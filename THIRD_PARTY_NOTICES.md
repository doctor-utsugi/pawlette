# Third-party notices

Pawlette is under the GPL version 3 (see `LICENSE`) and built on components
made by others. Those components keep their own licences, listed here; their terms
apply to them, not Pawlette's licence.

## Engine

- **Godot Engine** 4.7 (MIT), (c) 2014-present Godot Engine contributors,
  (c) 2007-2014 Juan Linietsky, Ariel Manzur. Godot bundles third-party
  libraries under their own licences (FreeType, mbedTLS, HarfBuzz, ICU and
  others); the full list ships with the engine and is shown by the app
  through `Engine.get_copyright_info()`.
- **godot-rust** (`godot` crate and its sub-crates), MPL-2.0. Used unchanged;
  its source is at https://github.com/godot-rust/gdext.
- **Android**: Godot's Gradle template and `godot-lib` (MIT), AndroidX
  `input-motionprediction` and `print` (Apache-2.0).

## Code

- **ncnn** 20261020 by Tencent (BSD-3-Clause), linked into the native library to run the
  image models on the GPU through Vulkan; source at https://github.com/Tencent/ncnn. It
  includes **glslang** (BSD-3-Clause and others, https://github.com/KhronosGroup/glslang).
  On macOS **MoltenVK** 1.4.2 (Apache-2.0, https://github.com/KhronosGroup/MoltenVK) runs
  Vulkan on Metal. OpenMP comes from LLVM (Apache-2.0 with LLVM exception) on Android and
  macOS, from GCC's libgomp (GPL with the GCC runtime exception) on Linux, and from
  Microsoft's `vcomp140.dll` and `msvcp140.dll` (Visual C++ redistributable) on Windows.

- **spectral.js** by Ronald van Wijnen (MIT): the spectral pigment mixing
  tables in `native/src/pigment.rs` and `pigment_shader.gd` are taken from it.

  ```
  MIT License

  Copyright (c) 2025 Ronald van Wijnen

  Permission is hereby granted, free of charge, to any person obtaining a copy
  of this software and associated documentation files (the "Software"), to deal
  in the Software without restriction, including without limitation the rights
  to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
  copies of the Software, and to permit persons to whom the Software is
  furnished to do so, subject to the following conditions:

  The above copyright notice and this permission notice shall be included in all
  copies or substantial portions of the Software.

  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
  OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
  SOFTWARE.
  ```

- **SQLite** (public domain), bundled through `rusqlite`.
- **jpeg-encoder**: this software is based in part on the work of the
  Independent JPEG Group.

## Models

- **MediaPipe BlazePose and hand landmark models** (Apache-2.0), Google LLC,
  converted to ONNX in `pose3d/scan/` for the pose scan.
- **Real-ESRGAN realesr-animevideov3** (BSD-3-Clause), (c) 2021 Xintao Wang,
  converted to ONNX in `plugins_bundled/upscale-anime/`, licence next to it.
- **informative-drawings line generator** (MIT), (c) 2022 Caroline Chan, the `sk_model.pth`
  weights, converted to ONNX in `plugins_bundled/line-art/`, licence next to it.
- **Figures and poses in `figures/`** are built by `tools/figures/make_figures.py` from
  MakeHuman's CC0 data (the base mesh, rig, weights and morph targets of
  `makehumancommunity/mpfb2`, and the cartoon01, poses01 and poses02 asset packs). The full list, file by
  file, is in `figures/SOURCES.md`.
- **Chibi figures and hairstyles** (`figures/free_chibi*`, `figures/hair/`) are converted by `tools/figures/convert_styloo.py`
  from "Chibi Characters" by styloo, CC0 1.0 as stated on <https://styloo.itch.io/chibi>; the plain ones
  by `tools/figures/make_chibi_doll.py`. The broad chibi's hair is "Anime Hair 2" by neutralize, CC BY 4.0,
  <https://sketchfab.com/3d-models/anime-hair-2-648b24e89b6648f58e85559105097915>, tinted brown
  (read 5 December 2026).
- **More hairstyles in `figures/hair/`**: three more from styloo's "Chibi Characters" (CC0 1.0), and
  "Anime Hair" 1 to 19 (not 12) by neutralize on Sketchfab, CC BY 4.0, each credited with its address in
  `figures/hair/hair.json` and in the app where the style is picked. Changed from the originals: the head
  and face removed, one mesh in head-relative units, flat colour.
- **Quaternius hairstyles** (`figures/hair/quaternius_*`) are converted by `tools/figures/convert_quaternius.py`
  from "Universal Base Characters" by Quaternius, CC0 1.0 (<https://quaternius.com>), with the grey textures tinted.

## Fonts (SIL Open Font License 1.1)

Each font's licence is next to it in `fonts/`.

- Inter, IBM Plex Sans Condensed
- Comic Neue, Shantell Sans, Patrick Hand, Kalam, Bangers, Mochiy Pop One

## Icons

- **Lucide** (ISC), (c) Lucide Icons and Contributors; some icons derive from
  Feather (MIT, the same text as spectral.js's above), Copyright (c)
  2013-present Cole Bemis. The list of those icons is in `art/lucide/LICENSE`.

  ```
  ISC License

  Copyright (c) 2026 Lucide Icons and Contributors

  Permission to use, copy, modify, and/or distribute this software for any
  purpose with or without fee is hereby granted, provided that the above
  copyright notice and this permission notice appear in all copies.

  THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
  WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
  MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
  ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES
  WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN
  ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF
  OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
  ```

## Colour profiles

- `profiles/FOGRA39L_coated.icc` (CC0), from colord.

## Rust crates

The native library links these crates (from `native/Cargo.lock`); where a
crate offers a choice of licences, Pawlette uses it under MIT or Apache-2.0.

| Crate | Licence |
|---|---|
| adler2 2.0.1 | 0BSD OR MIT OR Apache-2.0 |
| ahash 0.8.12 | MIT OR Apache-2.0 |
| anyhow 1.0.104 | MIT OR Apache-2.0 |
| anymap3 1.1.0 | BlueOak-1.0.0 OR MIT OR Apache-2.0 |
| autocfg 1.5.1 | Apache-2.0 OR MIT |
| bitflags 1.3.2 | MIT/Apache-2.0 |
| bitflags 2.13.2 | MIT OR Apache-2.0 |
| bit-set 0.11.1 | Apache-2.0 OR MIT |
| bit-vec 0.10.1 | Apache-2.0 OR MIT |
| borsh 1.8.1 | MIT OR Apache-2.0 |
| borsh-derive 1.8.1 | Apache-2.0 |
| byteorder 1.5.0 | Unlicense OR MIT |
| bytes 1.12.1 | MIT |
| cc 1.6.0 | MIT OR Apache-2.0 |
| cfg_aliases 0.2.2 | MIT |
| cfg-if 1.0.5 | MIT OR Apache-2.0 |
| chacha20 0.10.2 | MIT OR Apache-2.0 |
| color_quant 1.1.0 | MIT |
| cpufeatures 0.3.1 | MIT OR Apache-2.0 |
| crc32fast 1.5.2 | MIT OR Apache-2.0 |
| crossbeam-deque 0.8.8 | MIT OR Apache-2.0 |
| crossbeam-epoch 0.9.21 | MIT OR Apache-2.0 |
| crossbeam-utils 0.8.23 | MIT OR Apache-2.0 |
| crunchy 0.2.4 | MIT |
| derive-new 0.7.0 | MIT |
| downcast-rs 2.0.2 | MIT OR Apache-2.0 |
| dyn-clone 1.0.20 | MIT OR Apache-2.0 |
| dyn-hash 1.0.0 | MIT OR Apache-2.0 |
| either 1.18.0 | MIT OR Apache-2.0 |
| equivalent 1.0.2 | Apache-2.0 OR MIT |
| erased-serde 0.4.10 | MIT OR Apache-2.0 |
| errno 0.3.14 | MIT OR Apache-2.0 |
| fallible-iterator 0.3.0 | MIT/Apache-2.0 |
| fallible-streaming-iterator 0.1.9 | MIT/Apache-2.0 |
| fdeflate 0.3.7 | MIT OR Apache-2.0 |
| filetime 0.2.29 | MIT/Apache-2.0 |
| find-msvc-tools 0.1.14 | MIT OR Apache-2.0 |
| flate2 1.1.10 | MIT OR Apache-2.0 |
| float-ord 0.3.2 | MIT / Apache-2.0 |
| foldhash 0.2.0 | Zlib |
| gdextension-api 0.5.1 | MPL-2.0 |
| getrandom 0.4.3 | MIT OR Apache-2.0 |
| gif 0.13.3 | MIT OR Apache-2.0 |
| glam 0.32.1 | MIT OR Apache-2.0 |
| godot 0.5.5 | MPL-2.0 |
| godot-bindings 0.5.5 | MPL-2.0 |
| godot-cell 0.5.5 | MPL-2.0 |
| godot-codegen 0.5.5 | MPL-2.0 |
| godot-core 0.5.5 | MPL-2.0 |
| godot-ffi 0.5.5 | MPL-2.0 |
| godot-macros 0.5.5 | MPL-2.0 |
| half 2.7.1 | MIT OR Apache-2.0 |
| hashbrown 0.14.5 | MIT OR Apache-2.0 |
| hashbrown 0.16.1 | MIT OR Apache-2.0 |
| hashbrown 0.17.1 | MIT OR Apache-2.0 |
| hashlink 0.9.1 | MIT OR Apache-2.0 |
| heck 0.5.0 | MIT OR Apache-2.0 |
| indexmap 2.14.2 | Apache-2.0 OR MIT |
| inventory 0.3.24 | MIT OR Apache-2.0 |
| itertools 0.14.0 | MIT OR Apache-2.0 |
| itertools 0.15.0 | MIT OR Apache-2.0 |
| itoa 1.0.18 | MIT OR Apache-2.0 |
| jpeg-encoder 0.6.1 | (MIT OR Apache-2.0) AND IJG |
| lazy_static 1.5.1 | MIT OR Apache-2.0 |
| libc 0.2.190 | MIT OR Apache-2.0 |
| libm 0.2.16 | MIT |
| libsqlite3-sys 0.30.1 | MIT |
| linux-raw-sys 0.12.1 | Apache-2.0 WITH LLVM-exception OR Apache-2.0 OR MIT |
| lock_api 0.4.14 | MIT OR Apache-2.0 |
| log 0.4.34 | MIT OR Apache-2.0 |
| maplit 1.0.2 | MIT/Apache-2.0 |
| matrixmultiply 0.3.11 | MIT/Apache-2.0 |
| memchr 2.8.3 | Unlicense OR MIT |
| memmap2 0.9.11 | MIT OR Apache-2.0 |
| memo-map 0.3.4 | Apache-2.0 |
| minijinja 2.24.0 | Apache-2.0 |
| miniz_oxide 0.8.9 | MIT OR Zlib OR Apache-2.0 |
| miniz_oxide 0.9.1 | MIT OR Zlib OR Apache-2.0 |
| nanoserde 0.2.1 | MIT OR Apache-2.0 |
| nanoserde-derive 0.2.1 | MIT |
| ndarray 0.17.2 | MIT OR Apache-2.0 |
| nom 8.0.0 | MIT |
| nom-language 0.1.0 | MIT |
| num-bigint 0.4.8 | MIT OR Apache-2.0 |
| num-complex 0.4.6 | MIT OR Apache-2.0 |
| num-integer 0.1.47 | MIT OR Apache-2.0 |
| num-rational 0.4.2 | MIT OR Apache-2.0 |
| num-traits 0.2.19 | MIT OR Apache-2.0 |
| once_cell 1.21.4 | MIT OR Apache-2.0 |
| parking_lot 0.12.5 | MIT OR Apache-2.0 |
| parking_lot_core 0.9.12 | MIT OR Apache-2.0 |
| pastey 0.2.3 | MIT OR Apache-2.0 |
| pkg-config 0.3.34 | MIT OR Apache-2.0 |
| png 0.17.16 | MIT OR Apache-2.0 |
| portable-atomic 1.15.0 | Apache-2.0 OR MIT |
| portable-atomic-util 0.2.8 | Apache-2.0 OR MIT |
| primal-check 0.3.4 | MIT OR Apache-2.0 |
| proc-macro2 1.0.107 | MIT OR Apache-2.0 |
| proc-macro-crate 3.5.0 | MIT OR Apache-2.0 |
| prost 0.14.4 | Apache-2.0 |
| prost-derive 0.14.4 | Apache-2.0 |
| qrcode 0.14.1 | MIT OR Apache-2.0 |
| quote 1.0.47 | MIT OR Apache-2.0 |
| rand 0.10.3 | MIT OR Apache-2.0 |
| rand_core 0.10.1 | MIT OR Apache-2.0 |
| rand_distr 0.6.0 | MIT OR Apache-2.0 |
| rawpointer 0.2.1 | MIT/Apache-2.0 |
| rayon 1.12.0 | MIT OR Apache-2.0 |
| rayon-core 1.13.0 | MIT OR Apache-2.0 |
| redox_syscall 0.5.18 | MIT |
| r-efi 6.0.0 | MIT OR Apache-2.0 OR LGPL-2.1-or-later |
| rusqlite 0.32.1 | MIT |
| rustfft 6.4.1 | MIT OR Apache-2.0 |
| rustix 1.1.5 | Apache-2.0 WITH LLVM-exception OR Apache-2.0 OR MIT |
| rustversion 1.0.23 | MIT OR Apache-2.0 |
| same-file 1.0.6 | Unlicense/MIT |
| scopeguard 1.2.0 | MIT OR Apache-2.0 |
| serde 1.0.229 | MIT OR Apache-2.0 |
| serde_core 1.0.229 | MIT OR Apache-2.0 |
| serde_derive 1.0.229 | MIT OR Apache-2.0 |
| serde_json 1.0.151 | MIT OR Apache-2.0 |
| shlex 2.0.1 | MIT OR Apache-2.0 |
| simd-adler32 0.3.10 | MIT |
| smallvec 1.16.2 | MIT OR Apache-2.0 |
| strength_reduce 0.2.4 | MIT OR Apache-2.0 |
| string-interner 0.20.0 | MIT/Apache-2.0 |
| syn 2.0.119 | MIT OR Apache-2.0 |
| syn 3.0.6 | MIT OR Apache-2.0 |
| tar 0.4.46 | MIT OR Apache-2.0 |
| toml_datetime 1.1.1+spec-1.1.0 | MIT OR Apache-2.0 |
| toml_edit 0.25.15+spec-1.1.0 | MIT OR Apache-2.0 |
| toml_parser 1.1.3+spec-1.1.0 | MIT OR Apache-2.0 |
| tract-core 0.23.8 | MIT OR Apache-2.0 |
| tract-data 0.23.8 | MIT OR Apache-2.0 |
| tract-extra 0.23.8 | MIT OR Apache-2.0 |
| tract-hir 0.23.8 | MIT OR Apache-2.0 |
| tract-linalg 0.23.8 | MIT OR Apache-2.0 |
| tract-nnef 0.23.8 | MIT OR Apache-2.0 |
| tract-onnx 0.23.8 | MIT OR Apache-2.0 |
| tract-onnx-opl 0.23.8 | MIT OR Apache-2.0 |
| tract-transformers 0.23.8 | MIT OR Apache-2.0 |
| transpose 0.2.3 | MIT OR Apache-2.0 |
| typeid 1.0.3 | MIT OR Apache-2.0 |
| unicode-ident 1.0.26 | (MIT OR Apache-2.0) AND Unicode-3.0 |
| vcpkg 0.2.15 | MIT/Apache-2.0 |
| venial 0.6.1 | MIT |
| version_check 0.9.5 | MIT/Apache-2.0 |
| walkdir 2.5.0 | Unlicense/MIT |
| weezl 0.1.12 | MIT OR Apache-2.0 |
| winapi-util 0.1.11 | Unlicense OR MIT |
| windows-link 0.2.1 | MIT OR Apache-2.0 |
| windows-sys 0.61.2 | MIT OR Apache-2.0 |
| winnow 1.0.4 | MIT |
| xattr 1.6.1 | MIT OR Apache-2.0 |
| zerocopy 0.8.59 | BSD-2-Clause OR Apache-2.0 OR MIT |
| zerocopy-derive 0.8.59 | BSD-2-Clause OR Apache-2.0 OR MIT |
| zlib-rs 0.6.8 | Zlib |
| zmij 1.0.23 | MIT |

## Trademarks

Clip Studio Paint is a trademark of CELSYS, Inc., Photoshop of Adobe Inc., and Krita, GIMP, PaintTool SAI and
other names belong to their owners. Pawlette names them only to say which files it opens and which keys it
follows; it is not made, endorsed or sponsored by any of them.
