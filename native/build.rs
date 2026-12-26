// ncnn (Vulkan) for the image models when NCNN_DIR names an unpacked ncnn release for the target
// (its include/ and lib/); without it the models run on tract alone.
use std::env;
use std::path::PathBuf;

fn main() {
    println!("cargo::rustc-check-cfg=cfg(ncnn)");
    println!("cargo::rerun-if-env-changed=NCNN_DIR");
    println!("cargo::rerun-if-changed=cpp/gpu_shim.cpp");
    let Ok(dir) = env::var("NCNN_DIR") else { return };
    let dir = PathBuf::from(dir);
    let os = env::var("CARGO_CFG_TARGET_OS").unwrap();
    let (include, lib) = if os == "macos" {
        (dir.join("ncnn.framework/Headers"), dir.clone())
    } else {
        (dir.join("include"), dir.join("lib"))
    };
    let mut cc = cc::Build::new();
    cc.cpp(true).file("cpp/gpu_shim.cpp").include(&include);
    if os == "windows" {
        cc.static_crt(false);
    } else {
        cc.flag("-std=c++11");
    }
    if os == "android" {
        cc.cpp_link_stdlib(None);  // libc++ linked in whole below: Godot's libc++_shared is older than ncnn's
    }
    cc.compile("pawlette_gpu_shim");
    println!("cargo::rustc-cfg=ncnn");
    match os.as_str() {
        "macos" => {
            for fw in ["ncnn", "glslang", "openmp"] {
                if dir.join(format!("{fw}.framework")).exists() {
                    println!("cargo::rustc-link-search=framework={}", dir.display());
                    println!("cargo::rustc-link-lib=framework={fw}");
                }
            }
            // ncnn's Vulkan on Metal: MoltenVK, put beside the frameworks as libMoltenVK.a
            if dir.join("libMoltenVK.a").exists() {
                println!("cargo::rustc-link-search=native={}", dir.display());
                println!("cargo::rustc-link-lib=static=MoltenVK");
                for fw in ["Metal", "IOSurface", "QuartzCore", "CoreGraphics", "IOKit", "Foundation", "AppKit"] {
                    println!("cargo::rustc-link-lib=framework={fw}");
                }
                // MoltenVK's @available checks call into clang's runtime, which rustc does not link
                let res = std::process::Command::new("cc").arg("--print-resource-dir").output().expect("cc");
                let res = PathBuf::from(String::from_utf8_lossy(&res.stdout).trim().to_string());
                println!("cargo::rustc-link-search=native={}", res.join("lib/darwin").display());
                println!("cargo::rustc-link-lib=static=clang_rt.osx");
            }
            println!("cargo::rustc-link-lib=c++");
        }
        _ => {
            println!("cargo::rustc-link-search=native={}", lib.display());
            for l in ["ncnn", "glslang", "SPIRV", "MachineIndependent", "GenericCodeGen", "OSDependent", "glslang-default-resource-limits"] {
                println!("cargo::rustc-link-lib=static={l}");
            }
            match os.as_str() {
                "android" => {
                    // the NDK's OpenMP, linked in: the app ships no libomp.so
                    let ndk = env::var("ANDROID_NDK_HOME").expect("ANDROID_NDK_HOME");
                    let clang = PathBuf::from(ndk).join("toolchains/llvm/prebuilt/linux-x86_64/lib/clang");
                    let ver = std::fs::read_dir(&clang).unwrap().flatten().map(|e| e.path()).max().unwrap();
                    println!("cargo::rustc-link-search=native={}", ver.join("lib/linux/aarch64").display());
                    println!("cargo::rustc-link-lib=static=omp");
                    println!("cargo::rustc-link-lib=static=c++_static");
                    println!("cargo::rustc-link-lib=static=c++abi");
                    println!("cargo::rustc-link-lib=dl");
                    println!("cargo::rustc-link-lib=log");
                    println!("cargo::rustc-link-lib=android");
                }
                "windows" => {}
                _ => {
                    println!("cargo::rustc-link-lib=gomp");
                    println!("cargo::rustc-link-lib=stdc++");
                    println!("cargo::rustc-link-lib=dl");
                }
            }
        }
    }
}
