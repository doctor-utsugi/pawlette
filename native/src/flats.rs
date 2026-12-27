//! `flats` engine: every area closed by the lines filled with a colour of its own, to repaint
//! with the bucket. No model.
//!
//! Filled as with a trapped ball: areas a ball of `gap` fits in first (so openings narrower than
//! it are closed), then what is left with smaller and smaller balls, so a strip between near lines
//! is an area of its own instead of being split where two neighbours grow into it.

use std::cmp::Reverse;
use std::collections::{BinaryHeap, VecDeque};

const OUTSIDE: u32 = 1;
const STEP: u32 = 3; // a step across, in the distances; 4 diagonally (close to straight-line distance)

fn is_ink(p: &[u8]) -> bool {
    let a = p[3] as u32;
    let lum = (299 * p[0] as u32 + 587 * p[1] as u32 + 114 * p[2] as u32) / 1000;
    (lum * a + 255 * (255 - a)) / 255 < 160 // as it shows on white paper
}

fn near(k: usize, w: usize, n: usize) -> impl Iterator<Item = usize> {
    let x = k % w;
    [(x > 0).then(|| k - 1), (x + 1 < w).then(|| k + 1), (k >= w).then(|| k - w), (k + w < n).then(|| k + w)]
        .into_iter()
        .flatten()
}

/// The 8 neighbours and the step to each; a diagonal step only where it cuts no line's corner.
fn around(k: usize, w: usize, n: usize, ink: &[bool]) -> impl Iterator<Item = (usize, u32)> {
    let (x, y, h) = (k % w, k / w, n / w);
    let mut out = [(0usize, 0u32); 8];
    let mut len = 0;
    for (dx, dy) in [(-1i64, 0i64), (1, 0), (0, -1), (0, 1), (-1, -1), (1, -1), (-1, 1), (1, 1)] {
        let (nx, ny) = (x as i64 + dx, y as i64 + dy);
        if nx < 0 || ny < 0 || nx >= w as i64 || ny >= h as i64 {
            continue;
        }
        let m = ny as usize * w + nx as usize;
        if dx != 0 && dy != 0 && (ink[y * w + nx as usize] || ink[ny as usize * w + x]) {
            continue;
        }
        out[len] = (m, if dx != 0 && dy != 0 { 4 } else { STEP });
        len += 1;
    }
    out.into_iter().take(len)
}

/// Colours spread apart by the golden angle, light enough for lines to read over them.
fn colour(label: u32) -> [u8; 3] {
    let h = (label as f32 * 0.618_034).fract() * 6.0;
    let (v, s) = ([0.95, 0.85, 0.75][label as usize % 3], 0.45);
    let channel = |n: f32| {
        let k = (n + h) % 6.0;
        ((v - v * s * k.min(4.0 - k).clamp(0.0, 1.0)) * 255.0) as u8
    };
    [channel(5.0), channel(3.0), channel(1.0)]
}

/// Each pixel's distance to the nearest ink, in `STEP`s (two passes, 3 across and 4 diagonally).
fn distance(ink: &[bool], w: usize, h: usize) -> Vec<u32> {
    let mut d: Vec<u32> = ink.iter().map(|&i| if i { 0 } else { u32::MAX / 2 }).collect();
    for y in 0..h {
        for x in 0..w {
            let k = y * w + x;
            let mut v = d[k];
            if x > 0 { v = v.min(d[k - 1] + 3); }
            if y > 0 {
                v = v.min(d[k - w] + 3);
                if x > 0 { v = v.min(d[k - w - 1] + 4); }
                if x + 1 < w { v = v.min(d[k - w + 1] + 4); }
            }
            d[k] = v;
        }
    }
    for y in (0..h).rev() {
        for x in (0..w).rev() {
            let k = y * w + x;
            let mut v = d[k];
            if x + 1 < w { v = v.min(d[k + 1] + 3); }
            if y + 1 < h {
                v = v.min(d[k + w] + 3);
                if x + 1 < w { v = v.min(d[k + w + 1] + 4); }
                if x > 0 { v = v.min(d[k + w - 1] + 4); }
            }
            d[k] = v;
        }
    }
    d
}

/// The labelled pixels in `from` grown into unlabelled free ones, each pixel to the nearest, no
/// further than `limit`. Returns the pixels taken.
fn grow(labels: &mut [u32], ink: &[bool], from: &[usize], limit: u32, w: usize) -> Vec<usize> {
    let n = labels.len();
    let mut cost = vec![u32::MAX; n];
    let mut heap = BinaryHeap::new();
    for &k in from {
        cost[k] = 0;
        heap.push(Reverse((0u32, k)));
    }
    let mut taken = Vec::new();
    let mut fresh = vec![false; n];
    while let Some(Reverse((c, k))) = heap.pop() {
        if c > cost[k] {
            continue;
        }
        for (m, step) in around(k, w, n, ink) {
            let to = c + step;
            if ink[m] || to > limit || to >= cost[m] || (labels[m] != 0 && !fresh[m]) {
                continue;
            }
            if !fresh[m] {
                fresh[m] = true;
                taken.push(m);
            }
            labels[m] = labels[k];
            cost[m] = to;
            heap.push(Reverse((to, m)));
        }
    }
    taken
}

/// RGBA flats the size of `px`. Gaps in the lines up to about twice `gap` pixels are closed;
/// what reaches the picture's edge stays clear, and so does a strip that opens onto it.
pub fn run(px: &[u8], w: usize, h: usize, gap: usize) -> Vec<u8> {
    let (pw, ph) = (w + 2, h + 2); // a rim round the picture, so the outside is one area
    let n = pw * ph;
    let mut ink = vec![false; n];
    for y in 0..h {
        for x in 0..w {
            ink[(y + 1) * pw + x + 1] = is_ink(&px[(y * w + x) * 4..(y * w + x) * 4 + 4]);
        }
    }
    let rim = |k: usize| k < pw || k >= n - pw || k % pw == 0 || k % pw == pw - 1;
    let dist = distance(&ink, pw, ph);
    let mut labels = vec![0u32; n];
    let mut next = OUTSIDE + 1;
    let smallest = (2 * gap * gap).max(16); // an area found by a smaller ball, smaller than this, is a corner's sliver
    let mut radius = gap.max(1);
    let mut first = true;
    let mut strips = 0u32; // labels from here on came from a smaller ball
    loop {
        let fits = radius as u32 * STEP;
        let mut found_all = Vec::new();
        let mut seen = vec![false; n];
        for k in 0..n {
            if seen[k] || labels[k] != 0 || ink[k] || dist[k] < fits {
                continue;
            }
            let mut found = vec![k];
            seen[k] = true;
            let mut at = 0;
            while at < found.len() {
                for m in near(found[at], pw, n) {
                    if !seen[m] && labels[m] == 0 && !ink[m] && dist[m] >= fits {
                        seen[m] = true;
                        found.push(m);
                    }
                }
                at += 1;
            }
            let label = if first && found.iter().any(|&m| rim(m)) {
                OUTSIDE
            } else {
                next += 1;
                next - 1
            };
            for &m in &found {
                labels[m] = label;
            }
            found_all.extend_from_slice(&found);
        }
        let taken = grow(&mut labels, &ink, &found_all, fits, pw);
        if !first {
            let mut size = std::collections::HashMap::new();
            for &k in found_all.iter().chain(&taken) {
                *size.entry(labels[k]).or_insert(0usize) += 1;
            }
            for &k in found_all.iter().chain(&taken) {
                if size[&labels[k]] < smallest {
                    labels[k] = 0;
                }
            }
        }
        if radius == 1 {
            break;
        }
        radius = (radius / 2).max(1);
        if first {
            strips = next;
        }
        first = false;
    }
    // What no ball reached goes to the nearest area; free pockets no area touches get their own.
    let all: Vec<usize> = (0..n).filter(|&k| labels[k] != 0).collect();
    grow(&mut labels, &ink, &all, u32::MAX, pw);
    // Pieces of one strip, split where it narrows, meet with no line between them: one area again...
    if strips > 0 {
        let mut parent: Vec<u32> = (0..next).collect();
        fn root(parent: &mut [u32], mut a: u32) -> u32 {
            while parent[a as usize] != a {
                parent[a as usize] = parent[parent[a as usize] as usize];
                a = parent[a as usize];
            }
            a
        }
        for k in 0..n {
            if ink[k] || labels[k] < strips {
                continue;
            }
            for m in [k + 1, k + pw] {
                if m < n && !ink[m] && labels[m] >= strips && labels[m] != labels[k] {
                    let (a, b) = (root(&mut parent, labels[k]), root(&mut parent, labels[m]));
                    parent[a.max(b) as usize] = a.min(b);
                }
            }
        }
        for k in 0..n {
            if labels[k] >= strips {
                labels[k] = root(&mut parent, labels[k]);
            }
        }
        // ...and a strip that opens onto an area is part of the one it shares most border with:
        // cut once where it narrows, as a closed gap is, not again where that area stopped growing.
        let mut border: std::collections::HashMap<(u32, u32), usize> = std::collections::HashMap::new();
        for k in 0..n {
            if ink[k] {
                continue;
            }
            for m in [k + 1, k + pw] {
                if m < n && !ink[m] && labels[m] != labels[k] && labels[m] != 0 && labels[k] != 0 {
                    let (a, b) = (labels[k], labels[m]);
                    if a >= strips && b < strips {
                        *border.entry((a, b)).or_default() += 1;
                    } else if b >= strips && a < strips {
                        *border.entry((b, a)).or_default() += 1;
                    }
                }
            }
        }
        let mut into: std::collections::HashMap<u32, (u32, usize)> = std::collections::HashMap::new();
        for (&(strip, area), &len) in &border {
            let best = into.entry(strip).or_insert((area, len));
            if len > best.1 || (len == best.1 && area < best.0) {
                *best = (area, len);
            }
        }
        for label in labels.iter_mut() {
            if let Some(&(area, _)) = into.get(label) {
                *label = area;
            }
        }
    }
    for k in 0..n {
        if labels[k] == 0 && !ink[k] {
            let mut found = vec![k];
            labels[k] = next;
            let mut at = 0;
            while at < found.len() {
                for m in near(found[at], pw, n) {
                    if labels[m] == 0 && !ink[m] {
                        labels[m] = next;
                        found.push(m);
                    }
                }
                at += 1;
            }
            next += 1;
        }
    }
    // Under the lines: the nearest area's colour.
    let mut queue: VecDeque<usize> = (0..n).filter(|&k| labels[k] != 0).collect();
    while let Some(k) = queue.pop_front() {
        for m in near(k, pw, n) {
            if labels[m] == 0 {
                labels[m] = labels[k];
                queue.push_back(m);
            }
        }
    }
    let mut out = vec![0u8; w * h * 4];
    for y in 0..h {
        for x in 0..w {
            let label = labels[(y + 1) * pw + x + 1];
            if label > OUTSIDE {
                let o = (y * w + x) * 4;
                out[o..o + 3].copy_from_slice(&colour(label));
                out[o + 3] = 255;
            }
        }
    }
    out
}
