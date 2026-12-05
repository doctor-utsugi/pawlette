//! CSP's other filters: lens blur, artistic, pencil drawing, retro film, crystallize, normal
//! map, zigzag, curved surface, geometric distortion, JPEG noise removal and the quick looks.
//! Each takes straight RGBA8 and gives it back the same size.

fn px(rgba: &[u8], w: usize, x: usize, y: usize) -> [f32; 4] {
    let o = (y * w + x) * 4;
    [rgba[o] as f32, rgba[o + 1] as f32, rgba[o + 2] as f32, rgba[o + 3] as f32]
}

fn lum(p: [f32; 4]) -> f32 {
    p[0] * 0.299 + p[1] * 0.587 + p[2] * 0.114
}

fn put(out: &mut [u8], w: usize, x: usize, y: usize, p: [f32; 4]) {
    let o = (y * w + x) * 4;
    for c in 0..4 {
        out[o + c] = p[c].round().clamp(0.0, 255.0) as u8;
    }
}

/// Bilinear sample in premultiplied terms, straight out; outside the image clear.
fn sample(rgba: &[u8], w: usize, h: usize, x: f32, y: f32) -> [f32; 4] {
    let (x0, y0) = (x.floor(), y.floor());
    let (fx, fy) = (x - x0, y - y0);
    let mut acc = [0f32; 4];
    for (dx, dy, k) in [(0, 0, (1.0 - fx) * (1.0 - fy)), (1, 0, fx * (1.0 - fy)), (0, 1, (1.0 - fx) * fy), (1, 1, fx * fy)] {
        let (xx, yy) = (x0 as i64 + dx, y0 as i64 + dy);
        if xx < 0 || yy < 0 || xx >= w as i64 || yy >= h as i64 || k <= 0.0 {
            continue;
        }
        let p = px(rgba, w, xx as usize, yy as usize);
        let a = p[3] / 255.0;
        acc[0] += p[0] * a * k;
        acc[1] += p[1] * a * k;
        acc[2] += p[2] * a * k;
        acc[3] += p[3] * k;
    }
    let a = acc[3] / 255.0;
    if a <= 0.0001 {
        return [0.0; 4];
    }
    [acc[0] / a, acc[1] / a, acc[2] / a, acc[3]]
}

fn remap(rgba: &[u8], w: usize, h: usize, at: impl Fn(f32, f32) -> (f32, f32)) -> Vec<u8> {
    let mut out = vec![0u8; w * h * 4];
    for y in 0..h {
        for x in 0..w {
            let (sx, sy) = at(x as f32, y as f32);
            put(&mut out, w, x, y, sample(rgba, w, h, sx, sy));
        }
    }
    out
}

/// CSP's lens blur: each pixel the mean over a disc (the bokeh of a lens), not a bell, so
/// bright spots spread into even rounds. Row sums make it a disc's height per pixel.
pub fn lens_blur(rgba: &[u8], w: usize, h: usize, radius: f32) -> Vec<u8> {
    let r = radius.max(1.0) as i64;
    // premultiplied prefix sums per row
    let mut pre = vec![0f64; (w + 1) * h * 4];
    for y in 0..h {
        for x in 0..w {
            let p = px(rgba, w, x, y);
            let a = p[3] as f64 / 255.0;
            let v = [p[0] as f64 * a, p[1] as f64 * a, p[2] as f64 * a, p[3] as f64];
            for c in 0..4 {
                pre[(y * (w + 1) + x + 1) * 4 + c] = pre[(y * (w + 1) + x) * 4 + c] + v[c];
            }
        }
    }
    let spans: Vec<i64> = (-r..=r).map(|dy| (((r * r - dy * dy) as f64).sqrt()) as i64).collect();
    let mut out = vec![0u8; w * h * 4];
    for y in 0..h as i64 {
        for x in 0..w as i64 {
            let mut acc = [0f64; 4];
            let mut n = 0f64;
            for (k, dy) in (-r..=r).enumerate() {
                let yy = y + dy;
                if yy < 0 || yy >= h as i64 {
                    continue;
                }
                let x0 = (x - spans[k]).max(0) as usize;
                let x1 = ((x + spans[k]).min(w as i64 - 1) + 1) as usize;
                let row = yy as usize * (w + 1);
                for c in 0..4 {
                    acc[c] += pre[(row + x1) * 4 + c] - pre[(row + x0) * 4 + c];
                }
                n += (x1 - x0) as f64;
            }
            let a = acc[3] / n.max(1.0);
            let p = if a <= 0.01 {
                [0.0; 4]
            } else {
                let k = 255.0 / a;  // premultiplied means back to straight colour
                [(acc[0] / n * k) as f32, (acc[1] / n * k) as f32, (acc[2] / n * k) as f32, a as f32]
            };
            put(&mut out, w, x as usize, y as usize, p);
        }
    }
    out
}

fn sobel(rgba: &[u8], w: usize, h: usize, x: usize, y: usize) -> f32 {
    let g = |dx: i64, dy: i64| -> f32 {
        let (xx, yy) = ((x as i64 + dx).clamp(0, w as i64 - 1) as usize, (y as i64 + dy).clamp(0, h as i64 - 1) as usize);
        let p = px(rgba, w, xx, yy);
        // ink on clear ground counts as dark: light over what is not there
        lum(p) * p[3] / 255.0 + 255.0 * (1.0 - p[3] / 255.0)
    };
    let gx = g(1, -1) + 2.0 * g(1, 0) + g(1, 1) - g(-1, -1) - 2.0 * g(-1, 0) - g(-1, 1);
    let gy = g(-1, 1) + 2.0 * g(0, 1) + g(1, 1) - g(-1, -1) - 2.0 * g(0, -1) - g(1, -1);
    (gx * gx + gy * gy).sqrt() / 4.0
}

/// CSP's artistic: the colours in a few flat steps, outlined where they change sharply.
pub fn artistic(rgba: &[u8], w: usize, h: usize, levels: f32, edges: f32) -> Vec<u8> {
    let n = levels.clamp(2.0, 16.0) - 1.0;
    let mut out = vec![0u8; w * h * 4];
    for y in 0..h {
        for x in 0..w {
            let p = px(rgba, w, x, y);
            let mut q = p;
            for c in 0..3 {
                q[c] = (p[c] / 255.0 * n).round() / n * 255.0;
            }
            let e = (sobel(rgba, w, h, x, y) / 255.0 * edges * 2.0).clamp(0.0, 1.0);
            for c in 0..3 {
                q[c] *= 1.0 - e;
            }
            q[3] = p[3].max(e * 255.0);
            put(&mut out, w, x, y, q);
        }
    }
    out
}

fn hash(x: usize, y: usize, s: u32) -> f32 {
    let mut v = (x as u32).wrapping_mul(374761393) ^ (y as u32).wrapping_mul(668265263) ^ s.wrapping_mul(2246822519);
    v = (v ^ (v >> 13)).wrapping_mul(1274126177);
    ((v ^ (v >> 16)) & 0xffff) as f32 / 65535.0
}

/// CSP's pencil drawing: the picture's edges in graphite on white, its tones as light hatching.
pub fn pencil(rgba: &[u8], w: usize, h: usize, strength: f32, shading: f32) -> Vec<u8> {
    let mut out = vec![0u8; w * h * 4];
    for y in 0..h {
        for x in 0..w {
            let p = px(rgba, w, x, y);
            let tone = 1.0 - (lum(p) * p[3] / 255.0 + 255.0 * (1.0 - p[3] / 255.0)) / 255.0;  // how dark it was
            let edge = (sobel(rgba, w, h, x, y) / 255.0 * strength * 2.0).clamp(0.0, 1.0);
            let hatch = if (x + y) % 6 < 2 { 1.0 } else { 0.25 };  // diagonal strokes
            let grain = 0.75 + 0.25 * hash(x, y, 3);
            let dark = (edge + tone * shading * hatch * grain).clamp(0.0, 1.0);
            let v = 255.0 * (1.0 - dark * 0.85);
            put(&mut out, w, x, y, [v * 0.97, v * 0.97, v, 255.0]);
        }
    }
    out
}

/// CSP's retro film: sepia, a darkened rim and film grain.
pub fn retro_film(rgba: &[u8], w: usize, h: usize, vignette: f32, grain: f32) -> Vec<u8> {
    let mut out = vec![0u8; w * h * 4];
    let (cx, cy) = (w as f32 * 0.5, h as f32 * 0.5);
    let far = (cx * cx + cy * cy).sqrt();
    for y in 0..h {
        for x in 0..w {
            let p = px(rgba, w, x, y);
            let l = lum(p);
            let mut q = [l * 1.07 + 10.0, l * 0.93 + 4.0, l * 0.72, p[3]];
            let d = ((x as f32 - cx).powi(2) + (y as f32 - cy).powi(2)).sqrt() / far;
            let rim = 1.0 - vignette * d * d;
            let g = (hash(x, y, 9) - 0.5) * grain * 80.0;
            for c in 0..3 {
                q[c] = q[c] * rim + g;
            }
            put(&mut out, w, x, y, q);
        }
    }
    out
}

/// CSP's crystallize: the picture in cells round scattered points, each cell its point's colour.
pub fn crystallize(rgba: &[u8], w: usize, h: usize, cell: f32) -> Vec<u8> {
    let c = cell.max(2.0);
    let (gw, gh) = ((w as f32 / c).ceil() as i64 + 1, (h as f32 / c).ceil() as i64 + 1);
    let seed = |gx: i64, gy: i64| -> (f32, f32) {
        let (ux, uy) = (gx.max(0) as usize, gy.max(0) as usize);
        ((gx as f32 + hash(ux, uy, 1)) * c, (gy as f32 + hash(ux, uy, 2)) * c)
    };
    let mut out = vec![0u8; w * h * 4];
    for y in 0..h {
        for x in 0..w {
            let (gx, gy) = ((x as f32 / c) as i64, (y as f32 / c) as i64);
            let mut best = (f32::MAX, 0.0, 0.0);
            for oy in -1..=1 {
                for ox in -1..=1 {
                    let (nx, ny) = (gx + ox, gy + oy);
                    if nx < 0 || ny < 0 || nx >= gw || ny >= gh {
                        continue;
                    }
                    let (sx, sy) = seed(nx, ny);
                    let d = (sx - x as f32).powi(2) + (sy - y as f32).powi(2);
                    if d < best.0 {
                        best = (d, sx, sy);
                    }
                }
            }
            let (sx, sy) = ((best.1 as usize).min(w - 1), (best.2 as usize).min(h - 1));
            put(&mut out, w, x, y, px(rgba, w, sx, sy));
        }
    }
    out
}

/// A normal map from the picture's lightness taken as height (light high): what 3D shading reads.
pub fn normal_map(rgba: &[u8], w: usize, h: usize, depth: f32) -> Vec<u8> {
    let height = |x: i64, y: i64| -> f32 {
        let p = px(rgba, w, x.clamp(0, w as i64 - 1) as usize, y.clamp(0, h as i64 - 1) as usize);
        lum(p) * p[3] / 255.0 / 255.0
    };
    let mut out = vec![0u8; w * h * 4];
    for y in 0..h as i64 {
        for x in 0..w as i64 {
            let dx = (height(x + 1, y) - height(x - 1, y)) * depth;
            let dy = (height(x, y + 1) - height(x, y - 1)) * depth;
            let n = (dx * dx + dy * dy + 1.0).sqrt();
            put(&mut out, w, x as usize, y as usize, [(-dx / n * 0.5 + 0.5) * 255.0, (-dy / n * 0.5 + 0.5) * 255.0, (1.0 / n * 0.5 + 0.5) * 255.0, 255.0]);
        }
    }
    out
}

/// CSP's zigzag: rings out from the centre turned back and forth, as ripples on a pond.
pub fn zigzag(rgba: &[u8], w: usize, h: usize, degrees: f32, ridges: f32, centre: (f32, f32)) -> Vec<u8> {
    let (cx, cy) = (w as f32 * centre.0, h as f32 * centre.1);
    let reach = (w.max(h) as f32) * 0.5;
    let k = ridges.max(1.0) * std::f32::consts::TAU / reach;
    remap(rgba, w, h, |x, y| {
        let (dx, dy) = (x - cx, y - cy);
        let r = (dx * dx + dy * dy).sqrt();
        let a = degrees.to_radians() * (r * k).sin() * (1.0 - (r / reach).min(1.0));
        let (s, c) = a.sin_cos();
        (cx + dx * c - dy * s, cy + dx * s + dy * c)
    })
}

/// CSP's curved surface: the picture wrapped round a cylinder, across (or up and down).
pub fn curved_surface(rgba: &[u8], w: usize, h: usize, amount: f32, vertical: bool) -> Vec<u8> {
    let k = amount.clamp(-1.0, 1.0);
    remap(rgba, w, h, |x, y| {
        let (len, t) = if vertical { (h as f32, y) } else { (w as f32, x) };
        let u = t / len * 2.0 - 1.0;  // -1..1 across
        // bulging (positive): the middle closer and larger, as on a cylinder's face; hollow: the reverse
        let a = k.abs() * std::f32::consts::FRAC_PI_2;
        let bent = if k >= 0.0 { (u * a.sin()).asin() / a.max(0.0001) } else { (u * a).sin() / a.sin().max(0.0001) };
        let s = (bent.clamp(-1.0, 1.0) * 0.5 + 0.5) * len;
        let su = if k.abs() < 0.001 { t } else { s };
        if vertical { (x, su) } else { (su, y) }
    })
}

/// CSP's geometric distortion, as a lens bends straight lines: barrel (positive) or
/// pincushion (negative) about the middle.
pub fn geometric(rgba: &[u8], w: usize, h: usize, amount: f32) -> Vec<u8> {
    let (cx, cy) = (w as f32 * 0.5, h as f32 * 0.5);
    let norm = (cx * cx + cy * cy).sqrt();
    remap(rgba, w, h, |x, y| {
        let (dx, dy) = ((x - cx) / norm, (y - cy) / norm);
        let r2 = dx * dx + dy * dy;
        let f = 1.0 + amount * r2;
        (cx + dx * f * norm, cy + dy * f * norm)
    })
}

/// CSP's remove JPEG noise: each pixel the mean of the neighbours close to it in colour, so
/// the blocks and the ringing round edges smooth away and the edges themselves stay.
pub fn jpeg_noise(rgba: &[u8], w: usize, h: usize, tolerance: f32) -> Vec<u8> {
    let tol = tolerance.max(1.0);
    let mut out = vec![0u8; w * h * 4];
    for y in 0..h as i64 {
        for x in 0..w as i64 {
            let me = px(rgba, w, x as usize, y as usize);
            let mut acc = [0f32; 4];
            let mut n = 0f32;
            for dy in -2..=2 {
                for dx in -2..=2 {
                    let (xx, yy) = (x + dx, y + dy);
                    if xx < 0 || yy < 0 || xx >= w as i64 || yy >= h as i64 {
                        continue;
                    }
                    let p = px(rgba, w, xx as usize, yy as usize);
                    let d = (0..4).map(|c| (p[c] - me[c]).abs()).fold(0.0, f32::max);
                    if d <= tol {
                        for c in 0..4 {
                            acc[c] += p[c];
                        }
                        n += 1.0;
                    }
                }
            }
            put(&mut out, w, x as usize, y as usize, [acc[0] / n, acc[1] / n, acc[2] / n, acc[3] / n]);
        }
    }
    out
}

/// CSP's quick filters: a look in one go. 0 warm, 1 cool, 2 vivid, 3 faded, 4 high-contrast
/// black and white, 5 sepia, 6 night.
pub fn quick(rgba: &[u8], w: usize, h: usize, look: i32, amount: f32) -> Vec<u8> {
    let k = amount.clamp(0.0, 1.0);
    let mut out = vec![0u8; w * h * 4];
    for y in 0..h {
        for x in 0..w {
            let p = px(rgba, w, x, y);
            let l = lum(p);
            let q: [f32; 3] = match look {
                0 => [p[0] * 1.08 + 8.0, p[1] * 1.02, p[2] * 0.88],
                1 => [p[0] * 0.9, p[1] * 1.0, p[2] * 1.1 + 8.0],
                2 => [l + (p[0] - l) * 1.5, l + (p[1] - l) * 1.5, l + (p[2] - l) * 1.5],
                3 => [p[0] * 0.8 + 40.0, p[1] * 0.8 + 38.0, p[2] * 0.8 + 36.0],
                4 => { let v = ((l - 128.0) * 1.8 + 128.0).clamp(0.0, 255.0); [v, v, v] }
                5 => [l * 1.07 + 10.0, l * 0.93 + 4.0, l * 0.72],
                _ => [p[0] * 0.55, p[1] * 0.65, p[2] * 0.95 + 10.0],
            };
            put(&mut out, w, x, y, [p[0] + (q[0] - p[0]) * k, p[1] + (q[1] - p[1]) * k, p[2] + (q[2] - p[2]) * k, p[3]]);
        }
    }
    out
}

/// A float plane blurred by three box passes each way (close to a Gaussian of about `r`).
fn soft(plane: &mut Vec<f32>, w: usize, h: usize, r: usize) {
    if r == 0 {
        return;
    }
    let mut tmp = vec![0f32; w * h];
    for _ in 0..3 {
        for y in 0..h {
            let row = &plane[y * w..(y + 1) * w];
            let mut acc = 0f32;
            for x in 0..r.min(w) {
                acc += row[x];
            }
            for x in 0..w {
                if x + r < w {
                    acc += row[x + r];
                }
                tmp[y * w + x] = acc / (2 * r + 1) as f32;
                if x >= r {
                    acc -= row[x - r];
                }
            }
        }
        for x in 0..w {
            let mut acc = 0f32;
            for y in 0..r.min(h) {
                acc += tmp[y * w + x];
            }
            for y in 0..h {
                if y + r < h {
                    acc += tmp[(y + r) * w + x];
                }
                plane[y * w + x] = acc / (2 * r + 1) as f32;
                if y >= r {
                    acc -= tmp[(y - r) * w + x];
                }
            }
        }
    }
}

/// CSP 5.1's drop shadow: the layer's shape offset by (dx, dy), softened by `blur`, in `color` at
/// `opacity`, laid under the layer itself.
pub fn drop_shadow(rgba: &[u8], w: usize, h: usize, dx: f32, dy: f32, blur: f32, opacity: f32, color: [f32; 3]) -> Vec<u8> {
    let mut a = vec![0f32; w * h];
    let (ox, oy) = (dx.round() as i64, dy.round() as i64);
    for y in 0..h as i64 {
        for x in 0..w as i64 {
            let (sx, sy) = (x - ox, y - oy);
            if sx >= 0 && sy >= 0 && sx < w as i64 && sy < h as i64 {
                a[y as usize * w + x as usize] = rgba[(sy as usize * w + sx as usize) * 4 + 3] as f32 / 255.0;
            }
        }
    }
    soft(&mut a, w, h, (blur / 2.0).round().max(0.0) as usize);
    let mut out = vec![0u8; w * h * 4];
    for i in 0..w * h {
        let sa = a[i] * opacity.clamp(0.0, 1.0);
        let p = &rgba[i * 4..i * 4 + 4];
        let fa = p[3] as f32 / 255.0;
        let oa = fa + sa * (1.0 - fa);
        if oa <= 0.0001 {
            continue;
        }
        for c in 0..3 {
            let v = (p[c] as f32 * fa + color[c] * 255.0 * sa * (1.0 - fa)) / oa;
            out[i * 4 + c] = v.round().clamp(0.0, 255.0) as u8;
        }
        out[i * 4 + 3] = (oa * 255.0).round() as u8;
    }
    out
}

/// CSP 5.1's inflate: the drawing puffed up like a balloon, its shape softened into a height
/// (`size` px of rounding), lit from the upper left with a soft shine; `depth` how strongly.
pub fn inflate(rgba: &[u8], w: usize, h: usize, size: f32, depth: f32) -> Vec<u8> {
    let mut height: Vec<f32> = (0..w * h).map(|i| rgba[i * 4 + 3] as f32 / 255.0).collect();
    soft(&mut height, w, h, (size / 2.0).round().max(1.0) as usize);
    for v in height.iter_mut() {
        *v = (*v * (2.0 - *v)).sqrt();  // a round shoulder, not a ramp
    }
    let light = {
        let (x, y, z) = (-0.5f32, -0.6f32, 0.62f32);
        let n = (x * x + y * y + z * z).sqrt();
        (x / n, y / n, z / n)
    };
    let mut out = rgba.to_vec();
    let k = depth.max(0.0) * size.max(1.0) * 0.5;
    for y in 0..h {
        for x in 0..w {
            let i = y * w + x;
            if rgba[i * 4 + 3] == 0 {
                continue;
            }
            let at = |xx: i64, yy: i64| height[yy.clamp(0, h as i64 - 1) as usize * w + xx.clamp(0, w as i64 - 1) as usize];
            let gx = (at(x as i64 + 1, y as i64) - at(x as i64 - 1, y as i64)) * k;
            let gy = (at(x as i64, y as i64 + 1) - at(x as i64, y as i64 - 1)) * k;
            let n = (gx * gx + gy * gy + 1.0).sqrt();
            let (nx, ny, nz) = (-gx / n, -gy / n, 1.0 / n);
            let diffuse = (nx * light.0 + ny * light.1 + nz * light.2).max(0.0);
            let half = {
                let (hx, hy, hz) = (light.0, light.1, light.2 + 1.0);
                let m = (hx * hx + hy * hy + hz * hz).sqrt();
                (nx * hx + ny * hy + nz * hz) / m
            };
            let shine = half.max(0.0).powf(24.0) * 0.6;
            for c in 0..3 {
                let v = rgba[i * 4 + c] as f32 * (0.55 + 0.6 * diffuse) + 255.0 * shine;
                out[i * 4 + c] = v.round().clamp(0.0, 255.0) as u8;
            }
        }
    }
    out
}

/// The two shifts, about a dot spacing long, that lay a screen's ink back on itself best.
fn screen_shifts(ink: &[bool], w: usize, h: usize, cell: f32) -> [(isize, isize); 2] {
    let reach = (cell * 1.6).ceil() as isize;
    let inked: Vec<usize> = (0..ink.len()).filter(|i| ink[*i]).collect();
    let samples: Vec<usize> = inked.iter().step_by((inked.len() / 3000).max(1)).copied().collect();
    let hit = |i: usize, dx: isize, dy: isize| {
        let (x, y) = ((i % w) as isize + dx, (i / w) as isize + dy);
        x >= 0 && y >= 0 && (x as usize) < w && (y as usize) < h && ink[y as usize * w + x as usize]
    };
    let mut found: Vec<(usize, isize, isize)> = Vec::new();
    for dy in 0..=reach {
        for dx in -reach..=reach {
            let long = ((dx * dx + dy * dy) as f32).sqrt();
            if (dy == 0 && dx <= 0) || long < cell * 0.6 || long > cell * 1.6 {
                continue;
            }
            let score = samples.iter().map(|&i| hit(i, dx, dy) as usize + hit(i, -dx, -dy) as usize).sum();
            found.push((score, dx, dy));
        }
    }
    found.sort_by_key(|f| (std::cmp::Reverse(f.0), f.1 * f.1 + f.2 * f.2));
    let first = found.first().map_or((cell as isize, 0), |f| (f.1, f.2));
    let apart = |f: &(usize, isize, isize)| {
        let cross = (first.0 * f.2 - first.1 * f.1).abs() as f32;
        cross > 0.6 * (((first.0 * first.0 + first.1 * first.1) * (f.1 * f.1 + f.2 * f.2)) as f32).sqrt()
    };
    let second = found.iter().find(|f| apart(f)).map_or((-first.1, first.0), |f| (f.1, f.2));
    [first, second]
}

/// A scanned screentone back to the grey it stood for: the dots averaged over their spacing,
/// solid areas and straight stretches of line that break the screen's repetition kept.
pub fn descreen(rgba: &[u8], w: usize, h: usize, cell: f32) -> Vec<u8> {
    let n = w * h;
    let cell = cell.max(1.0);
    let ink: Vec<bool> = rgba.chunks_exact(4)
        .map(|p| p[3] as f32 * (255.0 - (0.299 * p[0] as f32 + 0.587 * p[1] as f32 + 0.114 * p[2] as f32)) > 100.0 * 255.0)
        .collect();
    // Ink the screen does not repeat a spacing away, on at least three of its four sides.
    let [a, b] = screen_shifts(&ink, w, h, cell);
    let near = |x: isize, y: isize| {
        [(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)].iter().any(|(dx, dy)| {
            let (x, y) = (x + dx, y + dy);
            x >= 0 && y >= 0 && (x as usize) < w && (y as usize) < h && ink[y as usize * w + x as usize]
        })
    };
    let odd: Vec<bool> = (0..n).map(|i| {
        let (x, y) = ((i % w) as isize, (i / w) as isize);
        ink[i] && [a, (-a.0, -a.1), b, (-b.0, -b.1)].iter().filter(|s| near(x + s.0, y + s.1)).count() <= 1
    }).collect();
    let mut keep = vec![false; n];
    // Solid areas: a square of ink wider than any dot.
    let side = (cell * 1.2).ceil() as usize;
    let mut sums = vec![0u32; (w + 1) * (h + 1)];
    for y in 0..h {
        for x in 0..w {
            let i = (y + 1) * (w + 1) + x + 1;
            sums[i] = ink[y * w + x] as u32 + sums[i - 1] + sums[i - w - 1] - sums[i - w - 2];
        }
    }
    for y in 0..h.saturating_sub(side - 1) {
        for x in 0..w.saturating_sub(side - 1) {
            let at = |x: usize, y: usize| sums[y * (w + 1) + x];
            if (at(x + side, y + side) + at(x, y) - at(x, y + side) - at(x + side, y)) as usize == side * side {
                for row in y..y + side {
                    keep[row * w + x..row * w + x + side].fill(true);
                }
            }
        }
    }
    let mut run = Vec::new();
    let longest = (cell * 1.7).max(4.0);
    for step in 0..16 {
        let angle = std::f32::consts::PI * step as f32 / 16.0;
        let (sin, cos) = angle.sin_cos();
        let flat = cos.abs() >= sin.abs(); // walked along x, else along y
        let (along, across) = if flat { (w, h) } else { (h, w) };
        let slope = if flat { sin / cos } else { cos / sin };
        let enough = (longest / (1.0 + slope * slope).sqrt()).ceil() as usize;
        let reach = (slope.abs() * along as f32).ceil() as isize + 1;
        let at = |a: usize, c: isize| (c >= 0 && (c as usize) < across)
            .then(|| if flat { c as usize * w + a } else { a * w + c as usize });
        for first in -reach..across as isize + reach {
            run.clear();
            for a in 0..=along {
                let c = first + (a as f32 * slope).round() as isize;
                let here = (a < along).then(|| at(a, c)).flatten();
                // A thin line may stray a pixel from the digital one walked.
                let on = a < along && [0, -1, 1].iter().any(|d| at(a, c + d).is_some_and(|i| ink[i]));
                if on {
                    run.push(here);
                    continue;
                }
                let strange = run.iter().flatten().filter(|i| odd[**i]).count();
                if run.len() >= enough && strange * 7 >= run.len() {
                    for i in run.iter().flatten() {
                        keep[*i] |= ink[*i];
                    }
                }
                run.clear();
            }
        }
    }
    // One pixel more, for the line's soft edge.
    let core = keep.clone();
    for y in 0..h {
        for x in 0..w {
            if core[y * w + x] {
                for ny in y.saturating_sub(1)..(y + 2).min(h) {
                    for nx in x.saturating_sub(1)..(x + 2).min(w) {
                        let p = &rgba[(ny * w + nx) * 4..];
                        // Only its greys: bare paper beside a line becomes tone like the rest.
                        keep[ny * w + nx] |= p[3] > 24 && (p[0] as u32 + p[1] as u32 + p[2] as u32) < 600;
                    }
                }
            }
        }
    }
    let px = super::premultiply(rgba);
    let share: Vec<f32> = keep.iter().map(|k| if *k { 0.0 } else { 1.0 }).collect();
    let weight = super::gaussian(&share, w, h, cell * 0.5);
    let mut out = px.clone();
    for channel in 0..4 {
        let only: Vec<f32> = (0..n).map(|i| px[i * 4 + channel] * share[i]).collect();
        let soft = super::gaussian(&only, w, h, cell * 0.5);
        for i in 0..n {
            if !keep[i] && weight[i] > 1e-3 {
                out[i * 4 + channel] = soft[i] / weight[i];
            }
        }
    }
    super::unpremultiply(&out)
}
