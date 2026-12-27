//! `tiled_image` engine: tract runs an RGB 0..1 NCHW square model over overlapping tiles, threaded.
//! Alpha is scaled apart, never through the model.

use godot::prelude::*;
use std::collections::HashMap;
use std::io::Cursor;
use std::sync::atomic::{AtomicBool, AtomicI64, AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};
use std::thread::JoinHandle;
use tract_onnx::prelude::*;

#[derive(Clone, Copy)]
pub struct Layout {
    pub w: usize,
    pub h: usize,
    pub tile: usize,    // the model's input side
    pub overlap: usize, // of it, context thrown away on each side
    pub scale: usize,   // what the model enlarges by
    pub out: usize,     // what the result is enlarged by: it divides `scale`
}

impl Layout {
    fn valid(&self, bytes: usize) -> bool {
        self.w > 0 && self.h > 0 && bytes == self.w * self.h * 4 && self.tile > 2 * self.overlap
            && self.scale > 0 && self.out > 0 && self.scale % self.out == 0
    }
}

#[derive(Default)]
struct Shared {
    next: AtomicUsize,
    done: AtomicUsize,
    total: AtomicUsize,
    stop: AtomicBool,
    failed: AtomicBool,
}

/// One tile's input: the colours around cell (`cx`, `cy`), the edges repeated, clear pixels
/// given their neighbours' colour (white where none is near) so no fringe is invented.
fn tile_input(px: &[u8], l: &Layout, cx: usize, cy: usize) -> Vec<f32> {
    let t = l.tile;
    let core = t - 2 * l.overlap;
    let mut rgb = vec![[1f32; 3]; t * t];
    let mut known = vec![false; t * t];
    for j in 0..t {
        let y = (cy * core + j).saturating_sub(l.overlap).min(l.h - 1);
        for i in 0..t {
            let x = (cx * core + i).saturating_sub(l.overlap).min(l.w - 1);
            let p = &px[(y * l.w + x) * 4..(y * l.w + x) * 4 + 4];
            if p[3] > 0 {
                rgb[j * t + i] = [p[0] as f32 / 255.0, p[1] as f32 / 255.0, p[2] as f32 / 255.0];
                known[j * t + i] = true;
            }
        }
    }
    for _ in 0..l.overlap.max(4) {
        let before = known.clone();
        for j in 0..t {
            for i in 0..t {
                let k = j * t + i;
                if before[k] {
                    continue;
                }
                let near = [(i > 0).then(|| k - 1), (i + 1 < t).then(|| k + 1), (j > 0).then(|| k - t), (j + 1 < t).then(|| k + t)];
                if let Some(n) = near.into_iter().flatten().find(|&n| before[n]) {
                    rgb[k] = rgb[n];
                    known[k] = true;
                }
            }
        }
    }
    let mut out = vec![0f32; 3 * t * t];
    for (k, c) in rgb.iter().enumerate() {
        for n in 0..3 {
            out[n * t * t + k] = c[n];
        }
    }
    out
}

/// The input's alpha at a result pixel, between the four source pixels round it.
fn alpha_at(px: &[u8], l: &Layout, ox: usize, oy: usize) -> u8 {
    let at = |v: usize, n: usize| -> (usize, usize, f32) {
        let s = ((v as f32 + 0.5) / l.out as f32 - 0.5).clamp(0.0, (n - 1) as f32);
        (s as usize, (s as usize + 1).min(n - 1), s.fract())
    };
    let (x0, x1, fx) = at(ox, l.w);
    let (y0, y1, fy) = at(oy, l.h);
    let a = |x: usize, y: usize| px[(y * l.w + x) * 4 + 3] as f32;
    let top = a(x0, y0) * (1.0 - fx) + a(x1, y0) * fx;
    let bottom = a(x0, y1) * (1.0 - fx) + a(x1, y1) * fx;
    (top * (1.0 - fy) + bottom * fy).round() as u8
}

/// The result being put together: RGBA, and how much of each pixel's weight the tiles have put in
/// so far (tiles fade into each other across their borders, in whatever order they come).
struct Canvas {
    rgba: Vec<u8>,
    weight: Vec<u8>,
}

impl Canvas {
    fn new(l: &Layout) -> Mutex<Canvas> {
        let n = l.w * l.out * l.h * l.out;
        Mutex::new(Canvas { rgba: vec![0u8; n * 4], weight: vec![0u8; n] })
    }
}

/// Along one axis, what cell `c` of `cells` puts in the result: its core and, toward each
/// neighbour, `overlap` on both sides of the border, faded from 1 to 0 across them. In result
/// pixels: (first, end, weight of each).
fn span(l: &Layout, c: usize, cells: usize, len: usize) -> (usize, usize, Vec<f32>) {
    let core = l.tile - 2 * l.overlap;
    let (lo, hi, ov) = (c * core * l.out, ((c + 1) * core).min(len) * l.out, l.overlap * l.out);
    let first = if c > 0 { lo - ov } else { 0 };
    let end = if c + 1 < cells { hi + ov } else { len * l.out };
    let ramp = (2 * ov).max(1) as f32;
    let weights = (first..end)
        .map(|v| {
            let mut w = 1f32;
            if c > 0 && v < lo + ov {
                w *= ((v + ov - lo) as f32 + 0.5) / ramp;
            }
            if c + 1 < cells && v + ov >= hi {
                w *= ((hi + ov - v) as f32 - 0.5) / ramp;
            }
            w
        })
        .collect();
    (first, end, weights)
}

/// Puts a tile's colours (`at` gives the colour of a result pixel) into the canvas with its weights.
fn blend(canvas: &Mutex<Canvas>, px: &[u8], l: &Layout, cx: usize, cy: usize, at: &dyn Fn(usize, usize) -> [u8; 3]) {
    let core = l.tile - 2 * l.overlap;
    let (across, down) = (l.w.div_ceil(core), l.h.div_ceil(core));
    let (x0, x1, wx) = span(l, cx, across, l.w);
    let (y0, y1, wy) = span(l, cy, down, l.h);
    let piece: Vec<([u8; 3], u8)> = (y0..y1)
        .flat_map(|y| (x0..x1).map(move |x| (x, y)))
        .map(|(x, y)| (at(x, y), (wx[x - x0] * wy[y - y0] * 255.0).round().max(1.0) as u8))
        .collect();
    let ow = l.w * l.out;
    let mut c = canvas.lock().unwrap();
    for (y, row) in (y0..y1).zip(piece.chunks_exact(x1 - x0)) {
        for (x, &(rgb, w)) in (x0..x1).zip(row) {
            let k = y * ow + x;
            let had = c.weight[k] as u32;
            let total = (had + w as u32).min(255);
            for n in 0..3 {
                let old = c.rgba[k * 4 + n] as u32;
                c.rgba[k * 4 + n] = ((old * had + rgb[n] as u32 * w as u32 + total / 2) / total.max(1)).min(255) as u8;
            }
            if had == 0 {
                c.rgba[k * 4 + 3] = alpha_at(px, l, x, y);
            }
            c.weight[k] = total as u8;
        }
    }
}

fn run(model: &[u8], px: &[u8], l: Layout, threads: usize, shared: &Shared) -> TractResult<Vec<u8>> {
    let plan = tract_onnx::onnx()
        .model_for_read(&mut Cursor::new(model))?
        .with_input_fact(0, f32::fact([1, 3, l.tile, l.tile]).into())?
        .into_optimized()?
        .into_runnable()?;
    let side = l.tile * l.scale;
    Ok(tiles(px, l, threads, shared, &|input: Vec<f32>| {
        let out = Tensor::from_shape(&[1, 3, l.tile, l.tile], &input).and_then(|t| plan.run(tvec!(t.into()))).ok()?;
        let view = out[0].to_plain_array_view::<f32>().ok()?;
        view.as_slice().filter(|v| v.len() == 3 * side * side).map(|v| v.to_vec())
    }))
}

/// The same tiles through ncnn, run one at a time on ncnn's own thread. With a GPU, a CPU copy of
/// the model on the fast cores takes tiles too: on a tablet it is as fast as the GPU or faster.
#[cfg(ncnn)]
fn run_ncnn(param: &str, bin: Vec<u8>, px: &[u8], l: Layout, threads: usize, shared: &Shared) -> Option<Vec<u8>> {
    let cpu_bin = crate::gpu::has_gpu().then(|| bin.clone());
    let helper = |work: &(dyn Fn(&dyn Fn(Vec<f32>) -> Option<Vec<f32>>) + Sync)| {
        if let Some(cpu_bin) = &cpu_bin {
            crate::gpu::on_cpu(|| {
                crate::gpu::with_model(param, cpu_bin.clone(), crate::gpu::big_cpus(), false, |model| {
                    work(&|mut input: Vec<f32>| model.run(&mut input, l.tile, l.scale))
                })
            });
        }
    };
    // its own CPU threads only wait on the GPU, spinning on the cores the helper needs
    let gpu_threads = if cpu_bin.is_some() { 1 } else { threads };
    crate::gpu::on_worker(move || {
        crate::gpu::with_model(param, bin, gpu_threads, true, |model| {
            tiles_piped(px, l, shared, &|mut input: Vec<f32>| model.run(&mut input, l.tile, l.scale), &helper)
        })
    })
    .flatten()
}

/// Whether the cell has anything drawn in it: an empty one stays clear, unworked.
fn drawn(px: &[u8], l: &Layout, cx: usize, cy: usize) -> bool {
    let core = l.tile - 2 * l.overlap;
    let (x0, y0) = (cx * core, cy * core);
    (y0..(y0 + core).min(l.h)).any(|y| (x0..(x0 + core).min(l.w)).any(|x| px[(y * l.w + x) * 4 + 3] > 0))
}

/// The one colour of a tile, overlap included, when it has nothing else (paper, a flat fill): the
/// model gives back the same colour within 1%, so it is put straight in, unworked.
fn flat(px: &[u8], l: &Layout, cx: usize, cy: usize) -> Option<[u8; 4]> {
    let core = l.tile - 2 * l.overlap;
    let (x0, y0) = ((cx * core).saturating_sub(l.overlap), (cy * core).saturating_sub(l.overlap));
    let (x1, y1) = ((cx * core + core + l.overlap).min(l.w), (cy * core + core + l.overlap).min(l.h));
    let at = |x: usize, y: usize| -> [u8; 4] { px[(y * l.w + x) * 4..(y * l.w + x) * 4 + 4].try_into().unwrap() };
    let first = at(x0, y0);
    (y0..y1).all(|y| px[(y * l.w + x0) * 4..(y * l.w + x1) * 4].chunks_exact(4).all(|p| p == first)).then_some(first)
}

/// A cell of one colour into the result.
fn put_flat(canvas: &Mutex<Canvas>, px: &[u8], l: &Layout, cx: usize, cy: usize, rgba: [u8; 4]) {
    blend(canvas, px, l, cx, cy, &|_, _| [rgba[0], rgba[1], rgba[2]]);
}

/// A tile's model output (3 planes of side tile * scale) into the result, brought down to `out`
/// by averaging.
fn put_cell(canvas: &Mutex<Canvas>, px: &[u8], l: &Layout, cx: usize, cy: usize, model: &[f32]) {
    let core = l.tile - 2 * l.overlap;
    let side = l.tile * l.scale;
    let f = l.scale / l.out;
    // the tile's input starts `overlap` before its core (the picture's edge repeated): its corner in result pixels
    let (ox, oy) = ((cx * core * l.out) as isize - (l.overlap * l.out) as isize, (cy * core * l.out) as isize - (l.overlap * l.out) as isize);
    blend(canvas, px, l, cx, cy, &|x, y| {
        let (i, j) = ((x as isize - ox) as usize, (y as isize - oy) as usize);
        let mut rgb = [0u8; 3];
        for (c, v) in rgb.iter_mut().enumerate() {
            let mut sum = 0f32;
            for dy in 0..f {
                for dx in 0..f {
                    sum += model[c * side * side + (j * f + dy).min(side - 1) * side + (i * f + dx).min(side - 1)];
                }
            }
            *v = (sum / (f * f) as f32 * 255.0).round().clamp(0.0, 255.0) as u8;
        }
        rgb
    });
}

/// How fast one runner of the model has gone: tiles done and the time they took.
#[cfg(ncnn)]
#[derive(Default)]
struct Pace {
    tiles: AtomicUsize,
    micros: AtomicUsize,
}

#[cfg(ncnn)]
impl Pace {
    fn add(&self, since: std::time::Instant) {
        self.micros.fetch_add(since.elapsed().as_micros() as usize, Ordering::Relaxed);
        self.tiles.fetch_add(1, Ordering::Relaxed);
    }

    fn per_tile(&self) -> Option<usize> {
        let n = self.tiles.load(Ordering::Relaxed);
        (n > 0).then(|| self.micros.load(Ordering::Relaxed) / n)
    }
}

/// A second runner of the model (`work` given its `infer`) on its own thread; it returns at once when there is none.
#[cfg(ncnn)]
type Helper<'a> = &'a (dyn Fn(&(dyn Fn(&dyn Fn(Vec<f32>) -> Option<Vec<f32>>) + Sync)) + Sync);

/// `tiles` with `infer` on this thread, and the `helper`'s runner beside it while it keeps up, while
/// other threads cut the next tiles and put the finished ones in place, so the GPU is not left waiting.
#[cfg(ncnn)]
fn tiles_piped(px: &[u8], l: Layout, shared: &Shared, infer: &dyn Fn(Vec<f32>) -> Option<Vec<f32>>, helper: Helper) -> Vec<u8> {
    let core = l.tile - 2 * l.overlap;
    let (across, down) = (l.w.div_ceil(core), l.h.div_ceil(core));
    shared.total.store(across * down, Ordering::Relaxed);
    let result = Canvas::new(&l);
    let (in_tx, in_rx) = std::sync::mpsc::sync_channel::<(usize, Vec<f32>)>(2);
    let (out_tx, out_rx) = std::sync::mpsc::sync_channel::<(usize, Vec<f32>)>(2);
    let out_rx = Mutex::new(out_rx);
    let whole = &result;
    let in_rx = Mutex::new(Some(in_rx)); // taken away when the main runner ends, so the cutting stops
    let (main_pace, help_pace) = (Pace::default(), Pace::default());
    let consume = |infer: &dyn Fn(Vec<f32>) -> Option<Vec<f32>>, pace: &Pace, out_tx: std::sync::mpsc::SyncSender<(usize, Vec<f32>)>, helping: bool| loop {
        if helping && !worth_helping(&main_pace, &help_pace, shared) {
            break;
        }
        let got = in_rx.lock().unwrap().as_ref().map(|rx| rx.recv());
        let Some(Ok((k, input))) = got else { break };
        if shared.stop.load(Ordering::Relaxed) {
            break;
        }
        let since = std::time::Instant::now();
        let Some(values) = infer(input) else {
            shared.failed.store(true, Ordering::Relaxed);
            shared.stop.store(true, Ordering::Relaxed);
            break;
        };
        pace.add(since);
        if out_tx.send((k, values)).is_err() {
            break;
        }
    };
    let (consume, help_pace_ref, in_rx_ref) = (&consume, &help_pace, &in_rx);
    std::thread::scope(|scope| {
        scope.spawn(move || loop {
            let k = shared.next.fetch_add(1, Ordering::Relaxed);
            if k >= across * down || shared.stop.load(Ordering::Relaxed) {
                break;
            }
            if !drawn(px, &l, k % across, k / across) {
                shared.done.fetch_add(1, Ordering::Relaxed);
            } else if let Some(rgba) = flat(px, &l, k % across, k / across) {
                put_flat(whole, px, &l, k % across, k / across, rgba);
                shared.done.fetch_add(1, Ordering::Relaxed);
            } else if in_tx.send((k, tile_input(px, &l, k % across, k / across))).is_err() {
                break;
            }
        });
        for _ in 0..2 {
            scope.spawn(|| loop {
                let Ok((k, values)) = out_rx.lock().unwrap().recv() else { break };
                put_cell(&result, px, &l, k % across, k / across, &values);
                shared.done.fetch_add(1, Ordering::Relaxed);
            });
        }
        let help_tx = out_tx.clone();
        scope.spawn(move || helper(&|infer| consume(infer, help_pace_ref, help_tx.clone(), true)));
        consume(infer, &main_pace, out_tx, false);
        in_rx_ref.lock().unwrap().take();
    });
    if shared.stop.load(Ordering::Relaxed) {
        return Vec::new();
    }
    result.into_inner().unwrap().rgba
}

/// Whether the helper should take another tile: only once the main runner has a pace, and only while
/// its own tile would be done before the main runner finishes the rest alone (no straggler at the end).
#[cfg(ncnn)]
fn worth_helping(main: &Pace, help: &Pace, shared: &Shared) -> bool {
    loop {
        if shared.stop.load(Ordering::Relaxed) {
            return false;
        }
        let left = shared.total.load(Ordering::Relaxed).saturating_sub(shared.done.load(Ordering::Relaxed));
        if left == 0 {
            return false;
        }
        if let Some(main) = main.per_tile() {
            return help.per_tile().map_or(left >= 4, |own| own <= main * left.saturating_sub(1));
        }
        std::thread::sleep(std::time::Duration::from_millis(20));
    }
}

/// The picture cut into overlapping tiles, each run through `infer` (3 planes in, 3 planes of
/// side tile * scale out) on `threads` threads (0: on this one), and put together; empty if stopped or failed.
fn tiles(px: &[u8], l: Layout, threads: usize, shared: &Shared, infer: &(dyn Fn(Vec<f32>) -> Option<Vec<f32>> + Sync)) -> Vec<u8> {
    let core = l.tile - 2 * l.overlap;
    let (across, down) = (l.w.div_ceil(core), l.h.div_ceil(core));
    shared.total.store(across * down, Ordering::Relaxed);
    let result = Canvas::new(&l);
    let work = || {
        loop {
            let k = shared.next.fetch_add(1, Ordering::Relaxed);
            if k >= across * down || shared.stop.load(Ordering::Relaxed) {
                break;
            }
            let (cx, cy) = (k % across, k / across);
            if let Some(rgba) = drawn(px, &l, cx, cy).then(|| flat(px, &l, cx, cy)).flatten() {
                put_flat(&result, px, &l, cx, cy, rgba);
            } else if drawn(px, &l, cx, cy) {
                let Some(values) = infer(tile_input(px, &l, cx, cy)) else {
                    shared.failed.store(true, Ordering::Relaxed);
                    shared.stop.store(true, Ordering::Relaxed);
                    break;
                };
                put_cell(&result, px, &l, cx, cy, &values);
            }
            shared.done.fetch_add(1, Ordering::Relaxed);
        }
    };
    if threads == 0 {
        work();
    } else {
        std::thread::scope(|scope| {
            for _ in 0..threads {
                scope.spawn(work);
            }
        });
    }
    if shared.stop.load(Ordering::Relaxed) {
        return Vec::new();
    }
    result.into_inner().unwrap().rgba
}

type Job = (Arc<Shared>, JoinHandle<Vec<u8>>);
static JOBS: Mutex<Option<HashMap<i64, Job>>> = Mutex::new(None);
static NEXT: AtomicI64 = AtomicI64::new(1);

/// Runs `work` on its own thread; the id to follow it by.
fn spawn(work: impl FnOnce(&Shared) -> Vec<u8> + Send + 'static) -> i64 {
    let shared = Arc::new(Shared::default());
    let seen = shared.clone();
    let handle = std::thread::spawn(move || work(&seen));
    let id = NEXT.fetch_add(1, Ordering::Relaxed);
    JOBS.lock().unwrap().get_or_insert_with(Default::default).insert(id, (shared, handle));
    id
}

#[derive(GodotClass)]
#[class(no_init)]
struct Upscale {}

#[godot_api]
impl Upscale {
    /// Starts the model over an RGBA image; the id of the job, 0 if the sizes do not fit.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn start(model: PackedByteArray, rgba: PackedByteArray, width: i32, height: i32, tile: i32, overlap: i32, scale: i32, out_scale: i32, threads: i32) -> i64 {
        let l = Layout { w: width.max(0) as usize, h: height.max(0) as usize, tile: tile.max(0) as usize, overlap: overlap.max(0) as usize,
            scale: scale.max(0) as usize, out: out_scale.max(0) as usize };
        let px = rgba.to_vec();
        if !l.valid(px.len()) {
            return 0;
        }
        let model = model.to_vec();
        spawn(move |seen| {
            run(&model, &px, l, threads.max(1) as usize, seen).unwrap_or_else(|e| {
                eprintln!("PENPLUGIN tiled_image failed: {e}");
                seen.failed.store(true, Ordering::Relaxed);
                Vec::new()
            })
        })
    }

    /// `start` through ncnn: the model as an ncnn graph (`param`, text) and weights (`bin`), on the
    /// GPU where Vulkan has one. 0 when this build has no ncnn or the sizes do not fit: the caller
    /// then runs the ONNX model with `start`.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn start_ncnn(param: GString, bin: PackedByteArray, rgba: PackedByteArray, width: i32, height: i32, tile: i32, overlap: i32, scale: i32, out_scale: i32, threads: i32) -> i64 {
        #[cfg(ncnn)]
        {
            let l = Layout { w: width.max(0) as usize, h: height.max(0) as usize, tile: tile.max(0) as usize, overlap: overlap.max(0) as usize,
                scale: scale.max(0) as usize, out: out_scale.max(0) as usize };
            let px = rgba.to_vec();
            if !l.valid(px.len()) || l.tile % 2 != 0 {
                return 0;
            }
            let (param, bin) = (param.to_string(), bin.to_vec());
            spawn(move |seen| {
                run_ncnn(&param, bin, &px, l, threads.max(1) as usize, seen).unwrap_or_else(|| {
                    eprintln!("PENPLUGIN ncnn failed");
                    seen.failed.store(true, Ordering::Relaxed);
                    Vec::new()
                })
            })
        }
        #[cfg(not(ncnn))]
        {
            let _ = (param, bin, rgba, width, height, tile, overlap, scale, out_scale, threads);
            0
        }
    }

    /// The GPU ncnn runs the models on, "cpu" without one, "" when this build has no ncnn.
    #[func]
    fn device() -> GString {
        #[cfg(ncnn)]
        {
            let d = crate::gpu::device();
            GString::from(if d.is_empty() { "cpu" } else { d.as_str() })
        }
        #[cfg(not(ncnn))]
        GString::new()
    }

    /// The `flats` engine over an RGBA image, a job as `start`'s.
    #[func]
    fn start_flats(rgba: PackedByteArray, width: i32, height: i32, gap: i32) -> i64 {
        let (w, h, px) = (width.max(0) as usize, height.max(0) as usize, rgba.to_vec());
        if w == 0 || h == 0 || px.len() != w * h * 4 {
            return 0;
        }
        spawn(move |_| crate::flats::run(&px, w, h, gap.clamp(0, 32) as usize))
    }

    /// The `matte` engine over an RGBA image, a job as `start`'s.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn start_matte(model: PackedByteArray, rgba: PackedByteArray, width: i32, height: i32, side: i32, mean: Vector3, std: Vector3) -> i64 {
        let (w, h, side, px) = (width.max(0) as usize, height.max(0) as usize, side.max(0) as usize, rgba.to_vec());
        if w == 0 || h == 0 || side == 0 || px.len() != w * h * 4 {
            return 0;
        }
        let model = model.to_vec();
        spawn(move |seen| {
            crate::matte::run(&model, &px, w, h, side, [mean.x, mean.y, mean.z], [std.x, std.y, std.z]).unwrap_or_else(|e| {
                eprintln!("PENPLUGIN matte failed: {e}");
                seen.failed.store(true, Ordering::Relaxed);
                Vec::new()
            })
        })
    }

    /// The `line_art` engine over an RGBA image on paper, run once no longer than `side`; a job
    /// as `start`'s, giving grey lines on white at the image's size.
    #[func]
    fn start_lineart(model: PackedByteArray, rgba: PackedByteArray, width: i32, height: i32, side: i32) -> i64 {
        let (w, h, px) = (width.max(0) as usize, height.max(0) as usize, rgba.to_vec());
        if w == 0 || h == 0 || side < 64 || px.len() != w * h * 4 {
            return 0;
        }
        let model = model.to_vec();
        spawn(move |seen| {
            crate::lineart::run(&model, &px, w, h, side as usize).unwrap_or_else(|e| {
                eprintln!("PENPLUGIN line_art failed: {e}");
                seen.failed.store(true, Ordering::Relaxed);
                Vec::new()
            })
        })
    }

    /// The `local_ai` eraser over a 512 px square: `mask` marks what to fill, a job as `start`'s.
    #[func]
    fn start_inpaint(model: PackedByteArray, rgba: PackedByteArray, mask: PackedByteArray) -> i64 {
        let n = crate::inpaint::SIDE * crate::inpaint::SIDE;
        let (px, mask) = (rgba.to_vec(), mask.to_vec());
        if px.len() != n * 4 || mask.len() != n {
            return 0;
        }
        let model = model.to_vec();
        spawn(move |seen| {
            crate::inpaint::run(&model, &px, &mask).unwrap_or_else(|e| {
                eprintln!("PENPLUGIN inpaint failed: {e}");
                seen.failed.store(true, Ordering::Relaxed);
                Vec::new()
            })
        })
    }

    /// 0..1 of the tiles worked, -1 if the model failed.
    #[func]
    fn progress(id: i64) -> f32 {
        let jobs = JOBS.lock().unwrap();
        let Some((s, _)) = jobs.as_ref().and_then(|m| m.get(&id)) else { return -1.0 };
        if s.failed.load(Ordering::Relaxed) {
            return -1.0;
        }
        s.done.load(Ordering::Relaxed) as f32 / s.total.load(Ordering::Relaxed).max(1) as f32
    }

    #[func]
    fn done(id: i64) -> bool {
        JOBS.lock().unwrap().as_ref().and_then(|m| m.get(&id)).is_none_or(|(_, h)| h.is_finished())
    }

    /// Asks the job to stop; it ends after the tiles in hand. Still to be taken.
    #[func]
    fn cancel(id: i64) {
        if let Some((s, _)) = JOBS.lock().unwrap().as_ref().and_then(|m| m.get(&id)) {
            s.stop.store(true, Ordering::Relaxed);
        }
    }

    /// The result, empty if it failed or was cancelled; the id is forgotten.
    #[func]
    fn take(id: i64) -> PackedByteArray {
        let job = JOBS.lock().unwrap().as_mut().and_then(|m| m.remove(&id));
        match job.map(|(_, h)| h.join()) {
            Some(Ok(v)) => PackedByteArray::from(v.as_slice()),
            _ => PackedByteArray::new(),
        }
    }
}
