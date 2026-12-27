// What ncnn's C API leaves out: whether a Vulkan device is there, its name, and its shutdown.
#include <ncnn/cpu.h>
#include <ncnn/gpu.h>
#include <cstring>

extern "C" int pawlette_gpu_count() { return ncnn::get_gpu_count(); }

extern "C" void pawlette_gpu_name(char* out, int size) {
    out[0] = 0;
    if (ncnn::get_gpu_count() > 0 && size > 0) {
        std::strncpy(out, ncnn::get_gpu_info(ncnn::get_default_gpu_index()).device_name(), size - 1);
        out[size - 1] = 0;
    }
}

extern "C" int pawlette_big_cpus() { return ncnn::get_physical_big_cpu_count(); }

extern "C" void pawlette_gpu_shutdown() { ncnn::destroy_gpu_instance(); }

#if defined(__ANDROID__)
// ncnn's Android build comes from a newer NDK whose libc++ hashes through this function; the
// NDK this library is built with has only the template it wraps.
#include <functional>
namespace std { inline namespace __ndk1 {
[[gnu::pure]] size_t __hash_memory(const void* p, size_t n) noexcept { return __murmur2_or_cityhash<size_t>()(p, n); }
} }
#endif
