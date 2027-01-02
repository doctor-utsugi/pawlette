//! The geometry the vector layer leans on, in native code: GDScript managed
//! it at about a microsecond per operation, and a vector eraser crossing a
//! dense drawing needs millions of them.
//!
//! `InkIndex` keeps every stroke's centerline and a grid of which segments
//! pass through each cell, and answers the three questions edits ask: which
//! strokes does the pen touch here, where on a stroke is closest to a point,
//! and where does a stroke next cross another one.

use std::collections::HashMap;

mod sut;
mod clip;
mod clip_write;
mod pigment;
mod psd;
mod pose_scan;
mod icc;
mod effects;
mod upscale;
#[cfg(ncnn)]
mod gpu;
mod flats;
mod inpaint;
mod matte;
mod lineart;
mod webdav;

use godot::prelude::*;
use rayon::prelude::*;

struct PawletteCore;

#[gdextension]
unsafe impl ExtensionLibrary for PawletteCore {
    #[cfg(ncnn)]
    fn on_stage_deinit(stage: InitStage) {
        if stage == InitStage::Scene {
            gpu::shutdown();
        }
    }
}

const CELL: f32 = 32.0;
/// Segment index marking a single-sample stroke, which has a point but no segment.
const DOT: u32 = u32::MAX;

struct Geom {
    points: Vec<Vector2>,
    width: f32,
    cells: Vec<(i32, i32)>,
    /// Each sample's half-width (set_radii); empty: half the width throughout.
    radii: Vec<f32>,
}

impl Geom {
    fn point_at(&self, q: f32) -> Vector2 {
        let i = (q.floor() as usize).min(self.points.len() - 1);
        let j = (i + 1).min(self.points.len() - 1);
        self.points[i].lerp(self.points[j], q - i as f32)
    }

    fn radius_at(&self, q: f32) -> f32 {
        if self.radii.len() != self.points.len() {
            return self.width * 0.5;
        }
        let i = (q.floor() as usize).min(self.radii.len() - 1);
        let j = (i + 1).min(self.radii.len() - 1);
        self.radii[i] + (self.radii[j] - self.radii[i]) * (q - i as f32)
    }

    fn bitten(&self, q: f32, p: Vector2, radius: f32) -> bool {
        self.point_at(q).distance_to(p) <= radius + self.radius_at(q)
    }

    /// Where between `inside` (bitten) and `outside` (not) the bite ends.
    fn edge(&self, p: Vector2, radius: f32, mut inside: f32, mut outside: f32) -> f32 {
        for _ in 0..8 {
            let mid = (inside + outside) * 0.5;
            if self.bitten(mid, p, radius) {
                inside = mid;
            } else {
                outside = mid;
            }
        }
        outside
    }
}

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
struct InkIndex {
    strokes: HashMap<i64, Geom>,
    grid: HashMap<(i32, i32), Vec<(i64, u32)>>,
}

#[godot_api]
impl InkIndex {
    /// Registers a stroke's centerline under `id`; `width` pads what counts as touching it.
    #[func]
    fn add(&mut self, id: i64, points: PackedVector2Array, width: f32) {
        self.remove(id);
        let points = points.as_slice().to_vec();
        let pad = width * 0.5;
        let mut cells = Vec::new();
        if points.len() == 1 {
            for c in cells_of(points[0], points[0], pad) {
                self.grid.entry(c).or_default().push((id, DOT));
                cells.push(c);
            }
        }
        for i in 0..points.len().saturating_sub(1) {
            for c in cells_of(points[i], points[i + 1], pad) {
                self.grid.entry(c).or_default().push((id, i as u32));
                cells.push(c);
            }
        }
        cells.sort_unstable();
        cells.dedup();
        self.strokes.insert(id, Geom { points, width, cells, radii: Vec::new() });
    }

    /// Each sample's half-width for stroke `id`, so bites follow the line as
    /// drawn (thin where the pen pressed lightly).
    #[func]
    fn set_radii(&mut self, id: i64, radii: PackedFloat32Array) {
        if let Some(g) = self.strokes.get_mut(&id) {
            g.radii = radii.as_slice().to_vec();
        }
    }

    /// Whether `id` has its half-widths (set_radii).
    #[func]
    fn has_radii(&self, id: i64) -> bool {
        self.strokes.get(&id).is_some_and(|g| g.radii.len() == g.points.len())
    }

    /// The touched-area eraser's circle at `p`: for each stroke whose ink it
    /// touches (as wide as the line is there), the stretch it takes, as
    /// {"ids": PackedInt64Array, "bites": PackedVector2Array (param from, to)}.
    /// Stepped out a quarter segment at a time, then the edge found by halving.
    #[func]
    fn bites(&self, p: Vector2, radius: f32) -> VarDictionary {
        let mut ids = PackedInt64Array::new();
        let mut out = PackedVector2Array::new();
        let mut seen = std::collections::HashSet::new();
        for c in cells_of(p, p, radius) {
            for &(id, _) in self.grid.get(&c).into_iter().flatten() {
                if !seen.insert(id) {
                    continue;
                }
                let g = &self.strokes[&id];
                let n = g.points.len();
                let (mut best_d, mut at) = (f32::INFINITY, 0.0);
                if n == 1 {
                    best_d = p.distance_to(g.points[0]);
                } else {
                    for i in 0..n - 1 {
                        let (d, t) = closest_on_segment(p, g.points[i], g.points[i + 1]);
                        if d < best_d {
                            best_d = d;
                            at = i as f32 + t;
                        }
                    }
                }
                if best_d > radius + g.radius_at(at) {
                    continue;
                }
                let end = (n - 1) as f32;
                let mut from = at;
                while from > 0.0 {
                    let q = (from - 0.25).max(0.0);
                    if !g.bitten(q, p, radius) {
                        from = g.edge(p, radius, from, q);
                        break;
                    }
                    from = q;
                }
                let mut to = at;
                while to < end {
                    let q = (to + 0.25).min(end);
                    if !g.bitten(q, p, radius) {
                        to = g.edge(p, radius, to, q);
                        break;
                    }
                    to = q;
                }
                ids.push(id);
                out.push(Vector2::new(from, to));
            }
        }
        let mut d = VarDictionary::new();
        d.set("ids", &ids.to_variant());
        d.set("bites", &out.to_variant());
        d
    }

    #[func]
    fn remove(&mut self, id: i64) {
        if let Some(g) = self.strokes.remove(&id) {
            for c in g.cells {
                if let Some(entries) = self.grid.get_mut(&c) {
                    entries.retain(|e| e.0 != id);
                }
            }
        }
    }

    #[func]
    fn clear(&mut self) {
        self.strokes.clear();
        self.grid.clear();
    }

    /// Ids of the strokes whose ink comes within `reach` of `p`.
    #[func]
    fn hits(&self, p: Vector2, reach: f32) -> PackedInt64Array {
        let mut best: HashMap<i64, f32> = HashMap::new();
        for c in cells_of(p, p, reach) {
            for &(id, seg) in self.grid.get(&c).into_iter().flatten() {
                let g = &self.strokes[&id];
                let d = if seg == DOT {
                    p.distance_to(g.points[0])
                } else {
                    let i = seg as usize;
                    closest_on_segment(p, g.points[i], g.points[i + 1]).0
                };
                if d <= g.width * 0.5 + reach {
                    let e = best.entry(id).or_insert(f32::INFINITY);
                    *e = e.min(d);
                }
            }
        }
        best.keys().copied().collect()
    }

    /// (distance, param) of the point on stroke `id` closest to `p`. The param's
    /// integer part is the segment, its fraction how far along it.
    #[func]
    fn nearest(&self, id: i64, p: Vector2) -> Vector2 {
        let Some(g) = self.strokes.get(&id) else {
            return Vector2::new(f32::INFINITY, 0.0);
        };
        if g.points.len() == 1 {
            return Vector2::new(p.distance_to(g.points[0]), 0.0);
        }
        let mut best = (f32::INFINITY, 0.0);
        for i in 0..g.points.len() - 1 {
            let (d, t) = closest_on_segment(p, g.points[i], g.points[i + 1]);
            if d < best.0 {
                best = (d, i as f32 + t);
            }
        }
        Vector2::new(best.0, best.1)
    }

    /// The nearest param on stroke `id` before (`dir` < 0) or after (`dir` > 0)
    /// `at` where another stroke crosses its centerline, or -1 when none does.
    /// Walks outward from `at` a segment at a time and stops at the first
    /// segment that has a crossing.
    #[func]
    fn next_crossing(&self, id: i64, at: f32, dir: i32, ends_count: bool) -> f32 {
        let Some(g) = self.strokes.get(&id) else {
            return -1.0;
        };
        if g.points.len() < 2 {
            return -1.0;
        }
        let last = g.points.len() as i64 - 2;
        let half = |geom: &Geom, k: usize| geom.radii.get(k).copied().unwrap_or(geom.width * 0.5);
        let mut i = (at.floor() as i64).clamp(0, last);
        while (0..=last).contains(&i) {
            let (a, b) = (g.points[i as usize], g.points[i as usize + 1]);
            let mut found: Option<f32> = None;
            for c in cells_of(a, b, g.width * 0.5 + 1.0) {
                for &(oid, seg) in self.grid.get(&c).into_iter().flatten() {
                    if seg == DOT {
                        continue;
                    }
                    let j = seg as usize;
                    if oid == id && (j as i64 - i).abs() <= 1 {
                        continue;  // its own neighbouring segments meet, they do not cross
                    }
                    let o = &self.strokes[&oid];
                    // Where the lines cross, or (another line's end) where its
                    // end touches this one's ink: a line stopped on another, as
                    // hatching stops at a contour, reads as crossing it, and CSP
                    // erases up to it.
                    let mut t_hit = intersect(a, b, o.points[j], o.points[j + 1]);
                    if t_hit.is_none() && oid != id && ends_count {
                        let n = o.points.len();
                        for (k, at_end) in [(0usize, j == 0), (n - 1, j + 2 == n)] {
                            if !at_end {
                                continue;
                            }
                            let e = o.points[k];
                            let ab = b - a;
                            let len2 = ab.length_squared();
                            let t = if len2 > 0.0 { ((e - a).dot(ab) / len2).clamp(0.0, 1.0) } else { 0.0 };
                            let touch = half(o, k) + half(g, i as usize) * (1.0 - t) + half(g, i as usize + 1) * t;
                            if (a + ab * t).distance_to(e) <= touch && (0.0..1.0).contains(&t) {
                                t_hit = Some(t);
                            }
                        }
                    }
                    let Some(t) = t_hit else {
                        continue;
                    };
                    let p = i as f32 + t;
                    // A crossing right at the touch point would cut nothing away.
                    let better = if dir < 0 {
                        p < at - 0.01 && found.is_none_or(|f| p > f)
                    } else {
                        p > at + 0.01 && found.is_none_or(|f| p < f)
                    };
                    if better {
                        found = Some(p);
                    }
                }
            }
            if let Some(p) = found {
                return p;
            }
            i += if dir < 0 { -1 } else { 1 };
        }
        -1.0
    }
}

/// Grid cells touched by the segment a-b grown by `pad`.
fn cells_of(a: Vector2, b: Vector2, pad: f32) -> impl Iterator<Item = (i32, i32)> {
    let x0 = ((a.x.min(b.x) - pad) / CELL).floor() as i32;
    let x1 = ((a.x.max(b.x) + pad) / CELL).floor() as i32;
    let y0 = ((a.y.min(b.y) - pad) / CELL).floor() as i32;
    let y1 = ((a.y.max(b.y) + pad) / CELL).floor() as i32;
    (y0..=y1).flat_map(move |y| (x0..=x1).map(move |x| (x, y)))
}

/// Distance from p to the segment a-b, and how far along it the closest point is.
fn closest_on_segment(p: Vector2, a: Vector2, b: Vector2) -> (f32, f32) {
    let ab = b - a;
    let l2 = ab.length_squared();
    let t = if l2 == 0.0 { 0.0 } else { ((p - a).dot(ab) / l2).clamp(0.0, 1.0) };
    (p.distance_to(a + ab * t), t)
}

/// Where along a-b the segments a-b and c-d cross, if they do.
fn intersect(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> Option<f32> {
    let r = b - a;
    let s = d - c;
    let denom = r.cross(s);
    if denom == 0.0 {
        return None;
    }
    let t = (c - a).cross(s) / denom;
    let u = (c - a).cross(r) / denom;
    ((0.0..=1.0).contains(&t) && (0.0..=1.0).contains(&u)).then_some(t)
}

/// Pixel work the raster layers need, too heavy for GDScript: a fill walks
/// every pixel of the region it floods.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
struct Raster {}

#[godot_api]
impl Raster {
    /// Flood fill, as a paint bucket does: from (x, y) over the pixels of
    /// `reference` (RGBA8, `width` x `height`) whose colour is within
    /// `tolerance` (0..1, per channel) of the seed's, then grown by `grow` px
    /// so the colour tucks under the line art instead of leaving a pale rim.
    ///
    /// `gap` closes openings in the line art up to that many px wide, as
    /// CSP's "close gap": the art is thickened by it before the flood, and
    /// the fill grown back by it after, so a nearly closed shape fills
    /// without leaking.
    ///
    /// Returns {"rect": Rect2i, "rgba": PackedByteArray}: the filled area's
    /// bounds and an RGBA8 image of that size, `color` where filled and
    /// transparent elsewhere. Empty if (x, y) is outside the image.
    #[func]
    fn flood_fill(reference: PackedByteArray, width: i32, height: i32, x: i32, y: i32, tolerance: f32,
                  grow: i32, gap: i32, color: Color) -> VarDictionary {
        Self::flood_fill_ex(reference, width, height, x, y, tolerance, grow, gap, color, true, 0)
    }

    /// Colouring area from (x, y): walls are opaque pixels unlike `own`; the smallest of `gaps` avoiding a leak is closed.
    /// Coarse grid of window / 400. Returns {rect, rgba, gap}, or {gap: -1} if all leak.
    #[func]
    fn region_in_lines(rgba: PackedByteArray, width: i32, height: i32, x: i32, y: i32, own: Color, tolerance: f32,
                       gaps: PackedInt32Array, window: i32) -> VarDictionary {
        let (w, h) = (width as usize, height as usize);
        let px = rgba.as_slice();
        if x < 0 || y < 0 || x >= width || y >= height || px.len() < w * h * 4 || gaps.is_empty() {
            return VarDictionary::new();
        }
        let f = ((window.max(64) as usize) / 400).max(1);
        let map = build_line_map(px, w, h, own_rgb(own), tolerance, &[f]);
        region_on(&map, x, y, gaps.as_slice(), window, 0, [255; 4])
    }

    /// flood_fill with CSP's other bucket settings: `contiguous` false fills every pixel of the
    /// seed's colour on the page, not only those joined to it; `grow_mode` is how the area
    /// scaling grows: 0 square, 1 round, 2 to the darkest pixel (only on while the ink deepens).
    #[func]
    fn flood_fill_ex(reference: PackedByteArray, width: i32, height: i32, x: i32, y: i32, tolerance: f32,
                     grow: i32, gap: i32, color: Color, contiguous: bool, grow_mode: i32) -> VarDictionary {
        let mut out = VarDictionary::new();
        let (w, h) = (width as usize, height as usize);
        let px = reference.as_slice();
        if x < 0 || y < 0 || x >= width || y >= height || px.len() < w * h * 4 {
            return out;
        }
        let tol = (tolerance.clamp(0.0, 1.0) * 255.0) as i32;
        let seed = (y as usize * w + x as usize) * 4;
        let mask = if !contiguous {
            (0..w * h).map(|i| (0..4).all(|c| (px[i * 4 + c] as i32 - px[seed + c] as i32).abs() <= tol)).collect()
        } else {
            // The line art (everything unlike the seed), thickened to close gaps; the flood keeps to
            // what is left. A line tapped floods as with no gap: its pixels are all in the closed-up art.
            let ink = px[seed + 3] > 128 && (px[seed] as u32 * 299 + px[seed + 1] as u32 * 587 + px[seed + 2] as u32 * 114) < 128_000;
            let closed = if gap > 0 && !ink {
                let seed_px = [px[seed], px[seed + 1], px[seed + 2], px[seed + 3]];
                let art: Vec<bool> = (0..w * h)
                    .map(|i| (0..4).any(|c| (px[i * 4 + c] as i32 - seed_px[c] as i32).abs() > tol))
                    .collect();
                let wall = dilate(&art, w, h, gap as usize);
                if wall[y as usize * w + x as usize] {
                    return out; // the seed is in the closed-up art: an area narrower than the gap
                }
                Some(wall)
            } else {
                None
            };
            match closed {
                Some(wall) => {
                    let open: Vec<u8> = wall.iter().flat_map(|&b| if b { [0u8, 0, 0, 0] } else { [255u8; 4] }).collect();
                    dilate(&flood(&open, w, h, x as usize, y as usize, 0), w, h, gap as usize)
                }
                None => flood(px, w, h, x as usize, y as usize, tol),
            }
        };
        let mask = match (grow > 0, grow_mode) {
            (false, _) => mask,
            (true, 1) => dilate_round(&mask, w, h, grow as usize),
            (true, 2) => grow_to_darkest(&mask, px, w, h, grow as usize),
            (true, 3) => grow_under_lines(&mask, px, w, h, grow as usize),
            _ => dilate(&mask, w, h, grow as usize),
        };

        let (mut x0, mut y0, mut x1, mut y1) = (w, h, 0usize, 0usize);
        for yy in 0..h {
            for xx in 0..w {
                if mask[yy * w + xx] {
                    x0 = x0.min(xx);
                    y0 = y0.min(yy);
                    x1 = x1.max(xx);
                    y1 = y1.max(yy);
                }
            }
        }
        if x1 < x0 {
            return out;
        }
        let (rw, rh) = (x1 - x0 + 1, y1 - y0 + 1);
        let rgb = [(color.r * 255.0) as u8, (color.g * 255.0) as u8, (color.b * 255.0) as u8];
        let mut rgba = vec![0u8; rw * rh * 4];
        for yy in 0..rh {
            for xx in 0..rw {
                if mask[(y0 + yy) * w + x0 + xx] {
                    let o = (yy * rw + xx) * 4;
                    rgba[o..o + 3].copy_from_slice(&rgb);
                    rgba[o + 3] = 255;
                }
            }
        }
        let rect = Rect2i::new(Vector2i::new(x0 as i32, y0 as i32), Vector2i::new(rw as i32, rh as i32));
        out.set("rect", &rect.to_variant());
        out.set("rgba", &PackedByteArray::from(rgba.as_slice()).to_variant());
        out
    }
}

/// Scanline flood fill over pixels close to the seed's colour.
fn flood(px: &[u8], w: usize, h: usize, x: usize, y: usize, tol: i32) -> Vec<bool> {
    let seed = &px[(y * w + x) * 4..(y * w + x) * 4 + 4];
    let near = |i: usize| -> bool {
        let p = &px[i * 4..i * 4 + 4];
        (0..4).all(|c| (p[c] as i32 - seed[c] as i32).abs() <= tol)
    };
    let mut mask = vec![false; w * h];
    let mut stack = vec![(x, y)];
    while let Some((sx, sy)) = stack.pop() {
        let row = sy * w;
        if mask[row + sx] || !near(row + sx) {
            continue;
        }
        let mut l = sx;
        while l > 0 && !mask[row + l - 1] && near(row + l - 1) {
            l -= 1;
        }
        let mut r = sx;
        while r + 1 < w && !mask[row + r + 1] && near(row + r + 1) {
            r += 1;
        }
        for xx in l..=r {
            mask[row + xx] = true;
        }
        for ny in [sy.wrapping_sub(1), sy + 1] {
            if ny >= h {
                continue;
            }
            let nrow = ny * w;
            let mut xx = l;
            while xx <= r {
                if !mask[nrow + xx] && near(nrow + xx) {
                    stack.push((xx, ny));
                    // One seed per run of fillable pixels on that row.
                    while xx <= r && !mask[nrow + xx] && near(nrow + xx) {
                        xx += 1;
                    }
                }
                xx += 1;
            }
        }
    }
    mask
}

/// Grows a mask by about `r` px round: one-pixel steps, square and cross in turn (an octagon).
fn dilate_round(mask: &[bool], w: usize, h: usize, r: usize) -> Vec<bool> {
    let mut cur = mask.to_vec();
    for step in 0..r {
        let mut next = cur.clone();
        for y in 0..h {
            for x in 0..w {
                if cur[y * w + x] {
                    continue;
                }
                let corners = step % 2 == 0;
                next[y * w + x] = [(-1i64, 0i64), (1, 0), (0, -1), (0, 1), (-1, -1), (1, -1), (-1, 1), (1, 1)].iter()
                    .filter(|(dx, dy)| corners || *dx == 0 || *dy == 0)
                    .any(|(dx, dy)| {
                        let (xx, yy) = (x as i64 + dx, y as i64 + dy);
                        xx >= 0 && yy >= 0 && xx < w as i64 && yy < h as i64 && cur[yy as usize * w + xx as usize]
                    });
            }
        }
        cur = next;
    }
    cur
}

/// CSP's area scaling to the darkest pixel: up to `r` px out, each step only into a pixel at
/// least as inky (dark and opaque) as the one it comes from, so the fill runs in under a line
/// as far as its middle and no further.
fn grow_to_darkest(mask: &[bool], px: &[u8], w: usize, h: usize, r: usize) -> Vec<bool> {
    let ink = |i: usize| -> i32 {
        let lum = (px[i * 4] as i32 * 30 + px[i * 4 + 1] as i32 * 59 + px[i * 4 + 2] as i32 * 11) / 100;
        px[i * 4 + 3] as i32 * (255 - lum) / 255
    };
    let mut cur = mask.to_vec();
    let mut front: Vec<usize> = (0..w * h).filter(|&i| mask[i]).collect();
    for _ in 0..r {
        let mut next_front = Vec::new();
        for &i in &front {
            let (x, y) = ((i % w) as i64, (i / w) as i64);
            for (dx, dy) in [(-1i64, 0i64), (1, 0), (0, -1), (0, 1)] {
                let (xx, yy) = (x + dx, y + dy);
                if xx < 0 || yy < 0 || xx >= w as i64 || yy >= h as i64 {
                    continue;
                }
                let j = yy as usize * w + xx as usize;
                if !cur[j] && ink(j) + 4 >= ink(i) {
                    cur[j] = true;
                    next_front.push(j);
                }
            }
        }
        if next_front.is_empty() {
            break;
        }
        front = next_front;
    }
    cur
}

/// The magic wand's reach in under the lines: out from the area across paper (near white or
/// clear: the unpainted gap a fill leaves by a line) and up any slope of ink, until the darkest of
/// the line is passed (its middle), at most `r` px. `grow_to_darkest` stopped at the first lighter
/// pixel, so a gap of paper before the line, or a textured colour, kept it out of the line.
fn grow_under_lines(mask: &[bool], px: &[u8], w: usize, h: usize, r: usize) -> Vec<bool> {
    const LINE: i32 = 110; // ink (0 paper .. 255 black) from which a pixel is part of a line
    const SLACK: i32 = 14; // how far below the darkest seen a pixel may be and still be climbed
    let ink = |i: usize| -> i32 {
        let lum = (px[i * 4] as i32 * 30 + px[i * 4 + 1] as i32 * 59 + px[i * 4 + 2] as i32 * 11) / 100;
        px[i * 4 + 3] as i32 * (255 - lum) / 255
    };
    let paper = |i: usize| -> bool { ink(i) < 24 };
    let mut cur = mask.to_vec();
    let mut peak = vec![0i32; w * h]; // the darkest ink on the way from the area to each pixel taken
    let mut front: Vec<usize> = (0..w * h).filter(|&i| mask[i]).collect();
    for &i in &front {
        peak[i] = ink(i);
    }
    for _ in 0..r {
        let mut next_front = Vec::new();
        for &i in &front {
            let (x, y) = ((i % w) as i64, (i / w) as i64);
            for (dx, dy) in [(-1i64, 0i64), (1, 0), (0, -1), (0, 1)] {
                let (xx, yy) = (x + dx, y + dy);
                if xx < 0 || yy < 0 || xx >= w as i64 || yy >= h as i64 {
                    continue;
                }
                let j = yy as usize * w + xx as usize;
                if cur[j] {
                    continue;
                }
                let (k, top) = (ink(j), peak[i]);
                let take = if top >= LINE { k + SLACK >= top } else { k + 4 >= ink(i) || paper(j) };
                if take {
                    cur[j] = true;
                    peak[j] = top.max(k);
                    next_front.push(j);
                }
            }
        }
        if next_front.is_empty() {
            break;
        }
        front = next_front;
    }
    cur
}

/// Line-art walls computed once per page (as GIMP does), so pen-down is cheap.
/// `art` is per pixel; `coarse` holds per grid factor each cell's chessboard distance to walls.
struct LineMap {
    w: usize,
    h: usize,
    art: Vec<bool>,
    coarse: Vec<(usize, usize, usize, Vec<u16>)>,
}

fn own_rgb(own: Color) -> [i32; 3] {
    [(own.r * 255.0) as i32, (own.g * 255.0) as i32, (own.b * 255.0) as i32]
}

/// Opaque pixels unlike `own` (within `tolerance`) are walls; a negative `own` makes every opaque pixel one.
fn build_line_map(px: &[u8], w: usize, h: usize, own: [i32; 3], tolerance: f32, factors: &[usize]) -> LineMap {
    let tol = (tolerance.clamp(0.0, 1.0) * 255.0) as i32;
    // A line layer's faint edges are lines too; on the layer being painted, its own soft edges are not.
    let solid = if own[0] < 0 { 24 } else { 96 };
    let art: Vec<bool> = (0..w * h).map(|i| {
        let o = i * 4;
        px[o + 3] > solid && (0..3).any(|c| (px[o + c] as i32 - own[c]).abs() > tol)
    }).collect();
    let coarse = factors.iter().map(|&f| {
        let (cw, ch) = (w.div_ceil(f), h.div_ceil(f));
        let mut walls = vec![false; cw * ch];
        for i in 0..w * h {
            if art[i] {
                walls[(i / w / f) * cw + (i % w) / f] = true;
            }
        }
        (f, cw, ch, chessboard_distance(&walls, cw, ch))
    }).collect();
    LineMap { w, h, art, coarse }
}

/// Area round (x, y) on a line map, grown back by the gap plus `grow` px under walls, coloured `ink`.
/// Returns {rect, rgba, gap}, {gap: -1} if all gaps leak, empty if it cannot start.
fn region_on(map: &LineMap, x: i32, y: i32, gaps: &[i32], window: i32, grow: usize, ink: [u8; 4]) -> VarDictionary {
    let mut out = VarDictionary::new();
    let (w, h) = (map.w, map.h);
    if x < 0 || y < 0 || x as usize >= w || y as usize >= h || gaps.is_empty() {
        return out;
    }
    let want = ((window.max(64) as usize) / 400).max(1);
    let Some((f, pcw, _pch, pdist)) = map.coarse.iter().min_by_key(|c| c.0.abs_diff(want)) else { return out; };
    let f = *f;
    // The window, on the grid's cells so its coarse map is a plain slice of the page's.
    let half = (window.max(64) / 2) as usize;
    let x0 = (x as usize).saturating_sub(half) / f * f;
    let y0 = (y as usize).saturating_sub(half) / f * f;
    let (x1, y1) = ((x as usize + half).min(w), (y as usize + half).min(h));
    let (ww, wh) = (x1 - x0, y1 - y0);
    let art: Vec<bool> = (0..wh).flat_map(|j| map.art[(y0 + j) * w + x0..(y0 + j) * w + x1].iter().copied()).collect();
    let (mut sx, mut sy) = (x as usize - x0, y as usize - y0);
    if art[sy * ww + sx] {
        // Begun on a line: the nearest open pixel, a few px round.
        let mut best: Option<(usize, usize, usize)> = None;
        for dy in -6i64..=6 {
            for dx in -6i64..=6 {
                let (nx, ny) = (sx as i64 + dx, sy as i64 + dy);
                if nx < 0 || ny < 0 || nx >= ww as i64 || ny >= wh as i64 || art[ny as usize * ww + nx as usize] {
                    continue;
                }
                let d = (dx * dx + dy * dy) as usize;
                if best.is_none_or(|b| d < b.2) {
                    best = Some((nx as usize, ny as usize, d));
                }
            }
        }
        match best {
            Some((bx, by, _)) => { sx = bx; sy = by; }
            None => return out,
        }
    }
    let (cx0, cy0) = (x0 / f, y0 / f);
    let (cw, ch) = (ww.div_ceil(f), wh.div_ceil(f));
    let wall_dist: Vec<u16> = (0..ch).flat_map(|j| pdist[(cy0 + j) * pcw + cx0..(cy0 + j) * pcw + cx0 + cw].iter().copied()).collect();
    let cell = |g: i32| ((g as usize).div_ceil(f)) as i32;
    // Begun beside a line, its cell holds the line: the nearest cell clear of lines, reached
    // without crossing one.
    let least = gaps.iter().copied().min().unwrap_or(0);
    let (mut cx, mut cy) = (sx / f, sy / f);
    if (wall_dist[cy * cw + cx] as i32) <= cell(least) {
        let r = 4 * f + 4;
        let mut seen = vec![false; ww * wh];
        let mut queue = std::collections::VecDeque::from([sy * ww + sx]);
        seen[sy * ww + sx] = true;
        while let Some(i) = queue.pop_front() {
            let (xx, yy) = (i % ww, i / ww);
            if (wall_dist[(yy / f) * cw + xx / f] as i32) > cell(least) {
                cx = xx / f;
                cy = yy / f;
                break;
            }
            for (nx, ny) in [(xx.wrapping_sub(1), yy), (xx + 1, yy), (xx, yy.wrapping_sub(1)), (xx, yy + 1)] {
                if nx >= ww || ny >= wh || nx.abs_diff(sx) > r || ny.abs_diff(sy) > r {
                    continue;
                }
                let n = ny * ww + nx;
                if !seen[n] && !art[n] {
                    seen[n] = true;
                    queue.push_back(n);
                }
            }
        }
    }
    let seed_d = wall_dist[cy * cw + cx] as i32;
    let usable: Vec<i32> = gaps.iter().copied().filter(|&g| cell(g) < seed_d).collect();
    if usable.is_empty() {
        return out;
    }
    let try_gap = |g: i32| -> (Vec<bool>, bool) {
        let area = flood_open(&wall_dist, cw, ch, cx, cy, cell(g) as u16);
        let leaks = (0..cw).any(|i| area[i] || area[(ch - 1) * cw + i]) || (0..ch).any(|j| area[j * cw] || area[j * cw + cw - 1]);
        (area, leaks)
    };
    // A wider gap only closes more: the least that holds, found by halving.
    let (mut lo, mut hi) = (0usize, usable.len() - 1);
    let (top_area, top_leaks) = try_gap(usable[hi]);
    if top_leaks {
        out.set("gap", &(-1i32).to_variant());
        return out;
    }
    let (area, g) = {
        let mut best = (top_area, usable[hi]);
        while lo < hi {
            let mid = (lo + hi) / 2;
            let (a, leaks) = try_gap(usable[mid]);
            if leaks {
                lo = mid + 1;
            } else {
                best = (a, usable[mid]);
                hi = mid;
            }
        }
        best
    };
    // The coarse grid only proposes the gap; the area is redone on full pixels so edges follow the lines.
    // Thin strokes are dot chains: widened 1 px to join, colour grown back under them below.
    let wall = dilate(&art, ww, wh, 1);
    let pdist = chessboard_distance(&wall, ww, wh);
    // Begun where the lines are nearer than the gap: the nearest pixel clear of them.
    let seed_for = |gu: u16| -> Option<(usize, usize)> {
        if pdist[sy * ww + sx] > gu {
            return Some((sx, sy));
        }
        let r = gu as i64 + 2 * f as i64 + 3;
        let mut best: Option<(usize, usize, i64)> = None;
        for dy in -r..=r {
            for dx in -r..=r {
                let (nx, ny) = (sx as i64 + dx, sy as i64 + dy);
                if nx < 0 || ny < 0 || nx >= ww as i64 || ny >= wh as i64 || pdist[ny as usize * ww + nx as usize] <= gu {
                    continue;
                }
                let d = dx * dx + dy * dy;
                if best.is_none_or(|b| d < b.2) {
                    best = Some((nx as usize, ny as usize, d));
                }
            }
        }
        best.map(|b| (b.0, b.1))
    };
    let touches_edge = |t: &[bool]| (0..ww).any(|i| t[i] || t[(wh - 1) * ww + i]) || (0..wh).any(|j| t[j * ww] || t[j * ww + ww - 1]);
    // A pixel-level leak the grid missed: the gap widened a pixel at a time on full pixels
    // first, so the area keeps the lines' own shape.
    let mut gu = g.max(0) as u16;
    let top = gu + 2 * f as u16 + 2;
    let mut found: Option<(Vec<bool>, usize, usize)> = None;
    let mut last_seed: Option<(usize, usize)> = None;
    loop {
        if let Some((px, py)) = seed_for(gu) {
            last_seed = Some((px, py));
            let t = flood_open(&pdist, ww, wh, px, py, gu);
            if !touches_edge(&t) {
                found = Some((t, px, py));
                break;
            }
        }
        if gu >= top {
            break;
        }
        gu += 1;
    }
    let mut take = match found {
        Some((t, _, _)) => t,
        None => {
            // Still leaking: kept to the grid's area (grown back by the gap).
            gu = g.max(0) as u16;
            let Some((px, py)) = seed_for(gu).or(last_seed) else { return out; };
            let reach = cell(g) + 1;
            let d = chessboard_distance(&area, cw, ch);
            let mut take = vec![false; ww * wh];
            let inside = |i: usize| pdist[i] > gu && d[((i / ww) / f) * cw + (i % ww) / f] as i32 <= reach;
            let mut stack = vec![py * ww + px];
            if inside(py * ww + px) {
                take[py * ww + px] = true;
            }
            while let Some(i) = stack.pop() {
                let (xx, yy) = (i % ww, i / ww);
                for (nx, ny) in [(xx.wrapping_sub(1), yy), (xx + 1, yy), (xx, yy.wrapping_sub(1)), (xx, yy + 1)] {
                    if nx >= ww || ny >= wh {
                        continue;
                    }
                    let n = ny * ww + nx;
                    if !take[n] && inside(n) {
                        take[n] = true;
                        stack.push(n);
                    }
                }
            }
            take
        }
    };
    // Grown back up to the gap's width, a step at a time and never through a line: into the
    // corners and up to the lines, the closed gap's mouth filled, nothing past a line.
    let mut front: Vec<usize> = (0..ww * wh).filter(|&i| take[i]).collect();
    for _ in 0..(gu as usize + 2) {  // (one more for the widened walls)
        let mut next = Vec::new();
        for &i in &front {
            let (xx, yy) = (i % ww, i / ww);
            for dy in -1i64..=1 {
                for dx in -1i64..=1 {
                    let (nx, ny) = (xx as i64 + dx, yy as i64 + dy);
                    if nx < 0 || ny < 0 || nx >= ww as i64 || ny >= wh as i64 {
                        continue;
                    }
                    let n = ny as usize * ww + nx as usize;
                    if !take[n] && !art[n] {
                        take[n] = true;
                        next.push(n);
                    }
                }
            }
        }
        if next.is_empty() {
            break;
        }
        front = next;
    }
    // Specks of paper the walls shut in against the area (a line's end close to another
    // line, say): too small to be an area of their own, so they are this one's.
    {
        const SPECK: usize = 48;
        let (mut bx0, mut by0, mut bx1, mut by1) = (ww, wh, 0usize, 0usize);
        for i in 0..ww * wh {
            if take[i] {
                let (xx, yy) = (i % ww, i / ww);
                bx0 = bx0.min(xx);
                by0 = by0.min(yy);
                bx1 = bx1.max(xx);
                by1 = by1.max(yy);
            }
        }
        if bx1 >= bx0 {
            let (bx0, by0, bx1, by1) = (bx0.saturating_sub(3), by0.saturating_sub(3), (bx1 + 3).min(ww - 1), (by1 + 3).min(wh - 1));
            let mut seen = vec![false; ww * wh];
            let mut part = Vec::new();
            for y0 in by0..=by1 {
                for x0 in bx0..=bx1 {
                    let i0 = y0 * ww + x0;
                    if seen[i0] || take[i0] || art[i0] {
                        continue;
                    }
                    part.clear();
                    seen[i0] = true;
                    part.push(i0);
                    let mut k = 0;
                    let mut open = false;  // runs past the area's box: paper outside, not a speck
                    while k < part.len() {
                        let i = part[k];
                        k += 1;
                        let (xx, yy) = (i % ww, i / ww);
                        for (nx, ny) in [(xx.wrapping_sub(1), yy), (xx + 1, yy), (xx, yy.wrapping_sub(1)), (xx, yy + 1)] {
                            if nx < bx0 || ny < by0 || nx > bx1 || ny > by1 || nx >= ww || ny >= wh {
                                open = true;
                                continue;
                            }
                            let n = ny * ww + nx;
                            if !seen[n] && !take[n] && !art[n] {
                                seen[n] = true;
                                part.push(n);
                            }
                        }
                    }
                    if open || part.len() > SPECK {
                        continue;
                    }
                    let near = part.iter().any(|&i| {
                        let (xx, yy) = ((i % ww) as i64, (i / ww) as i64);
                        (-3i64..=3).any(|dy| (-3i64..=3).any(|dx| {
                            let (nx, ny) = (xx + dx, yy + dy);
                            nx >= 0 && ny >= 0 && (nx as usize) < ww && (ny as usize) < wh && take[ny as usize * ww + nx as usize]
                        }))
                    });
                    if near {
                        for &i in &part {
                            take[i] = true;
                        }
                    }
                }
            }
        }
    }
    if grow > 0 {
        // CSP's area scaling: in under the lines round it, so no paper shows at their edges.
        // Line pixels go to whichever side reaches them first, so it stops at a line's middle.
        let mut owner = vec![0u8; ww * wh];  // 1 the area, 2 the far side of a line
        let mut front = Vec::new();
        for i in 0..ww * wh {
            if take[i] {
                owner[i] = 1;
                front.push(i);
            } else if !art[i] {
                owner[i] = 2;
                front.push(i);
            }
        }
        for _ in 0..grow {
            let mut next = Vec::new();
            for &i in &front {
                let (xx, yy) = (i % ww, i / ww);
                for (nx, ny) in [(xx.wrapping_sub(1), yy), (xx + 1, yy), (xx, yy.wrapping_sub(1)), (xx, yy + 1)] {
                    if nx >= ww || ny >= wh {
                        continue;
                    }
                    let n = ny * ww + nx;
                    if owner[n] == 0 {
                        owner[n] = owner[i];
                        next.push(n);
                    }
                }
            }
            if next.is_empty() {
                break;
            }
            front = next;
        }
        for i in 0..ww * wh {
            take[i] = take[i] || owner[i] == 1;
        }
    }
    let (bw, sx0, sy0) = (ww, 0usize, 0usize);
    let (mut bx0, mut by0, mut bx1, mut by1) = (ww, wh, 0usize, 0usize);
    for i in 0..ww * wh {
        if take[i] {
            let (xx, yy) = (i % ww, i / ww);
            bx0 = bx0.min(xx);
            by0 = by0.min(yy);
            bx1 = bx1.max(xx);
            by1 = by1.max(yy);
        }
    }
    if bx1 < bx0 {
        return out;
    }
    let (rw, rh) = (bx1 - bx0 + 1, by1 - by0 + 1);
    let mut patch = vec![0u8; rw * rh * 4];
    for yy in 0..rh {
        for xx in 0..rw {
            if take[(by0 + yy) * bw + bx0 + xx] {
                let o = (yy * rw + xx) * 4;
                patch[o..o + 4].copy_from_slice(&ink);
            }
        }
    }
    let rect = Rect2i::new(Vector2i::new((x0 + sx0 + bx0) as i32, (y0 + sy0 + by0) as i32), Vector2i::new(rw as i32, rh as i32));
    out.set("rect", &rect.to_variant());
    out.set("rgba", &PackedByteArray::from(patch.as_slice()).to_variant());
    out.set("gap", &g.to_variant());
    out
}

enum LineMapSlot {
    Building(std::thread::JoinHandle<LineMap>),
    Ready(std::sync::Arc<LineMap>),
}

static LINE_MAPS: std::sync::Mutex<Option<HashMap<i64, LineMapSlot>>> = std::sync::Mutex::new(None);

/// Map `id`, waited for if it is still being built.
fn line_map(id: i64) -> Option<std::sync::Arc<LineMap>> {
    let mut guard = LINE_MAPS.lock().unwrap();
    let m = guard.as_mut()?;
    match m.remove(&id)? {
        LineMapSlot::Ready(a) => {
            m.insert(id, LineMapSlot::Ready(a.clone()));
            Some(a)
        }
        LineMapSlot::Building(h) => {
            drop(guard);
            let a = std::sync::Arc::new(h.join().ok()?);
            LINE_MAPS.lock().unwrap().get_or_insert_with(Default::default).insert(id, LineMapSlot::Ready(a.clone()));
            Some(a)
        }
    }
}

/// Colour mask for a stroke: within `radius` of `path` (x, y pairs) without crossing a line,
/// plus `grow` px under lines. Returns {rect, rgba}.
fn reach_on(map: &LineMap, path: &[Vector2], radius: f32, grow: usize) -> VarDictionary {
    let mut out = VarDictionary::new();
    let (w, h) = (map.w as i64, map.h as i64);
    if path.is_empty() || w == 0 || h == 0 {
        return out;
    }
    let r = (radius.ceil() as i64).max(1);
    let pad = r + grow as i64 + 1;
    let (mut lx, mut ly, mut hx, mut hy) = (f32::MAX, f32::MAX, f32::MIN, f32::MIN);
    for p in path {
        lx = lx.min(p.x);
        ly = ly.min(p.y);
        hx = hx.max(p.x);
        hy = hy.max(p.y);
    }
    let x0 = (lx.floor() as i64 - pad).clamp(0, w - 1);
    let y0 = (ly.floor() as i64 - pad).clamp(0, h - 1);
    let x1 = (hx.ceil() as i64 + pad).clamp(0, w - 1) + 1;
    let y1 = (hy.ceil() as i64 + pad).clamp(0, h - 1) + 1;
    let (bw, bh) = ((x1 - x0) as usize, (y1 - y0) as usize);
    let art = |x: i64, y: i64| map.art[(y * w + x) as usize];
    let mut kept = vec![false; bw * bh];

    // The centres, close enough together that their discs leave no gaps along the path.
    let step = (radius * 0.25).max(1.0);
    let mut centres = vec![path[0]];
    for pair in path.windows(2) {
        let n = (pair[0].distance_to(pair[1]) / step).ceil().max(1.0) as usize;
        for k in 1..=n {
            centres.push(pair[0].lerp(pair[1], k as f32 / n as f32));
        }
    }

    let side = (2 * r + 1) as usize;
    let mut seen = vec![0u32; side * side];
    let mut stack: Vec<(i64, i64)> = Vec::new();
    for (n, c) in centres.iter().enumerate() {
        let (cx, cy) = (c.x.floor() as i64, c.y.floor() as i64);
        if cx < 0 || cy < 0 || cx >= w || cy >= h || art(cx, cy) {
            continue; // on a line: the places beside it on the path say which side
        }
        let stamp = n as u32 + 1;
        stack.clear();
        stack.push((cx, cy));
        seen[(r * side as i64 + r) as usize] = stamp;
        while let Some((x, y)) = stack.pop() {
            if x >= x0 && y >= y0 && x < x1 && y < y1 {
                kept[(y - y0) as usize * bw + (x - x0) as usize] = true;
            }
            // Four ways only: a thin slanted line is not slipped through at its corners.
            for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] {
                let (dx, dy) = (nx - cx, ny - cy);
                if nx < 0 || ny < 0 || nx >= w || ny >= h || dx * dx + dy * dy > r * r {
                    continue;
                }
                let i = ((dy + r) * side as i64 + dx + r) as usize;
                if seen[i] != stamp && !art(nx, ny) {
                    seen[i] = stamp;
                    stack.push((nx, ny));
                }
            }
        }
    }

    for _ in 0..grow {
        let mut under = Vec::new();
        for y in 0..bh {
            for x in 0..bw {
                if kept[y * bw + x] || !art(x0 + x as i64, y0 + y as i64) {
                    continue;
                }
                if (x > 0 && kept[y * bw + x - 1]) || (x + 1 < bw && kept[y * bw + x + 1])
                    || (y > 0 && kept[(y - 1) * bw + x]) || (y + 1 < bh && kept[(y + 1) * bw + x]) {
                    under.push(y * bw + x);
                }
            }
        }
        for i in under {
            kept[i] = true;
        }
    }

    let mut rgba = vec![0u8; bw * bh * 4];
    for (i, &k) in kept.iter().enumerate() {
        if k {
            rgba[i * 4..i * 4 + 4].copy_from_slice(&[255; 4]);
        }
    }
    let rect = Rect2i::new(Vector2i::new(x0 as i32, y0 as i32), Vector2i::new(bw as i32, bh as i32));
    out.set("rect", &rect.to_variant());
    out.set("rgba", &PackedByteArray::from(rgba.as_slice()).to_variant());
    out
}

/// Line maps for the colouring brush and the bucket, built on a thread of their own while the pen is up.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
struct LineMaps {}

#[godot_api]
impl LineMaps {
    /// Starts a page's line map (see build_line_map); returns its id.
    #[func]
    fn build(rgba: PackedByteArray, width: i32, height: i32, own: Color, tolerance: f32) -> i64 {
        let (w, h) = (width.max(0) as usize, height.max(0) as usize);
        if rgba.len() < w * h * 4 {
            return 0;
        }
        let px = rgba.to_vec();
        let own = own_rgb(own);
        let handle = std::thread::spawn(move || build_line_map(&px, w, h, own, tolerance, &[2, 4]));
        let id = NEXT_JOB.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
        LINE_MAPS.lock().unwrap().get_or_insert_with(Default::default).insert(id, LineMapSlot::Building(handle));
        id
    }

    #[func]
    fn ready(id: i64) -> bool {
        match LINE_MAPS.lock().unwrap().as_ref().and_then(|m| m.get(&id)) {
            Some(LineMapSlot::Building(h)) => h.is_finished(),
            Some(LineMapSlot::Ready(_)) => true,
            None => false,
        }
    }

    /// region_on for map `id`, waiting for it if it is still being built.
    #[func]
    fn region(id: i64, x: i32, y: i32, gaps: PackedInt32Array, window: i32) -> VarDictionary {
        let Some(map) = line_map(id) else { return VarDictionary::new(); };
        region_on(&map, x, y, gaps.as_slice(), window, 0, [255; 4])
    }

    /// reach_on for map `id`: where a stroke along `path` is kept.
    #[func]
    fn reach(id: i64, path: PackedVector2Array, radius: f32, grow: i32) -> VarDictionary {
        let Some(map) = line_map(id) else { return VarDictionary::new(); };
        reach_on(&map, path.as_slice(), radius, grow.max(0) as usize)
    }

    /// The bucket on map `id`: region's area in `color`, reaching `grow` px in under the lines.
    #[func]
    fn fill_region(id: i64, x: i32, y: i32, gaps: PackedInt32Array, window: i32, grow: i32, color: Color) -> VarDictionary {
        let Some(map) = line_map(id) else { return VarDictionary::new(); };
        let ink = [(color.r * 255.0) as u8, (color.g * 255.0) as u8, (color.b * 255.0) as u8, (color.a * 255.0) as u8];
        region_on(&map, x, y, gaps.as_slice(), window, grow.max(0) as usize, ink)
    }

    /// Drops map `id` (a map still building is dropped once it is done).
    #[func]
    fn free(id: i64) {
        if let Some(m) = LINE_MAPS.lock().unwrap().as_mut() {
            m.remove(&id);
        }
    }
}

/// Each pixel's chessboard distance to the nearest set pixel of `mask` (0 on it), capped at
/// u16::MAX: two row-major passes.
fn chessboard_distance(mask: &[bool], w: usize, h: usize) -> Vec<u16> {
    const FAR: u16 = u16::MAX - 1;
    let mut d: Vec<u16> = mask.iter().map(|&m| if m { 0 } else { FAR }).collect();
    for y in 0..h {
        for x in 0..w {
            let i = y * w + x;
            if d[i] == 0 {
                continue;
            }
            let mut m = d[i];
            if x > 0 { m = m.min(d[i - 1] + 1); }
            if y > 0 {
                let u = i - w;
                m = m.min(d[u] + 1);
                if x > 0 { m = m.min(d[u - 1] + 1); }
                if x + 1 < w { m = m.min(d[u + 1] + 1); }
            }
            d[i] = m;
        }
    }
    for y in (0..h).rev() {
        for x in (0..w).rev() {
            let i = y * w + x;
            if d[i] == 0 {
                continue;
            }
            let mut m = d[i];
            if x + 1 < w { m = m.min(d[i + 1] + 1); }
            if y + 1 < h {
                let b = i + w;
                m = m.min(d[b] + 1);
                if x > 0 { m = m.min(d[b - 1] + 1); }
                if x + 1 < w { m = m.min(d[b + 1] + 1); }
            }
            d[i] = m;
        }
    }
    d
}

/// Scanline flood over the pixels farther than `g` from the walls (a distance map).
fn flood_open(dist: &[u16], w: usize, h: usize, x: usize, y: usize, g: u16) -> Vec<bool> {
    let open = |i: usize| dist[i] > g;
    let mut mask = vec![false; w * h];
    let mut stack = vec![(x, y)];
    while let Some((sx, sy)) = stack.pop() {
        let row = sy * w;
        if mask[row + sx] || !open(row + sx) {
            continue;
        }
        let mut l = sx;
        while l > 0 && !mask[row + l - 1] && open(row + l - 1) {
            l -= 1;
        }
        let mut r = sx;
        while r + 1 < w && !mask[row + r + 1] && open(row + r + 1) {
            r += 1;
        }
        for xx in l..=r {
            mask[row + xx] = true;
        }
        for ny in [sy.wrapping_sub(1), sy + 1] {
            if ny >= h {
                continue;
            }
            let nrow = ny * w;
            let mut xx = l;
            while xx <= r {
                if !mask[nrow + xx] && open(nrow + xx) {
                    stack.push((xx, ny));
                    while xx <= r && !mask[nrow + xx] && open(nrow + xx) {
                        xx += 1;
                    }
                }
                xx += 1;
            }
        }
    }
    mask
}

/// Grows a mask by `r` px in every direction (a square max filter, done
/// separably: across, then down).
fn dilate(mask: &[bool], w: usize, h: usize, r: usize) -> Vec<bool> {
    let mut across = vec![false; w * h];
    for y in 0..h {
        let row = &mask[y * w..(y + 1) * w];
        let mut last: Option<usize> = None; // last set pixel seen, scanning both ways
        for x in 0..w {
            if row[x] {
                last = Some(x);
            }
            if last.is_some_and(|l| x - l <= r) {
                across[y * w + x] = true;
            }
        }
        last = None;
        for x in (0..w).rev() {
            if row[x] {
                last = Some(x);
            }
            if last.is_some_and(|l| l - x <= r) {
                across[y * w + x] = true;
            }
        }
    }
    let mut out = vec![false; w * h];
    for x in 0..w {
        let mut last: Option<usize> = None;
        for y in 0..h {
            if across[y * w + x] {
                last = Some(y);
            }
            if last.is_some_and(|l| y - l <= r) {
                out[y * w + x] = true;
            }
        }
        last = None;
        for y in (0..h).rev() {
            if across[y * w + x] {
                last = Some(y);
            }
            if last.is_some_and(|l| l - y <= r) {
                out[y * w + x] = true;
            }
        }
    }
    out
}

/// Pixel work on a thread of its own, so the interface keeps drawing while
/// a filter or a line extraction runs over a full page. Godot's objects
/// never leave the main thread: the bytes are copied in on `start`, worked
/// on as plain Vec<u8>, and handed back by `take`, both called from the main
/// thread. One id per job; `done` says when it can be taken.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
struct Jobs {}

type JobMap = std::collections::HashMap<i64, std::thread::JoinHandle<Vec<u8>>>;
static JOBS: std::sync::Mutex<Option<JobMap>> = std::sync::Mutex::new(None);
static NEXT_JOB: std::sync::atomic::AtomicI64 = std::sync::atomic::AtomicI64::new(1);

#[godot_api]
impl Jobs {
    /// Starts `op` on the bytes: "lines" (thickness, detail, black), "tone"
    /// (black, white), "blur" (radius), "sharpen" (radius, amount), "noise"
    /// (amount, seed), "mosaic" (cell), "posterize" (levels), "motion_blur"
    /// (angle, length), and CSP's others round the page's centre:
    /// "zoom_blur" (amount), "spin_blur" (degrees), "chromatic" (px),
    /// "fisheye" (amount, negative pinches), each then (centre x, y) as shares
    /// of the image, its middle when left out; "wave" (amplitude, wavelength)
    /// and "glow" (radius, amount); "polar" (amount), "ripple" (amplitude,
    /// wavelength, centre x, y), "whirl" (degrees, reach as a share, centre
    /// x, y), "median" (radius), "dust" (largest speck in px), "perlin"
    /// (cell px, contrast, seed), "line_width" (px, negative thins), and effects.rs's: "lens_blur" (radius), "artistic"
    /// (levels, edges), "pencil" (edges, shading), "retro_film" (vignette, grain), "crystallize"
    /// (cell), "descreen" (dot spacing px), "normal_map" (depth), "zigzag" (degrees, ridges, centre x, y), "curved" (amount,
    /// vertical), "geometric" (amount), "jpeg_noise" (tolerance), "quick" (look, amount). Returns its id, or 0 for an op it does
    /// not know.
    #[func]
    fn start(op: GString, rgba: PackedByteArray, width: i32, height: i32, args: PackedFloat32Array) -> i64 {
        let op = op.to_string();
        if !["lines", "tone", "blur", "sharpen", "noise", "mosaic", "posterize", "motion_blur", "zoom_blur", "spin_blur",
            "chromatic", "fisheye", "wave", "glow", "shade", "vectorize", "polar", "ripple", "whirl", "median", "dust", "perlin", "line_width",
            "lens_blur", "artistic", "pencil", "retro_film", "crystallize", "normal_map", "zigzag", "curved", "geometric", "jpeg_noise", "quick", "drop_shadow", "inflate", "descreen", "lines_guess", "lines_read"].contains(&op.as_str()) {
            return 0;
        }
        let px = rgba.to_vec();
        let a = args.to_vec();
        let centre = (a.get(1).copied().unwrap_or(0.5), a.get(2).copied().unwrap_or(0.5));
        let centre_after_two = (a.get(2).copied().unwrap_or(0.5), a.get(3).copied().unwrap_or(0.5));
        let arg = move |i: usize| a.get(i).copied().unwrap_or(0.0);
        let (w, h) = (width, height);
        let handle = std::thread::spawn(move || match op.as_str() {
            "lines_guess" => lines_guess(&px, w as usize, h as usize).iter().flat_map(|v| v.to_le_bytes()).collect(),
            "lines_read" => lines_read(&px, w as usize, h as usize, arg(0), arg(1), arg(2), arg(3), arg(4), arg(5)),
            "lines" => lines_of(&px, w as usize, h as usize, arg(0), arg(1), arg(2), arg(3), arg(4), arg(5), arg(6), arg(7)),
            "tone" => extract_tone_px(&px, w, h, arg(0), arg(1)),
            "blur" => blur_px(&px, w, h, arg(0)),
            "sharpen" => sharpen_px(&px, w, h, arg(0), arg(1)),
            "noise" => noise_px(&px, w, h, arg(0), arg(1) as i64),
            "mosaic" => mosaic_px(&px, w, h, arg(0) as i32),
            "posterize" => posterize_px(&px, arg(0) as i32),
            "zoom_blur" => radial_blur_px(&px, w, h, arg(0), 0.0, centre),
            "spin_blur" => radial_blur_px(&px, w, h, 0.0, arg(0), centre),
            "chromatic" => chromatic_px(&px, w, h, arg(0), centre),
            "fisheye" => fisheye_px(&px, w, h, arg(0), centre),
            "wave" => wave_px(&px, w, h, arg(0), arg(1)),
            "glow" => glow_px(&px, w, h, arg(0), arg(1)),
            "polar" => polar_px(&px, w, h, arg(0)),
            "ripple" => ripple_px(&px, w, h, arg(0), arg(1), centre_after_two),
            "whirl" => whirl_px(&px, w, h, arg(0), arg(1), centre_after_two),
            "median" => median_px(&px, w, h, arg(0) as i32),
            "dust" => dust_px(&px, w as usize, h as usize, arg(0) as usize),
            "line_width" => line_width_px(&px, w as usize, h as usize, arg(0)),
            "descreen" => effects::descreen(&px, w as usize, h as usize, arg(0)),
            "lens_blur" => effects::lens_blur(&px, w as usize, h as usize, arg(0)),
            "artistic" => effects::artistic(&px, w as usize, h as usize, arg(0), arg(1)),
            "pencil" => effects::pencil(&px, w as usize, h as usize, arg(0), arg(1)),
            "retro_film" => effects::retro_film(&px, w as usize, h as usize, arg(0), arg(1)),
            "crystallize" => effects::crystallize(&px, w as usize, h as usize, arg(0)),
            "normal_map" => effects::normal_map(&px, w as usize, h as usize, arg(0)),
            "drop_shadow" => effects::drop_shadow(&px, w as usize, h as usize, arg(0), arg(1), arg(2), arg(3), [arg(4), arg(5), arg(6)]),
            "inflate" => effects::inflate(&px, w as usize, h as usize, arg(0), arg(1)),
            "zigzag" => effects::zigzag(&px, w as usize, h as usize, arg(0), arg(1), centre_after_two),
            "curved" => effects::curved_surface(&px, w as usize, h as usize, arg(0), arg(1) > 0.5),
            "geometric" => effects::geometric(&px, w as usize, h as usize, arg(0)),
            "jpeg_noise" => effects::jpeg_noise(&px, w as usize, h as usize, arg(0)),
            "quick" => effects::quick(&px, w as usize, h as usize, arg(0) as i32, arg(1)),
            "perlin" => perlin_px(w as usize, h as usize, arg(0), arg(1), arg(2) as u32),
            // (threshold, least length, alpha cut or 0 for one half): the lines, each [u32 point count][f32 x, y, radius ...], little-endian.
            "vectorize" => {
                let mut bytes = Vec::new();
                let cut = if arg(2) > 0.0 { arg(2) } else { 0.5 };
                for line in vectorize_px(&px, w as usize, h as usize, arg(0), arg(1), cut) {
                    bytes.extend_from_slice(&(line.len() as u32).to_le_bytes());
                    for p in line {
                        bytes.extend_from_slice(&p.0.to_le_bytes());
                        bytes.extend_from_slice(&p.1.to_le_bytes());
                        bytes.extend_from_slice(&p.2.to_le_bytes());
                    }
                }
                bytes
            }
            "shade" => {
                // (lx, ly, dist, soft, r, g, b, tint, reach): the shadow in that colour, as RGBA; with
                // tint > 0 each pixel's own colour instead, darkened (tint 1) or lightened (tint 2)
                // and leant cool or warm, as CSP 4.0's shading assist colours each flat area.
                // tint 2 or 3 are highlights: the band on the lamp's side (see shade_lamp_px).
                let rgb = [(arg(4) * 255.0) as u8, (arg(5) * 255.0) as u8, (arg(6) * 255.0) as u8];
                let tint = arg(7).round() as i32;
                let lit = tint >= 2;
                let a = shade_lamp_px(&px, w as usize, h as usize, arg(0), arg(1), arg(8), arg(2), arg(3), lit);
                let tint = if tint == 3 { 0 } else { tint };  // 3: highlights in the plain colour
                a.iter().enumerate().flat_map(|(i, &v)| {
                    if tint == 0 || v == 0 {
                        return [rgb[0], rgb[1], rgb[2], v];
                    }
                    let p = &px[i * 4..i * 4 + 3];
                    let (r, g, b) = (p[0] as f32, p[1] as f32, p[2] as f32);
                    let c = if tint == 1 {
                        [r * 0.62 + 10.0, g * 0.6 + 8.0, b * 0.7 + 30.0]  // darker, leant blue-violet
                    } else {
                        [r * 0.7 + 85.0, g * 0.7 + 80.0, b * 0.7 + 60.0]  // lighter, leant warm
                    };
                    [c[0].clamp(0.0, 255.0) as u8, c[1].clamp(0.0, 255.0) as u8, c[2].clamp(0.0, 255.0) as u8, v]
                }).collect()
            }
            _ => motion_blur_px(&px, w, h, arg(0), arg(1) as i32),
        });
        let id = NEXT_JOB.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
        JOBS.lock().unwrap().get_or_insert_with(Default::default).insert(id, handle);
        id
    }

    /// Whether the job has finished (an unknown id counts as finished).
    #[func]
    fn done(id: i64) -> bool {
        JOBS.lock().unwrap().as_ref().and_then(|m| m.get(&id)).is_none_or(|h| h.is_finished())
    }

    /// The job's result, waiting for it if need be; empty for an unknown id
    /// or a job that failed. The id is forgotten after.
    #[func]
    fn take(id: i64) -> PackedByteArray {
        let handle = JOBS.lock().unwrap().as_mut().and_then(|m| m.remove(&id));
        match handle.map(|h| h.join()) {
            Some(Ok(v)) => PackedByteArray::from(v.as_slice()),
            _ => PackedByteArray::new(),
        }
    }
}

/// Filters over a raster layer's pixels (RGBA8, straight alpha), whole page.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
struct Filters {}

#[godot_api]
impl Filters {
    /// Gaussian blur, near enough: three box blurs of the right widths, each
    /// across then down. Colours are blurred premultiplied, so transparent
    /// pixels (black with no alpha) do not darken the edges they meet.
    #[func]
    fn blur(rgba: PackedByteArray, width: i32, height: i32, radius: f32) -> PackedByteArray {
        PackedByteArray::from(blur_px(rgba.as_slice(), width, height, radius).as_slice())
    }

    /// CSP's extract line: the lines of a picture as black ink on
    /// transparent. A difference of Gaussians on its lightness (paper where
    /// it is transparent) finds where it is darker than round about, at the
    /// scale of `thickness` px; `detail` (0..1) lowers the contrast a line
    /// needs; areas darker than `black` (0..1 lightness) are kept solid, so
    /// filled blacks are not left hollow.
    #[func]
    fn extract_lines(rgba: PackedByteArray, width: i32, height: i32, thickness: f32, detail: f32, black: f32) -> PackedByteArray {
        PackedByteArray::from(lines_of(rgba.as_slice(), width as usize, height as usize, thickness, detail, black, 0.0, 0.0, 0.0, 0.0, 0.0).as_slice())
    }

    /// The other half of CSP's line and tone conversion: the picture's mid
    /// greys (between `black` and `white` lightness) as grey ink, for a layer
    /// with screentone on to turn into dots.
    #[func]
    fn extract_tone(rgba: PackedByteArray, width: i32, height: i32, black: f32, white: f32) -> PackedByteArray {
        PackedByteArray::from(extract_tone_px(rgba.as_slice(), width, height, black, white).as_slice())
    }

    /// Unsharp mask: the image pushed away from its own blur by `amount`.
    #[func]
    fn sharpen(rgba: PackedByteArray, width: i32, height: i32, radius: f32, amount: f32) -> PackedByteArray {
        PackedByteArray::from(sharpen_px(rgba.as_slice(), width, height, radius, amount).as_slice())
    }

    /// Grain: each inked pixel's colour moved by up to `amount` (0..1) at random.
    #[func]
    fn noise(rgba: PackedByteArray, width: i32, height: i32, amount: f32, seed: i64) -> PackedByteArray {
        PackedByteArray::from(noise_px(rgba.as_slice(), width, height, amount, seed).as_slice())
    }
}

/// The three box radii whose successive blurs approximate a gaussian of this
/// radius (as sigma), after Kovesi's "Fast almost-Gaussian filtering".
/// The filters on plain bytes, callable from any thread (see Jobs).
fn blur_px(rgba: &[u8], width: i32, height: i32, radius: f32) -> Vec<u8> {
    let (w, h) = (width as usize, height as usize);
    let mut px = premultiply(rgba);
    for box_r in box_radii(radius.max(0.5)) {
        box_blur(&mut px, w, h, box_r);
    }
    unpremultiply(&px)
}

fn extract_tone_px(rgba: &[u8], width: i32, height: i32, black: f32, white: f32) -> Vec<u8> {
    let light = lightness_on_paper(rgba);
    let mut out = vec![0u8; (width * height) as usize * 4];
    for (i, l) in light.iter().enumerate() {
        if *l >= black && *l < white {
            out[i * 4 + 3] = ((1.0 - l) * 255.0) as u8;
        }
    }
    out
}

fn sharpen_px(rgba: &[u8], width: i32, height: i32, radius: f32, amount: f32) -> Vec<u8> {
    let (w, h) = (width as usize, height as usize);
    let src = rgba;
    let mut soft = premultiply(src);
    for box_r in box_radii(radius.max(0.5)) {
        box_blur(&mut soft, w, h, box_r);
    }
    let soft = unpremultiply(&soft);
    let mut out = src.to_vec();
    for i in 0..w * h {
        for c in 0..3 {
            let o = i * 4 + c;
            let v = src[o] as f32 + (src[o] as f32 - soft[o] as f32) * amount;
            out[o] = v.clamp(0.0, 255.0) as u8;
        }
    }
    out
}

fn noise_px(rgba: &[u8], width: i32, height: i32, amount: f32, seed: i64) -> Vec<u8> {
    let mut out = rgba.to_vec();
    let mut state = seed as u64 ^ 0x9E37_79B9_7F4A_7C15;
    for i in 0..(width * height) as usize {
        if out[i * 4 + 3] == 0 {
            continue;
        }
        // xorshift: plenty for grain.
        state ^= state << 13;
        state ^= state >> 7;
        state ^= state << 17;
        let shift = ((state % 2001) as f32 / 1000.0 - 1.0) * amount * 255.0;
        for c in 0..3 {
            out[i * 4 + c] = (out[i * 4 + c] as f32 + shift).clamp(0.0, 255.0) as u8;
        }
    }
    out
}

fn mosaic_px(rgba: &[u8], width: i32, height: i32, cell: i32) -> Vec<u8> {
    let (w, h, c) = (width as usize, height as usize, cell.max(2) as usize);
    let mut px = rgba.to_vec();
    for by in (0..h).step_by(c) {
        for bx in (0..w).step_by(c) {
            let (mut acc, mut n) = ([0u32; 4], 0u32);
            for y in by..(by + c).min(h) {
                for x in bx..(bx + c).min(w) {
                    let i = (y * w + x) * 4;
                    for k in 0..4 {
                        acc[k] += px[i + k] as u32;
                    }
                    n += 1;
                }
            }
            for y in by..(by + c).min(h) {
                for x in bx..(bx + c).min(w) {
                    let i = (y * w + x) * 4;
                    for k in 0..4 {
                        px[i + k] = (acc[k] / n.max(1)) as u8;
                    }
                }
            }
        }
    }
    px
}

fn posterize_px(rgba: &[u8], levels: i32) -> Vec<u8> {
    let l = levels.clamp(2, 64) as f32 - 1.0;
    let mut px = rgba.to_vec();
    for (i, v) in px.iter_mut().enumerate() {
        if i % 4 != 3 {
            *v = (((*v as f32 / 255.0) * l).round() / l * 255.0) as u8;
        }
    }
    px
}

/// Runs `f(first_row, rows)` over the buffer split in bands of whole rows, one thread a core:
/// the per-pixel filters are slow on a page-sized layer on one.
fn par_rows<T: Send, F: Fn(usize, &mut [T]) + Sync>(buf: &mut [T], row_len: usize, f: F) {
    let rows = if row_len == 0 { 0 } else { buf.len() / row_len };
    let n = std::thread::available_parallelism().map(|n| n.get()).unwrap_or(1).min(rows.max(1));
    if n <= 1 {
        f(0, buf);
        return;
    }
    let per = rows.div_ceil(n);
    std::thread::scope(|sc| {
        for (i, band) in buf.chunks_mut(per * row_len).enumerate() {
            let f = &f;
            sc.spawn(move || f(i * per, band));
        }
    });
}

fn motion_blur_px(rgba: &[u8], width: i32, height: i32, angle: f32, length: i32) -> Vec<u8> {
    let (w, h) = (width as usize, height as usize);
    let src = rgba;
    let (dx, dy) = (angle.to_radians().cos(), angle.to_radians().sin());
    let n = length.max(1);
    let mut out = vec![0u8; w * h * 4];
    par_rows(&mut out, w * 4, |y0, band| {
        for (ry, row) in band.chunks_mut(w * 4).enumerate() {
            let y = y0 + ry;
            for x in 0..w {
                let mut acc = [0f32; 4];
                for k in -n / 2..=n / 2 {
                    let sx = (x as f32 + dx * k as f32).round() as i32;
                    let sy = (y as f32 + dy * k as f32).round() as i32;
                    if sx < 0 || sy < 0 || sx >= w as i32 || sy >= h as i32 {
                        continue;
                    }
                    let i = (sy as usize * w + sx as usize) * 4;
                    let a = src[i + 3] as f32 / 255.0;
                    acc[0] += src[i] as f32 * a;
                    acc[1] += src[i + 1] as f32 * a;
                    acc[2] += src[i + 2] as f32 * a;
                    acc[3] += a;
                }
                let cnt = (n / 2 * 2 + 1) as f32;
                let o = x * 4;
                if acc[3] > 0.0 {
                    row[o] = (acc[0] / acc[3]).round() as u8;
                    row[o + 1] = (acc[1] / acc[3]).round() as u8;
                    row[o + 2] = (acc[2] / acc[3]).round() as u8;
                }
                row[o + 3] = (acc[3] / cnt * 255.0).round() as u8;
            }
        }
    });
    out
}

/// Shadow bands of a lamp at (`lx`, `ly`); beyond `reach` colour areas are fully shadowed.
/// With `lit`, highlights instead: lamp side, within reach only.
#[allow(clippy::too_many_arguments)]
fn shade_lamp_px(px: &[u8], w: usize, h: usize, lx: f32, ly: f32, reach: f32, dist: f32, soft: f32, lit: bool) -> Vec<u8> {
    let mut out = vec![0u8; w * h];
    let rows = h.div_ceil(std::thread::available_parallelism().map_or(1, |n| n.get())).max(1);
    let fade = soft.max(reach * 0.12).max(1.0);
    std::thread::scope(|scope| {
        for (n, chunk) in out.chunks_mut(w * rows).enumerate() {
            scope.spawn(move || {
                for (k, v) in chunk.iter_mut().enumerate() {
                    let (x, y) = (k % w, n * rows + k / w);
                    if px[(y * w + x) * 4 + 3] <= 32 {
                        continue;
                    }
                    let (ax, ay) = (x as f32 - lx, y as f32 - ly);
                    let d = (ax * ax + ay * ay).sqrt();
                    let (ux, uy) = if d > 0.5 { (ax / d, ay / d) } else { (0.0, 1.0) };
                    let past = ((d - reach) / fade).clamp(0.0, 1.0);
                    let a = if lit {
                        shade_band(px, w, h, x, y, -ux, -uy, dist, soft) * (1.0 - past)
                    } else {
                        shade_band(px, w, h, x, y, ux, uy, dist, soft).max(past)
                    };
                    *v = (a * 255.0).round() as u8;
                }
            });
        }
    });
    out
}

/// How much of the shadow band the pixel at (`x`, `y`) is in, going towards (`dx`, `dy`).
#[allow(clippy::too_many_arguments)]
fn shade_band(px: &[u8], w: usize, h: usize, x: usize, y: usize, dx: f32, dy: f32, dist: f32, soft: f32) -> f32 {
    let i = y * w + x;
    let same = |j: usize| -> bool {
        let (a, b) = (&px[i * 4..i * 4 + 4], &px[j * 4..j * 4 + 4]);
        b[3] > 32 && (0..3).all(|c| (a[c] as i32 - b[c] as i32).abs() <= 12)
    };
    // How far it can go inside its own colour's area.
    let steps = dist.max(1.0).ceil() as i32;
    for k in 1..=steps {
        let sx = (x as f32 + dx * k as f32).round() as i64;
        let sy = (y as f32 + dy * k as f32).round() as i64;
        if sx < 0 || sy < 0 || sx >= w as i64 || sy >= h as i64 || !same(sy as usize * w + sx as usize) {
            // In the band; its far side (the deepest inside) fades over `soft` px.
            let from_far = (steps - (k - 1)) as f32;
            return if soft > 0.0 { (from_far / soft).min(1.0) } else { 1.0 };
        }
    }
    0.0
}

/// One RGBA pixel, laid on white, as CMYK with its grey taken into the black.
fn rgba_to_cmyk(p: &[u8]) -> [u8; 4] {
    let a = p[3] as f32 / 255.0;
    let on_white = |v: u8| (v as f32 / 255.0) * a + (1.0 - a);
    let (r, g, b) = (on_white(p[0]), on_white(p[1]), on_white(p[2]));
    let k = 1.0 - r.max(g).max(b);
    if k >= 0.999 {
        return [0, 0, 0, 255];
    }
    let c = (1.0 - r - k) / (1.0 - k);
    let m = (1.0 - g - k) / (1.0 - k);
    let y = (1.0 - b - k) / (1.0 - k);
    [(c * 255.0).round() as u8, (m * 255.0).round() as u8, (y * 255.0).round() as u8, (k * 255.0).round() as u8]
}

fn tiff_cmyk_bytes(w: u32, h: u32, rgba: &[u8], dpi: f32) -> Vec<u8> {
    let data_len = w * h * 4;
    let mut out = Vec::with_capacity(data_len as usize + 512);
    out.extend_from_slice(b"II");
    out.extend_from_slice(&42u16.to_le_bytes());
    let ifd_at = 8 + data_len + (data_len & 1);  // the directory after the pixels, on a word boundary
    out.extend_from_slice(&ifd_at.to_le_bytes());
    for px in rgba.chunks_exact(4) {
        out.extend_from_slice(&rgba_to_cmyk(px));
    }
    if data_len & 1 == 1 {
        out.push(0);
    }
    const SHORT: u16 = 3;
    const LONG: u16 = 4;
    const RATIONAL: u16 = 5;
    let entries: u32 = 14;
    let extra_at = ifd_at + 2 + entries * 12 + 4;  // bits per sample, then the two resolutions
    let res = (dpi.max(1.0) * 100.0).round() as u32;
    let fields: [(u16, u16, u32, u32); 14] = [
        (256, LONG, 1, w),
        (257, LONG, 1, h),
        (258, SHORT, 4, extra_at),
        (259, SHORT, 1, 1),  // no compression
        (262, SHORT, 1, 5),  // separated: CMYK
        (273, LONG, 1, 8),
        (277, SHORT, 1, 4),
        (278, LONG, 1, h),
        (279, LONG, 1, data_len),
        (282, RATIONAL, 1, extra_at + 8),
        (283, RATIONAL, 1, extra_at + 16),
        (284, SHORT, 1, 1),  // chunky
        (296, SHORT, 1, 2),  // per inch
        (332, SHORT, 1, 1),  // ink set: CMYK
    ];
    out.extend_from_slice(&(entries as u16).to_le_bytes());
    for (tag, kind, count, value) in fields {
        out.extend_from_slice(&tag.to_le_bytes());
        out.extend_from_slice(&kind.to_le_bytes());
        out.extend_from_slice(&count.to_le_bytes());
        if kind == SHORT && count == 1 {
            out.extend_from_slice(&(value as u16).to_le_bytes());
            out.extend_from_slice(&[0, 0]);
        } else {
            out.extend_from_slice(&value.to_le_bytes());
        }
    }
    out.extend_from_slice(&0u32.to_le_bytes());  // no next directory
    for _ in 0..4 {
        out.extend_from_slice(&8u16.to_le_bytes());
    }
    for _ in 0..2 {
        out.extend_from_slice(&res.to_le_bytes());
        out.extend_from_slice(&100u32.to_le_bytes());
    }
    out
}

/// A premultiplied pixel at a fractional place, bilinear; clear outside.
fn sample_pm(pm: &[f32], w: usize, h: usize, x: f32, y: f32) -> [f32; 4] {
    let (x0, y0) = (x.floor(), y.floor());
    let (fx, fy) = (x - x0, y - y0);
    let mut out = [0f32; 4];
    for (dx, dy, k) in [(0, 0, (1.0 - fx) * (1.0 - fy)), (1, 0, fx * (1.0 - fy)), (0, 1, (1.0 - fx) * fy), (1, 1, fx * fy)] {
        let (sx, sy) = (x0 as i64 + dx, y0 as i64 + dy);
        if k <= 0.0 || sx < 0 || sy < 0 || sx >= w as i64 || sy >= h as i64 {
            continue;
        }
        let i = (sy as usize * w + sx as usize) * 4;
        for c in 0..4 {
            out[c] += pm[i + c] * k;
        }
    }
    out
}

/// Each pixel the average along a line through it towards the centre
/// (zoom, `amount` of the distance) or along the arc round it (spin,
/// `degrees` in all): CSP's radial blurs.
fn radial_blur_px(rgba: &[u8], width: i32, height: i32, amount: f32, degrees: f32, centre: (f32, f32)) -> Vec<u8> {
    let (w, h) = (width as usize, height as usize);
    let pm = premultiply(rgba);
    let (cx, cy) = (w as f32 * centre.0, h as f32 * centre.1);
    let spin = degrees.to_radians();
    let mut out = vec![0f32; w * h * 4];
    par_rows(&mut out, w * 4, |y0, band| {
        for (ry, row) in band.chunks_mut(w * 4).enumerate() {
            let y = y0 + ry;
            for x in 0..w {
                let (dx, dy) = (x as f32 - cx, y as f32 - cy);
                let reach = (dx * dx + dy * dy).sqrt() * amount.abs() + (dx * dx + dy * dy).sqrt() * spin.abs();
                let n = (reach.ceil() as usize).clamp(1, 48);
                let mut acc = [0f32; 4];
                for k in 0..n {
                    let t = if n == 1 { 0.0 } else { k as f32 / (n - 1) as f32 - 0.5 };
                    let (sx, sy) = if spin != 0.0 {
                        let a = spin * t;
                        (cx + dx * a.cos() - dy * a.sin(), cy + dx * a.sin() + dy * a.cos())
                    } else {
                        let s = 1.0 + amount * t;
                        (cx + dx * s, cy + dy * s)
                    };
                    let p = sample_pm(&pm, w, h, sx, sy);
                    for c in 0..4 {
                        acc[c] += p[c];
                    }
                }
                let o = x * 4;
                for c in 0..4 {
                    row[o + c] = acc[c] / n as f32;
                }
            }
        }
    });
    unpremultiply(&out)
}

/// CSP's polar coordinates: the picture's width wrapped round its middle (x the angle, y the
/// distance out), mixed in by `amount`.
fn polar_px(rgba: &[u8], width: i32, height: i32, amount: f32) -> Vec<u8> {
    let (w, h) = (width as usize, height as usize);
    let pm = premultiply(rgba);
    let (cx, cy) = (w as f32 * 0.5, h as f32 * 0.5);
    let reach = cx.min(cy).max(1.0);
    let mut out = vec![0f32; w * h * 4];
    for y in 0..h {
        for x in 0..w {
            let (dx, dy) = (x as f32 - cx, y as f32 - cy);
            let a = (dy.atan2(dx) / std::f32::consts::TAU + 0.5) * w as f32;
            let r = (dx * dx + dy * dy).sqrt() / reach * h as f32;
            let (sx, sy) = (x as f32 + (a - x as f32) * amount, y as f32 + (r - y as f32) * amount);
            let o = (y * w + x) * 4;
            out[o..o + 4].copy_from_slice(&sample_pm(&pm, w, h, sx, sy));
        }
    }
    unpremultiply(&out)
}

/// Rings spreading from the centre, as on water: each pixel pushed in or out along its ray.
fn ripple_px(rgba: &[u8], width: i32, height: i32, amplitude: f32, wavelength: f32, centre: (f32, f32)) -> Vec<u8> {
    let (w, h) = (width as usize, height as usize);
    let pm = premultiply(rgba);
    let (cx, cy) = (w as f32 * centre.0, h as f32 * centre.1);
    let k = std::f32::consts::TAU / wavelength.max(2.0);
    let mut out = vec![0f32; w * h * 4];
    for y in 0..h {
        for x in 0..w {
            let (dx, dy) = (x as f32 - cx, y as f32 - cy);
            let r = (dx * dx + dy * dy).sqrt().max(0.0001);
            let push = amplitude * (r * k).sin();
            let o = (y * w + x) * 4;
            out[o..o + 4].copy_from_slice(&sample_pm(&pm, w, h, x as f32 + dx / r * push, y as f32 + dy / r * push));
        }
    }
    unpremultiply(&out)
}

/// A whirlpool: turned round the centre by `degrees` at the middle, less further out, none
/// past `reach` (a share of the smaller side).
fn whirl_px(rgba: &[u8], width: i32, height: i32, degrees: f32, reach: f32, centre: (f32, f32)) -> Vec<u8> {
    let (w, h) = (width as usize, height as usize);
    let pm = premultiply(rgba);
    let (cx, cy) = (w as f32 * centre.0, h as f32 * centre.1);
    let radius = (w.min(h) as f32 * reach).max(1.0);
    let mut out = vec![0f32; w * h * 4];
    for y in 0..h {
        for x in 0..w {
            let (dx, dy) = (x as f32 - cx, y as f32 - cy);
            let r = (dx * dx + dy * dy).sqrt();
            let t = (1.0 - r / radius).max(0.0);
            let a = degrees.to_radians() * t * t;
            let (s, c) = a.sin_cos();
            let o = (y * w + x) * 4;
            out[o..o + 4].copy_from_slice(&sample_pm(&pm, w, h, cx + dx * c - dy * s, cy + dx * s + dy * c));
        }
    }
    unpremultiply(&out)
}

/// CSP's smoothing: each channel the median of the square round it, which takes out noise and
/// grain while edges stay sharp.
fn median_px(rgba: &[u8], width: i32, height: i32, radius: i32) -> Vec<u8> {
    let (w, h) = (width as usize, height as usize);
    let r = radius.clamp(1, 2) as i64;
    let mut out = rgba.to_vec();
    let mut vals: Vec<u8> = Vec::with_capacity(81);
    for y in 0..h as i64 {
        for x in 0..w as i64 {
            for c in 0..4 {
                vals.clear();
                for yy in (y - r).max(0)..(y + r + 1).min(h as i64) {
                    for xx in (x - r).max(0)..(x + r + 1).min(w as i64) {
                        vals.push(rgba[((yy as usize) * w + xx as usize) * 4 + c]);
                    }
                }
                vals.sort_unstable();
                out[((y as usize) * w + x as usize) * 4 + c] = vals[vals.len() / 2];
            }
        }
    }
    out
}

/// CSP's adjust line width: each pass every pixel takes the inkiest (thickening) or the least
/// inky (thinning) pixel round it, ink being dark and opaque, so lines on clear ground and on
/// white paper alike; square and cross passes in turn grow it about round.
fn line_width_px(rgba: &[u8], w: usize, h: usize, by: f32) -> Vec<u8> {
    let ink = |p: &[u8]| -> u32 {
        let lum = (p[0] as u32 * 30 + p[1] as u32 * 59 + p[2] as u32 * 11) / 100;
        p[3] as u32 * (255 - lum)
    };
    let mut cur = rgba.to_vec();
    let thicken = by > 0.0;
    for pass in 0..(by.abs().round() as usize).min(30) {
        let mut next = cur.clone();
        for y in 0..h {
            for x in 0..w {
                let mut best = (y * w + x) * 4;
                let mut best_ink = ink(&cur[best..best + 4]);
                for (dx, dy) in [(-1i64, 0i64), (1, 0), (0, -1), (0, 1), (-1, -1), (1, -1), (-1, 1), (1, 1)] {
                    if pass % 2 == 1 && dx != 0 && dy != 0 {
                        continue;
                    }
                    let (xx, yy) = (x as i64 + dx, y as i64 + dy);
                    if xx < 0 || yy < 0 || xx >= w as i64 || yy >= h as i64 {
                        continue;
                    }
                    let i = (yy as usize * w + xx as usize) * 4;
                    let k = ink(&cur[i..i + 4]);
                    if (thicken && k > best_ink) || (!thicken && k < best_ink) {
                        best = i;
                        best_ink = k;
                    }
                }
                next[(y * w + x) * 4..(y * w + x) * 4 + 4].copy_from_slice(&cur[best..best + 4]);
            }
        }
        cur = next;
    }
    cur
}

/// CSP's remove dust: every speck of paint (pixels over a quarter opaque, joined edge to edge)
/// no bigger than `most` pixels taken away; the lines, being bigger, stay.
fn dust_px(rgba: &[u8], w: usize, h: usize, most: usize) -> Vec<u8> {
    let mut out = rgba.to_vec();
    let mut seen = vec![false; w * h];
    let mut stack = Vec::new();
    let mut piece = Vec::new();
    for start in 0..w * h {
        if seen[start] || rgba[start * 4 + 3] < 64 {
            continue;
        }
        seen[start] = true;
        stack.push(start);
        piece.clear();
        while let Some(i) = stack.pop() {
            piece.push(i);
            let (x, y) = (i % w, i / w);
            for (nx, ny) in [(x.wrapping_sub(1), y), (x + 1, y), (x, y.wrapping_sub(1)), (x, y + 1)] {
                if nx < w && ny < h {
                    let j = ny * w + nx;
                    if !seen[j] && rgba[j * 4 + 3] >= 64 {
                        seen[j] = true;
                        stack.push(j);
                    }
                }
            }
        }
        if piece.len() <= most {
            for &i in &piece {
                out[i * 4 + 3] = 0;
            }
        }
    }
    out
}

/// CSP's Perlin noise: soft clouds of grey over the whole layer, `cell` px across at the
/// coarsest of four octaves, its contrast as given.
fn perlin_px(w: usize, h: usize, cell: f32, contrast: f32, seed: u32) -> Vec<u8> {
    let hash = |x: i32, y: i32, o: u32| -> f32 {
        let mut n = (x as u32).wrapping_mul(374761393) ^ (y as u32).wrapping_mul(668265263) ^ seed.wrapping_mul(2246822519) ^ o.wrapping_mul(3266489917);
        n = (n ^ (n >> 13)).wrapping_mul(1274126177);
        ((n ^ (n >> 16)) & 0xffff) as f32 / 65535.0
    };
    let smooth = |t: f32| t * t * (3.0 - 2.0 * t);
    let mut out = vec![0u8; w * h * 4];
    for y in 0..h {
        for x in 0..w {
            let (mut v, mut amp, mut sum, mut size) = (0.0f32, 1.0f32, 0.0f32, cell.max(2.0));
            for o in 0..4u32 {
                let (fx, fy) = (x as f32 / size, y as f32 / size);
                let (ix, iy) = (fx.floor() as i32, fy.floor() as i32);
                let (tx, ty) = (smooth(fx - ix as f32), smooth(fy - iy as f32));
                let top = hash(ix, iy, o) + (hash(ix + 1, iy, o) - hash(ix, iy, o)) * tx;
                let bottom = hash(ix, iy + 1, o) + (hash(ix + 1, iy + 1, o) - hash(ix, iy + 1, o)) * tx;
                v += (top + (bottom - top) * ty) * amp;
                sum += amp;
                amp *= 0.5;
                size *= 0.5;
            }
            let g = ((v / sum - 0.5) * contrast + 0.5).clamp(0.0, 1.0);
            let o = (y * w + x) * 4;
            let c = (g * 255.0) as u8;
            out[o..o + 4].copy_from_slice(&[c, c, c, 255]);
        }
    }
    out
}

/// Red pushed out from the centre and blue drawn in, `px` apart at the
/// corners: a lens's colour fringes (CSP's chromatic aberration).
fn chromatic_px(rgba: &[u8], width: i32, height: i32, px: f32, centre: (f32, f32)) -> Vec<u8> {
    let (w, h) = (width as usize, height as usize);
    let pm = premultiply(rgba);
    let (cx, cy) = (w as f32 * centre.0, h as f32 * centre.1);
    let corner = (w as f32 * 0.5).hypot(h as f32 * 0.5).max(1.0);
    let mut out = vec![0f32; w * h * 4];
    for y in 0..h {
        for x in 0..w {
            let (dx, dy) = (x as f32 - cx, y as f32 - cy);
            let k = px / corner;
            let r = sample_pm(&pm, w, h, cx + dx * (1.0 - k), cy + dy * (1.0 - k));
            let g = sample_pm(&pm, w, h, x as f32, y as f32);
            let b = sample_pm(&pm, w, h, cx + dx * (1.0 + k), cy + dy * (1.0 + k));
            let o = (y * w + x) * 4;
            out[o] = r[0];
            out[o + 1] = g[1];
            out[o + 2] = b[2];
            out[o + 3] = r[3].max(g[3]).max(b[3]);
        }
    }
    unpremultiply(&out)
}

/// The page seen through a round lens: `amount` above 0 bulges the middle
/// out, below 0 pinches it in.
fn fisheye_px(rgba: &[u8], width: i32, height: i32, amount: f32, centre: (f32, f32)) -> Vec<u8> {
    let (w, h) = (width as usize, height as usize);
    let pm = premultiply(rgba);
    let (cx, cy) = (w as f32 * centre.0, h as f32 * centre.1);
    let radius = (w as f32 * 0.5).min(h as f32 * 0.5).max(1.0);
    let mut out = vec![0f32; w * h * 4];
    for y in 0..h {
        for x in 0..w {
            let (dx, dy) = ((x as f32 - cx) / radius, (y as f32 - cy) / radius);
            let r = (dx * dx + dy * dy).sqrt();
            let o = (y * w + x) * 4;
            let (sx, sy) = if r < 1.0 && r > 0.0 {
                let to = r.powf(1.0 + amount.clamp(-0.9, 3.0)) / r;
                (cx + dx * to * radius, cy + dy * to * radius)
            } else {
                (x as f32, y as f32)
            };
            let p = sample_pm(&pm, w, h, sx, sy);
            out[o..o + 4].copy_from_slice(&p);
        }
    }
    unpremultiply(&out)
}

/// Every row and column moved along a sine: `amplitude` px, one wave
/// every `wavelength` px (CSP's wave).
fn wave_px(rgba: &[u8], width: i32, height: i32, amplitude: f32, wavelength: f32) -> Vec<u8> {
    let (w, h) = (width as usize, height as usize);
    let pm = premultiply(rgba);
    let k = std::f32::consts::TAU / wavelength.max(2.0);
    let mut out = vec![0f32; w * h * 4];
    for y in 0..h {
        for x in 0..w {
            let sx = x as f32 + amplitude * (y as f32 * k).sin();
            let sy = y as f32 + amplitude * (x as f32 * k).sin();
            let o = (y * w + x) * 4;
            out[o..o + 4].copy_from_slice(&sample_pm(&pm, w, h, sx, sy));
        }
    }
    unpremultiply(&out)
}

/// The light parts blurred and laid back over the picture as light (a
/// screen): a soft bloom round what is bright, `amount` 0..1.
fn glow_px(rgba: &[u8], width: i32, height: i32, radius: f32, amount: f32) -> Vec<u8> {
    let (w, h) = (width as usize, height as usize);
    let mut bright = premultiply(rgba);
    for p in bright.chunks_exact_mut(4) {
        let a = p[3] / 255.0;
        let l = if a > 0.0 { (0.299 * p[0] + 0.587 * p[1] + 0.114 * p[2]) / (255.0 * a) } else { 0.0 };
        let keep = ((l - 0.7) / 0.3).clamp(0.0, 1.0);
        for c in p.iter_mut() {
            *c *= keep;
        }
    }
    for box_r in box_radii(radius.max(0.5)) {
        box_blur(&mut bright, w, h, box_r);
    }
    let mut out = premultiply(rgba);
    for i in 0..w * h {
        let o = i * 4;
        for c in 0..3 {
            let (base, add) = (out[o + c] / 255.0, bright[o + c] / 255.0 * amount);
            out[o + c] = (1.0 - (1.0 - base) * (1.0 - add)) * 255.0;
        }
        out[o + 3] = out[o + 3].max(bright[o + 3] * amount).min(255.0);
    }
    unpremultiply(&out)
}

/// Filters::extract_lines on plain bytes. `flatten` (px, 0 off) evens out uneven light first, as a
/// photographed page has: each pixel against the paper's brightness around it. `specks` (px of
/// area, 0 off) drops the bits of line smaller than that. `dark` and `bright` (lightness 0..1;
/// bright 0 off) are levels set after: dark and below go black, bright and above white.
fn lines_of(px: &[u8], w: usize, h: usize, thickness: f32, detail: f32, black: f32, flatten: f32, specks: f32, dark: f32, bright: f32, gaps: f32) -> Vec<u8> {
    let mut light = lightness_on_paper(px);
    if flatten > 0.5 {
        // The paper alone: the lines closed over by the brightest pixel near, then blurred wide.
        let reach = (thickness * 1.5).clamp(2.0, 8.0) as usize;
        let paper = gaussian(&brightest_near(&light, w, h, reach), w, h, flatten);
        for i in 0..w * h {
            light[i] = (light[i] / paper[i].max(0.05)).min(1.0);
        }
    }
    if bright > dark + 0.01 {
        for l in light.iter_mut() {
            *l = ((*l - dark) / (bright - dark)).clamp(0.0, 1.0);
        }
    }
    if bright > dark + 0.01 {
        let soft = gaussian(&light, w, h, (thickness * 0.3).max(0.6));
        let around = gaussian(&light, w, h, (thickness * 5.0).max(8.0));
        // Sauvola's threshold: ink is a share darker than the paper around it, so the same pencil
        // reads alike in a bright corner and a shaded one, and broad shadows stay paper.
        let k = 0.3 - 0.25 * detail.clamp(0.0, 1.0);
        let mut out = vec![0u8; w * h * 4];
        for i in 0..w * h {
            let need = around[i] * (1.0 - k);
            let ink = ((need - soft[i]) / (around[i] * k * 0.7).max(0.01)).clamp(0.0, 1.0);
            let solid = if light[i] < black { 1.0 } else { 0.0 };
            out[i * 4 + 3] = (ink.max(solid) * 255.0) as u8;
        }
        close_gaps(&mut out, w, h, gaps);
        if specks >= 1.0 {
            drop_specks(&mut out, w, h, specks as usize);
        }
        return out;
    }
    let sigma = (thickness * 0.5).max(0.6);
    let fine = gaussian(&light, w, h, sigma);
    let wide = gaussian(&light, w, h, sigma * 1.6);
    let need = 0.06 * (1.0 - detail.clamp(0.0, 1.0)) + 0.004;
    let mut out = vec![0u8; w * h * 4];
    for i in 0..w * h {
        let d = wide[i] - fine[i];  // > 0: darker than its surroundings
        let edge = ((d - need) / need).clamp(0.0, 1.0);
        let solid = if light[i] < black { 1.0 } else { 0.0 };
        out[i * 4 + 3] = (edge.max(solid) * 255.0) as u8;
    }
    close_gaps(&mut out, w, h, gaps);
    if specks >= 1.0 {
        drop_specks(&mut out, w, h, specks as usize);
    }
    out
}


/// Lines a line_art model already read (dark on white): their greys kept as the ink's alpha,
/// so pencil stays pencil. Levels set what counts as paper and as full ink; `detail` above
/// one half brings out the fainter greys, below it lets them go.
fn lines_read(px: &[u8], w: usize, h: usize, detail: f32, black: f32, specks: f32, dark: f32, bright: f32, gaps: f32) -> Vec<u8> {
    let light = lightness_on_paper(px);
    let span = (bright - dark).max(0.01);
    let gamma = 2f32.powf(1.0 - 2.0 * detail.clamp(0.0, 1.0));
    let mut out = vec![0u8; w * h * 4];
    for i in 0..w * h {
        let ink = (1.0 - ((light[i] - dark) / span).clamp(0.0, 1.0)).powf(gamma);
        let solid = if light[i] < black { 1.0 } else { 0.0 };
        out[i * 4 + 3] = (ink.max(solid) * 255.0).round() as u8;
    }
    close_gaps(&mut out, w, h, gaps);
    if specks >= 1.0 {
        drop_specks(&mut out, w, h, specks as usize);
    }
    out
}

/// lines_of's settings for a drawing or a photo of one, read off it: [flatten px, dark, bright,
/// line width px, detail, specks px], in its own pixels.
fn lines_guess(px: &[u8], w: usize, h: usize) -> [f32; 6] {
    let n_px = w * h;
    let light = lightness_on_paper(px);
    let reach = (w.min(h) as f32 * 0.06).max(4.0);
    let paper = gaussian(&brightest_near(&light, w, h, 4), w, h, reach);
    let mut sorted = paper.clone();
    sorted.sort_by(|a, b| a.partial_cmp(b).unwrap());
    let uneven = sorted[n_px * 98 / 100] - sorted[n_px * 2 / 100] > 0.08;
    let flatten = if uneven { reach } else { 0.0 };
    let seen: Vec<f32> = (0..n_px).map(|i| if uneven { (light[i] / paper[i].max(0.05)).min(1.0) } else { light[i] }).collect();
    let mut order = seen.clone();
    order.sort_by(|a, b| a.partial_cmp(b).unwrap());
    let dark = order[n_px / 200].clamp(0.0, 0.6);
    let bright = (order[n_px / 2] - 0.06).clamp(dark + 0.1, 1.0);
    let level = |i: usize| ((seen[i] - dark) / (bright - dark)).clamp(0.0, 1.0);
    let (mut area, mut rim, mut depth) = (0usize, 0usize, 0f32);
    for y in 0..h {
        for x in 0..w {
            let i = y * w + x;
            let m = level(i);
            if m >= 0.7 || m < 0.15 {
                continue;  // paper, or a black mass (a margin, the binding): neither tells the lines' width
            }
            area += 1;
            depth += 1.0 - m;
            let edge = x == 0 || y == 0 || x + 1 == w || y + 1 == h
                || level(i - 1) >= 0.7 || level(i + 1) >= 0.7 || level(i - w) >= 0.7 || level(i + w) >= 0.7;
            if edge {
                rim += 1;
            }
        }
    }
    let width = (2.0 * area as f32 / rim.max(1) as f32).clamp(1.0, 8.0);
    let _ = depth;
    // How much darker the lines are than the paper around them (as lines_of will see it): the
    // threshold set at half of what the clearer lines show, so the faint ones come out too.
    let leveled: Vec<f32> = (0..n_px).map(level).collect();
    let soft = gaussian(&leveled, w, h, (width * 0.3).max(0.6));
    let around = gaussian(&leveled, w, h, (width * 5.0).max(8.0));
    let mut ratio: Vec<f32> = (0..n_px).filter(|i| around[*i] > 0.6).map(|i| 1.0 - soft[i] / around[i]).collect();
    let k = if ratio.len() > 100 {
        let at = ratio.len() * 98 / 100;
        ratio.select_nth_unstable_by(at, |a, b| a.partial_cmp(b).unwrap());
        (ratio[at] * 0.4).clamp(0.03, 0.3)
    } else {
        0.15
    };
    let detail = ((0.3 - k) / 0.25).clamp(0.0, 1.0);
    let specks = (n_px as f32 * 0.00002).max(4.0);
    [flatten, dark, bright, width, detail, specks]
}


/// Each pixel as the brightest within `r` of it (a square), rows then columns.
fn brightest_near(px: &[f32], w: usize, h: usize, r: usize) -> Vec<f32> {
    let mut rows = vec![0f32; px.len()];
    for y in 0..h {
        for x in 0..w {
            let (a, b) = (x.saturating_sub(r), (x + r).min(w - 1));
            rows[y * w + x] = px[y * w + a..=y * w + b].iter().cloned().fold(0.0, f32::max);
        }
    }
    let mut out = vec![0f32; px.len()];
    for x in 0..w {
        for y in 0..h {
            let (a, b) = (y.saturating_sub(r), (y + r).min(h - 1));
            out[y * w + x] = (a..=b).map(|k| rows[k * w + x]).fold(0.0, f32::max);
        }
    }
    out
}


/// Bridges breaks up to `gap` px: from each line end, on in its direction, to the nearest line there,
/// as wide and dark as the line it leaves, with soft edges. Nothing else is filled in.
fn close_gaps(rgba: &mut [u8], w: usize, h: usize, gap: f32) {
    if gap < 1.0 || w < 3 || h < 3 {
        return;
    }
    let alpha = |rgba: &[u8], i: usize| rgba[i * 4 + 3] as f32 / 255.0;
    let mut sk: Vec<u8> = (0..w * h).map(|i| (rgba[i * 4 + 3] > 64) as u8).collect();
    thin(&mut sk, w, h);
    let around = |sk: &[u8], i: usize| -> Vec<usize> {
        let (x, y) = ((i % w) as i64, (i / w) as i64);
        let mut out = Vec::new();
        for (dx, dy) in [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)] {
            let (nx, ny) = (x + dx, y + dy);
            if nx >= 0 && ny >= 0 && (nx as usize) < w && (ny as usize) < h && sk[ny as usize * w + nx as usize] == 1 {
                out.push(ny as usize * w + nx as usize);
            }
        }
        out
    };
    let reach = gap.ceil() as i64;
    let mut bridges: Vec<(f32, f32, f32, f32, f32, f32)> = Vec::new();
    let mut joined = std::collections::HashSet::new();
    for e in 0..w * h {
        if sk[e] != 1 || around(&sk, e).len() != 1 {
            continue;
        }
        // Its own line near the end (walked along the centre line) is no place to bridge to.
        let mut own = std::collections::HashMap::new();
        own.insert(e, 0usize);
        let mut walk = vec![e];
        let mut back = e;
        while let Some(i) = walk.pop() {
            let d = own[&i];
            if d == 6 {
                back = i;
            }
            if d as i64 >= reach * 2 + 6 {
                continue;
            }
            for n in around(&sk, i) {
                if !own.contains_key(&n) {
                    own.insert(n, d + 1);
                    walk.push(n);
                }
            }
        }
        let (ex, ey) = ((e % w) as f32, (e / w) as f32);
        let (bx, by) = ((back % w) as f32, (back / w) as f32);
        let len = ((ex - bx).powi(2) + (ey - by).powi(2)).sqrt();
        if len < 2.0 {
            continue; // a dot, not a line: no direction to go on in
        }
        let (dx, dy) = ((ex - bx) / len, (ey - by) / len);
        let mut best: Option<(usize, f32)> = None;
        for oy in -reach..=reach {
            for ox in -reach..=reach {
                let (qx, qy) = (ex as i64 + ox, ey as i64 + oy);
                if qx < 0 || qy < 0 || qx as usize >= w || qy as usize >= h {
                    continue;
                }
                let q = qy as usize * w + qx as usize;
                let dist = ((ox * ox + oy * oy) as f32).sqrt();
                if sk[q] != 1 || own.contains_key(&q) || dist > gap || dist < 1.0 {
                    continue;
                }
                let ahead = (ox as f32 * dx + oy as f32 * dy) / dist;
                if ahead < 0.5 {
                    continue; // more than 60 degrees off the line's way
                }
                let score = dist * (2.0 - ahead);
                if best.map_or(true, |(_, s)| score < s) {
                    best = Some((q, score));
                }
            }
        }
        let Some((q, _)) = best else { continue };
        if !joined.insert((e.min(q), e.max(q))) {
            continue;
        }
        // The line's width across it, a few pixels back from the end, and its darkness there.
        let (px_, py_) = (-dy, dx);
        let mut across = 1.0f32;
        for side in [-1.0f32, 1.0] {
            for k in 1..12 {
                let (sx, sy) = ((bx + px_ * side * k as f32).round(), (by + py_ * side * k as f32).round());
                if sx < 0.0 || sy < 0.0 || sx as usize >= w || sy as usize >= h || alpha(rgba, sy as usize * w + sx as usize) < 0.25 {
                    break;
                }
                across += 1.0;
            }
        }
        let dark = (0..9).map(|k| {
            let (sx, sy) = ((ex as i64 + k % 3 - 1).clamp(0, w as i64 - 1), (ey as i64 + k / 3 - 1).clamp(0, h as i64 - 1));
            alpha(rgba, sy as usize * w + sx as usize)
        }).fold(0.0, f32::max);
        // Across ink already there (hatching, a filled eye) it is no gap: leave it.
        let (qx, qy) = ((q % w) as f32, (q / w) as f32);
        let steps = ((qx - ex).abs().max((qy - ey).abs()) as usize).max(1);
        let inked = (1..steps).filter(|&k| {
            let t = k as f32 / steps as f32;
            alpha(rgba, (ey + (qy - ey) * t).round() as usize * w + (ex + (qx - ex) * t).round() as usize) > 0.25
        }).count();
        if steps > 2 && inked * 3 > steps {
            continue;
        }
        bridges.push((ex, ey, qx, qy, (across * 0.5).clamp(0.7, 2.0), dark));
    }
    for (x0, y0, x1, y1, half, dark) in bridges {
        let (lo_x, hi_x) = ((x0.min(x1) - half - 2.0).max(0.0) as usize, ((x0.max(x1) + half + 2.0) as usize).min(w - 1));
        let (lo_y, hi_y) = ((y0.min(y1) - half - 2.0).max(0.0) as usize, ((y0.max(y1) + half + 2.0) as usize).min(h - 1));
        let (vx, vy) = (x1 - x0, y1 - y0);
        let span = (vx * vx + vy * vy).max(1e-6);
        for y in lo_y..=hi_y {
            for x in lo_x..=hi_x {
                let t = (((x as f32 - x0) * vx + (y as f32 - y0) * vy) / span).clamp(0.0, 1.0);
                let d = ((x as f32 - x0 - vx * t).powi(2) + (y as f32 - y0 - vy * t).powi(2)).sqrt();
                let cover = (half + 0.5 - d).clamp(0.0, 1.0) * dark;
                let a = &mut rgba[(y * w + x) * 4 + 3];
                *a = (*a).max((cover * 255.0).round() as u8);
            }
        }
    }
}


/// Zhang-Suen thinning of a 0/1 mask to one-pixel centre lines, in place.
fn thin(sk: &mut [u8], w: usize, h: usize) {
    let nb = |sk: &[u8], i: usize| -> [u8; 8] {
        [sk[i - w], sk[i - w + 1], sk[i + 1], sk[i + w + 1], sk[i + w], sk[i + w - 1], sk[i - 1], sk[i - w - 1]]
    };
    for x in 0..w {
        sk[x] = 0;
        sk[(h - 1) * w + x] = 0;
    }
    for y in 0..h {
        sk[y * w] = 0;
        sk[y * w + w - 1] = 0;
    }
    let mut edge: Vec<usize> = (w..w * (h - 1)).filter(|&i| sk[i] == 1).collect();
    loop {
        let mut changed = false;
        for step in 0..2 {
            let gone: Vec<usize> = edge.iter().copied().filter(|&i| {
                if sk[i] == 0 {
                    return false;
                }
                let p = nb(sk, i);
                let b: u8 = p.iter().sum();
                let a = (0..8).filter(|&k| p[k] == 0 && p[(k + 1) % 8] == 1).count();
                (2..=6).contains(&b) && a == 1 && if step == 0 {
                    p[0] * p[2] * p[4] == 0 && p[2] * p[4] * p[6] == 0
                } else {
                    p[0] * p[2] * p[6] == 0 && p[0] * p[4] * p[6] == 0
                }
            }).collect();
            for &i in &gone {
                sk[i] = 0;
                changed = true;
            }
        }
        if !changed {
            break;
        }
        edge.retain(|&i| sk[i] == 1);
    }
}


/// Clears every patch of ink (alpha over a quarter, joined side to side) smaller than `least` pixels.
fn drop_specks(rgba: &mut [u8], w: usize, h: usize, least: usize) {
    let ink = |rgba: &[u8], i: usize| rgba[i * 4 + 3] > 64;
    let mut seen = vec![false; w * h];
    let mut patch = Vec::new();
    let mut todo = Vec::new();
    for start in 0..w * h {
        if seen[start] || !ink(rgba, start) {
            continue;
        }
        patch.clear();
        todo.push(start);
        seen[start] = true;
        while let Some(i) = todo.pop() {
            patch.push(i);
            let (x, y) = (i % w, i / w);
            let mut near = [usize::MAX; 4];
            if x > 0 { near[0] = i - 1; }
            if x + 1 < w { near[1] = i + 1; }
            if y > 0 { near[2] = i - w; }
            if y + 1 < h { near[3] = i + w; }
            for n in near {
                if n != usize::MAX && !seen[n] && ink(rgba, n) {
                    seen[n] = true;
                    todo.push(n);
                }
            }
        }
        if patch.len() < least {
            for &i in &patch {
                rgba[i * 4 + 3] = 0;
            }
        }
    }
}

/// Each pixel's lightness (0 black .. 1 white) as seen on white paper.
fn lightness_on_paper(px: &[u8]) -> Vec<f32> {
    px.chunks_exact(4)
        .map(|p| {
            let l = (0.299 * p[0] as f32 + 0.587 * p[1] as f32 + 0.114 * p[2] as f32) / 255.0;
            let a = p[3] as f32 / 255.0;
            l * a + (1.0 - a)
        })
        .collect()
}

/// A one-channel Gaussian blur, as three box blurs each way: along the
/// rows, then along the rows of the transposed image (see box_blur), the
/// rows shared out over the cores.
fn gaussian(px: &[f32], w: usize, h: usize, sigma: f32) -> Vec<f32> {
    let radii: Vec<usize> = box_radii(sigma).into_iter().filter(|r| *r > 0).collect();
    let mut a = px.to_vec();
    let mut b = vec![0f32; px.len()];
    for r in &radii {
        box_rows1(&a, &mut b, w, h, *r);
        std::mem::swap(&mut a, &mut b);
    }
    transpose1(&a, &mut b, w, h);
    std::mem::swap(&mut a, &mut b);
    for r in &radii {
        box_rows1(&a, &mut b, h, w, *r);
        std::mem::swap(&mut a, &mut b);
    }
    transpose1(&a, &mut b, h, w);
    b
}

/// box_rows for one channel.
fn box_rows1(src: &[f32], dst: &mut [f32], w: usize, h: usize, r: usize) {
    let per = h.div_ceil(workers(h));
    let norm = 1.0 / (2 * r + 1) as f32;
    std::thread::scope(|scope| {
        for (k, out) in dst.chunks_mut(per * w).enumerate() {
            scope.spawn(move || {
                for (dy, row_out) in out.chunks_mut(w).enumerate() {
                    let row = &src[(k * per + dy) * w..(k * per + dy + 1) * w];
                    let at = |x: isize| row[x.clamp(0, w as isize - 1) as usize];
                    let mut sum: f32 = (-(r as isize)..=r as isize).map(at).sum();
                    for (x, o) in row_out.iter_mut().enumerate() {
                        *o = sum * norm;
                        sum += at(x as isize + r as isize + 1) - at(x as isize - r as isize);
                    }
                }
            });
        }
    });
}

/// transpose4 for one channel.
fn transpose1(src: &[f32], dst: &mut [f32], w: usize, h: usize) {
    let per = w.div_ceil(workers(w));
    std::thread::scope(|scope| {
        for (k, out) in dst.chunks_mut(per * h).enumerate() {
            scope.spawn(move || {
                for (dx, col) in out.chunks_mut(h).enumerate() {
                    let x = k * per + dx;
                    for (y, o) in col.iter_mut().enumerate() {
                        *o = src[y * w + x];
                    }
                }
            });
        }
    });
}

fn box_radii(sigma: f32) -> [usize; 3] {
    let ideal = (12.0 * sigma * sigma / 3.0 + 1.0).sqrt();
    let mut wl = ideal.floor() as i32;
    if wl % 2 == 0 {
        wl -= 1;
    }
    let wu = wl + 2;
    let m = ((12.0 * sigma * sigma - (3 * wl * wl) as f32 - (12 * wl) as f32 - 9.0) / (-4 * wl - 4) as f32).round() as i32;
    let mut out = [0usize; 3];
    for (i, r) in out.iter_mut().enumerate() {
        let size = if (i as i32) < m { wl } else { wu };
        *r = ((size - 1) / 2).max(0) as usize;
    }
    out
}

fn premultiply(px: &[u8]) -> Vec<f32> {
    let mut out = vec![0f32; px.len()];
    per_pixel(px, &mut out, |p, o| {
        let a = p[3] as f32 / 255.0;
        o.copy_from_slice(&[p[0] as f32 * a, p[1] as f32 * a, p[2] as f32 * a, p[3] as f32]);
    });
    out
}

fn unpremultiply(px: &[f32]) -> Vec<u8> {
    let mut out = vec![0u8; px.len()];
    per_pixel(px, &mut out, |p, o| {
        let a = p[3] / 255.0;
        if a > 0.0 {
            o.copy_from_slice(&[(p[0] / a).clamp(0.0, 255.0) as u8, (p[1] / a).clamp(0.0, 255.0) as u8,
                                (p[2] / a).clamp(0.0, 255.0) as u8, p[3].clamp(0.0, 255.0) as u8]);
        }
    });
    out
}

/// `f` from each RGBA pixel of `src` into the same pixel of `dst`, a big image shared out over the cores.
fn per_pixel<S: Sync, D: Send>(src: &[S], dst: &mut [D], f: impl Fn(&[S], &mut [D]) + Sync) {
    let pixels = src.len() / 4;
    let per = if pixels < 1 << 16 { pixels.max(1) } else { pixels.div_ceil(workers(pixels)) };
    std::thread::scope(|scope| {
        for (s, d) in src.chunks(per * 4).zip(dst.chunks_mut(per * 4)) {
            let f = &f;
            scope.spawn(move || {
                for (p, o) in s.chunks_exact(4).zip(d.chunks_exact_mut(4)) {
                    f(p, o);
                }
            });
        }
    });
}

/// One box blur of radius r, across then down, with a running sum.
fn box_blur(px: &mut [f32], w: usize, h: usize, r: usize) {
    if r == 0 {
        return;
    }
    // Across the rows, then down the columns as rows of the transposed
    // image: walking a column of a page-wide image jumps a whole row of
    // memory each step, and that, more than the sums, made a full-page
    // blur take seconds. Rows are shared out over the cores.
    let mut tmp = vec![0f32; px.len()];
    box_rows(px, &mut tmp, w, h, r);
    let mut turned = vec![0f32; px.len()];
    transpose4(&tmp, &mut turned, w, h);
    box_rows(&turned, &mut tmp, h, w, r);
    transpose4(&tmp, px, h, w);
}

/// How many threads to share a pass over, at most one per core.
fn workers(rows: usize) -> usize {
    std::thread::available_parallelism().map(|n| n.get()).unwrap_or(1).clamp(1, 8).min(rows.max(1))
}

/// One box blur of radius `r` along each row of an RGBA float image, from
/// `src` into `dst`, the edges held (pixels past them repeat the edge).
fn box_rows(src: &[f32], dst: &mut [f32], w: usize, h: usize, r: usize) {
    let per = h.div_ceil(workers(h));
    let norm = 1.0 / (2 * r + 1) as f32;
    std::thread::scope(|scope| {
        for (k, out) in dst.chunks_mut(per * w * 4).enumerate() {
            scope.spawn(move || {
                for (dy, row_out) in out.chunks_mut(w * 4).enumerate() {
                    let row = &src[(k * per + dy) * w * 4..(k * per + dy + 1) * w * 4];
                    for c in 0..4 {
                        let at = |x: isize| row[x.clamp(0, w as isize - 1) as usize * 4 + c];
                        let mut sum: f32 = (-(r as isize)..=r as isize).map(at).sum();
                        for x in 0..w {
                            row_out[x * 4 + c] = sum * norm;
                            sum += at(x as isize + r as isize + 1) - at(x as isize - r as isize);
                        }
                    }
                }
            });
        }
    });
}

/// An RGBA float image w x h turned into h x w (rows become columns).
fn transpose4(src: &[f32], dst: &mut [f32], w: usize, h: usize) {
    let per = w.div_ceil(workers(w));
    std::thread::scope(|scope| {
        for (k, out) in dst.chunks_mut(per * h * 4).enumerate() {
            scope.spawn(move || {
                for (dx, col) in out.chunks_mut(h * 4).enumerate() {
                    let x = k * per + dx;
                    for y in 0..h {
                        col[y * 4..y * 4 + 4].copy_from_slice(&src[(y * w + x) * 4..(y * w + x) * 4 + 4]);
                    }
                }
            });
        }
    });
}

/// Brushes that work on the pixels already there (blur, smudge), applied
/// once the pen lifts: they read the layer, which drawing on the GPU cannot.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
struct PixelBrushes {}

#[godot_api]
impl PixelBrushes {
    /// A blur brush's stroke, applied once the pen lifts: under a soft mask
    /// along `path` (radius `radius`), the pixels move towards a blurred copy
    /// of themselves by up to `strength`. Returns {"rect", "rgba"}: the patch
    /// that replaces that part of the layer.
    #[func]
    fn blur_along(rgba: PackedByteArray, width: i32, height: i32, path: PackedVector2Array, radius: f32,
                  strength: f32) -> VarDictionary {
        let Some((x0, y0, rw, rh, mut region)) = region_of(rgba.as_slice(), width, height, &path, radius * 2.0) else {
            return VarDictionary::new();
        };
        let mask = path_mask(&path, x0, y0, rw, rh, radius);
        let mut soft = region.clone();
        for r in box_radii((radius * 0.5).max(1.0)) {
            box_blur(&mut soft, rw, rh, r);
        }
        for i in 0..rw * rh {
            let w = mask[i] * strength;
            for c in 0..4 {
                region[i * 4 + c] += (soft[i * 4 + c] - region[i * 4 + c]) * w;
            }
        }
        patch(x0, y0, rw, rh, &region)
    }

    /// CSP's copy stamp, applied once the pen lifts: along `path`, what lies
    /// `offset` away (the source the user set) laid over the layer, as the
    /// layer was before the stroke, with a soft edge. Returns {"rect",
    /// "rgba"} like blur_along.
    #[func]
    fn clone_along(rgba: PackedByteArray, width: i32, height: i32, path: PackedVector2Array, radius: f32,
                   offset: Vector2, strength: f32) -> VarDictionary {
        let src = rgba.as_slice();
        let Some((x0, y0, rw, rh, mut region)) = region_of(src, width, height, &path, radius * 2.0) else {
            return VarDictionary::new();
        };
        let mask = path_mask(&path, x0, y0, rw, rh, radius);
        let (dx, dy) = (offset.x.round() as i64, offset.y.round() as i64);
        for y in 0..rh {
            for x in 0..rw {
                let i = y * rw + x;
                let w = (mask[i] * 1.6).min(1.0) * strength;  // a firm middle, a soft rim
                if w <= 0.0 {
                    continue;
                }
                let (sx, sy) = ((x0 + x) as i64 + dx, (y0 + y) as i64 + dy);
                if sx < 0 || sy < 0 || sx >= width as i64 || sy >= height as i64 {
                    continue;  // nothing to copy from off the page
                }
                let j = (sy as usize * width as usize + sx as usize) * 4;
                let a = src[j + 3] as f32 / 255.0;
                let pm = [src[j] as f32 * a, src[j + 1] as f32 * a, src[j + 2] as f32 * a, src[j + 3] as f32];
                for c in 0..4 {
                    region[i * 4 + c] += (pm[c] - region[i * 4 + c]) * w;
                }
            }
        }
        patch(x0, y0, rw, rh, &region)
    }

    /// A smudge brush's stroke, applied once the pen lifts: paint picked up
    /// where the stroke starts is dragged along `path`, laid down by
    /// `strength` and picking up what it passes, as wet paint pushed by a
    /// finger. Returns {"rect", "rgba"} like blur_along.
    #[func]
    fn smudge_along(rgba: PackedByteArray, width: i32, height: i32, path: PackedVector2Array, radius: f32,
                    strength: f32, pigment: bool) -> VarDictionary {
        let Some((x0, y0, rw, rh, mut region)) = region_of(rgba.as_slice(), width, height, &path, radius * 2.0) else {
            return VarDictionary::new();
        };
        let r = radius.max(1.0) as i32;
        let side = (2 * r + 1) as usize;
        let at = |x: i32, y: i32| -> Option<usize> {
            (x >= 0 && y >= 0 && (x as usize) < rw && (y as usize) < rh).then(|| y as usize * rw + x as usize)
        };
        let stamps = resample(&path, (radius * 0.2).max(1.0));
        let first = stamps[0];
        let mut carry = vec![0f32; side * side * 4];
        for oy in -r..=r {
            for ox in -r..=r {
                if let Some(i) = at(first.x as i32 - x0 as i32 + ox, first.y as i32 - y0 as i32 + oy) {
                    let k = ((oy + r) as usize * side + (ox + r) as usize) * 4;
                    carry[k..k + 4].copy_from_slice(&region[i * 4..i * 4 + 4]);
                }
            }
        }
        // The brush's footprint once, row by row: its first column and each pixel's weight.
        let rows: Vec<(i32, Vec<f32>)> = (-r..=r).map(|oy| {
            let ws: Vec<f32> = (-r..=r).map(|ox| {
                let d = ((ox * ox + oy * oy) as f32).sqrt() / radius;
                if d <= 1.0 { strength * (1.0 - d * d) } else { -1.0 }
            }).collect();
            (oy, ws)
        }).collect();
        let keep = 1.0 - strength;
        // One row of a dab: the paint under it and the paint carried mixed into each other.
        let dab_row = |line: &mut [f32], car: &mut [f32], ws: &[f32], first: usize| {
            for (n, px) in line.chunks_exact_mut(4).enumerate() {
                let w = ws[first + n];
                if w < 0.0 {
                    continue;
                }
                let k = (first + n) * 4;
                let car = &mut car[k..k + 4];
                if px[3] == 0.0 && car[3] == 0.0 {
                    continue;  // nothing under and nothing carried: both stay empty
                }
                if pigment {
                    mix_px_pair(px, car, w, keep);
                } else {
                    for c in 0..4 {
                        let (u, v) = (px[c], car[c]);
                        px[c] = u + (v - u) * w;
                        car[c] = v + (u - v) * keep;
                    }
                }
            }
        };
        for p in stamps.iter().skip(1) {
            let (cx, cy) = (p.x as i32 - x0 as i32, p.y as i32 - y0 as i32);
            let (ylo, yhi) = ((cy - r).max(0), (cy + r).min(rh as i32 - 1));
            let (lo, hi) = ((cx - r).max(0), (cx + r).min(rw as i32 - 1));
            if ylo > yhi || lo > hi {
                continue;
            }
            let first = (lo - (cx - r)) as usize;
            let top = (ylo - (cy - r)) as usize;
            let block = &mut region[ylo as usize * rw * 4..(yhi as usize + 1) * rw * 4];
            let carried = &mut carry[top * side * 4..(top + (yhi - ylo) as usize + 1) * side * 4];
            let span = (lo as usize * 4, (hi as usize + 1) * 4);
            if pigment {
                // Paint mixes cost a spectrum each: a dab's rows (each with rows of its own, here and in
                // the carried paint) are shared out over the cores.
                block.par_chunks_mut(rw * 4).zip(carried.par_chunks_mut(side * 4)).zip(rows[top..].par_iter()).with_min_len(4)
                    .for_each(|((line, car), (_, ws))| dab_row(&mut line[span.0..span.1], car, ws, first));
            } else {
                for ((line, car), (_, ws)) in block.chunks_mut(rw * 4).zip(carried.chunks_mut(side * 4)).zip(rows[top..].iter()) {
                    dab_row(&mut line[span.0..span.1], car, ws, first);
                }
            }
        }
        patch(x0, y0, rw, rh, &region)
    }
}

/// A pixel (premultiplied, 0..255) moved `w` of the way to `src` (the same):
/// as light mixes (straight interpolation), or with `pigment` as paint mixes
/// (Kubelka-Munk on the colours, each weighted by how much paint it is, the
/// coverage interpolated).
fn mix_px(px: &mut [f32], src: &[f32], w: f32, pigment: bool) {
    if !pigment {
        for c in 0..4 {
            px[c] += (src[c] - px[c]) * w;
        }
        return;
    }
    let (a0, a1) = (px[3] / 255.0, src[3] / 255.0);
    let a = a0 + (a1 - a0) * w;
    let colour = if a0 < 0.004 {
        [src[0] / src[3].max(1e-3), src[1] / src[3].max(1e-3), src[2] / src[3].max(1e-3)]
    } else if a1 < 0.004 {
        [px[0] / px[3], px[1] / px[3], px[2] / px[3]]
    } else {
        let t = (w * a1) / (w * a1 + (1.0 - w) * a0).max(1e-6);
        pigment::mix([px[0] / px[3], px[1] / px[3], px[2] / px[3]], [src[0] / src[3], src[1] / src[3], src[2] / src[3]], t)
    };
    for c in 0..3 {
        px[c] = colour[c].clamp(0.0, 1.0) * a * 255.0;
    }
    px[3] = a * 255.0;
}

/// A smudge's two pigment mixes at a pixel, as mix_px gives them, sharing the paints' spectra:
/// the pixel `w` of the way to the carried paint, the carried paint `keep` of the way to the pixel.
fn mix_px_pair(px: &mut [f32], car: &mut [f32], w: f32, keep: f32) {
    let (a0, a1) = (px[3] / 255.0, car[3] / 255.0);
    let (under, carried) = ([px[0], px[1], px[2], px[3]], [car[0], car[1], car[2], car[3]]);
    if a0 < 0.004 || a1 < 0.004 {
        mix_px(px, &carried, w, true);
        mix_px(car, &under, keep, true);
        return;
    }
    let t = (w * a1) / (w * a1 + (1.0 - w) * a0).max(1e-6);
    let u = (keep * a0) / (keep * a0 + (1.0 - keep) * a1).max(1e-6);
    // The carried paint u of the way to the pixel's is the pixel's 1 - u of the way to it.
    let (on_px, on_car) = pigment::mix_both([px[0] / px[3], px[1] / px[3], px[2] / px[3]], [car[0] / car[3], car[1] / car[3], car[2] / car[3]], t, 1.0 - u);
    let (a, ac) = (a0 + (a1 - a0) * w, a1 + (a0 - a1) * keep);
    for c in 0..3 {
        px[c] = on_px[c].clamp(0.0, 1.0) * a * 255.0;
        car[c] = on_car[c].clamp(0.0, 1.0) * ac * 255.0;
    }
    px[3] = a * 255.0;
    car[3] = ac * 255.0;
}

/// The part of the image a stroke along `path` can touch (premultiplied),
/// as (x, y, width, height, pixels); None when it misses the image.
fn region_of(px: &[u8], width: i32, height: i32, path: &PackedVector2Array, pad: f32)
             -> Option<(usize, usize, usize, usize, Vec<f32>)> {
    let pts = path.as_slice();
    if pts.is_empty() {
        return None;
    }
    let (mut lo_x, mut lo_y, mut hi_x, mut hi_y) = (f32::MAX, f32::MAX, f32::MIN, f32::MIN);
    for p in pts {
        lo_x = lo_x.min(p.x);
        lo_y = lo_y.min(p.y);
        hi_x = hi_x.max(p.x);
        hi_y = hi_y.max(p.y);
    }
    let x0 = ((lo_x - pad).floor() as i32).clamp(0, width);
    let y0 = ((lo_y - pad).floor() as i32).clamp(0, height);
    let x1 = ((hi_x + pad).ceil() as i32).clamp(0, width);
    let y1 = ((hi_y + pad).ceil() as i32).clamp(0, height);
    if x1 <= x0 || y1 <= y0 {
        return None;
    }
    let (rw, rh) = ((x1 - x0) as usize, (y1 - y0) as usize);
    let mut region = vec![0f32; rw * rh * 4];
    let per = rh.div_ceil(workers(rh));
    std::thread::scope(|scope| {
        for (k, out) in region.chunks_mut(per * rw * 4).enumerate() {
            scope.spawn(move || {
                for (dy, row_out) in out.chunks_mut(rw * 4).enumerate() {
                    let row = ((y0 as usize + k * per + dy) * width as usize + x0 as usize) * 4;
                    for (p, o) in px[row..row + rw * 4].chunks_exact(4).zip(row_out.chunks_exact_mut(4)) {
                        let a = p[3] as f32 / 255.0;
                        o.copy_from_slice(&[p[0] as f32 * a, p[1] as f32 * a, p[2] as f32 * a, p[3] as f32]);
                    }
                }
            });
        }
    });
    Some((x0 as usize, y0 as usize, rw, rh, region))
}

/// A soft mask along the path: 1 on it, falling to 0 at `radius` away.
fn path_mask(path: &PackedVector2Array, x0: usize, y0: usize, rw: usize, rh: usize, radius: f32) -> Vec<f32> {
    let mut mask = vec![0f32; rw * rh];
    let r = radius.ceil() as i32;
    for p in resample(path, (radius * 0.25).max(1.0)) {
        let (cx, cy) = (p.x as i32 - x0 as i32, p.y as i32 - y0 as i32);
        for y in (cy - r).max(0)..(cy + r + 1).min(rh as i32) {
            for x in (cx - r).max(0)..(cx + r + 1).min(rw as i32) {
                let d = (((x - cx) * (x - cx) + (y - cy) * (y - cy)) as f32).sqrt() / radius;
                if d < 1.0 {
                    let i = y as usize * rw + x as usize;
                    mask[i] = mask[i].max(1.0 - d * d);
                }
            }
        }
    }
    mask
}

/// Points along the path no more than `step` apart.
fn resample(path: &PackedVector2Array, step: f32) -> Vec<Vector2> {
    let pts = path.as_slice();
    let mut out = vec![pts[0]];
    for w in pts.windows(2) {
        let n = (w[0].distance_to(w[1]) / step).ceil().max(1.0) as usize;
        for k in 1..=n {
            out.push(w[0].lerp(w[1], k as f32 / n as f32));
        }
    }
    out
}

/// Like `resample`, but a point nearer than `step` to the last stamp is left out: a pen reporting
/// a point every millimetre gave a stamp for each, thousands on a long drag, and the work grew
/// with the pen's rate instead of the length of the line.
fn resample_spaced(path: &PackedVector2Array, step: f32) -> Vec<Vector2> {
    let pts = path.as_slice();
    let mut out = vec![pts[0]];
    let mut last = pts[0];
    for (i, p) in pts.iter().enumerate().skip(1) {
        let d = last.distance_to(*p);
        if d < step && i + 1 < pts.len() {
            continue;
        }
        let n = (d / step).ceil().max(1.0) as usize;
        for k in 1..=n {
            out.push(last.lerp(*p, k as f32 / n as f32));
        }
        last = *p;
    }
    out
}

fn patch(x0: usize, y0: usize, rw: usize, rh: usize, region: &[f32]) -> VarDictionary {
    let mut out = VarDictionary::new();
    let rect = Rect2i::new(Vector2i::new(x0 as i32, y0 as i32), Vector2i::new(rw as i32, rh as i32));
    out.set("rect", &rect.to_variant());
    out.set("rgba", &PackedByteArray::from(unpremultiply(region).as_slice()).to_variant());
    out
}

/// A PNG's chunks as (type, data), or None if it is not a PNG.
fn png_chunks(png: &[u8]) -> Option<Vec<([u8; 4], &[u8])>> {
    if png.len() < 8 || &png[..8] != b"\x89PNG\r\n\x1a\n" {
        return None;
    }
    let mut out = Vec::new();
    let mut at = 8;
    while at + 12 <= png.len() {
        let len = u32::from_be_bytes([png[at], png[at + 1], png[at + 2], png[at + 3]]) as usize;
        let kind = [png[at + 4], png[at + 5], png[at + 6], png[at + 7]];
        if at + 12 + len > png.len() {
            return None;
        }
        out.push((kind, &png[at + 8..at + 8 + len]));
        at += 12 + len;
    }
    Some(out)
}

fn crc32(parts: &[&[u8]]) -> u32 {
    let mut c = 0xFFFF_FFFFu32;
    for part in parts {
        for &b in part.iter() {
            c ^= b as u32;
            for _ in 0..8 {
                c = if c & 1 != 0 { 0xEDB8_8320 ^ (c >> 1) } else { c >> 1 };
            }
        }
    }
    !c
}

fn push_chunk(out: &mut Vec<u8>, kind: &[u8; 4], data: &[u8]) {
    out.extend_from_slice(&(data.len() as u32).to_be_bytes());
    out.extend_from_slice(kind);
    out.extend_from_slice(data);
    out.extend_from_slice(&crc32(&[kind, data]).to_be_bytes());
}

/// See Formats::apng. The first frame's IDAT stays as it is (a plain viewer
/// shows it); the others go in fdAT chunks, each frame after an fcTL.
fn apng_bytes(frames: &[Vec<u8>], delays: &[u16], den: u16) -> Vec<u8> {
    let mut parsed = Vec::new();
    for f in frames {
        match png_chunks(f) {
            Some(c) => parsed.push(c),
            None => return Vec::new(),
        }
    }
    if parsed.is_empty() {
        return Vec::new();
    }
    let ihdr = match parsed[0].iter().find(|c| &c.0 == b"IHDR") {
        Some(c) => c.1.to_vec(),
        None => return Vec::new(),
    };
    let (w, h) = (&ihdr[0..4], &ihdr[4..8]);
    let mut out = b"\x89PNG\r\n\x1a\n".to_vec();
    push_chunk(&mut out, b"IHDR", &ihdr);
    let mut actl = Vec::new();
    actl.extend_from_slice(&(parsed.len() as u32).to_be_bytes());
    actl.extend_from_slice(&0u32.to_be_bytes()); // loops forever
    push_chunk(&mut out, b"acTL", &actl);
    let mut seq = 0u32;
    for (k, chunks) in parsed.iter().enumerate() {
        let mut fctl = Vec::new();
        fctl.extend_from_slice(&seq.to_be_bytes());
        seq += 1;
        fctl.extend_from_slice(w);
        fctl.extend_from_slice(h);
        fctl.extend_from_slice(&0u32.to_be_bytes()); // x
        fctl.extend_from_slice(&0u32.to_be_bytes()); // y
        fctl.extend_from_slice(&delays.get(k).copied().unwrap_or(1).to_be_bytes());
        fctl.extend_from_slice(&den.to_be_bytes());
        fctl.push(0); // dispose: none
        fctl.push(0); // blend: source (each frame whole, transparency kept)
        push_chunk(&mut out, b"fcTL", &fctl);
        for (kind, data) in chunks.iter() {
            if kind != b"IDAT" {
                continue;
            }
            if k == 0 {
                push_chunk(&mut out, b"IDAT", data);
            } else {
                let mut fdat = seq.to_be_bytes().to_vec();
                seq += 1;
                fdat.extend_from_slice(data);
                push_chunk(&mut out, b"fdAT", &fdat);
            }
        }
    }
    push_chunk(&mut out, b"IEND", &[]);
    out
}

/// File formats too heavy to write in GDScript.
#[derive(GodotClass)]
#[class(init, base = RefCounted)]
struct Formats {}

#[godot_api]
impl Formats {
    /// A file's last change in Unix seconds, 0 if unknown. Godot's own reads the
    /// inode's change time on Android, which moving or copying a file resets.
    #[func]
    fn mtime(path: GString) -> i64 {
        std::fs::metadata(path.to_string())
            .and_then(|m| m.modified())
            .ok()
            .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
            .map_or(0, |d| d.as_secs() as i64)
    }

    /// An animated PNG (APNG) looping forever, from each frame already
    /// written as a PNG (all the same size, RGBA8 as Godot saves them):
    /// frame k shown `delays[k]` / `den` seconds. Lossless and with real
    /// transparency, which a GIF has neither of. Empty if a frame is not a PNG.
    #[func]
    fn apng(pngs: VarArray, delays: PackedInt32Array, den: i32) -> PackedByteArray {
        let frames: Vec<Vec<u8>> = pngs.iter_shared().map(|v| v.to::<PackedByteArray>().to_vec()).collect();
        let delays: Vec<u16> = delays.as_slice().iter().map(|d| (*d).clamp(1, 65535) as u16).collect();
        PackedByteArray::from(apng_bytes(&frames, &delays, den.clamp(1, 65535) as u16).as_slice())
    }

    /// Sound tracks mixed into one: `tracks` an Array of [pcm (s16 little-endian, interleaved),
    /// rate, channels, offset (seconds into the mix it starts), envelope (PackedFloat32Array of
    /// time, volume pairs, linear between them; empty: full volume)]. Out at `out_rate` with
    /// `out_channels` (1 or 2), as long as the last track reaches.
    #[func]
    fn audio_mix(tracks: VarArray, out_rate: i32, out_channels: i32) -> PackedByteArray {
        struct Track { pcm: Vec<i16>, rate: f64, ch: usize, offset: f64, env: Vec<f32> }
        let out_rate = out_rate.max(1) as f64;
        let och = out_channels.clamp(1, 2) as usize;
        let mut list: Vec<Track> = Vec::new();
        let mut length = 0.0f64;
        for v in tracks.iter_shared() {
            let Ok(t) = v.try_to::<VarArray>() else { continue };
            if t.len() < 5 { continue; }
            let Ok(bytes) = t.at(0).try_to::<PackedByteArray>() else { continue };
            let rate = t.at(1).try_to::<i32>().unwrap_or(44100).max(1) as f64;
            let ch = t.at(2).try_to::<i32>().unwrap_or(1).clamp(1, 2) as usize;
            let offset = t.at(3).try_to::<f64>().unwrap_or(0.0).max(0.0);
            let env = t.at(4).try_to::<PackedFloat32Array>().map(|e| e.to_vec()).unwrap_or_default();
            let b = bytes.as_slice();
            let pcm: Vec<i16> = b.chunks_exact(2).map(|c| i16::from_le_bytes([c[0], c[1]])).collect();
            let frames = pcm.len() / ch;
            length = length.max(offset + frames as f64 / rate);
            list.push(Track { pcm, rate, ch, offset, env });
        }
        let total = (length * out_rate).ceil() as usize;
        let mut mix = vec![0.0f32; total * och];
        for t in &list {
            let frames = t.pcm.len() / t.ch;
            if frames == 0 { continue; }
            let start = (t.offset * out_rate).floor() as usize;
            let mut k = 0usize; // the envelope segment reached
            for i in start..total {
                let at = i as f64 / out_rate;
                let pos = (at - t.offset) * t.rate;
                if pos < 0.0 { continue; }
                let j = pos.floor() as usize;
                if j + 1 >= frames { break; }
                let f = (pos - j as f64) as f32;
                let vol = if t.env.len() >= 2 {
                    while k + 3 < t.env.len() && (t.env[k + 2] as f64) <= at { k += 2; }
                    let (t0, v0) = (t.env[k] as f64, t.env[k + 1]);
                    if k + 3 < t.env.len() && at > t0 {
                        let (t1, v1) = (t.env[k + 2] as f64, t.env[k + 3]);
                        let u = ((at - t0) / (t1 - t0).max(1e-9)).clamp(0.0, 1.0) as f32;
                        v0 + (v1 - v0) * u
                    } else { v0 }
                } else { 1.0 };
                for c in 0..och {
                    let sc = if t.ch == 2 { if och == 2 { c } else { 0 } } else { 0 };
                    let mut a = t.pcm[j * t.ch + sc] as f32 * (1.0 - f) + t.pcm[(j + 1) * t.ch + sc] as f32 * f;
                    if t.ch == 2 && och == 1 {
                        a = (a + t.pcm[j * 2 + 1] as f32 * (1.0 - f) + t.pcm[(j + 1) * 2 + 1] as f32 * f) * 0.5;
                    }
                    mix[i * och + c] += a * vol;
                }
            }
        }
        let mut out: Vec<u8> = Vec::with_capacity(mix.len() * 2);
        for v in mix {
            out.extend_from_slice(&(v.clamp(-32768.0, 32767.0) as i16).to_le_bytes());
        }
        PackedByteArray::from(out.as_slice())
    }

    /// An animated GIF looping forever: `frames` is an Array of RGBA8
    /// PackedByteArrays of `width` x `height`, each shown `delay_cs`
    /// hundredths of a second. Each frame gets its own 256-colour palette
    /// (NeuQuant, through the gif crate).
    #[func]
    fn gif(width: i32, height: i32, frames: VarArray, delay_cs: i32) -> PackedByteArray {
        Self::gif_with(width, height, frames, delay_cs, 0, false)
    }

    /// As `gif`, playing `plays` times (0: forever, CSP's loop count), and with `clear` the
    /// frames' transparent pixels left clear, each frame replacing the last rather than over it.
    #[func]
    fn gif_with(width: i32, height: i32, frames: VarArray, delay_cs: i32, plays: i32, clear: bool) -> PackedByteArray {
        let (w, h) = (width as u16, height as u16);
        let mut out: Vec<u8> = Vec::new();
        {
            let Ok(mut enc) = gif::Encoder::new(&mut out, w, h, &[]) else {
                return PackedByteArray::new();
            };
            let _ = enc.set_repeat(if plays <= 0 { gif::Repeat::Infinite } else { gif::Repeat::Finite((plays - 1).clamp(0, 65535) as u16) });
            for v in frames.iter_shared() {
                let Ok(bytes) = v.try_to::<PackedByteArray>() else { continue };
                let mut rgba = bytes.to_vec();
                if rgba.len() != w as usize * h as usize * 4 {
                    continue;
                }
                let mut frame = gif::Frame::from_rgba_speed(w, h, &mut rgba, 10);
                frame.delay = delay_cs.clamp(1, 65535) as u16;
                if clear {
                    frame.dispose = gif::DisposalMethod::Background;
                }
                if enc.write_frame(&frame).is_err() {
                    return PackedByteArray::new();
                }
            }
        }
        PackedByteArray::from(out.as_slice())
    }

    /// The sampled brush tips in a Photoshop brush file (.abr, versions 1,
    /// 2 and 6 to 10): an Array of {"width", "height", "alpha" (one byte a
    /// pixel, 255 paints), "spacing" (fraction of the size, or 0 when unknown)}.
    #[func]
    fn abr(data: PackedByteArray) -> VarArray {
        let mut out = VarArray::new();
        let b = data.as_slice();
        if b.len() < 4 {
            return out;
        }
        let version = be_u16(b, 0);
        let tips = match version {
            1 | 2 => abr_v12(b, version),
            6..=10 => abr_v6(b, be_u16(b, 2)),
            _ => Vec::new(),
        };
        for (w, h, alpha, spacing) in tips {
            let mut d = VarDictionary::new();
            d.set("width", &(w as i64).to_variant());
            d.set("height", &(h as i64).to_variant());
            d.set("alpha", &PackedByteArray::from(alpha.as_slice()).to_variant());
            d.set("spacing", &spacing.to_variant());
            out.push(&d.to_variant());
        }
        out
    }

    /// The sub tools in a Clip Studio Paint brush file (.sut) at `path` (a
    /// real file: SQLite opens it): {"brushes": Array of Dictionaries (see
    /// sut::SutBrush; "tip"/"texture" index into the lists below, -1 for
    /// none; "size_pressure" -1 when pressure leaves the size alone),
    /// "tips"/"textures": Arrays of {"width", "height", "pixels"} (tips:
    /// 255 paints; textures: light lets paint through), "notes", "error"}.
    #[func]
    fn sut(path: GString) -> VarDictionary {
        let mut out = VarDictionary::new();
        let file = match sut::read(&path.to_string()) {
            Ok(f) => f,
            Err(e) => {
                out.set("error", &e.to_variant());
                return out;
            }
        };
        let mut brushes = VarArray::new();
        for b in &file.brushes {
            let mut d = VarDictionary::new();
            d.set("name", &b.name.to_variant());
            d.set("size", &b.size.to_variant());
            d.set("hardness", &b.hardness.to_variant());
            d.set("interval", &b.interval.to_variant());
            d.set("flow", &b.flow.to_variant());
            d.set("opacity", &b.opacity.to_variant());
            d.set("size_pressure", &b.size_pressure.unwrap_or(-1.0).to_variant());
            d.set("opacity_pressure", &b.opacity_pressure.to_variant());
            d.set("spray", &b.spray.to_variant());
            d.set("particle", &b.particle.to_variant());
            d.set("spray_density", &b.spray_density.to_variant());
            d.set("angle_random", &b.angle_random.to_variant());
            d.set("tip", &b.tip.map_or(-1, |k| k as i64).to_variant());
            d.set("texture", &b.texture.map_or(-1, |k| k as i64).to_variant());
            d.set("texture_density", &b.texture_density.to_variant());
            d.set("texture_scale", &b.texture_scale.to_variant());
            d.set("texture_reverse", &b.texture_reverse.to_variant());
            d.set("watercolor", &b.watercolor.to_variant());
            d.set("direction", &b.direction.to_variant());
            d.set("along_line", &b.along_line.to_variant());
            let curve = |points: &[(f64, f64)]| points.iter().map(|(x, y)| format!("{x:.4},{y:.4};")).collect::<String>();
            d.set("size_curve", &curve(&b.size_curve).to_variant());
            d.set("opacity_curve", &curve(&b.opacity_curve).to_variant());
            d.set("tips", &b.tips.iter().map(|&k| k as i64).collect::<PackedInt64Array>().to_variant());
            d.set("dual_tip", &b.dual_tip.map_or(-1, |k| k as i64).to_variant());
            let mut plain = VarDictionary::new();
            for (column, value) in &b.plain {
                plain.set(*column, &value.to_variant());
            }
            d.set("plain", &plain.to_variant());
            brushes.push(&d.to_variant());
        }
        let images = |list: &[sut::Gray]| {
            let mut a = VarArray::new();
            for g in list {
                let mut d = VarDictionary::new();
                d.set("width", &(g.width as i64).to_variant());
                d.set("height", &(g.height as i64).to_variant());
                d.set("pixels", &PackedByteArray::from(g.pixels.as_slice()).to_variant());
                a.push(&d.to_variant());
            }
            a
        };
        let mut notes = PackedStringArray::new();
        for n in &file.notes {
            notes.push(n.as_str());
        }
        out.set("brushes", &brushes.to_variant());
        out.set("tips", &images(&file.tips).to_variant());
        out.set("textures", &images(&file.textures).to_variant());
        out.set("notes", &notes.to_variant());
        out.set("error", &"".to_variant());
        out
    }

    /// A Clip Studio Paint drawing (.clip) at `path` (`db_path`: a writable
    /// place for its database, removed after): {"width", "height", "layers"
    /// (bottom first: {"name", "opacity", "blend", "visible", "clipped",
    /// "rect" (Rect2i on the page), "rgba"}), "notes", "error"}. Folders come
    /// across as their own render when `flatten_folders` (pass-through ones
    /// opened), every layer on its own otherwise.
    #[func]
    fn clip(path: GString, db_path: GString, flatten_folders: bool) -> VarDictionary {
        let mut out = VarDictionary::new();
        let file = std::fs::read(path.to_string()).map_err(|e| e.to_string())
            .and_then(|data| clip::read(&data, &db_path.to_string(), flatten_folders));
        let f = match file {
            Ok(f) => f,
            Err(e) => {
                out.set("error", &e.to_variant());
                return out;
            }
        };
        let mut layers = VarArray::new();
        for l in &f.layers {
            let mut d = VarDictionary::new();
            d.set("name", &l.name.to_variant());
            d.set("opacity", &l.opacity.to_variant());
            d.set("blend", &l.blend.to_variant());
            d.set("visible", &l.visible.to_variant());
            d.set("clipped", &l.clipped.to_variant());
            d.set("rect", &Rect2i::new(Vector2i::new(l.x, l.y), Vector2i::new(l.width as i32, l.height as i32)).to_variant());
            d.set("rgba", &PackedByteArray::from(l.rgba.as_slice()).to_variant());
            let mut vectors = VarArray::new();  // a vector layer's lines: {"size", "points", "pressures"}
            for st in &l.vectors {
                let mut v = VarDictionary::new();
                v.set("size", &st.size.to_variant());
                let pts: Vec<Vector2> = st.points.iter().map(|p| Vector2::new(p.0, p.1)).collect();
                v.set("points", &PackedVector2Array::from(pts.as_slice()).to_variant());
                v.set("pressures", &PackedFloat32Array::from(st.pressures.as_slice()).to_variant());
                vectors.push(&v.to_variant());
            }
            d.set("vectors", &vectors.to_variant());
            if let Some(adj) = &l.adjust {  // a correction layer: {"kind", and the values by Layer.adjust's names}
                let mut a = VarDictionary::new();
                a.set("kind", &adj.kind.to_variant());
                for (k, v) in &adj.numbers {
                    a.set(k.as_str(), &v.to_variant());
                }
                for (k, v) in &adj.texts {
                    a.set(k.as_str(), &v.to_variant());
                }
                d.set("adjust", &a.to_variant());
            }
            layers.push(&d.to_variant());
        }
        let mut notes = PackedStringArray::new();
        for n in &f.notes {
            notes.push(n.as_str());
        }
        out.set("width", &(f.width as i64).to_variant());
        out.set("height", &(f.height as i64).to_variant());
        out.set("layers", &layers.to_variant());
        out.set("notes", &notes.to_variant());
        out.set("error", &"".to_variant());
        out
    }

    /// A Photoshop document's layers, read (see psd.rs), in the same shape as
    /// `clip`: {"width", "height", "layers" (bottom first: {"name", "opacity",
    /// "blend", "visible", "clipped", "rect", "rgba"}), "notes", "error"}.
    #[func]
    fn psd_read(data: PackedByteArray) -> VarDictionary {
        let mut out = VarDictionary::new();
        let f = match psd::read(data.as_slice()) {
            Ok(f) => f,
            Err(e) => {
                out.set("error", &e.to_variant());
                return out;
            }
        };
        let mut layers = VarArray::new();
        for l in &f.layers {
            let mut d = VarDictionary::new();
            d.set("name", &l.name.to_variant());
            d.set("opacity", &l.opacity.to_variant());
            d.set("blend", &l.blend.to_variant());
            d.set("visible", &l.visible.to_variant());
            d.set("clipped", &l.clipped.to_variant());
            d.set("rect", &Rect2i::new(Vector2i::new(l.left, l.top), Vector2i::new(l.width as i32, l.height as i32)).to_variant());
            d.set("rgba", &PackedByteArray::from(l.rgba.as_slice()).to_variant());
            d.set("is_folder", &l.is_folder.to_variant());
            d.set("folder", &(l.folder as i64).to_variant());
            layers.push(&d.to_variant());
        }
        let mut notes = PackedStringArray::new();
        for n in &f.notes {
            notes.push(n.as_str());
        }
        out.set("width", &(f.width as i64).to_variant());
        out.set("height", &(f.height as i64).to_variant());
        out.set("layers", &layers.to_variant());
        out.set("notes", &notes.to_variant());
        out.set("error", &"".to_variant());
        out
    }

    /// A Photoshop document with layers: `layers` is an Array of
    /// Dictionaries {"name", "rgba" (RGBA8, page-sized), "opacity" (0..1),
    /// "visible", "blend" (a Pawlette blend name), "clipped", and for a
    /// folder "divider" (1: the folder's own record, 3: its end marker, both
    /// without pixels)}, bottom first; `composite` is the flattened page.
    /// Channels are stored raw.
    /// A CMYK TIFF for print, from an RGBA page (laid on white first): 8 bits
    /// a channel, uncompressed, one strip, `dpi` written in. The black is
    /// taken out of the colours whole (grey component replacement), so a
    /// black line prints in black ink alone, not in four.
    #[func]
    fn tiff_cmyk(width: i32, height: i32, rgba: PackedByteArray, dpi: f32) -> PackedByteArray {
        PackedByteArray::from(tiff_cmyk_bytes(width as u32, height as u32, rgba.as_slice(), dpi).as_slice())
    }

    /// The nearest triangle a ray meets (Moller-Trumbore), `tris` three corners a triangle:
    /// (distance along `dir`, triangle index, weight of its second corner, of its third), or a
    /// negative distance when it meets none. For painting on 3D objects.
    #[func]
    fn ray_triangles(origin: Vector3, dir: Vector3, tris: PackedVector3Array) -> Vector4 {
        let t = tris.as_slice();
        let mut best = Vector4::new(-1.0, -1.0, 0.0, 0.0);
        let mut nearest = f32::INFINITY;
        for (k, c) in t.chunks_exact(3).enumerate() {
            let e1 = c[1] - c[0];
            let e2 = c[2] - c[0];
            let p = dir.cross(e2);
            let det = e1.dot(p);
            if det.abs() < 1e-9 {
                continue;
            }
            let inv = 1.0 / det;
            let s = origin - c[0];
            let u = s.dot(p) * inv;
            if !(0.0..=1.0).contains(&u) {
                continue;
            }
            let q = s.cross(e1);
            let v = dir.dot(q) * inv;
            if v < 0.0 || u + v > 1.0 {
                continue;
            }
            let d = e2.dot(q) * inv;
            if d > 1e-6 && d < nearest {
                nearest = d;
                best = Vector4::new(d, k as f32, u, v);
            }
        }
        best
    }

    /// A PNG or JPEG (told apart by its first bytes) carrying an sRGB ICC profile, as CSP's
    /// export with the colour profile embedded.
    #[func]
    fn with_srgb_profile(data: PackedByteArray) -> PackedByteArray {
        let d = data.as_slice();
        let profile = icc::srgb_profile();
        let out = if d.starts_with(&[0x89, b'P', b'N', b'G']) { icc::png_with_icc(d, &profile) } else { icc::jpg_with_icc(d, &profile) };
        PackedByteArray::from(out.as_slice())
    }

    /// A CMYK JPEG for print (the inks as tiff_cmyk works them out), at `quality` 1-100, `dpi`
    /// written in; empty if it could not be made.
    #[func]
    fn jpg_cmyk(width: i32, height: i32, rgba: PackedByteArray, quality: i32, dpi: i32) -> PackedByteArray {
        let (w, h) = (width.clamp(1, 65535) as usize, height.clamp(1, 65535) as usize);
        let px = rgba.as_slice();
        if px.len() < w * h * 4 {
            return PackedByteArray::new();
        }
        let mut inks = Vec::with_capacity(w * h * 4);
        for p in px.chunks_exact(4).take(w * h) {
            inks.extend_from_slice(&rgba_to_cmyk(p));
        }
        let mut out = Vec::new();
        let mut enc = jpeg_encoder::Encoder::new(&mut out, quality.clamp(1, 100) as u8);
        enc.set_density(jpeg_encoder::Density::Inch { x: dpi.clamp(1, 65535) as u16, y: dpi.clamp(1, 65535) as u16 });
        if enc.encode(&inks, w as u16, h as u16, jpeg_encoder::ColorType::Cmyk).is_err() {
            return PackedByteArray::new();
        }
        PackedByteArray::from(out.as_slice())
    }

    /// A flat CMYK Photoshop file (CSP's export with CMYK as the expression colour): the
    /// picture's inks as tiff_cmyk works them out, planar, stored inverted as PSD keeps CMYK.
    #[func]
    fn psd_cmyk(width: i32, height: i32, rgba: PackedByteArray) -> PackedByteArray {
        let (w, h) = (width.max(1) as usize, height.max(1) as usize);
        let px = rgba.as_slice();
        if px.len() < w * h * 4 {
            return PackedByteArray::new();
        }
        let mut out: Vec<u8> = Vec::with_capacity(w * h * 4 + 64);
        out.extend_from_slice(b"8BPS");
        out.extend_from_slice(&1u16.to_be_bytes());
        out.extend_from_slice(&[0u8; 6]);
        out.extend_from_slice(&4u16.to_be_bytes());
        out.extend_from_slice(&(h as u32).to_be_bytes());
        out.extend_from_slice(&(w as u32).to_be_bytes());
        out.extend_from_slice(&8u16.to_be_bytes());
        out.extend_from_slice(&4u16.to_be_bytes());  // CMYK
        out.extend_from_slice(&0u32.to_be_bytes());  // colour mode data
        out.extend_from_slice(&0u32.to_be_bytes());  // image resources
        out.extend_from_slice(&0u32.to_be_bytes());  // layers: none, the picture is the composite
        out.extend_from_slice(&0u16.to_be_bytes());  // raw
        let inks: Vec<[u8; 4]> = px.chunks_exact(4).take(w * h).map(rgba_to_cmyk).collect();
        for c in 0..4 {
            out.extend(inks.iter().map(|k| 255 - k[c]));
        }
        PackedByteArray::from(out.as_slice())
    }

    #[func]
    fn psd(width: i32, height: i32, layers: VarArray, composite: PackedByteArray) -> PackedByteArray {
        let mut list = Vec::new();
        for k in 0..layers.len() {
            let d: VarDictionary = layers.at(k).to();
            let rgba: PackedByteArray = d.get("rgba").map(|v| v.to()).unwrap_or_default();
            list.push(PsdLayer {
                name: d.at("name").to::<GString>().to_string(),
                rgba: rgba.to_vec(),
                opacity: d.at("opacity").to(),
                visible: d.at("visible").to(),
                blend: d.get("blend").map(|v| v.to::<GString>().to_string()).unwrap_or_default(),
                clipped: d.get("clipped").map(|v| v.to()).unwrap_or(false),
                divider: d.get("divider").map(|v| v.to::<i64>() as u32).unwrap_or(0),
            });
        }
        PackedByteArray::from(psd_bytes(width as u32, height as u32, &list, composite.as_slice()).as_slice())
    }

    /// RGBA as an uncompressed 32-bit BMP (BITMAPV4 header, so readers keep the alpha) or TGA.
    #[func]
    fn bitmap(rgba: PackedByteArray, width: i32, height: i32, tga: bool) -> PackedByteArray {
        let (w, h) = (width.max(1) as usize, height.max(1) as usize);
        let px = rgba.as_slice();
        if px.len() < w * h * 4 {
            return PackedByteArray::new();
        }
        let mut out: Vec<u8> = Vec::with_capacity(w * h * 4 + 160);
        let le32 = |v: u32, o: &mut Vec<u8>| o.extend_from_slice(&v.to_le_bytes());
        let le16 = |v: u16, o: &mut Vec<u8>| o.extend_from_slice(&v.to_le_bytes());
        if tga {
            out.extend_from_slice(&[0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0]);
            le16(w as u16, &mut out);
            le16(h as u16, &mut out);
            out.extend_from_slice(&[32, 0x28]);  // 32 bits, 8 of alpha, rows from the top
        } else {
            let header = 14 + 108;
            out.extend_from_slice(b"BM");
            le32((header + w * h * 4) as u32, &mut out);
            le32(0, &mut out);
            le32(header as u32, &mut out);
            le32(108, &mut out);
            le32(w as u32, &mut out);
            le32((-(h as i32)) as u32, &mut out);  // negative: rows from the top
            le16(1, &mut out);
            le16(32, &mut out);
            le32(3, &mut out);  // BI_BITFIELDS
            le32((w * h * 4) as u32, &mut out);
            le32(11811, &mut out);  // 300 dpi, in px a metre
            le32(11811, &mut out);
            le32(0, &mut out);
            le32(0, &mut out);
            for mask in [0x00FF0000u32, 0x0000FF00, 0x000000FF, 0xFF000000] {
                le32(mask, &mut out);
            }
            out.extend_from_slice(b"BGRs");
            out.extend_from_slice(&[0u8; 48]);  // colour space endpoints and gamma: unused for sRGB
        }
        for p in px[..w * h * 4].chunks_exact(4) {
            out.extend_from_slice(&[p[2], p[1], p[0], p[3]]);
        }
        PackedByteArray::from(out.as_slice())
    }

    /// A QR code for `text`: {"size": modules a side, "dark": one byte a module, row by row}.
    #[func]
    fn qr(text: GString) -> VarDictionary {
        let mut out = VarDictionary::new();
        if let Ok(code) = qrcode::QrCode::new(text.to_string().as_bytes()) {
            let dark: Vec<u8> = code.to_colors().iter().map(|c| (*c == qrcode::Color::Dark) as u8).collect();
            out.set("size", &(code.width() as i64).to_variant());
            out.set("dark", &PackedByteArray::from(dark.as_slice()).to_variant());
        }
        out
    }

    /// The pose in an RGB photo (pose_scan.rs; the models' bytes loaded once): {"score",
    /// "image": 33 (x, y, visibility), "world": 33 points in metres} or {"error"}.
    #[func]
    fn pose_scan(detector: PackedByteArray, landmarks: PackedByteArray, rgb: PackedByteArray, width: i32, height: i32) -> VarDictionary {
        static SCANNER: std::sync::Mutex<Option<(usize, pose_scan::Scanner)>> = std::sync::Mutex::new(None);
        let mut out = VarDictionary::new();
        let mut held = SCANNER.lock().unwrap();
        let key = detector.len() * 31 + landmarks.len();
        if held.as_ref().map(|h| h.0) != Some(key) {
            match pose_scan::Scanner::new(detector.as_slice(), landmarks.as_slice()) {
                Ok(s) => *held = Some((key, s)),
                Err(e) => {
                    out.set("error", &format!("{e:#}").to_variant());
                    return out;
                }
            }
        }
        let (w, h) = (width.max(1) as usize, height.max(1) as usize);
        if rgb.len() < w * h * 3 {
            out.set("error", &"short image".to_variant());
            return out;
        }
        match held.as_ref().unwrap().1.scan(rgb.as_slice(), w, h) {
            Ok(pose) => {
                let v3 = |p: &[f32; 3]| Vector3::new(p[0], p[1], p[2]);
                out.set("score", &pose.score.to_variant());
                out.set("image", &PackedVector3Array::from_iter(pose.image.iter().take(33).map(v3)).to_variant());
                out.set("world", &PackedVector3Array::from_iter(pose.world.iter().take(33).map(v3)).to_variant());
            }
            Err(e) => out.set("error", &format!("{e:#}").to_variant()),
        }
        out
    }

    /// A hand in an RGB photo (pose_scan.rs): {"score", "right" (as MediaPipe sees a mirrored
    /// picture), "image", "world": 21 points each}, {} for no hand, or {"error"}.
    /// A soft proof through an ICC printer profile (CMYK, RGB or grey): a `size`³ table of
    /// what each sRGB colour looks like printed, RGB8 in `size` blue slices side by side
    /// (x = red + blue × size, y = green). `intent` 0 perceptual, 1 relative colorimetric.
    /// Empty when the profile cannot be read.
    #[func]
    fn icc_proof_table(profile: PackedByteArray, size: i32, intent: i32) -> PackedByteArray {
        let table = icc::Profile::parse(profile.as_slice())
            .and_then(|p| icc::Proof::new(&p, intent.clamp(0, 2) as u8))
            .map(|proof| proof.table(size.clamp(2, 65) as usize))
            .unwrap_or_default();
        PackedByteArray::from(table.as_slice())
    }

    /// One sRGB colour through the profile: {"device": its device values 0..1, "proof": the
    /// sRGB it prints as}; empty when the profile cannot be read.
    #[func]
    fn icc_convert(profile: PackedByteArray, rgb: Color, intent: i32) -> VarDictionary {
        let mut out = VarDictionary::new();
        if let Some(proof) = icc::Profile::parse(profile.as_slice()).and_then(|p| icc::Proof::new(&p, intent.clamp(0, 2) as u8)) {
            let c = [rgb.r as f64, rgb.g as f64, rgb.b as f64];
            let dev: Vec<f32> = proof.device(c).iter().map(|&v| v as f32).collect();
            let p = proof.proof(c);
            out.set("device", &PackedFloat32Array::from(dev.as_slice()).to_variant());
            out.set("proof", &Color::from_rgb(p[0] as f32, p[1] as f32, p[2] as f32).to_variant());
        }
        out
    }

    #[func]
    fn hand_scan(detector: PackedByteArray, landmarks: PackedByteArray, rgb: PackedByteArray, width: i32, height: i32) -> VarDictionary {
        static SCANNER: std::sync::Mutex<Option<(usize, pose_scan::HandScanner)>> = std::sync::Mutex::new(None);
        let mut out = VarDictionary::new();
        let mut held = SCANNER.lock().unwrap();
        let key = detector.len() * 31 + landmarks.len();
        if held.as_ref().map(|h| h.0) != Some(key) {
            match pose_scan::HandScanner::new(detector.as_slice(), landmarks.as_slice()) {
                Ok(s) => *held = Some((key, s)),
                Err(e) => {
                    out.set("error", &format!("{e:#}").to_variant());
                    return out;
                }
            }
        }
        let (w, h) = (width.max(1) as usize, height.max(1) as usize);
        if rgb.len() < w * h * 3 {
            out.set("error", &"short image".to_variant());
            return out;
        }
        match held.as_ref().unwrap().1.scan(rgb.as_slice(), w, h) {
            Ok(Some(hand)) => {
                let v3 = |p: &[f32; 3]| Vector3::new(p[0], p[1], p[2]);
                out.set("score", &hand.score.to_variant());
                out.set("right", &hand.right.to_variant());
                out.set("image", &PackedVector3Array::from_iter(hand.image.iter().map(v3)).to_variant());
                out.set("world", &PackedVector3Array::from_iter(hand.world.iter().map(v3)).to_variant());
            }
            Ok(None) => {}
            Err(e) => out.set("error", &format!("{e:#}").to_variant()),
        }
        out
    }

    /// A .clip written to `path` from the list `psd` takes (folders as PSD's dividers); "" or the error.
    #[func]
    fn clip_write(path: GString, width: i32, height: i32, dpi: f32, title: GString, layers: VarArray,
                  preview_png: PackedByteArray, preview_w: i32, preview_h: i32, db_path: GString) -> GString {
        let mut items: Vec<VarDictionary> = Vec::new();
        for k in 0..layers.len() {
            items.push(layers.at(k).to());
        }
        let divider = |d: &VarDictionary| d.get("divider").map(|v| v.to::<i64>()).unwrap_or(0);
        // PSD names a folder at its end (divider 1); the start (divider 3) needs it.
        let mut ends = vec![usize::MAX; items.len()];
        let mut open: Vec<usize> = Vec::new();
        for (k, d) in items.iter().enumerate() {
            match divider(d) {
                3 => open.push(k),
                1 | 2 => {
                    if let Some(start) = open.pop() {
                        ends[start] = k;
                    }
                }
                _ => {}
            }
        }
        let text = |d: &VarDictionary, key: &str| d.get(key).map(|v| v.to::<GString>().to_string()).unwrap_or_default();
        let mut parts = Vec::new();
        for (k, d) in items.iter().enumerate() {
            match divider(d) {
                3 => {
                    let end = if ends[k] != usize::MAX { &items[ends[k]] } else { d };
                    parts.push(clip_write::ClipPart::FolderStart {
                        name: text(end, "name"),
                        opacity: end.get("opacity").map(|v| v.to()).unwrap_or(1.0),
                        blend: text(end, "blend"),
                        visible: end.get("visible").map(|v| v.to()).unwrap_or(true),
                    });
                }
                1 | 2 => parts.push(clip_write::ClipPart::FolderEnd),
                _ if d.contains_key("adjust") => {
                    let a: VarDictionary = d.get("adjust").map(|v| v.to()).unwrap_or_default();
                    let num = |k: &str, or: f32| a.get(k).map(|v| v.to::<f32>()).unwrap_or(or);
                    let curve = |k: &str| -> Vec<(f32, f32)> {
                        a.get(k).map(|v| v.to::<GString>().to_string()).unwrap_or_default().split(';').filter_map(|p| {
                            let mut xy = p.split(',');
                            Some((xy.next()?.trim().parse().ok()?, xy.next()?.trim().parse().ok()?))
                        }).collect()
                    };
                    let info = match a.get("kind").map(|v| v.to::<GString>().to_string()).unwrap_or_default().as_str() {
                        "levels" => clip_write::levels_info(num("lo", 0.0), num("hi", 1.0), num("gamma", 1.0)),
                        "curves" => clip_write::curves_info(&[curve("curve"), curve("curve_r"), curve("curve_g"), curve("curve_b")]),
                        "hsv" => clip_write::hsv_info(num("hue", 0.0), num("sat", 1.0), num("val", 1.0)),
                        _ => continue,  // no CSP file seen with the others: left out
                    };
                    parts.push(clip_write::ClipPart::Adjust {
                        name: text(d, "name"),
                        info,
                        opacity: d.get("opacity").map(|v| v.to()).unwrap_or(1.0),
                        blend: text(d, "blend"),
                        visible: d.get("visible").map(|v| v.to()).unwrap_or(true),
                        clipped: d.get("clipped").map(|v| v.to()).unwrap_or(false),
                    });
                }
                _ => {
                    let rgba: PackedByteArray = d.get("rgba").map(|v| v.to()).unwrap_or_default();
                    let mut vectors = Vec::new();
                    if let Some(lines) = d.get("strokes") {
                        let lines: VarArray = lines.to();
                        for k in 0..lines.len() {
                            let l: VarDictionary = lines.at(k).to();
                            let pts: PackedVector2Array = l.get("points").map(|v| v.to()).unwrap_or_default();
                            let prs: PackedFloat32Array = l.get("pressures").map(|v| v.to()).unwrap_or_default();
                            vectors.push(clip_write::VectorLine {
                                size: l.get("size").map(|v| v.to::<f64>()).unwrap_or(1.0),
                                points: pts.as_slice().iter().map(|p| (p.x as f64, p.y as f64)).collect(),
                                widths: prs.to_vec(),
                            });
                        }
                    }
                    parts.push(clip_write::ClipPart::Layer {
                        name: text(d, "name"),
                        rgba: rgba.to_vec(),
                        opacity: d.get("opacity").map(|v| v.to()).unwrap_or(1.0),
                        blend: text(d, "blend"),
                        visible: d.get("visible").map(|v| v.to()).unwrap_or(true),
                        clipped: d.get("clipped").map(|v| v.to()).unwrap_or(false),
                        vectors,
                    });
                }
            }
        }
        match clip_write::write(width as usize, height as usize, dpi as f64, &title.to_string(), &parts, preview_png.as_slice(),
                                preview_w as u32, preview_h as u32, &db_path.to_string())
                .and_then(|bytes| std::fs::write(path.to_string(), bytes).map_err(|e| e.to_string())) {
            Ok(()) => GString::new(),
            Err(e) => GString::from(e.as_str()),
        }
    }
}

/// One layer for psd_bytes: see Formats::psd.
struct PsdLayer {
    name: String,
    rgba: Vec<u8>,
    opacity: f32,
    visible: bool,
    blend: String,
    clipped: bool,
    divider: u32,
}

fn psd_blend_key(blend: &str, divider: u32) -> &'static [u8; 4] {
    if divider == 1 && (blend.is_empty() || blend == "pass_through") {
        return b"pass"; // a folder passing its layers' blending through; one blending as a group keeps its mode
    }
    match blend {
        "multiply" => b"mul ",
        "screen" => b"scrn",
        "overlay" => b"over",
        "add" => b"lddg",
        "darken" => b"dark",
        "lighten" => b"lite",
        "color_burn" => b"idiv",
        "color_dodge" => b"div ",
        "linear_burn" => b"lbrn",
        "soft_light" => b"sLit",
        "hard_light" => b"hLit",
        "difference" => b"diff",
        "hue" => b"hue ",
        "saturation" => b"sat ",
        "color" => b"colr",
        "luminosity" => b"lum ",
        "subtract" => b"fsub",
        "divide" => b"fdiv",
        "exclusion" => b"smud",
        "vivid_light" => b"vLit",
        "linear_light" => b"lLit",
        "pin_light" => b"pLit",
        "hard_mix" => b"hMix",
        "darker_color" => b"dkCl",
        "lighter_color" => b"lgCl",
        "glow_dodge" => b"div ",
        "add_glow" => b"lddg",
        _ => b"norm",
    }
}

/// Additional layer information: "8BIM", the key, the length, the data
/// (padded to even, as the spec asks).
fn psd_tagged(out: &mut Vec<u8>, key: &[u8; 4], data: &[u8]) {
    out.extend_from_slice(b"8BIM");
    out.extend_from_slice(key);
    let mut d = data.to_vec();
    if d.len() % 2 != 0 {
        d.push(0);
    }
    be32(out, d.len() as u32);
    out.extend_from_slice(&d);
}

/// One row as PackBits, what PSD calls RLE: runs of 3 or more as a pair, the rest copied.
fn pack_bits(row: &[u8], out: &mut Vec<u8>) {
    let mut i = 0;
    while i < row.len() {
        let mut run = 1;
        while run < 128 && i + run < row.len() && row[i + run] == row[i] {
            run += 1;
        }
        if run >= 3 {
            out.push((257 - run) as u8);
            out.push(row[i]);
            i += run;
            continue;
        }
        let from = i;
        while i < row.len() && i - from < 128 && !(i + 2 < row.len() && row[i] == row[i + 1] && row[i] == row[i + 2]) {
            i += 1;
        }
        out.push((i - from - 1) as u8);
        out.extend_from_slice(&row[from..i]);
    }
}

/// Channel `c` of an RGBA picture, RLE: each row's packed length, then the rows.
fn psd_rle_plane(rgba: &[u8], w: usize, c: usize) -> (Vec<u8>, Vec<u8>) {
    let (mut counts, mut rows) = (Vec::new(), Vec::new());
    let mut line = vec![0u8; w];
    for row in rgba.chunks_exact(w * 4) {
        for (x, px) in row.chunks_exact(4).enumerate() {
            line[x] = px[c];
        }
        let before = rows.len();
        pack_bits(&line, &mut rows);
        be16(&mut counts, (rows.len() - before) as u16);
    }
    (counts, rows)
}

/// See Formats::psd.
fn psd_bytes(w: u32, h: u32, layers: &[PsdLayer], composite: &[u8]) -> Vec<u8> {
    let plane = (w * h) as usize;
    let mut out: Vec<u8> = Vec::new();
    // File header.
    out.extend_from_slice(b"8BPS");
    be16(&mut out, 1);
    out.extend_from_slice(&[0; 6]);
    be16(&mut out, 4); // channels in the merged image: RGBA
    be32(&mut out, h);
    be32(&mut out, w);
    be16(&mut out, 8); // bits per channel
    be16(&mut out, 3); // RGB
    be32(&mut out, 0); // colour mode data
    be32(&mut out, 0); // image resources

    // Layer and mask information.
    let mut info: Vec<u8> = Vec::new();
    let mut records: Vec<u8> = Vec::new();
    let mut channel_data: Vec<u8> = Vec::new();
    for l in layers {
        let pixels = l.divider == 0 && l.rgba.len() == plane * 4;
        let (bh, bw) = if pixels { (h, w) } else { (0, 0) };
        be32(&mut records, 0); // top
        be32(&mut records, 0); // left
        be32(&mut records, bh); // bottom
        be32(&mut records, bw); // right
        be16(&mut records, 4);
        for (id, c) in [(-1i16, 3usize), (0, 0), (1, 1), (2, 2)] {
            let start = channel_data.len();
            be16(&mut channel_data, if pixels { 1 } else { 0 }); // RLE, or raw and empty
            if pixels {
                let (counts, rows) = psd_rle_plane(&l.rgba, w as usize, c);
                channel_data.extend_from_slice(&counts);
                channel_data.extend_from_slice(&rows);
            }
            be16(&mut records, id as u16);
            be32(&mut records, (channel_data.len() - start) as u32);
        }
        records.extend_from_slice(b"8BIM");
        records.extend_from_slice(psd_blend_key(&l.blend, l.divider));
        records.push((l.opacity.clamp(0.0, 1.0) * 255.0) as u8);
        records.push(if l.clipped && l.divider == 0 { 1 } else { 0 }); // clipping: to the layer below
        records.push(if l.visible { 0 } else { 2 }); // flags: bit 1 = hidden
        records.push(0);
        let mut name_bytes: Vec<u8> = l.name.clone().into_bytes();
        name_bytes.truncate(255);
        let mut pascal = vec![name_bytes.len() as u8];
        pascal.extend_from_slice(&name_bytes);
        while pascal.len() % 4 != 0 {
            pascal.push(0);
        }
        let mut tagged = Vec::new();
        // The name in Unicode, so accents and kana survive.
        let units: Vec<u16> = l.name.encode_utf16().collect();
        let mut luni = Vec::new();
        be32(&mut luni, units.len() as u32);
        for u in &units {
            be16(&mut luni, *u);
        }
        psd_tagged(&mut tagged, b"luni", &luni);
        if l.divider != 0 {
            let mut lsct = Vec::new();
            be32(&mut lsct, l.divider);
            psd_tagged(&mut tagged, b"lsct", &lsct);
        }
        let extra_len = 4 + 4 + pascal.len() + tagged.len();
        be32(&mut records, extra_len as u32);
        be32(&mut records, 0); // no layer mask (masks are baked into the pixels)
        be32(&mut records, 0); // no blending ranges
        records.extend_from_slice(&pascal);
        records.extend_from_slice(&tagged);
    }
    let mut layer_info: Vec<u8> = Vec::new();
    be16(&mut layer_info, (-(layers.len() as i16)) as u16); // negative: first alpha channel is merged transparency
    layer_info.extend_from_slice(&records);
    layer_info.extend_from_slice(&channel_data);
    if layer_info.len() % 2 != 0 {
        layer_info.push(0);
    }
    be32(&mut info, layer_info.len() as u32);
    info.extend_from_slice(&layer_info);
    be32(&mut info, 0); // global layer mask info
    be32(&mut out, info.len() as u32);
    out.extend_from_slice(&info);

    // The merged image, planar: every channel's row lengths first, then the rows.
    be16(&mut out, 1);
    let planes: Vec<_> = (0..4).map(|c| psd_rle_plane(composite, w as usize, c)).collect();
    for (counts, _) in &planes {
        out.extend_from_slice(counts);
    }
    for (_, rows) in &planes {
        out.extend_from_slice(rows);
    }
    out
}

fn be16(out: &mut Vec<u8>, v: u16) {
    out.extend_from_slice(&v.to_be_bytes());
}

fn be32(out: &mut Vec<u8>, v: u32) {
    out.extend_from_slice(&v.to_be_bytes());
}

/// Selections as masks (one byte a pixel, page-sized), what they do to the
/// pixels painted under them, and the perspective warp the pixel transform
/// uses. Kept here for speed: a page is millions of pixels.
#[derive(GodotClass)]
#[class(init, base = Object)]
struct Masks {}

#[godot_api]
impl Masks {
    /// The transforms' interpolation from now on: 0 nearest, 1 bilinear, 2 bicubic, 3 smart
    /// smoothing (bicubic, sharpened back after enlarging).
    #[func]
    fn set_interpolation(mode: i32) {
        INTERPOLATION.store(mode.clamp(0, 3) as u8, std::sync::atomic::Ordering::Relaxed);
    }

    /// A polygon (lasso, rectangle, ellipse as many points) filled into a
    /// width x height mask, even-odd, sampled at pixel centres.
    #[func]
    fn polygon(points: PackedVector2Array, width: i32, height: i32) -> PackedByteArray {
        let (w, h) = (width.max(0) as usize, height.max(0) as usize);
        let mut out = vec![0u8; w * h];
        let pts = points.as_slice();
        if pts.len() < 3 {
            return PackedByteArray::from(out.as_slice());
        }
        let (mut y0, mut y1) = (f32::MAX, f32::MIN);
        for p in pts {
            y0 = y0.min(p.y);
            y1 = y1.max(p.y);
        }
        let ys = (y0.floor().max(0.0)) as usize;
        let ye = (y1.ceil().min(h as f32)) as usize;
        let mut xs: Vec<f32> = Vec::new();
        for y in ys..ye {
            let cy = y as f32 + 0.5;
            xs.clear();
            for i in 0..pts.len() {
                let a = pts[i];
                let b = pts[(i + 1) % pts.len()];
                if (a.y <= cy && b.y > cy) || (b.y <= cy && a.y > cy) {
                    xs.push(a.x + (cy - a.y) / (b.y - a.y) * (b.x - a.x));
                }
            }
            xs.sort_by(|p, q| p.partial_cmp(q).unwrap());
            for pair in xs.chunks(2) {
                if pair.len() < 2 {
                    break;
                }
                let xa = (pair[0] - 0.5).ceil().max(0.0) as usize;
                let xb = ((pair[1] - 0.5).floor() + 1.0).min(w as f32).max(0.0) as usize;
                for x in xa..xb {
                    out[y * w + x] = 255;
                }
            }
        }
        PackedByteArray::from(out.as_slice())
    }

    /// Two masks combined: 0 the second alone, 1 added, 2 taken away, 3 where both are.
    #[func]
    fn combine(a: PackedByteArray, b: PackedByteArray, mode: i32) -> PackedByteArray {
        let (pa, pb) = (a.as_slice(), b.as_slice());
        if mode == 0 || pa.len() != pb.len() {
            return b;
        }
        let out: Vec<u8> = pa.iter().zip(pb).map(|(&x, &y)| match mode {
            1 => x.max(y),
            2 => ((x as u16 * (255 - y) as u16) / 255) as u8,
            _ => x.min(y),
        }).collect();
        PackedByteArray::from(out.as_slice())
    }

    #[func]
    fn invert(a: PackedByteArray) -> PackedByteArray {
        let out: Vec<u8> = a.as_slice().iter().map(|&x| 255 - x).collect();
        PackedByteArray::from(out.as_slice())
    }

    /// The smallest rect holding every selected pixel (empty when none).
    #[func]
    fn bounds(mask: PackedByteArray, width: i32, height: i32) -> Rect2i {
        let (w, h) = (width as usize, height as usize);
        let m = mask.as_slice();
        let (mut x0, mut y0, mut x1, mut y1) = (usize::MAX, usize::MAX, 0usize, 0usize);
        for y in 0..h {
            let row = &m[y * w..(y + 1) * w];
            if let Some(first) = row.iter().position(|&v| v > 0) {
                let last = row.iter().rposition(|&v| v > 0).unwrap();
                x0 = x0.min(first);
                x1 = x1.max(last);
                y0 = y0.min(y);
                y1 = y;
            }
        }
        if x0 == usize::MAX {
            return Rect2i::new(Vector2i::ZERO, Vector2i::ZERO);
        }
        Rect2i::new(Vector2i::new(x0 as i32, y0 as i32), Vector2i::new((x1 - x0 + 1) as i32, (y1 - y0 + 1) as i32))
    }

    /// A patch of `color` wherever `mask` (page-sized) is set, its value the
    /// coverage: {"rect", "rgba"}, or {} when the mask is empty.
    #[func]
    fn paint(mask: PackedByteArray, width: i32, height: i32, color: Color) -> VarDictionary {
        let mut out = VarDictionary::new();
        let r = Self::bounds(mask.clone(), width, height);
        if r.size.x <= 0 || r.size.y <= 0 {
            return out;
        }
        let (w, m) = (width as usize, mask.as_slice());
        let (rx, ry, rw, rh) = (r.position.x as usize, r.position.y as usize, r.size.x as usize, r.size.y as usize);
        let c = [(color.r * 255.0).round() as u8, (color.g * 255.0).round() as u8, (color.b * 255.0).round() as u8];
        let mut px = vec![0u8; rw * rh * 4];
        for y in 0..rh {
            for x in 0..rw {
                let v = m[(ry + y) * w + rx + x];
                if v > 0 {
                    let i = (y * rw + x) * 4;
                    px[i..i + 3].copy_from_slice(&c);
                    px[i + 3] = (v as f32 * color.a).round() as u8;
                }
            }
        }
        out.set("rect", &r.to_variant());
        out.set("rgba", &PackedByteArray::from(px.as_slice()).to_variant());
        out
    }

    /// CSP's "enclose and fill": inside the lasso `area` (a page-sized
    /// mask), the open regions (clear, or near-white paper, in `reference`,
    /// page-sized RGBA) that do not run out to the lasso's edge, so only what
    /// lines close off fills; then grown `grow` px in under the lines round
    /// them, so no paper shows at their soft edges. A page-sized mask. With
    /// `closed_only` off it is CSP's "paint unpainted area": every open pixel
    /// in the lasso, closed off or not.
    #[func]
    fn enclosed(reference: PackedByteArray, width: i32, height: i32, area: PackedByteArray, grow: i32, closed_only: bool) -> PackedByteArray {
        let (w, h) = (width as usize, height as usize);
        let (px, a) = (reference.as_slice(), area.as_slice());
        let mut out = vec![0u8; w * h];
        if px.len() < w * h * 4 || a.len() < w * h {
            return PackedByteArray::from(out.as_slice());
        }
        let open = |i: usize| px[i * 4 + 3] < 128 || px[i * 4].min(px[i * 4 + 1]).min(px[i * 4 + 2]) > 215;
        let inside = |x: i64, y: i64| x >= 0 && y >= 0 && (x as usize) < w && (y as usize) < h && a[y as usize * w + x as usize] > 127;
        // What leaks: open pixels reachable from the lasso's edge.
        let mut leaked = vec![false; w * h];
        let mut queue: Vec<usize> = Vec::new();
        for y in 0..h as i64 {
            for x in 0..w as i64 {
                let i = y as usize * w + x as usize;
                if !inside(x, y) || !open(i) {
                    continue;
                }
                if closed_only && (!inside(x - 1, y) || !inside(x + 1, y) || !inside(x, y - 1) || !inside(x, y + 1)) {
                    leaked[i] = true;
                    queue.push(i);
                }
            }
        }
        while let Some(i) = queue.pop() {
            let (x, y) = ((i % w) as i64, (i / w) as i64);
            for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] {
                if inside(nx, ny) {
                    let j = ny as usize * w + nx as usize;
                    if !leaked[j] && open(j) {
                        leaked[j] = true;
                        queue.push(j);
                    }
                }
            }
        }
        let mut frontier: Vec<usize> = Vec::new();
        for i in 0..w * h {
            if a[i] > 127 && open(i) && !leaked[i] {
                out[i] = 255;
                frontier.push(i);
            }
        }
        // Under the lines: a few px into what is not open, still in the lasso.
        for _ in 0..grow.max(0) {
            let mut next = Vec::new();
            for &i in &frontier {
                let (x, y) = ((i % w) as i64, (i / w) as i64);
                for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)] {
                    if inside(nx, ny) {
                        let j = ny as usize * w + nx as usize;
                        if out[j] == 0 && !leaked[j] {
                            out[j] = 255;
                            next.push(j);
                        }
                    }
                }
            }
            frontier = next;
        }
        PackedByteArray::from(out.as_slice())
    }

    /// A contour gradient (Krita's shapeburst): each pixel inside `mask` (over half) coloured by
    /// how far it is from the area's edge, `lut` (256 RGBA colours) from the edge to the deepest
    /// point. {"rect": the area's bounds, "rgba": that rect's pixels}; empty when nothing is inside.
    #[func]
    fn contour_fill(mask: PackedByteArray, width: i32, height: i32, lut: PackedByteArray) -> VarDictionary {
        let mut out = VarDictionary::new();
        let (w, h) = (width as usize, height as usize);
        let m = mask.as_slice();
        let lut = lut.as_slice();
        if m.len() < w * h || lut.len() < 1024 {
            return out;
        }
        // Chamfer 3-4 distances to the nearest pixel outside, in two passes.
        let big = u32::MAX / 2;
        let mut d: Vec<u32> = m.iter().take(w * h).map(|&v| if v > 127 { big } else { 0 }).collect();
        let (mut x0, mut y0, mut x1, mut y1) = (w, h, 0, 0);
        for y in 0..h {
            for x in 0..w {
                let i = y * w + x;
                if d[i] == 0 {
                    continue;
                }
                (x0, y0, x1, y1) = (x0.min(x), y0.min(y), x1.max(x), y1.max(y));
                let mut v = if x == 0 || y == 0 { 3 } else { d[i] };
                if x > 0 { v = v.min(d[i - 1] + 3); }
                if y > 0 {
                    v = v.min(d[i - w] + 3);
                    if x > 0 { v = v.min(d[i - w - 1] + 4); }
                    if x + 1 < w { v = v.min(d[i - w + 1] + 4); }
                }
                d[i] = v;
            }
        }
        if x1 < x0 {
            return out;
        }
        let mut deepest = 1;
        for y in (0..h).rev() {
            for x in (0..w).rev() {
                let i = y * w + x;
                if d[i] == 0 {
                    continue;
                }
                let mut v = if x + 1 == w || y + 1 == h { 3 } else { d[i] };
                if x + 1 < w { v = v.min(d[i + 1] + 3); }
                if y + 1 < h {
                    v = v.min(d[i + w] + 3);
                    if x + 1 < w { v = v.min(d[i + w + 1] + 4); }
                    if x > 0 { v = v.min(d[i + w - 1] + 4); }
                }
                d[i] = v;
                deepest = deepest.max(v);
            }
        }
        let (rw, rh) = (x1 - x0 + 1, y1 - y0 + 1);
        let mut rgba = vec![0u8; rw * rh * 4];
        for y in 0..rh {
            for x in 0..rw {
                let v = d[(y0 + y) * w + x0 + x];
                if v == 0 {
                    continue;
                }
                let k = ((v - 3) as u64 * 255 / (deepest.saturating_sub(3).max(1)) as u64).min(255) as usize;
                let o = (y * rw + x) * 4;
                rgba[o..o + 4].copy_from_slice(&lut[k * 4..k * 4 + 4]);
            }
        }
        out.set("rect", &Rect2i::new(Vector2i::new(x0 as i32, y0 as i32), Vector2i::new(rw as i32, rh as i32)).to_variant());
        out.set("rgba", &PackedByteArray::from(rgba.as_slice()).to_variant());
        out
    }

    /// A hard mask's edge softened by a pixel (CSP's anti-aliasing for selections): each pixel
    /// whose neighbours differ takes the mean of the 3x3 round it; the rest stay as they are.
    #[func]
    fn antialias(mask: PackedByteArray, width: i32, height: i32) -> PackedByteArray {
        let (w, h) = (width as usize, height as usize);
        let m = mask.as_slice();
        if m.len() < w * h || w < 3 || h < 3 {
            return mask;
        }
        let mut out = m.to_vec();
        for y in 1..h - 1 {
            for x in 1..w - 1 {
                let i = y * w + x;
                let v = m[i];
                if m[i - 1] == v && m[i + 1] == v && m[i - w] == v && m[i + w] == v {
                    continue;
                }
                let mut sum = 0u32;
                for row in [i - w, i, i + w] {
                    sum += m[row - 1] as u32 + m[row] as u32 + m[row + 1] as u32;
                }
                out[i] = ((sum + 4) / 9) as u8;
            }
        }
        PackedByteArray::from(out.as_slice())
    }

    /// A page-sized mask from a patch (a flood fill's result): its painted pixels.
    #[func]
    fn from_patch(width: i32, height: i32, rect: Rect2i, rgba: PackedByteArray) -> PackedByteArray {
        let (w, h) = (width as usize, height as usize);
        let mut out = vec![0u8; w * h];
        let px = rgba.as_slice();
        let (rx, ry, rw, rh) = (rect.position.x, rect.position.y, rect.size.x as usize, rect.size.y as usize);
        for y in 0..rh {
            for x in 0..rw {
                let (gx, gy) = (rx + x as i32, ry + y as i32);
                if gx < 0 || gy < 0 || gx as usize >= w || gy as usize >= h {
                    continue;
                }
                if px[(y * rw + x) * 4 + 3] > 0 {
                    out[gy as usize * w + gx as usize] = 255;
                }
            }
        }
        PackedByteArray::from(out.as_slice())
    }

    /// Colour from hints, no model (as LazyBrush): every pixel takes the colour of the hint it is
    /// nearest, distance measured through the drawing with ink costly to cross (`lines` RGBA:
    /// the line art over clear; `hints` RGBA: dabs of colour, any alpha over half). Ink is
    /// widened by `gap` px first, so gaps in the lines up to twice that hold too. RGBA out.
    #[func]
    fn hint_fill(lines: PackedByteArray, hints: PackedByteArray, width: i32, height: i32, gap: i32) -> PackedByteArray {
        let (w, h) = (width.max(1) as usize, height.max(1) as usize);
        let (l, hi) = (lines.as_slice(), hints.as_slice());
        let n = w * h;
        if l.len() < n * 4 || hi.len() < n * 4 {
            return PackedByteArray::new();
        }
        // Each pixel's cost to step onto: 1 on paper, up to 1 + 255 on full dark ink.
        let cost: Vec<u16> = (0..n).map(|i| {
            let a = l[i * 4 + 3] as u32;
            let luma = (l[i * 4] as u32 * 54 + l[i * 4 + 1] as u32 * 183 + l[i * 4 + 2] as u32 * 19) >> 8;
            let ink = a * (255 - luma) / 255;
            1 + ((ink * ink) / 255) as u16
        }).collect();
        // Gap closing: every pixel within `gap` of solid ink costs as ink does (a two-pass
        // chamfer distance from the ink, in steps of 3 straight and 4 diagonal).
        let mut cost = cost;
        if gap > 0 {
            let far = u32::MAX / 2;
            let mut dist: Vec<u32> = cost.iter().map(|&c| if c > 64 { 0 } else { far }).collect();
            for y in 0..h {
                for x in 0..w {
                    let i = y * w + x;
                    let mut d = dist[i];
                    if x > 0 { d = d.min(dist[i - 1] + 3); }
                    if y > 0 {
                        d = d.min(dist[i - w] + 3);
                        if x > 0 { d = d.min(dist[i - w - 1] + 4); }
                        if x + 1 < w { d = d.min(dist[i - w + 1] + 4); }
                    }
                    dist[i] = d;
                }
            }
            for y in (0..h).rev() {
                for x in (0..w).rev() {
                    let i = y * w + x;
                    let mut d = dist[i];
                    if x + 1 < w { d = d.min(dist[i + 1] + 3); }
                    if y + 1 < h {
                        d = d.min(dist[i + w] + 3);
                        if x + 1 < w { d = d.min(dist[i + w + 1] + 4); }
                        if x > 0 { d = d.min(dist[i + w - 1] + 4); }
                    }
                    dist[i] = d;
                }
            }
            let reach = gap as u32 * 3;
            for i in 0..n {
                if dist[i] <= reach {
                    cost[i] = cost[i].max(200);
                }
            }
        }
        let mut best = vec![u32::MAX; n];
        let mut from = vec![u32::MAX; n];  // the seed pixel each one takes its colour from
        let mut buckets: Vec<Vec<u32>> = vec![Vec::new(); 257];  // Dial's queue, by cost modulo its span
        for i in 0..n {
            if hi[i * 4 + 3] > 127 {
                best[i] = 0;
                from[i] = i as u32;
                buckets[0].push(i as u32);
            }
        }
        let mut at = 0u32;
        let mut left: usize = buckets[0].len();
        while left > 0 {
            let slot = (at % 257) as usize;
            while let Some(i) = buckets[slot].pop() {
                left -= 1;
                let i = i as usize;
                if best[i] != at {
                    continue;  // a stale entry: reached cheaper since
                }
                let (x, y) = (i % w, i / w);
                let mut step = |j: usize| {
                    let d = at + cost[j] as u32;
                    if d < best[j] {
                        best[j] = d;
                        from[j] = from[i];
                        buckets[(d % 257) as usize].push(j as u32);
                        left += 1;
                    }
                };
                if x > 0 { step(i - 1); }
                if x + 1 < w { step(i + 1); }
                if y > 0 { step(i - w); }
                if y + 1 < h { step(i + w); }
            }
            at += 1;
        }
        let mut out = vec![0u8; n * 4];
        for i in 0..n {
            let s = from[i];
            if s != u32::MAX {
                let s = s as usize * 4;
                out[i * 4..i * 4 + 3].copy_from_slice(&hi[s..s + 3]);
                out[i * 4 + 3] = 255;
            }
        }
        PackedByteArray::from(out.as_slice())
    }

    /// Three patches of a size: each pixel from `changed` where it differs from `base`, else
    /// from `own`. A tool run over every layer shown writes back only what it changed.
    #[func]
    fn keep_changed(base: PackedByteArray, changed: PackedByteArray, own: PackedByteArray) -> PackedByteArray {
        let (b, c, o) = (base.as_slice(), changed.as_slice(), own.as_slice());
        let n = b.len().min(c.len()).min(o.len()) / 4;
        let mut out = vec![0u8; n * 4];
        for i in 0..n {
            let moved = (0..4).any(|k| (b[i * 4 + k] as i32 - c[i * 4 + k] as i32).abs() > 1);
            out[i * 4..i * 4 + 4].copy_from_slice(if moved { &c[i * 4..i * 4 + 4] } else { &o[i * 4..i * 4 + 4] });
        }
        PackedByteArray::from(out.as_slice())
    }

    /// What a stroke may change under a selection (and, with the layer's
    /// transparent pixels locked, only where there was paint): the rect of
    /// the page between `before` and `after` (both page-sized RGBA), each
    /// pixel taken from `after` as far as the mask allows.
    #[func]
    fn lerp_patch(before: PackedByteArray, after: PackedByteArray, mask: PackedByteArray, alpha_lock: bool,
                  width: i32, rect: Rect2i) -> PackedByteArray {
        let w = width as usize;
        let (b, a, m) = (before.as_slice(), after.as_slice(), mask.as_slice());
        let (rx, ry, rw, rh) = (rect.position.x as usize, rect.position.y as usize, rect.size.x as usize, rect.size.y as usize);
        let mut out = vec![0u8; rw * rh * 4];
        for y in 0..rh {
            for x in 0..rw {
                let g = (ry + y) * w + rx + x;
                let mut t = if m.is_empty() { 1.0 } else { m[g] as f32 / 255.0 };
                if alpha_lock {
                    t *= b[g * 4 + 3] as f32 / 255.0;
                    if a[g * 4 + 3] < b[g * 4 + 3] {
                        t = 0.0; // paint taken away (an eraser's): locked, so kept; its colour was the cleared black
                    }
                }
                for c in 0..4 {
                    let v = b[g * 4 + c] as f32 + (a[g * 4 + c] as f32 - b[g * 4 + c] as f32) * t;
                    out[(y * rw + x) * 4 + c] = v.round().clamp(0.0, 255.0) as u8;
                }
                if alpha_lock {
                    out[(y * rw + x) * 4 + 3] = b[g * 4 + 3];  // locked: the paint's coverage stays
                }
            }
        }
        PackedByteArray::from(out.as_slice())
    }

    /// A patch (at `rect` on a page `width` wide) with its alpha scaled by the
    /// mask there, or by what the mask leaves out (`outside`).
    #[func]
    fn masked(rgba: PackedByteArray, rect: Rect2i, mask: PackedByteArray, width: i32, outside: bool) -> PackedByteArray {
        let w = width as usize;
        let mut px = rgba.to_vec();
        let m = mask.as_slice();
        if m.is_empty() {
            return rgba;
        }
        let (rx, ry, rw, rh) = (rect.position.x, rect.position.y, rect.size.x as usize, rect.size.y as usize);
        for y in 0..rh {
            for x in 0..rw {
                let (gx, gy) = (rx + x as i32, ry + y as i32);
                let mut t = if gx < 0 || gy < 0 || gx as usize >= w || (gy as usize * w + gx as usize) >= m.len() {
                    0.0
                } else {
                    m[gy as usize * w + gx as usize] as f32 / 255.0
                };
                if outside {
                    t = 1.0 - t;
                }
                let i = (y * rw + x) * 4 + 3;
                px[i] = (px[i] as f32 * t).round() as u8;
            }
        }
        PackedByteArray::from(px.as_slice())
    }

    /// An image (sw x sh) laid onto a quadrilateral (its corners, clockwise
    /// from top left, on the page): the perspective transform's result, as a
    /// patch {"rect", "rgba"}, sampled bilinearly (premultiplied).
    #[func]
    fn warp_quad(src: PackedByteArray, sw: i32, sh: i32, quad: PackedVector2Array) -> VarDictionary {
        let mut out = VarDictionary::new();
        let q = quad.as_slice();
        if q.len() != 4 || sw <= 0 || sh <= 0 {
            return out;
        }
        let (mut x0, mut y0, mut x1, mut y1) = (f32::MAX, f32::MAX, f32::MIN, f32::MIN);
        for p in q {
            x0 = x0.min(p.x);
            y0 = y0.min(p.y);
            x1 = x1.max(p.x);
            y1 = y1.max(p.y);
        }
        let (bx, by) = (x0.floor() as i32, y0.floor() as i32);
        let (bw, bh) = (((x1.ceil() as i32) - bx).clamp(1, 16384) as usize, ((y1.ceil() as i32) - by).clamp(1, 16384) as usize);
        let hm = square_to_quad(q);
        let Some(inv) = invert3(&hm) else { return out };
        let s = src.as_slice();
        let (sw, sh) = (sw as usize, sh as usize);
        let mut px = vec![0u8; bw * bh * 4];
        for y in 0..bh {
            for x in 0..bw {
                let (dx, dy) = (bx as f32 + x as f32 + 0.5, by as f32 + y as f32 + 0.5);
                let zw = inv[6] * dx + inv[7] * dy + inv[8];
                if zw.abs() < 1e-9 {
                    continue;
                }
                let u = (inv[0] * dx + inv[1] * dy + inv[2]) / zw;
                let v = (inv[3] * dx + inv[4] * dy + inv[5]) / zw;
                if !(0.0..=1.0).contains(&u) || !(0.0..=1.0).contains(&v) {
                    continue;
                }
                let c = bilinear(s, sw, sh, u * sw as f32 - 0.5, v * sh as f32 - 0.5);
                let o = (y * bw + x) * 4;
                px[o..o + 4].copy_from_slice(&c);
            }
        }
        if INTERPOLATION.load(std::sync::atomic::Ordering::Relaxed) == 3 {
            // smart smoothing: enlarged, the soft edges bicubic leaves taken back over the
            // scale's own width, so lines stay crisp rather than going blurry
            let grow = ((bw as f32 / sw as f32).max(bh as f32 / sh as f32)).max(1.0);
            if grow > 1.2 {
                px = sharpen_px(&px, bw as i32, bh as i32, (grow * 0.6).min(6.0), 0.8);
            }
        }
        out.set("rect", &Rect2i::new(Vector2i::new(bx, by), Vector2i::new(bw as i32, bh as i32)).to_variant());
        out.set("rgba", &PackedByteArray::from(px.as_slice()).to_variant());
        out
    }

    /// CSP's mesh transformation: `src` (sw x sh RGBA) cut into cols x rows
    /// cells, each laid onto its cell of `mesh` ((cols + 1) x (rows + 1)
    /// points, row by row) by the bilinear map between their corners, as the
    /// preview draws it. {"rect", "rgba"}, or {} when the mesh is not whole.
    #[func]
    fn warp_mesh(src: PackedByteArray, sw: i32, sh: i32, mesh: PackedVector2Array, cols: i32, rows: i32) -> VarDictionary {
        let mut out = VarDictionary::new();
        let m = mesh.as_slice();
        let (cols, rows) = (cols.max(1) as usize, rows.max(1) as usize);
        if m.len() != (cols + 1) * (rows + 1) || sw <= 0 || sh <= 0 {
            return out;
        }
        let (mut x0, mut y0, mut x1, mut y1) = (f32::MAX, f32::MAX, f32::MIN, f32::MIN);
        for p in m {
            x0 = x0.min(p.x);
            y0 = y0.min(p.y);
            x1 = x1.max(p.x);
            y1 = y1.max(p.y);
        }
        let (bx, by) = (x0.floor() as i32, y0.floor() as i32);
        let (bw, bh) = (((x1.ceil() as i32) - bx + 1).clamp(1, 16384) as usize, ((y1.ceil() as i32) - by + 1).clamp(1, 16384) as usize);
        let s = src.as_slice();
        let (swu, shu) = (sw as usize, sh as usize);
        let mut px = vec![0u8; bw * bh * 4];
        let mut done = vec![false; bw * bh];
        let at = |c: usize, r: usize| m[r * (cols + 1) + c];
        let cross = |a: Vector2, b: Vector2| a.x * b.y - a.y * b.x;
        for r in 0..rows {
            for c in 0..cols {
                let (a, b, cc, d) = (at(c, r), at(c + 1, r), at(c + 1, r + 1), at(c, r + 1));
                let (cx0, cy0) = (a.x.min(b.x).min(cc.x).min(d.x).floor() as i32, a.y.min(b.y).min(cc.y).min(d.y).floor() as i32);
                let (cx1, cy1) = (a.x.max(b.x).max(cc.x).max(d.x).ceil() as i32, a.y.max(b.y).max(cc.y).max(d.y).ceil() as i32);
                let (e, f, g) = (b - a, d - a, a - b + cc - d);
                for y in cy0..=cy1 {
                    for x in cx0..=cx1 {
                        let (ox, oy) = ((x - bx) as usize, (y - by) as usize);
                        if ox >= bw || oy >= bh || done[oy * bw + ox] {
                            continue;
                        }
                        let p = Vector2::new(x as f32 + 0.5, y as f32 + 0.5);
                        let h = p - a;
                        // The inverse of the bilinear map (after Inigo Quilez).
                        let (k2, k1, k0) = (cross(g, f), cross(e, f) + cross(h, g), cross(h, e));
                        let v = if k2.abs() < 1e-6 {
                            if k1.abs() < 1e-9 { continue; }
                            -k0 / k1
                        } else {
                            let w = k1 * k1 - 4.0 * k0 * k2;
                            if w < 0.0 { continue; }
                            let w = w.sqrt();
                            let v1 = (-k1 - w) / (2.0 * k2);
                            let v2 = (-k1 + w) / (2.0 * k2);
                            if (-0.001..=1.001).contains(&v1) { v1 } else { v2 }
                        };
                        if !(-0.001..=1.001).contains(&v) {
                            continue;
                        }
                        let (denx, deny) = (e.x + g.x * v, e.y + g.y * v);
                        let u = if denx.abs() > deny.abs() { (h.x - f.x * v) / denx } else { (h.y - f.y * v) / deny };
                        if !(-0.001..=1.001).contains(&u) {
                            continue;
                        }
                        let su = (c as f32 + u.clamp(0.0, 1.0)) / cols as f32 * swu as f32 - 0.5;
                        let sv = (r as f32 + v.clamp(0.0, 1.0)) / rows as f32 * shu as f32 - 0.5;
                        let col = bilinear(s, swu, shu, su, sv);
                        let o = (oy * bw + ox) * 4;
                        px[o..o + 4].copy_from_slice(&col);
                        done[oy * bw + ox] = true;
                    }
                }
            }
        }
        out.set("rect", &Rect2i::new(Vector2i::new(bx, by), Vector2i::new(bw as i32, bh as i32)).to_variant());
        out.set("rgba", &PackedByteArray::from(px.as_slice()).to_variant());
        out
    }
}

/// The homography taking the unit square onto quad q (Heckbert's).
fn square_to_quad(q: &[Vector2]) -> [f32; 9] {
    let (x0, y0, x1, y1, x2, y2, x3, y3) = (q[0].x, q[0].y, q[1].x, q[1].y, q[2].x, q[2].y, q[3].x, q[3].y);
    let (dx1, dx2, dx3) = (x1 - x2, x3 - x2, x0 - x1 + x2 - x3);
    let (dy1, dy2, dy3) = (y1 - y2, y3 - y2, y0 - y1 + y2 - y3);
    if dx3.abs() < 1e-6 && dy3.abs() < 1e-6 {
        return [x1 - x0, x3 - x0, x0, y1 - y0, y3 - y0, y0, 0.0, 0.0, 1.0];
    }
    let den = dx1 * dy2 - dx2 * dy1;
    let g = (dx3 * dy2 - dx2 * dy3) / den;
    let h = (dx1 * dy3 - dx3 * dy1) / den;
    [x1 - x0 + g * x1, x3 - x0 + h * x3, x0, y1 - y0 + g * y1, y3 - y0 + h * y3, y0, g, h, 1.0]
}

fn invert3(m: &[f32; 9]) -> Option<[f32; 9]> {
    let det = m[0] * (m[4] * m[8] - m[5] * m[7]) - m[1] * (m[3] * m[8] - m[5] * m[6]) + m[2] * (m[3] * m[7] - m[4] * m[6]);
    if det.abs() < 1e-12 {
        return None;
    }
    let d = 1.0 / det;
    Some([
        (m[4] * m[8] - m[5] * m[7]) * d, (m[2] * m[7] - m[1] * m[8]) * d, (m[1] * m[5] - m[2] * m[4]) * d,
        (m[5] * m[6] - m[3] * m[8]) * d, (m[0] * m[8] - m[2] * m[6]) * d, (m[2] * m[3] - m[0] * m[5]) * d,
        (m[3] * m[7] - m[4] * m[6]) * d, (m[1] * m[6] - m[0] * m[7]) * d, (m[0] * m[4] - m[1] * m[3]) * d,
    ])
}

/// How the transforms resample (CSP's interpolation): 0 nearest pixel (pixel art stays crisp),
/// 1 bilinear, 2 bicubic (sharper when enlarged), 3 smart smoothing (see warp_quad).
static INTERPOLATION: std::sync::atomic::AtomicU8 = std::sync::atomic::AtomicU8::new(1);

/// A pixel at (fx, fy) for the transforms, by the interpolation set.
fn bilinear(s: &[u8], w: usize, h: usize, fx: f32, fy: f32) -> [u8; 4] {
    match INTERPOLATION.load(std::sync::atomic::Ordering::Relaxed) {
        0 => {
            let (xi, yi) = ((fx + 0.5).floor().clamp(0.0, (w - 1) as f32) as usize, (fy + 0.5).floor().clamp(0.0, (h - 1) as f32) as usize);
            let i = (yi * w + xi) * 4;
            [s[i], s[i + 1], s[i + 2], s[i + 3]]
        }
        2 | 3 => bicubic(s, w, h, fx, fy),
        _ => linear2(s, w, h, fx, fy),
    }
}

/// Catmull-Rom over the 4 x 4 pixels round (fx, fy), premultiplied, clamped against ringing.
fn bicubic(s: &[u8], w: usize, h: usize, fx: f32, fy: f32) -> [u8; 4] {
    let (x0, y0) = (fx.floor(), fy.floor());
    let (tx, ty) = (fx - x0, fy - y0);
    let k = |t: f32| -> [f32; 4] {
        let (t2, t3) = (t * t, t * t * t);
        [-0.5 * t3 + t2 - 0.5 * t, 1.5 * t3 - 2.5 * t2 + 1.0, -1.5 * t3 + 2.0 * t2 + 0.5 * t, 0.5 * t3 - 0.5 * t2]
    };
    let (kx, ky) = (k(tx), k(ty));
    let mut acc = [0f32; 4];
    for j in 0..4 {
        for i in 0..4 {
            let (xi, yi) = ((x0 + i as f32 - 1.0).clamp(0.0, (w - 1) as f32) as usize, (y0 + j as f32 - 1.0).clamp(0.0, (h - 1) as f32) as usize);
            let o = (yi * w + xi) * 4;
            let a = s[o + 3] as f32 / 255.0;
            let wt = kx[i] * ky[j];
            acc[0] += s[o] as f32 * a * wt;
            acc[1] += s[o + 1] as f32 * a * wt;
            acc[2] += s[o + 2] as f32 * a * wt;
            acc[3] += a * wt;
        }
    }
    let a = acc[3].clamp(0.0, 1.0);
    if a <= 0.0001 {
        return [0, 0, 0, 0];
    }
    [(acc[0] / a).clamp(0.0, 255.0) as u8, (acc[1] / a).clamp(0.0, 255.0) as u8, (acc[2] / a).clamp(0.0, 255.0) as u8, (a * 255.0).round() as u8]
}

/// A pixel between four, in straight RGBA, blended premultiplied so edges do not darken.
fn linear2(s: &[u8], w: usize, h: usize, fx: f32, fy: f32) -> [u8; 4] {
    let (x0, y0) = (fx.floor(), fy.floor());
    let (tx, ty) = (fx - x0, fy - y0);
    let mut acc = [0f32; 4];
    for (ox, oy, wt) in [(0.0, 0.0, (1.0 - tx) * (1.0 - ty)), (1.0, 0.0, tx * (1.0 - ty)), (0.0, 1.0, (1.0 - tx) * ty), (1.0, 1.0, tx * ty)] {
        let (xi, yi) = ((x0 + ox).clamp(0.0, (w - 1) as f32) as usize, (y0 + oy).clamp(0.0, (h - 1) as f32) as usize);
        let i = (yi * w + xi) * 4;
        let a = s[i + 3] as f32 / 255.0;
        acc[0] += s[i] as f32 * a * wt;
        acc[1] += s[i + 1] as f32 * a * wt;
        acc[2] += s[i + 2] as f32 * a * wt;
        acc[3] += a * wt;
    }
    if acc[3] <= 0.0 {
        return [0, 0, 0, 0];
    }
    [(acc[0] / acc[3]).round() as u8, (acc[1] / acc[3]).round() as u8, (acc[2] / acc[3]).round() as u8, (acc[3] * 255.0).round() as u8]
}

/// More of CSP's pixel operations: a selection grown, shrunk or softened,
/// selecting a colour everywhere, and the filters mosaic, posterize, motion
/// blur and brightness-to-opacity.
#[derive(GodotClass)]
#[class(init, base = Object)]
struct Ops {}

#[godot_api]
impl Ops {
    /// CSP's color match: the layer's colours moved towards a reference picture's, in Lab, each
    /// channel's mean and spread made the reference's (Reinhard's colour transfer), by `strength`
    /// 0..1; only pixels with paint change, and alpha stays. A reference with no opaque pixel: unchanged.
    #[func]
    fn color_match(rgba: PackedByteArray, reference: PackedByteArray, strength: f32) -> PackedByteArray {
        let px = rgba.as_slice();
        let rf = reference.as_slice();
        let lab_of = |p: &[u8]| icc::xyz_to_lab(icc::srgb_to_xyz([p[0] as f64 / 255.0, p[1] as f64 / 255.0, p[2] as f64 / 255.0]));
        let stats = |data: &[u8]| -> Option<([f64; 3], [f64; 3])> {
            let mut n = 0.0;
            let mut sum = [0.0f64; 3];
            let mut sq = [0.0f64; 3];
            let mut seen: HashMap<u32, [f64; 3]> = HashMap::new();
            for p in data.chunks_exact(4).step_by(if data.len() > 4_000_000 { 4 } else { 1 }) {
                if p[3] < 128 {
                    continue;
                }
                let key = (p[0] as u32) << 16 | (p[1] as u32) << 8 | p[2] as u32;
                let l = *seen.entry(key).or_insert_with(|| lab_of(p));
                for k in 0..3 {
                    sum[k] += l[k];
                    sq[k] += l[k] * l[k];
                }
                n += 1.0;
            }
            if n < 1.0 {
                return None;
            }
            let mean = [sum[0] / n, sum[1] / n, sum[2] / n];
            let sd = [(sq[0] / n - mean[0] * mean[0]).max(0.0).sqrt().max(0.5), (sq[1] / n - mean[1] * mean[1]).max(0.0).sqrt().max(0.5),
                (sq[2] / n - mean[2] * mean[2]).max(0.0).sqrt().max(0.5)];
            Some((mean, sd))
        };
        let (Some((ms, ss)), Some((mr, sr))) = (stats(px), stats(rf)) else {
            return rgba;
        };
        let t = strength.clamp(0.0, 1.0) as f64;
        let mut out = px.to_vec();
        let mut done: HashMap<u32, [u8; 3]> = HashMap::new();  // a drawing repeats its colours: each worked out once
        for p in out.chunks_exact_mut(4) {
            if p[3] == 0 {
                continue;
            }
            let key = (p[0] as u32) << 16 | (p[1] as u32) << 8 | p[2] as u32;
            let c = *done.entry(key).or_insert_with(|| {
                let l = lab_of(p);
                let mut m = [0.0f64; 3];
                for k in 0..3 {
                    let moved = (l[k] - ms[k]) * (sr[k] / ss[k]) + mr[k];
                    m[k] = l[k] + (moved - l[k]) * t;
                }
                m[0] = m[0].clamp(0.0, 100.0);
                let c = icc::xyz_to_srgb(icc::lab_to_xyz(m));
                [(c[0] * 255.0).round().clamp(0.0, 255.0) as u8, (c[1] * 255.0).round().clamp(0.0, 255.0) as u8, (c[2] * 255.0).round().clamp(0.0, 255.0) as u8]
            });
            p[0] = c[0];
            p[1] = c[1];
            p[2] = c[2];
        }
        PackedByteArray::from(out.as_slice())
    }

    /// The mask grown (r > 0) or shrunk (r < 0) by r pixels (a square brush, separable).
    #[func]
    fn grow_mask(mask: PackedByteArray, width: i32, height: i32, r: i32) -> PackedByteArray {
        let (w, h) = (width as usize, height as usize);
        let m = mask.as_slice();
        if r == 0 || m.len() < w * h {
            return mask;
        }
        let grow = r > 0;
        let rad = r.unsigned_abs() as usize;
        let pick = |a: u8, b: u8| if grow { a.max(b) } else { a.min(b) };
        let mut tmp = vec![0u8; w * h];
        for y in 0..h {
            for x in 0..w {
                let (x0, x1) = (x.saturating_sub(rad), (x + rad).min(w - 1));
                let mut v = m[y * w + x];
                for xx in x0..=x1 {
                    v = pick(v, m[y * w + xx]);
                }
                tmp[y * w + x] = v;
            }
        }
        let mut out = vec![0u8; w * h];
        for y in 0..h {
            let (y0, y1) = (y.saturating_sub(rad), (y + rad).min(h - 1));
            for x in 0..w {
                let mut v = tmp[y * w + x];
                for yy in y0..=y1 {
                    v = pick(v, tmp[yy * w + x]);
                }
                out[y * w + x] = v;
            }
        }
        PackedByteArray::from(out.as_slice())
    }

    /// A page-sized mask of everything within `radius` of the path (the
    /// selection pen's stroke, and its eraser).
    #[func]
    fn stroke_mask(path: PackedVector2Array, radius: f32, width: i32, height: i32) -> PackedByteArray {
        let (w, h) = (width.max(0) as usize, height.max(0) as usize);
        let mut out = vec![0u8; w * h];
        let pts = path.as_slice();
        if pts.is_empty() {
            return PackedByteArray::from(out.as_slice());
        }
        let r2 = radius * radius;
        for i in 0..pts.len() {
            let a = pts[i];
            let b = if i + 1 < pts.len() { pts[i + 1] } else { a };
            let x0 = (a.x.min(b.x) - radius).floor().max(0.0) as usize;
            let x1 = ((a.x.max(b.x) + radius).ceil() as usize).min(w);
            let y0 = (a.y.min(b.y) - radius).floor().max(0.0) as usize;
            let y1 = ((a.y.max(b.y) + radius).ceil() as usize).min(h);
            for y in y0..y1 {
                for x in x0..x1 {
                    let p = Vector2::new(x as f32 + 0.5, y as f32 + 0.5);
                    let (d, _) = closest_on_segment(p, a, b);
                    if d * d <= r2 {
                        out[y * w + x] = 255;
                    }
                }
            }
        }
        PackedByteArray::from(out.as_slice())
    }

    /// The mask's edge softened over r pixels (three box blurs).
    #[func]
    fn blur_mask(mask: PackedByteArray, width: i32, height: i32, r: i32) -> PackedByteArray {
        let (w, h) = (width as usize, height as usize);
        let mut px: Vec<f32> = mask.as_slice().iter().map(|&v| v as f32).collect();
        if r <= 0 || px.len() < w * h {
            return mask;
        }
        let rad = (r as usize / 2).max(1);
        for _ in 0..3 {
            blur_line(&mut px, w, h, rad, true);
            blur_line(&mut px, w, h, rad, false);
        }
        let out: Vec<u8> = px.iter().map(|&v| v.round().clamp(0.0, 255.0) as u8).collect();
        PackedByteArray::from(out.as_slice())
    }

    /// Every pixel of `rgba` within `tolerance` of `color`, wherever it is (CSP's select colour gamut).
    #[func]
    fn color_gamut(rgba: PackedByteArray, color: Color, tolerance: f32) -> PackedByteArray {
        let px = rgba.as_slice();
        let tol = (tolerance.clamp(0.0, 1.0) * 255.0) as i32;
        let c = [(color.r * 255.0) as i32, (color.g * 255.0) as i32, (color.b * 255.0) as i32];
        let out: Vec<u8> = px.chunks(4).map(|p| {
            let d = (p[0] as i32 - c[0]).abs().max((p[1] as i32 - c[1]).abs()).max((p[2] as i32 - c[2]).abs());
            if d <= tol && p[3] > 0 { 255 } else { 0 }
        }).collect();
        PackedByteArray::from(out.as_slice())
    }

    /// Blocks of `cell` pixels, each the average of what it covers.
    #[func]
    fn mosaic(rgba: PackedByteArray, width: i32, height: i32, cell: i32) -> PackedByteArray {
        PackedByteArray::from(mosaic_px(rgba.as_slice(), width, height, cell).as_slice())
    }

    /// Each colour channel cut to `levels` steps.
    #[func]
    fn posterize(rgba: PackedByteArray, levels: i32) -> PackedByteArray {
        PackedByteArray::from(posterize_px(rgba.as_slice(), levels).as_slice())
    }

    /// Smeared along an angle (degrees) over `length` pixels, premultiplied.
    #[func]
    fn motion_blur(rgba: PackedByteArray, width: i32, height: i32, angle: f32, length: i32) -> PackedByteArray {
        PackedByteArray::from(motion_blur_px(rgba.as_slice(), width, height, angle, length).as_slice())
    }

    /// CSP's round mixing brush, laid along the path: the brush carries
    /// paint that picks up what is under it (`pickup`) and drifts back to its
    /// own colour, and lays it down at `amount`. Returns a patch {"rect", "rgba"}.
    #[func]
    fn mix_along(rgba: PackedByteArray, width: i32, height: i32, path: PackedVector2Array, radius: f32,
                 color: Color, amount: f32, pickup: f32, pigment: bool) -> VarDictionary {
        let Some((x0, y0, rw, rh, mut region)) = region_of(rgba.as_slice(), width, height, &path, radius * 2.0) else {
            return VarDictionary::new();
        };
        let r = radius.max(1.0) as i32;
        let own = [color.r * 255.0, color.g * 255.0, color.b * 255.0, 255.0];
        let mut res = own;
        let stamps = resample(&path, (radius * 0.25).max(1.0));
        for p in stamps.iter() {
            // What is under the brush, averaged (premultiplied).
            let (mut acc, mut n) = ([0f32; 4], 0f32);
            for oy in -r..=r {
                for ox in -r..=r {
                    if ((ox * ox + oy * oy) as f32).sqrt() > radius {
                        continue;
                    }
                    let (x, y) = (p.x as i32 - x0 as i32 + ox, p.y as i32 - y0 as i32 + oy);
                    if x < 0 || y < 0 || x as usize >= rw || y as usize >= rh {
                        continue;
                    }
                    let i = (y as usize * rw + x as usize) * 4;
                    for c in 0..4 {
                        acc[c] += region[i + c];
                    }
                    n += 1.0;
                }
            }
            if n > 0.0 && acc[3] > 0.0 {
                // Colour only, weighted by how much paint is there: empty
                // paper gives nothing to pick up, and the brush stays opaque.
                let cover = (acc[3] / n / 255.0).clamp(0.0, 1.0);
                let t = pickup * cover;
                let under = [acc[0] / acc[3], acc[1] / acc[3], acc[2] / acc[3]];  // 0..1
                if pigment {
                    let m = pigment::mix([res[0] / 255.0, res[1] / 255.0, res[2] / 255.0], under, t);
                    for c in 0..3 {
                        res[c] = m[c] * 255.0;
                    }
                } else {
                    for c in 0..3 {
                        res[c] = res[c] * (1.0 - t) + under[c] * 255.0 * t;
                    }
                }
            }
            // The brush's own paint comes back (as paint mixes, in pigment), so
            // it carries a quarter of its colour once it has run a while.
            if pigment {
                let m = pigment::mix([res[0] / 255.0, res[1] / 255.0, res[2] / 255.0], [own[0] / 255.0, own[1] / 255.0, own[2] / 255.0], 0.05);
                for c in 0..3 {
                    res[c] = m[c] * 255.0;
                }
            } else {
                for c in 0..3 {
                    res[c] = res[c] * 0.95 + own[c] * 0.05;
                }
            }
            for oy in -r..=r {
                for ox in -r..=r {
                    let d = ((ox * ox + oy * oy) as f32).sqrt() / radius;
                    if d > 1.0 {
                        continue;
                    }
                    let (x, y) = (p.x as i32 - x0 as i32 + ox, p.y as i32 - y0 as i32 + oy);
                    if x < 0 || y < 0 || x as usize >= rw || y as usize >= rh {
                        continue;
                    }
                    let i = (y as usize * rw + x as usize) * 4;
                    let w = amount * (1.0 - d * d);
                    let paint = [res[0] * res[3] / 255.0, res[1] * res[3] / 255.0, res[2] * res[3] / 255.0, res[3]];  // premultiplied, as the region
                    mix_px(&mut region[i..i + 4], &paint, w, pigment);
                }
            }
        }
        patch(x0, y0, rw, rh, &region)
    }

    /// CSP's liquify (push): the pixels under the brush pushed along the
    /// path, most at its centre. Returns a patch {"rect", "rgba"}.
    #[func]
    fn liquify_along(rgba: PackedByteArray, width: i32, height: i32, path: PackedVector2Array, radius: f32,
                     strength: f32) -> VarDictionary {
        Self::liquify_mode(rgba, width, height, path, radius, strength, 0)
    }

    /// CSP's liquify in each of its modes, at every stamp along the path:
    /// 0 push (along the path), 1 expand (out from the brush's middle),
    /// 2 pinch (in towards it), 3 twirl clockwise, 4 twirl anticlockwise, 5 push left and
    /// 6 push right (square to the path);
    /// most at the middle, nothing at the rim. Returns a patch {"rect", "rgba"}.
    #[func]
    fn liquify_mode(rgba: PackedByteArray, width: i32, height: i32, path: PackedVector2Array, radius: f32,
                    strength: f32, mode: i32) -> VarDictionary {
        let Some((x0, y0, rw, rh, mut region)) = region_of(rgba.as_slice(), width, height, &path, radius * 2.0) else {
            return VarDictionary::new();
        };
        let r = radius.max(1.0) as i32;
        let nearest = mode & 256 != 0;  // CSP's liquify with anti-aliasing off: each pixel taken whole
        let mode = mode & 255;
        let stamps = resample_spaced(&path, (radius * 0.15).max(1.0));
        // What each stamp reads is the region as it was before the stamp: kept as a copy, brought
        // up to date only where the last stamp wrote (a whole-region clone per stamp was most of the cost).
        let mut src = region.clone();
        let reach = r + (radius * 0.2).ceil() as i32 + 2;
        for k in 1..stamps.len() {
            let (p, d) = (stamps[k], stamps[k] - stamps[k - 1]);
            let sample = |fx: f32, fy: f32| -> [f32; 4] {
                if nearest {
                    let x = (fx.round() as i32).clamp(0, rw as i32 - 1) as usize;
                    let y = (fy.round() as i32).clamp(0, rh as i32 - 1) as usize;
                    let i = (y * rw + x) * 4;
                    return [src[i], src[i + 1], src[i + 2], src[i + 3]];
                }
                let (xa, ya) = (fx.floor(), fy.floor());
                let (tx, ty) = (fx - xa, fy - ya);
                let mut out = [0f32; 4];
                for (ox, oy, w) in [(0.0, 0.0, (1.0 - tx) * (1.0 - ty)), (1.0, 0.0, tx * (1.0 - ty)), (0.0, 1.0, (1.0 - tx) * ty), (1.0, 1.0, tx * ty)] {
                    let x = ((xa + ox) as i32).clamp(0, rw as i32 - 1) as usize;
                    let y = ((ya + oy) as i32).clamp(0, rh as i32 - 1) as usize;
                    let i = (y * rw + x) * 4;
                    for c in 0..4 {
                        out[c] += src[i + c] * w;
                    }
                }
                out
            };
            for oy in -r..=r {
                for ox in -r..=r {
                    let dist = ((ox * ox + oy * oy) as f32).sqrt() / radius;
                    if dist > 1.0 {
                        continue;
                    }
                    let (x, y) = (p.x as i32 - x0 as i32 + ox, p.y as i32 - y0 as i32 + oy);
                    if x < 0 || y < 0 || x as usize >= rw || y as usize >= rh {
                        continue;
                    }
                    let f = (1.0 - dist * dist).powi(2) * strength;
                    // Where this pixel takes its colour from: behind it along the path
                    // (push), nearer the middle (expand), further out (pinch), or turned
                    // about the middle (twirl). Each stamp moves things a little.
                    let (cx, cy) = (p.x - x0 as f32, p.y - y0 as f32);
                    let (rx, ry) = (x as f32 - cx, y as f32 - cy);
                    let (sx, sy) = match mode {
                        1 => (cx + rx * (1.0 - 0.12 * f), cy + ry * (1.0 - 0.12 * f)),
                        2 => (cx + rx * (1.0 + 0.12 * f), cy + ry * (1.0 + 0.12 * f)),
                        3 | 4 => {
                            let a = if mode == 3 { -0.15 } else { 0.15 } * f;
                            let (sn, cs) = a.sin_cos();
                            (cx + rx * cs - ry * sn, cy + rx * sn + ry * cs)
                        }
                        // push left / right of the way the brush goes (CSP's push left, push right)
                        5 => (x as f32 - d.y * f, y as f32 + d.x * f),
                        6 => (x as f32 + d.y * f, y as f32 - d.x * f),
                        _ => (x as f32 - d.x * f, y as f32 - d.y * f),
                    };
                    let px = sample(sx, sy);
                    let i = (y as usize * rw + x as usize) * 4;
                    region[i..i + 4].copy_from_slice(&px);
                }
            }
            let (cxi, cyi) = (p.x as i32 - x0 as i32, p.y as i32 - y0 as i32);
            let (ya, yb) = ((cyi - reach).max(0) as usize, ((cyi + reach).min(rh as i32 - 1)).max(-1));
            let (xa, xb) = ((cxi - reach).max(0) as usize, ((cxi + reach).min(rw as i32 - 1)).max(-1));
            if yb >= 0 && xb >= 0 {
                for y in ya..=yb as usize {
                    let (a, b) = ((y * rw + xa) * 4, (y * rw + xb as usize + 1) * 4);
                    if a < b {
                        src[a..b].copy_from_slice(&region[a..b]);
                    }
                }
            }
        }
        patch(x0, y0, rw, rh, &region)
    }

    /// The magnetic lasso: each point of the path moved to the strongest
    /// edge (change of brightness) within `radius` of it.
    #[func]
    fn snap_to_edges(rgba: PackedByteArray, width: i32, height: i32, path: PackedVector2Array, radius: f32) -> PackedVector2Array {
        let (w, h) = (width as i32, height as i32);
        let px = rgba.as_slice();
        let lum = |x: i32, y: i32| -> f32 {
            let (x, y) = (x.clamp(0, w - 1) as usize, y.clamp(0, h - 1) as usize);
            let i = (y * w as usize + x) * 4;
            let a = px[i + 3] as f32 / 255.0;
            (0.299 * px[i] as f32 + 0.587 * px[i + 1] as f32 + 0.114 * px[i + 2] as f32) * a + 255.0 * (1.0 - a)
        };
        let r = radius.max(1.0) as i32;
        let mut out = PackedVector2Array::new();
        for p in path.as_slice() {
            let (cx, cy) = (p.x as i32, p.y as i32);
            let (mut best, mut at) = (-1f32, *p);
            for oy in -r..=r {
                for ox in -r..=r {
                    let (x, y) = (cx + ox, cy + oy);
                    let g = (lum(x + 1, y) - lum(x - 1, y)).abs() + (lum(x, y + 1) - lum(x, y - 1)).abs();
                    let near = 1.0 - ((ox * ox + oy * oy) as f32).sqrt() / (radius * 1.5);
                    let score = g * near.max(0.1);
                    if score > best {
                        best = score;
                        at = Vector2::new(x as f32, y as f32);
                    }
                }
            }
            out.push(if best > 8.0 { at } else { *p });
        }
        out
    }

    /// Pixels as a viewport renders them (colour already multiplied by
    /// alpha) back to plain colour and alpha, as images and files expect.
    #[func]
    fn unpremultiply(rgba: PackedByteArray) -> PackedByteArray {
        let mut px = rgba.to_vec();
        for p in px.chunks_mut(4) {
            let a = p[3] as u32;
            if a > 0 && a < 255 {
                for c in 0..3 {
                    p[c] = ((p[c] as u32 * 255 + a / 2) / a).min(255) as u8;
                }
            }
        }
        PackedByteArray::from(px.as_slice())
    }

    /// A viewport's pixels (colour times alpha, `w` x `h`) put at (`ox`, `oy`) on a clear page of
    /// `pw` x `ph` as plain colour and alpha: the layer as a whole page, in one pass over the cores.
    #[func]
    fn unpremultiply_page(rgba: PackedByteArray, w: i32, h: i32, ox: i32, oy: i32, pw: i32, ph: i32) -> PackedByteArray {
        let (w, h, pw, ph) = (w.max(0) as usize, h.max(0) as usize, pw.max(0) as usize, ph.max(0) as usize);
        let src = rgba.as_slice();
        let mut out = vec![0u8; pw * ph * 4];
        if src.len() < w * h * 4 || pw == 0 {
            return PackedByteArray::from(out.as_slice());
        }
        par_rows(&mut out, pw * 4, |y0, band| {
            for (r, row) in band.chunks_mut(pw * 4).enumerate() {
                let y = (y0 + r) as i64 - oy as i64;
                if y < 0 || y >= h as i64 {
                    continue;
                }
                for x in 0..w {
                    let dx = x as i64 + ox as i64;
                    if dx < 0 || dx >= pw as i64 {
                        continue;
                    }
                    let i = (y as usize * w + x) * 4;
                    let a = src[i + 3] as u32;
                    let o = dx as usize * 4;
                    if a == 0 {
                        continue;
                    }
                    for c in 0..3 {
                        row[o + c] = if a < 255 { ((src[i + c] as u32 * 255 + a / 2) / a).min(255) as u8 } else { src[i + c] };
                    }
                    row[o + 3] = a as u8;
                }
            }
        });
        PackedByteArray::from(out.as_slice())
    }

    /// `top` laid over `base` (same size, plain colour and alpha), as Image.blend_rect does, a band of
    /// rows to a core.
    #[func]
    fn stack_over(base: PackedByteArray, top: PackedByteArray, w: i32) -> PackedByteArray {
        let mut out = base.to_vec();
        let t = top.as_slice();
        if t.len() != out.len() || w <= 0 {
            return base;
        }
        par_rows(&mut out, w as usize * 4, |y0, band| {
            let off = y0 * w as usize * 4;
            for (i, d) in band.chunks_exact_mut(4).enumerate() {
                let s = &t[off + i * 4..off + i * 4 + 4];
                let sa = s[3] as u32;
                if sa == 0 {
                    continue;
                }
                let da = d[3] as u32;
                if sa == 255 || da == 0 {
                    d.copy_from_slice(s);
                    continue;
                }
                // out alpha in 0..255*255 fixed point
                let oa = sa * 255 + da * (255 - sa);
                for c in 0..3 {
                    let v = (s[c] as u32 * sa * 255 + d[c] as u32 * da * (255 - sa)) / oa;
                    d[c] = v.min(255) as u8;
                }
                d[3] = ((oa + 127) / 255).min(255) as u8;
            }
        });
        PackedByteArray::from(out.as_slice())
    }

    /// CSP's vectorize: a raster layer's lines as vector strokes. Ink
    /// (opaque and darker than `threshold`, 0..1) is thinned to its centre
    /// lines (Zhang-Suen), which are traced from end to end (and round
    /// loops); each line's points carry its half width there, from a distance
    /// transform of the ink. Returns [{"points": PackedVector2Array,
    /// "radii": PackedFloat32Array}], lines shorter than `min_len` px left out.
    #[func]
    fn vectorize(rgba: PackedByteArray, width: i32, height: i32, threshold: f32, min_len: f32) -> VarArray {
        let mut out = VarArray::new();
        for line in vectorize_px(rgba.as_slice(), width as usize, height as usize, threshold, min_len, 0.5) {
            let mut d = VarDictionary::new();
            let pts: Vec<Vector2> = line.iter().map(|p| Vector2::new(p.0, p.1)).collect();
            let radii: Vec<f32> = line.iter().map(|p| p.2).collect();
            d.set("points", &PackedVector2Array::from(pts.as_slice()).to_variant());
            d.set("radii", &PackedFloat32Array::from(radii.as_slice()).to_variant());
            out.push(&d.to_variant());
        }
        out
    }

    /// CSP's convert brightness to opacity: dark becomes opaque ink of `color`,
    /// white becomes clear (scanned line art onto a transparent layer).
    #[func]
    fn brightness_to_opacity(rgba: PackedByteArray, color: Color) -> PackedByteArray {
        let mut px = rgba.to_vec();
        let c = [(color.r * 255.0) as u8, (color.g * 255.0) as u8, (color.b * 255.0) as u8];
        for p in px.chunks_mut(4) {
            let lum = 0.299 * p[0] as f32 + 0.587 * p[1] as f32 + 0.114 * p[2] as f32;
            let a = ((255.0 - lum) * p[3] as f32 / 255.0).round() as u8;
            p[0] = c[0];
            p[1] = c[1];
            p[2] = c[2];
            p[3] = a;
        }
        PackedByteArray::from(px.as_slice())
    }
}

fn blur_line(px: &mut [f32], w: usize, h: usize, r: usize, across: bool) {
    let (outer, inner) = if across { (h, w) } else { (w, h) };
    let mut line = vec![0f32; inner];
    for o in 0..outer {
        for i in 0..inner {
            line[i] = if across { px[o * w + i] } else { px[i * w + o] };
        }
        let mut acc = 0f32;
        let k = (2 * r + 1) as f32;
        for i in 0..=r.min(inner - 1) {
            acc += line[i];
        }
        acc += line[0] * r as f32;
        for i in 0..inner {
            let v = acc / k;
            let add = line[(i + r + 1).min(inner - 1)];
            let sub = line[i.saturating_sub(r)];
            acc += add - sub;
            if across { px[o * w + i] = v } else { px[i * w + o] = v }
        }
    }
}


fn be_u16(b: &[u8], at: usize) -> u16 {
    if at + 2 > b.len() { 0 } else { u16::from_be_bytes([b[at], b[at + 1]]) }
}

fn be_u32(b: &[u8], at: usize) -> u32 {
    if at + 4 > b.len() { 0 } else { u32::from_be_bytes([b[at], b[at + 1], b[at + 2], b[at + 3]]) }
}

/// One sampled tip's pixels at `at` (bounds, depth, compression, data, as
/// both ABR generations store them); None if it runs off the file.
fn abr_sample(b: &[u8], at: usize) -> Option<(usize, usize, Vec<u8>)> {
    let top = be_u32(b, at) as i32;
    let left = be_u32(b, at + 4) as i32;
    let bottom = be_u32(b, at + 8) as i32;
    let right = be_u32(b, at + 12) as i32;
    let depth = be_u16(b, at + 16) as usize;
    let compressed = *b.get(at + 18)? != 0;
    let (w, h) = ((right - left).max(0) as usize, (bottom - top).max(0) as usize);
    if w == 0 || h == 0 || w > 8192 || h > 8192 {
        return None;
    }
    let bpp = (depth / 8).max(1);
    let mut px = vec![0u8; w * h * bpp];
    let mut pos = at + 19;
    if !compressed {
        let n = px.len();
        px.copy_from_slice(b.get(pos..pos + n)?);
    } else {
        // PackBits, one run of rows after a table of each row's packed length.
        pos += h * 2;
        let mut o = 0usize;
        while o < px.len() {
            let n = *b.get(pos)? as i8;
            pos += 1;
            if n >= 0 {
                let k = n as usize + 1;
                let end = (o + k).min(px.len());
                px[o..end].copy_from_slice(b.get(pos..pos + (end - o))?);
                pos += k;
                o = end;
            } else if n != -128 {
                let k = (-(n as i32)) as usize + 1;
                let v = *b.get(pos)?;
                pos += 1;
                let end = (o + k).min(px.len());
                px[o..end].fill(v);
                o = end;
            }
        }
    }
    let alpha = if bpp == 1 { px } else { px.chunks(bpp).map(|c| c[0]).collect() };  // 16-bit: the high byte
    Some((w, h, alpha))
}

fn abr_v12(b: &[u8], version: u16) -> Vec<(usize, usize, Vec<u8>, f32)> {
    let mut tips = Vec::new();
    let count = be_u16(b, 2) as usize;
    let mut pos = 4usize;
    for _ in 0..count {
        let kind = be_u16(b, pos);
        let size = be_u32(b, pos + 2) as usize;
        let next = pos + 6 + size;
        if kind == 2 {
            let mut at = pos + 6 + 4;  // misc
            let spacing = be_u16(b, at) as f32 / 100.0;
            at += 2;
            if version == 2 {
                let len = be_u32(b, at) as usize;
                at += 4 + len * 2;  // the name, UCS-2
            }
            at += 1 + 8;  // antialias, short bounds
            if let Some((w, h, a)) = abr_sample(b, at) {
                tips.push((w, h, a, spacing));
            }
        }
        if next <= pos || next > b.len() {
            break;
        }
        pos = next;
    }
    tips
}

fn abr_v6(b: &[u8], subversion: u16) -> Vec<(usize, usize, Vec<u8>, f32)> {
    let mut tips = Vec::new();
    // The '8BIMsamp' section holds the sampled tips.
    let mut pos = 4usize;
    let mut section: Option<(usize, usize)> = None;
    while pos + 12 <= b.len() {
        if &b[pos..pos + 4] != b"8BIM" {
            break;
        }
        let key = &b[pos + 4..pos + 8];
        let size = be_u32(b, pos + 8) as usize;
        if key == b"samp" {
            section = Some((pos + 12, (pos + 12 + size).min(b.len())));
            break;
        }
        pos += 12 + size;
    }
    let Some((mut at, end)) = section else { return tips };
    while at + 4 < end {
        let size = be_u32(b, at) as usize;
        let padded = (size + 3) & !3;
        let next = at + 4 + padded;
        let skip = if subversion == 1 { 47 } else { 301 };
        if let Some((w, h, a)) = abr_sample(b, at + 4 + skip) {
            tips.push((w, h, a, 0.0));
        }
        if next <= at || next > end {
            break;
        }
        at = next;
    }
    tips
}


#[cfg(test)]
mod tests {
    use super::*;

    /// A grey square on white: its edge comes out as a line, its flat inside
    /// and the paper round it do not; a black square stays solid.
    #[test]
    fn extract_lines_finds_edges_not_flats() {
        let (w, h) = (80usize, 80usize);
        let mut px = vec![255u8; w * h * 4];
        for y in 20..60 {
            for x in 20..60 {
                let o = (y * w + x) * 4;
                px[o..o + 3].copy_from_slice(&[110, 110, 110]);
            }
        }
        let out = lines_of(&px, w, h, 3.0, 0.5, 0.2, 0.0, 0.0, 0.0, 0.0, 0.0);
        let a = |x: usize, y: usize| out[(y * w + x) * 4 + 3];
        assert!(a(21, 40) > 128, "edge {}", a(21, 40));
        assert_eq!(a(40, 40), 0, "flat inside");
        assert_eq!(a(5, 5), 0, "paper");
        for y in 20..60 {
            for x in 20..60 {
                let o = (y * w + x) * 4;
                px[o..o + 3].copy_from_slice(&[10, 10, 10]);
            }
        }
        let out = lines_of(&px, w, h, 3.0, 0.5, 0.2, 0.0, 0.0, 0.0, 0.0, 0.0);
        assert_eq!(out[(40 * w + 40) * 4 + 3], 255, "solid black kept");
    }
}


#[cfg(test)]
mod job_tests {
    use super::*;

    /// The pure filters behave as the old #[func]s did: posterize to two
    /// levels snaps the colour channels and leaves alpha.
    #[test]
    fn posterize_px_snaps_channels() {
        assert_eq!(posterize_px(&[100, 200, 10, 77], 2), vec![0, 255, 0, 77]);
    }
}


#[cfg(test)]
mod blur_tests {
    use super::*;

    /// The shared-out, transposed blur gives what the plain one did: a
    /// straightforward box blur each way, edges held, on an uneven image.
    #[test]
    fn the_lens_filters_keep_the_picture_where_they_leave_it_alone() {
        // A flat colour stays flat through every sampling filter (inside the page).
        let (w, h) = (32, 24);
        let px: Vec<u8> = (0..w * h).flat_map(|_| [200u8, 100, 50, 255]).collect();
        for out in [radial_blur_px(&px, w, h, 0.2, 0.0, (0.5, 0.5)), radial_blur_px(&px, w, h, 0.0, 20.0, (0.5, 0.5)), fisheye_px(&px, w, h, 0.5, (0.5, 0.5)),
                    chromatic_px(&px, w, h, 0.0, (0.5, 0.5))] {
            let mid = ((h / 2 * w + w / 2) * 4) as usize;
            assert_eq!(&out[mid..mid + 4], &[200, 100, 50, 255]);
        }
        // Glow lightens only what is bright: a black picture stays black.
        let dark: Vec<u8> = (0..w * h).flat_map(|_| [0u8, 0, 0, 255]).collect();
        assert!(glow_px(&dark, w, h, 4.0, 1.0).chunks_exact(4).all(|p| p[0] == 0));
    }

    #[test]
    fn shading_falls_on_the_side_away_from_the_light() {
        // A 20 px square of one colour, a lamp far to the left: the right edge is shaded, the left is not.
        let (w, h) = (40usize, 40usize);
        let mut px = vec![0u8; w * h * 4];
        for y in 10..30 {
            for x in 10..30 {
                px[(y * w + x) * 4..(y * w + x) * 4 + 4].copy_from_slice(&[200, 120, 80, 255]);
            }
        }
        let s = shade_lamp_px(&px, w, h, -1000.0, 20.0, 1.0e6, 5.0, 0.0, false);
        assert_eq!(s[20 * w + 28], 255);
        assert_eq!(s[20 * w + 12], 0);
        assert_eq!(s[20 * w + 5], 0);  // outside: nothing
    }

    #[test]
    fn cmyk_takes_black_into_k() {
        assert_eq!(rgba_to_cmyk(&[0, 0, 0, 255]), [0, 0, 0, 255]);
        assert_eq!(rgba_to_cmyk(&[255, 255, 255, 255]), [0, 0, 0, 0]);
        assert_eq!(rgba_to_cmyk(&[0, 0, 0, 0]), [0, 0, 0, 0]);  // clear is the white paper
        assert_eq!(rgba_to_cmyk(&[255, 0, 0, 255]), [0, 255, 255, 0]);
        let t = tiff_cmyk_bytes(3, 2, &[0u8; 24], 300.0);
        assert_eq!(&t[..4], b"II*\0");
    }

    #[test]
    fn box_blur_matches_the_plain_one() {
        let (w, h, r) = (37usize, 23usize, 3usize);
        let px: Vec<f32> = (0..w * h * 4).map(|i| ((i * 7919) % 255) as f32).collect();
        let mut fast = px.clone();
        box_blur(&mut fast, w, h, r);
        let mut tmp = vec![0f32; px.len()];
        let mut slow = px.clone();
        let norm = 1.0 / (2 * r + 1) as f32;
        for y in 0..h {
            for x in 0..w {
                for c in 0..4 {
                    let s: f32 = (-(r as isize)..=r as isize).map(|d| px[(y * w + (x as isize + d).clamp(0, w as isize - 1) as usize) * 4 + c]).sum();
                    tmp[(y * w + x) * 4 + c] = s * norm;
                }
            }
        }
        for y in 0..h {
            for x in 0..w {
                for c in 0..4 {
                    let s: f32 = (-(r as isize)..=r as isize).map(|d| tmp[((y as isize + d).clamp(0, h as isize - 1) as usize * w + x) * 4 + c]).sum();
                    slow[(y * w + x) * 4 + c] = s * norm;
                }
            }
        }
        for (a, b) in fast.iter().zip(slow.iter()) {
            assert!((a - b).abs() < 0.01, "{a} vs {b}");
        }
    }
}


#[cfg(test)]
mod apng_tests {
    use super::*;

    fn tiny_png(color: u8) -> Vec<u8> {
        // A 1x1 RGBA PNG, stored (uncompressed) deflate.
        let raw = [0u8, color, color, color, 255];
        let mut z = vec![0x78, 0x01, 1, raw.len() as u8, 0, !(raw.len() as u8), 0xFF];
        z.extend_from_slice(&raw);
        let mut a: u32 = 1;
        let mut b: u32 = 0;
        for &x in raw.iter() {
            a = (a + x as u32) % 65521;
            b = (b + a) % 65521;
        }
        z.extend_from_slice(&((b << 16) | a).to_be_bytes());
        let mut out = b"\x89PNG\r\n\x1a\n".to_vec();
        push_chunk(&mut out, b"IHDR", &[0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0]);
        push_chunk(&mut out, b"IDAT", &z);
        push_chunk(&mut out, b"IEND", &[]);
        out
    }

    #[test]
    fn crc_matches_the_png_spec() {
        // The CRC of an empty IEND chunk is a well-known constant.
        assert_eq!(crc32(&[b"IEND"]), 0xAE42_6082);
    }

    #[test]
    fn three_frames_make_an_animation() {
        let frames = vec![tiny_png(0), tiny_png(128), tiny_png(255)];
        let out = apng_bytes(&frames, &[1, 2, 1], 12);
        let chunks = png_chunks(&out).expect("a PNG");
        let kinds: Vec<&[u8]> = chunks.iter().map(|c| &c.0[..]).collect();
        assert_eq!(kinds, vec![&b"IHDR"[..], b"acTL", b"fcTL", b"IDAT", b"fcTL", b"fdAT", b"fcTL", b"fdAT", b"IEND"]);
        assert_eq!(&chunks[1].1[0..4], &3u32.to_be_bytes());
        // Sequence numbers run 0.. across fcTL and fdAT alike.
        assert_eq!(&chunks[4].1[0..4], &1u32.to_be_bytes());
        assert_eq!(&chunks[5].1[0..4], &2u32.to_be_bytes());
        // The second frame is held twice as long.
        assert_eq!(&chunks[4].1[20..22], &2u16.to_be_bytes());
    }

    #[test]
    fn not_a_png_gives_nothing() {
        assert!(apng_bytes(&[b"nope".to_vec()], &[1], 12).is_empty());
    }
}


#[cfg(test)]
mod psd_write_tests {
    use super::*;

    fn solid(w: u32, h: u32, px: [u8; 4]) -> Vec<u8> {
        px.iter().copied().cycle().take((w * h * 4) as usize).collect()
    }

    fn layer(name: &str, rgba: Vec<u8>, divider: u32, visible: bool, clipped: bool) -> PsdLayer {
        PsdLayer { name: name.to_string(), rgba, opacity: 0.5, visible, blend: "multiply".to_string(), clipped, divider }
    }

    #[test]
    fn folders_round_trip_through_the_reader() {
        let (w, h) = (3, 2);
        // Bottom first: a plain layer, then a hidden folder holding two (the top one clipped).
        let layers = vec![
            layer("Ground", solid(w, h, [10, 20, 30, 255]), 0, true, false),
            layer("", Vec::new(), 3, true, false),
            layer("Lines", solid(w, h, [0, 0, 0, 255]), 0, true, false),
            layer("Shade é", solid(w, h, [50, 50, 50, 128]), 0, true, true),
            layer("Figure", Vec::new(), 1, false, false),
        ];
        let bytes = psd_bytes(w, h, &layers, &solid(w, h, [255, 255, 255, 255]));
        let doc = psd::read(&bytes).expect("it reads back");
        let names: Vec<&str> = doc.layers.iter().map(|l| l.name.as_str()).collect();
        assert_eq!(names, vec!["Ground", "Lines", "Shade é", "Figure"]);
        assert!(doc.layers[3].is_folder && !doc.layers[3].visible);
        assert_eq!(doc.layers[1].folder, 3);
        assert_eq!(doc.layers[2].folder, 3);
        assert_eq!(doc.layers[0].folder, -1);
        assert!(doc.layers[2].clipped && !doc.layers[1].clipped);
        assert_eq!(doc.layers[0].blend, "multiply");
    }
}


/// See Ops::vectorize: centre lines with their half widths, (x, y, radius).
fn vectorize_px(rgba: &[u8], w: usize, h: usize, threshold: f32, min_len: f32, cut: f32) -> Vec<Vec<(f32, f32, f32)>> {
    if w < 3 || h < 3 || rgba.len() < w * h * 4 {
        return Vec::new();
    }
    // Ink: opaque enough and dark enough (premultiplied or not, a dark line
    // on clear or on white both count).
    let mut ink = vec![0u8; w * h];
    for i in 0..w * h {
        let a = rgba[i * 4 + 3] as f32 / 255.0;
        let lum = (rgba[i * 4] as f32 * 0.299 + rgba[i * 4 + 1] as f32 * 0.587 + rgba[i * 4 + 2] as f32 * 0.114) / 255.0;
        let darkness = a * (1.0 - lum.min(1.0));
        if a > cut && (darkness >= 1.0 - threshold * cut / 0.5 || lum < threshold) {
            ink[i] = 1;
        }
    }
    // Distance to the nearest clear pixel (two passes, chamfer 3-4): the half width.
    let big = 1u32 << 30;
    let mut dist: Vec<u32> = ink.iter().map(|&v| if v == 1 { big } else { 0 }).collect();
    for y in 0..h {
        for x in 0..w {
            let i = y * w + x;
            if dist[i] == 0 { continue; }
            let mut d = dist[i];
            if x > 0 { d = d.min(dist[i - 1] + 3); }
            if y > 0 {
                d = d.min(dist[i - w] + 3);
                if x > 0 { d = d.min(dist[i - w - 1] + 4); }
                if x + 1 < w { d = d.min(dist[i - w + 1] + 4); }
            }
            dist[i] = d;
        }
    }
    for y in (0..h).rev() {
        for x in (0..w).rev() {
            let i = y * w + x;
            if dist[i] == 0 { continue; }
            let mut d = dist[i];
            if x + 1 < w { d = d.min(dist[i + 1] + 3); }
            if y + 1 < h {
                d = d.min(dist[i + w] + 3);
                if x + 1 < w { d = d.min(dist[i + w + 1] + 4); }
                if x > 0 { d = d.min(dist[i + w - 1] + 4); }
            }
            dist[i] = d;
        }
    }
    // Zhang-Suen thinning to one-pixel centre lines. Only pixels on the
    // ink's edge can go in a pass, so each pass looks at those alone (the
    // edge moves in as the ink thins): a wide filled area costs its area
    // once, not its width times the page.
    let mut sk = ink.clone();
    let nb = |sk: &Vec<u8>, x: usize, y: usize| -> [u8; 8] {
        let g = |dx: i32, dy: i32| -> u8 { sk[((y as i32 + dy) as usize) * w + (x as i32 + dx) as usize] };
        [g(0, -1), g(1, -1), g(1, 0), g(1, 1), g(0, 1), g(-1, 1), g(-1, 0), g(-1, -1)]
    };
    let mut edge: Vec<usize> = Vec::new();
    for y in 1..h - 1 {
        for x in 1..w - 1 {
            if sk[y * w + x] == 1 && nb(&sk, x, y).iter().any(|&v| v == 0) {
                edge.push(y * w + x);
            }
        }
    }
    let mut queued = vec![false; w * h];
    loop {
        let mut changed = false;
        for step in 0..2 {
            let mut gone = Vec::new();
            for &i in edge.iter() {
                let (x, y) = (i % w, i / w);
                {
                    if sk[y * w + x] == 0 { continue; }
                    let p = nb(&sk, x, y);
                    let b: u8 = p.iter().sum();
                    if !(2..=6).contains(&b) { continue; }
                    let mut a = 0;
                    for k in 0..8 {
                        if p[k] == 0 && p[(k + 1) % 8] == 1 { a += 1; }
                    }
                    if a != 1 { continue; }
                    let ok = if step == 0 {
                        p[0] * p[2] * p[4] == 0 && p[2] * p[4] * p[6] == 0
                    } else {
                        p[0] * p[2] * p[6] == 0 && p[0] * p[4] * p[6] == 0
                    };
                    if ok { gone.push(y * w + x); }
                }
            }
            if !gone.is_empty() { changed = true; }
            // The next edge: what is left of this one, and what the removed
            // pixels uncover.
            let mut next: Vec<usize> = Vec::new();
            for &i in gone.iter() { sk[i] = 0; }
            for &i in edge.iter().chain(gone.iter()) {
                let (x, y) = (i % w, i / w);
                for dy in -1i32..=1 {
                    for dx in -1i32..=1 {
                        let (nx, ny) = (x as i32 + dx, y as i32 + dy);
                        if nx < 1 || ny < 1 || nx as usize >= w - 1 || ny as usize >= h - 1 { continue; }
                        let q = ny as usize * w + nx as usize;
                        if sk[q] == 1 && !queued[q] {
                            queued[q] = true;
                            next.push(q);
                        }
                    }
                }
            }
            for &q in next.iter() { queued[q] = false; }
            edge = next;
        }
        if !changed { break; }
    }
    // Trace: from each end (one neighbour) or junction (three or more) along
    // the line until the next; what is left after that is loops.
    // A pixel's kind by its neighbourhood's crossings (0 to 1 going round):
    // 1 an end, 2 a line (a staircase's extra neighbour does not count), 3+
    // a junction. Returned as the count the walk compares with 2.
    let count = |sk: &Vec<u8>, x: usize, y: usize| -> usize {
        let at = |dx: i32, dy: i32| -> u8 {
            let (nx, ny) = (x as i32 + dx, y as i32 + dy);
            if nx < 0 || ny < 0 || nx as usize >= w || ny as usize >= h { 0 } else { sk[ny as usize * w + nx as usize] }
        };
        let ring = [at(0, -1), at(1, -1), at(1, 0), at(1, 1), at(0, 1), at(-1, 1), at(-1, 0), at(-1, -1)];
        let mut crossings = 0;
        for k in 0..8 {
            if ring[k] == 0 && ring[(k + 1) % 8] == 1 { crossings += 1; }
        }
        let any: u8 = ring.iter().sum();
        if any == 0 { 0 } else if crossings == 0 { 2 } else { crossings }
    };
    let mut seen = vec![false; w * h];
    let mut lines: Vec<Vec<(f32, f32, f32)>> = Vec::new();
    let radius = |i: usize| -> f32 { (dist[i] as f32 / 3.0).max(0.5) };
    let walk = |start: usize, seen: &mut Vec<bool>, lines: &mut Vec<Vec<(f32, f32, f32)>>| {
        let (sx, sy) = (start % w, start / w);
        for dy in -1i32..=1 {
            for dx in -1i32..=1 {
                if dx == 0 && dy == 0 { continue; }
                let (nx, ny) = (sx as i32 + dx, sy as i32 + dy);
                if nx < 0 || ny < 0 || nx as usize >= w || ny as usize >= h { continue; }
                let first = ny as usize * w + nx as usize;
                if sk[first] == 0 || seen[first] { continue; }
                let mut line = vec![(sx as f32 + 0.5, sy as f32 + 0.5, radius(start))];
                let mut cur = first;
                let mut prev = start;
                loop {
                    seen[cur] = true;
                    let (cx, cy) = (cur % w, cur / w);
                    line.push((cx as f32 + 0.5, cy as f32 + 0.5, radius(cur)));
                    let n = count(&sk, cx, cy);
                    if n != 2 { break; } // an end or a junction: this line stops here
                    let mut next = usize::MAX;
                    // The neighbours across before those diagonal: a staircase's
                    // corner pixel is not stepped over.
                    for (ddx, ddy) in [(0i32, -1i32), (1, 0), (0, 1), (-1, 0), (1, -1), (1, 1), (-1, 1), (-1, -1)] {
                        let (qx, qy) = (cx as i32 + ddx, cy as i32 + ddy);
                        if qx < 0 || qy < 0 || qx as usize >= w || qy as usize >= h { continue; }
                        let q = qy as usize * w + qx as usize;
                        if sk[q] == 1 && q != prev && !seen[q] {
                            next = q;
                            break;
                        }
                    }
                    if next == usize::MAX { break; }
                    prev = cur;
                    cur = next;
                }
                lines.push(line);
            }
        }
        seen[start] = true;
    };
    for i in 0..w * h {
        if sk[i] == 1 && !seen[i] {
            let n = count(&sk, i % w, i / w);
            if n == 1 || n >= 3 { walk(i, &mut seen, &mut lines); }
        }
    }
    for i in 0..w * h {
        if sk[i] == 1 && !seen[i] { walk(i, &mut seen, &mut lines); } // loops: no end to start from
    }
    // Pieces whose ends meet where no third does are one line (a staircase
    // in the thinned line reads as a junction with eight neighbours).
    let lines = join_ends(lines, 2.5);
    // Simplified (Ramer-Douglas-Peucker, 1 px), the short ones left out.
    let mut out = Vec::new();
    for line in lines {
        let len: f32 = line.windows(2).map(|p| ((p[1].0 - p[0].0).powi(2) + (p[1].1 - p[0].1).powi(2)).sqrt()).sum();
        if len < min_len { continue; }
        out.push(rdp(&line, 1.0));
    }
    out
}

/// Lines joined end to end wherever exactly two ends lie within `reach`. Ends are found through a
/// grid and each pair is linked once, so a page of thousands of pieces stays quick.
fn join_ends(lines: Vec<Vec<(f32, f32, f32)>>, reach: f32) -> Vec<Vec<(f32, f32, f32)>> {
    let n = lines.len();
    // End e: line e / 2, its last point when e is odd.
    let at = |e: usize| -> (f32, f32) {
        let l = &lines[e / 2];
        let p = if e % 2 == 1 { l[l.len() - 1] } else { l[0] };
        (p.0, p.1)
    };
    let cell = |p: (f32, f32)| -> (i32, i32) { ((p.0 / reach).floor() as i32, (p.1 / reach).floor() as i32) };
    let mut grid: std::collections::HashMap<(i32, i32), Vec<usize>> = std::collections::HashMap::new();
    for e in 0..n * 2 {
        grid.entry(cell(at(e))).or_default().push(e);
    }
    let mates = |e: usize| -> Vec<usize> {
        let p = at(e);
        let c = cell(p);
        let mut out = Vec::new();
        for dy in -1..=1 {
            for dx in -1..=1 {
                if let Some(v) = grid.get(&(c.0 + dx, c.1 + dy)) {
                    for &o in v {
                        let q = at(o);
                        if o != e && ((p.0 - q.0).powi(2) + (p.1 - q.1).powi(2)).sqrt() <= reach {
                            out.push(o);
                        }
                    }
                }
            }
        }
        out
    };
    let mut link = vec![usize::MAX; n * 2];
    for e in 0..n * 2 {
        let m = mates(e);
        if m.len() == 1 && m[0] / 2 != e / 2 && mates(m[0]).len() == 1 {
            link[e] = m[0];
        }
    }
    let mut used = vec![false; n];
    let mut out = Vec::new();
    // A chain entered at end `from`: each line put in order, then on through the link at its far end.
    let chain = |from: usize, used: &mut Vec<bool>, out: &mut Vec<Vec<(f32, f32, f32)>>| {
        let mut joined: Vec<(f32, f32, f32)> = Vec::new();
        let mut e = from;
        while e != usize::MAX && !used[e / 2] {
            used[e / 2] = true;
            let l = &lines[e / 2];
            if e % 2 == 1 {
                joined.extend(l.iter().rev());
            } else {
                joined.extend(l.iter());
            }
            e = link[e ^ 1];
        }
        out.push(joined);
    };
    for e in 0..n * 2 {
        if link[e] == usize::MAX && !used[e / 2] {
            chain(e, &mut used, &mut out);
        }
    }
    for k in 0..n {
        if !used[k] {
            chain(k * 2, &mut used, &mut out); // a ring of pieces: no free end to start from
        }
    }
    out
}

fn rdp(pts: &[(f32, f32, f32)], tol: f32) -> Vec<(f32, f32, f32)> {
    if pts.len() < 3 {
        return pts.to_vec();
    }
    let (a, b) = (pts[0], pts[pts.len() - 1]);
    if ((a.0 - b.0).powi(2) + (a.1 - b.1).powi(2)).sqrt() < 0.01 {
        // A loop: no chord to measure from. Split at the point farthest from
        // its start and simplify each half.
        let far = (1..pts.len() - 1).max_by(|&i, &j| {
            let di = (pts[i].0 - a.0).powi(2) + (pts[i].1 - a.1).powi(2);
            let dj = (pts[j].0 - a.0).powi(2) + (pts[j].1 - a.1).powi(2);
            di.partial_cmp(&dj).unwrap_or(std::cmp::Ordering::Equal)
        }).unwrap_or(pts.len() / 2);
        let mut left = rdp(&pts[..=far], tol);
        let right = rdp(&pts[far..], tol);
        left.pop();
        left.extend(right);
        return left;
    }
    let (dx, dy) = (b.0 - a.0, b.1 - a.1);
    let len = (dx * dx + dy * dy).sqrt().max(1e-6);
    let mut far = 0.0;
    let mut at = 0;
    for (k, p) in pts.iter().enumerate().take(pts.len() - 1).skip(1) {
        let d = ((p.0 - a.0) * dy - (p.1 - a.1) * dx).abs() / len;
        if d > far { far = d; at = k; }
    }
    if far <= tol {
        return vec![a, b];
    }
    let mut left = rdp(&pts[..=at], tol);
    let right = rdp(&pts[at..], tol);
    left.pop();
    left.extend(right);
    left
}
