//! `flats` engine: every area closed by the lines filled with a colour of its own, to repaint
//! with the bucket. No model.

use std::collections::VecDeque;

const OUTSIDE: u32 = 1;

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

/// RGBA flats the size of `px`. Gaps in the lines up to about twice `gap` pixels are closed;
/// what reaches the picture's edge stays clear.
pub fn run(px: &[u8], w: usize, h: usize, gap: usize) -> Vec<u8> {
    let (pw, ph) = (w + 2, h + 2); // a rim round the picture, so the outside is one area
    let n = pw * ph;
    let mut ink = vec![false; n];
    for y in 0..h {
        for x in 0..w {
            ink[(y + 1) * pw + x + 1] = is_ink(&px[(y * w + x) * 4..(y * w + x) * 4 + 4]);
        }
    }
    // Lines thickened by `gap`, so what leaks through a small opening is cut off.
    let mut reach = vec![usize::MAX; n];
    let mut queue: VecDeque<usize> = (0..n).filter(|&k| ink[k]).collect();
    for &k in &queue {
        reach[k] = 0;
    }
    while let Some(k) = queue.pop_front() {
        if reach[k] >= gap {
            continue;
        }
        for m in near(k, pw, n) {
            if reach[m] == usize::MAX {
                reach[m] = reach[k] + 1;
                queue.push_back(m);
            }
        }
    }
    let mut labels = vec![0u32; n];
    let mut next = OUTSIDE;
    let mut flood = |start: usize, labels: &mut Vec<u32>, open: &dyn Fn(usize) -> bool| {
        let mut found = vec![start];
        labels[start] = next;
        let mut at = 0;
        while at < found.len() {
            for m in near(found[at], pw, n) {
                if labels[m] == 0 && open(m) {
                    labels[m] = next;
                    found.push(m);
                }
            }
            at += 1;
        }
        next += 1;
    };
    flood(0, &mut labels, &|m| !ink[m]);
    // The outside keeps only what the thickened lines leave reachable from the rim.
    for k in 0..n {
        if labels[k] == OUTSIDE && reach[k] != usize::MAX {
            labels[k] = 0;
        }
    }
    let mut seen = vec![false; n];
    seen[0] = true;
    let mut rim = vec![0usize];
    while let Some(k) = rim.pop() {
        for m in near(k, pw, n) {
            if !seen[m] && labels[m] == OUTSIDE {
                seen[m] = true;
                rim.push(m);
            }
        }
    }
    for k in 0..n {
        if !seen[k] {
            labels[k] = 0;
        }
    }
    for k in 0..n {
        if labels[k] == 0 && reach[k] == usize::MAX {
            flood(k, &mut labels, &|m| reach[m] == usize::MAX);
        }
    }
    // Back out to the lines and under them; areas the thickening swallowed whole get their own.
    let grow = |labels: &mut Vec<u32>, open: &dyn Fn(usize) -> bool| {
        let mut queue: VecDeque<usize> = (0..n).filter(|&k| labels[k] != 0).collect();
        while let Some(k) = queue.pop_front() {
            for m in near(k, pw, n) {
                if labels[m] == 0 && open(m) {
                    labels[m] = labels[k];
                    queue.push_back(m);
                }
            }
        }
    };
    grow(&mut labels, &|m| !ink[m]);
    for k in 0..n {
        if labels[k] == 0 && !ink[k] {
            flood(k, &mut labels, &|m| !ink[m]);
        }
    }
    grow(&mut labels, &|_| true);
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
