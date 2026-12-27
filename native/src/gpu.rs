//! ncnn with Vulkan for the `tiled_image` models: the GPU where there is one, as Upscayl does.
//! Built only with NCNN_DIR (see build.rs).

use std::ffi::{c_char, c_int, c_void, CStr, CString};

#[allow(non_camel_case_types)]
type handle = *mut c_void;

unsafe extern "C" {
    fn ncnn_option_create() -> handle;
    fn ncnn_option_destroy(opt: handle);
    fn ncnn_option_set_num_threads(opt: handle, n: c_int);
    fn ncnn_option_set_use_vulkan_compute(opt: handle, on: c_int);
    fn ncnn_net_create() -> handle;
    fn ncnn_net_destroy(net: handle);
    fn ncnn_net_set_option(net: handle, opt: handle);
    fn ncnn_net_load_param_memory(net: handle, mem: *const c_char) -> c_int;
    fn ncnn_net_load_model_memory(net: handle, mem: *const u8) -> usize;
    fn ncnn_extractor_create(net: handle) -> handle;
    fn ncnn_extractor_destroy(ex: handle);
    fn ncnn_extractor_input(ex: handle, name: *const c_char, mat: handle) -> c_int;
    fn ncnn_extractor_extract(ex: handle, name: *const c_char, mat: *mut handle) -> c_int;
    fn ncnn_mat_create_external_3d(w: c_int, h: c_int, c: c_int, data: *mut c_void, allocator: handle) -> handle;
    fn ncnn_mat_destroy(mat: handle);
    fn ncnn_mat_get_w(mat: handle) -> c_int;
    fn ncnn_mat_get_h(mat: handle) -> c_int;
    fn ncnn_mat_get_c(mat: handle) -> c_int;
    fn ncnn_mat_get_channel_data(mat: handle, c: c_int) -> *mut c_void;
    fn pawlette_gpu_count() -> c_int;
    fn pawlette_gpu_name(out: *mut c_char, size: c_int);
    fn pawlette_gpu_shutdown();
    fn pawlette_big_cpus() -> c_int;
}

type Work = Box<dyn FnOnce() + Send + 'static>;

/// Runs `f` on the one thread all ncnn GPU work uses, and waits for it. libomp shuts down when the thread
/// that started it ends, and starting it again aborts on some Android devices, so that thread never ends.
pub fn on_worker<R: Send>(f: impl FnOnce() -> R + Send) -> Option<R> {
    worker(0, f)
}

/// `on_worker` for the CPU copy of a model that helps the GPU, on a second thread kept the same way.
pub fn on_cpu<R: Send>(f: impl FnOnce() -> R + Send) -> Option<R> {
    worker(1, f)
}

fn worker<R: Send>(lane: usize, f: impl FnOnce() -> R + Send) -> Option<R> {
    static TX: [std::sync::OnceLock<std::sync::Mutex<std::sync::mpsc::Sender<Work>>>; 2] = [const { std::sync::OnceLock::new() }; 2];
    let tx = TX[lane].get_or_init(|| {
        let (tx, rx) = std::sync::mpsc::channel::<Work>();
        std::thread::Builder::new()
            .name(if lane == 0 { "ncnn".into() } else { "ncnn-cpu".into() })
            .spawn(move || {
                for work in rx {
                    let _ = std::panic::catch_unwind(std::panic::AssertUnwindSafe(work));
                }
            })
            .expect("ncnn thread");
        std::sync::Mutex::new(tx)
    });
    let (done_tx, done_rx) = std::sync::mpsc::sync_channel(1);
    let work: Box<dyn FnOnce() + Send + '_> = Box::new(move || {
        let _ = done_tx.send(f());
    });
    // SAFETY: this call blocks until `work` has run or been dropped (done_rx returns), so what `f`
    // borrows outlives it.
    let work: Work = unsafe { std::mem::transmute(work) };
    tx.lock().unwrap().send(work).ok()?;
    done_rx.recv().ok()
}

thread_local! {
    /// The last model loaded on the ncnn thread, kept for the next job: loading it (weights to the
    /// GPU, shaders compiled) takes longer than many tiles.
    static LOADED: std::cell::RefCell<Option<(u64, Model)>> = const { std::cell::RefCell::new(None) };
}

/// `f` with the model of `param` and `bin`, loaded once and kept while the same one is asked for,
/// on the GPU when `vulkan` and there is one. Only on an ncnn thread (`on_worker`, `on_cpu`).
pub fn with_model<R>(param: &str, bin: Vec<u8>, threads: usize, vulkan: bool, f: impl FnOnce(&Model) -> R) -> Option<R> {
    use std::hash::{Hash, Hasher};
    let mut h = std::collections::hash_map::DefaultHasher::new();
    (param, &bin, threads, vulkan).hash(&mut h);
    let key = h.finish();
    LOADED.with_borrow_mut(|slot| {
        if slot.as_ref().is_none_or(|(k, _)| *k != key) {
            *slot = None; // the old model leaves the GPU before the new one comes
            *slot = Some((key, Model::load(param, bin, threads, vulkan)?));
        }
        slot.as_ref().map(|(_, m)| f(m))
    })
}

/// The Vulkan device ncnn would use, or "" when there is none (ncnn then runs on the CPU).
pub fn device() -> String {
    unsafe {
        if pawlette_gpu_count() <= 0 {
            return String::new();
        }
        let mut name = [0 as c_char; 256];
        pawlette_gpu_name(name.as_mut_ptr(), name.len() as c_int);
        CStr::from_ptr(name.as_ptr()).to_string_lossy().into_owned()
    }
}

/// Whether ncnn has a Vulkan device to run the models on.
pub fn has_gpu() -> bool {
    unsafe { pawlette_gpu_count() > 0 }
}

/// The CPU's fast cores: the threads a CPU copy of a model runs on (the slow ones only hold it back).
pub fn big_cpus() -> usize {
    unsafe { pawlette_big_cpus().max(1) as usize }
}

/// Lets the Vulkan device go before the process ends (some drivers crash on one left open).
pub fn shutdown() {
    unsafe { pawlette_gpu_shutdown() }
}

/// A loaded model; tiles are run through it one extractor each.
pub struct Model {
    net: handle,
    opt: handle,
    _bin: Vec<u8>, // ncnn reads the weights in place: they live as long as the net
}

unsafe impl Send for Model {}
unsafe impl Sync for Model {}

impl Model {
    pub fn load(param: &str, bin: Vec<u8>, threads: usize, vulkan: bool) -> Option<Model> {
        let param = CString::new(param).ok()?;
        unsafe {
            let opt = ncnn_option_create();
            ncnn_option_set_num_threads(opt, threads.max(1) as c_int);
            ncnn_option_set_use_vulkan_compute(opt, (vulkan && pawlette_gpu_count() > 0) as c_int);
            let net = ncnn_net_create();
            ncnn_net_set_option(net, opt);
            let model = Model { net, opt, _bin: bin };
            if ncnn_net_load_param_memory(net, param.as_ptr()) != 0 || ncnn_net_load_model_memory(net, model._bin.as_ptr()) == 0 {
                return None;
            }
            Some(model)
        }
    }

    /// `input`: 3 planes of `side` x `side`; the output's planes, side * scale each, or None.
    pub fn run(&self, input: &mut [f32], side: usize, scale: usize) -> Option<Vec<f32>> {
        unsafe {
            let ex = ncnn_extractor_create(self.net);
            let inp = ncnn_mat_create_external_3d(side as c_int, side as c_int, 3, input.as_mut_ptr() as *mut c_void, std::ptr::null_mut());
            let mut out: handle = std::ptr::null_mut();
            // pnnx names the graph's ends in0 and out0
            let ok = ncnn_extractor_input(ex, c"in0".as_ptr(), inp) == 0 && ncnn_extractor_extract(ex, c"out0".as_ptr(), &mut out) == 0 && !out.is_null();
            let o = side * scale;
            let got = if ok && ncnn_mat_get_w(out) as usize == o && ncnn_mat_get_h(out) as usize == o && ncnn_mat_get_c(out) == 3 {
                let mut planes = vec![0f32; 3 * o * o];
                for c in 0..3 {
                    let src = ncnn_mat_get_channel_data(out, c as c_int) as *const f32;
                    std::ptr::copy_nonoverlapping(src, planes[c * o * o..].as_mut_ptr(), o * o);
                }
                Some(planes)
            } else {
                None
            };
            if !out.is_null() {
                ncnn_mat_destroy(out);
            }
            ncnn_mat_destroy(inp);
            ncnn_extractor_destroy(ex);
            got
        }
    }
}

impl Drop for Model {
    fn drop(&mut self) {
        unsafe {
            ncnn_net_destroy(self.net);
            ncnn_option_destroy(self.opt);
        }
    }
}
