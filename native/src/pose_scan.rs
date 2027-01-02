//! Pose from a photo, on the device: MediaPipe's BlazePose (Apache 2.0) as ONNX, run by tract.
//! The detector finds hips and crown; the landmark model, on a square turned upright round them, the 33 points.

use std::io::Cursor;
use tract_onnx::prelude::*;

type Plan = Arc<TypedRunnableModel>;

pub struct Scanner {
    det: Plan,
    lm: Plan,
    anchors: Vec<[f32; 2]>,
}

pub struct Pose {
    pub score: f32,
    pub image: Vec<[f32; 3]>, // x, y in the photo's pixels, visibility 0..1
    pub world: Vec<[f32; 3]>, // metres, origin between the hips, x right, y down, z away from the camera
}

const DET: usize = 224;
const LM: usize = 256;
const FRAMINGS: [f32; 5] = [1.0, 1.5, 1.25, 0.85, 0.7]; // of the photo's longest side
const SURE: f32 = 0.95;

fn plan(bytes: &[u8], side: usize) -> TractResult<Plan> {
    tract_onnx::onnx()
        .model_for_read(&mut Cursor::new(bytes))?
        .with_input_fact(0, f32::fact([1, side, side, 3]).into())?
        .into_optimized()?
        .into_runnable()
}

/// The detector's SSD anchors: 28x28 cells of 2 at stride 8, 14x14 of 2, 7x7 of 6.
fn anchors() -> Vec<[f32; 2]> {
    let mut out = Vec::with_capacity(2254);
    for (stride, per) in [(8, 2), (16, 2), (32, 6)] {
        let n = DET / stride;
        for y in 0..n {
            for x in 0..n {
                for _ in 0..per {
                    out.push([(x as f32 + 0.5) / n as f32, (y as f32 + 0.5) / n as f32]);
                }
            }
        }
    }
    out
}

/// A square of `size` px round (cx, cy), turned by `rot`, as side x side of `scale * v + shift`;
/// shrinking, each pixel averages n x n samples (one bilinear sample a pixel aliases).
fn sample(rgb: &[u8], w: usize, h: usize, cx: f32, cy: f32, size: f32, rot: f32, side: usize, scale: f32, shift: f32) -> Tensor {
    let (c, s) = (rot.cos(), rot.sin());
    let mut out = vec![0f32; side * side * 3];
    let px = |x: i64, y: i64, k: usize| -> f32 {
        if x < 0 || y < 0 || x >= w as i64 || y >= h as i64 { 0.0 } else { rgb[(y as usize * w + x as usize) * 3 + k] as f32 }
    };
    let n = (size / side as f32).ceil().clamp(1.0, 6.0) as usize;
    let weight = scale / (n * n) as f32;
    for j in 0..side {
        for i in 0..side {
            let mut sum = [0f32; 3];
            for sj in 0..n {
                for si in 0..n {
                    let gx = (i as f32 + (si as f32 + 0.5) / n as f32) / side as f32 - 0.5;
                    let gy = (j as f32 + (sj as f32 + 0.5) / n as f32) / side as f32 - 0.5;
                    let x = cx + (gx * c - gy * s) * size - 0.5;
                    let y = cy + (gx * s + gy * c) * size - 0.5;
                    let (x0, y0) = (x.floor(), y.floor());
                    let (fx, fy) = (x - x0, y - y0);
                    let (x0, y0) = (x0 as i64, y0 as i64);
                    for k in 0..3 {
                        sum[k] += px(x0, y0, k) * (1.0 - fx) * (1.0 - fy) + px(x0 + 1, y0, k) * fx * (1.0 - fy)
                            + px(x0, y0 + 1, k) * (1.0 - fx) * fy + px(x0 + 1, y0 + 1, k) * fx * fy;
                    }
                }
            }
            for k in 0..3 {
                out[(j * side + i) * 3 + k] = sum[k] * weight + shift;
            }
        }
    }
    tract_ndarray::Array4::from_shape_vec((1, side, side, 3), out).unwrap().into_tensor()
}

/// MediaPipe's square round a body: on the hips, 2.5 times the reach to the crown, crown up.
fn square(hips: [f32; 2], crown: [f32; 2]) -> (f32, f32, f32, f32) {
    let (dx, dy) = (crown[0] - hips[0], crown[1] - hips[1]);
    let size = 2.0 * dx.hypot(dy) * 1.25;
    let mut rot = std::f32::consts::FRAC_PI_2 - (-dy).atan2(dx);
    rot = (rot + std::f32::consts::PI).rem_euclid(std::f32::consts::TAU) - std::f32::consts::PI;
    (hips[0], hips[1], size, rot)
}

/// Two sure poses with the head and both hips in the same places, within a fifth of the trunk.
fn agree(a: &Pose, b: &Pose) -> bool {
    let apart = |p: &[f32; 3], q: &[f32; 3]| (p[0] - q[0]).hypot(p[1] - q[1]);
    let near = 0.2 * apart(&a.image[0], &a.image[23]).min(apart(&b.image[0], &b.image[23]));
    a.score > SURE && b.score > SURE && [0, 23, 24].iter().all(|&k| apart(&a.image[k], &b.image[k]) < near)
}

fn sigmoid(v: f32) -> f32 {
    1.0 / (1.0 + (-v.clamp(-80.0, 80.0)).exp())
}

impl Scanner {
    pub fn new(det: &[u8], lm: &[u8]) -> TractResult<Scanner> {
        Ok(Scanner { det: plan(det, DET)?, lm: plan(lm, LM)?, anchors: anchors() })
    }

    /// The most certain person's hips and crown in a square of `side` px round the photo's middle, if any.
    fn detect(&self, rgb: &[u8], w: usize, h: usize, side: f32) -> TractResult<Option<([f32; 2], [f32; 2])>> {
        let input = sample(rgb, w, h, w as f32 / 2.0, h as f32 / 2.0, side, 0.0, DET, 1.0 / 127.5, -1.0);
        let out = self.det.run(tvec!(input.into()))?;
        let (boxes, scores) = if out[0].shape()[2] == 12 { (&out[0], &out[1]) } else { (&out[1], &out[0]) };
        let boxes = boxes.try_as_plain_ram()?.as_slice::<f32>()?.to_vec();
        let scores = scores.try_as_plain_ram()?.as_slice::<f32>()?.to_vec();
        let best = (0..scores.len()).max_by(|&a, &b| scores[a].total_cmp(&scores[b]));
        let Some(i) = best.filter(|&i| sigmoid(scores[i]) > 0.5) else { return Ok(None) };
        let point = |k: usize| -> [f32; 2] {
            let r = &boxes[i * 12..i * 12 + 12];
            let nx = r[4 + 2 * k] / DET as f32 + self.anchors[i][0];
            let ny = r[5 + 2 * k] / DET as f32 + self.anchors[i][1];
            [(nx - 0.5) * side + w as f32 / 2.0, (ny - 0.5) * side + h as f32 / 2.0]
        };
        Ok(Some((point(0), point(1))))
    }

    fn landmarks(&self, rgb: &[u8], w: usize, h: usize, (cx, cy, size, rot): (f32, f32, f32, f32)) -> TractResult<Pose> {
        let input = sample(rgb, w, h, cx, cy, size, rot, LM, 1.0 / 255.0, 0.0);
        let out = self.lm.run(tvec!(input.into()))?;
        let by_len = |n: usize| out.iter().find(|t| t.len() == n).map(|t| t.try_as_plain_ram().and_then(|v| v.as_slice::<f32>().map(|s| s.to_vec())));
        let points = by_len(195).ok_or_else(|| TractError::msg("no landmarks"))??;
        let world = by_len(117).ok_or_else(|| TractError::msg("no world landmarks"))??;
        let score = by_len(1).ok_or_else(|| TractError::msg("no score"))??[0];
        let (c, s) = (rot.cos(), rot.sin());
        let mut pose = Pose { score, image: Vec::with_capacity(39), world: Vec::with_capacity(39) };
        for k in 0..39 {
            let p = &points[k * 5..k * 5 + 5];
            let (gx, gy) = (p[0] / LM as f32 - 0.5, p[1] / LM as f32 - 0.5);
            pose.image.push([cx + (gx * c - gy * s) * size, cy + (gx * s + gy * c) * size, sigmoid(p[3])]);
            let q = &world[k * 3..k * 3 + 3];
            pose.world.push([q[0] * c - q[1] * s, q[0] * s + q[1] * c, q[2]]);  // the crop's turn undone
        }
        Ok(pose)
    }

    /// The clearest person's pose in an RGB photo. Who fills the photo, or hides their face, is often
    /// missed in one framing and plain in the next; things take a sure score too, but elsewhere in
    /// each framing. So two that agree are a person, and with none the plain framing's answer stands.
    pub fn scan(&self, rgb: &[u8], w: usize, h: usize) -> TractResult<Pose> {
        let mut seen: Vec<Pose> = Vec::new();
        for k in FRAMINGS {
            let pose = self.scan_framed(rgb, w, h, k)?;
            if let Some(i) = seen.iter().position(|o| agree(o, &pose)) {
                return Ok(if seen[i].score > pose.score { seen.swap_remove(i) } else { pose });
            }
            seen.push(pose);
        }
        Ok(seen.swap_remove(0))
    }

    /// The pose seen in a square `k` times the photo's longest side; the whole square searched when
    /// the detector finds no one (a figure too small for it, or cut off).
    fn scan_framed(&self, rgb: &[u8], w: usize, h: usize, k: f32) -> TractResult<Pose> {
        let side = w.max(h) as f32 * k;
        if let Some((hips, crown)) = self.detect(rgb, w, h, side)? {
            return self.landmarks(rgb, w, h, square(hips, crown));
        }
        let first = self.landmarks(rgb, w, h, (w as f32 / 2.0, h as f32 / 2.0, side, 0.0))?;
        let at = |k: usize| [first.image[k][0], first.image[k][1]];
        self.landmarks(rgb, w, h, square(at(33), at(34)))
    }
}


/// The same for a hand (MediaPipe's palm detector and hand landmarks): the palm's box, turned
/// wrist to middle knuckle and grown 2.6 times towards the fingers, cropped for the 21 points.
pub struct HandScanner {
    det: Plan,
    lm: Plan,
    anchors: Vec<[f32; 2]>,
}

pub struct Hand {
    pub score: f32,
    pub right: f32, // over 0.5: a right hand, in a photo that is not mirrored
    pub image: Vec<[f32; 3]>,
    pub world: Vec<[f32; 3]>,
}

const PALM: usize = 192;
const HAND: usize = 224;

impl HandScanner {
    pub fn new(det: &[u8], lm: &[u8]) -> TractResult<HandScanner> {
        let mut anchors = Vec::with_capacity(2016);
        for (stride, per) in [(8, 2), (16, 6)] {
            let n = PALM / stride;
            for y in 0..n {
                for x in 0..n {
                    for _ in 0..per {
                        anchors.push([(x as f32 + 0.5) / n as f32, (y as f32 + 0.5) / n as f32]);
                    }
                }
            }
        }
        Ok(HandScanner { det: plan(det, PALM)?, lm: plan(lm, HAND)?, anchors })
    }

    pub fn scan(&self, rgb: &[u8], w: usize, h: usize) -> TractResult<Option<Hand>> {
        let side = w.max(h) as f32;
        let input = sample(rgb, w, h, w as f32 / 2.0, h as f32 / 2.0, side, 0.0, PALM, 1.0 / 255.0, 0.0);
        let out = self.det.run(tvec!(input.into()))?;
        let (boxes, scores) = if out[0].shape()[2] == 18 { (&out[0], &out[1]) } else { (&out[1], &out[0]) };
        let boxes = boxes.try_as_plain_ram()?.as_slice::<f32>()?.to_vec();
        let scores = scores.try_as_plain_ram()?.as_slice::<f32>()?.to_vec();
        let Some(i) = (0..scores.len()).max_by(|&a, &b| scores[a].total_cmp(&scores[b])).filter(|&i| sigmoid(scores[i]) > 0.5) else {
            return Ok(None);
        };
        let r = &boxes[i * 18..i * 18 + 18];
        let to_px = |nx: f32, ny: f32| [(nx - 0.5) * side + w as f32 / 2.0, (ny - 0.5) * side + h as f32 / 2.0];
        let at = |k: usize| to_px(r[4 + 2 * k] / PALM as f32 + self.anchors[i][0], r[5 + 2 * k] / PALM as f32 + self.anchors[i][1]);
        let centre = to_px(r[0] / PALM as f32 + self.anchors[i][0], r[1] / PALM as f32 + self.anchors[i][1]);
        let (bw, bh) = (r[2] / PALM as f32 * side, r[3] / PALM as f32 * side);
        let (wrist, knuckle) = (at(0), at(2));
        let (_, _, _, rot) = square(wrist, knuckle);
        let (c, s) = (rot.cos(), rot.sin());
        let (cx, cy) = (centre[0] + 0.5 * bh * s, centre[1] - 0.5 * bh * c);  // half the palm on towards the fingers
        let size = bw.max(bh) * 2.6;
        let crop = sample(rgb, w, h, cx, cy, size, rot, HAND, 1.0 / 255.0, 0.0);
        let out = self.lm.run(tvec!(crop.into()))?;
        let mut sized = out.iter().filter(|t| t.len() == 63).map(|t| t.try_as_plain_ram().and_then(|v| v.as_slice::<f32>().map(|s| s.to_vec())));
        let points = sized.next().ok_or_else(|| TractError::msg("no hand points"))??;
        let world = sized.next().ok_or_else(|| TractError::msg("no hand world points"))??;
        let mut ones = out.iter().filter(|t| t.len() == 1).map(|t| t.try_as_plain_ram().and_then(|v| v.as_slice::<f32>().map(|s| s[0])));
        let score = ones.next().ok_or_else(|| TractError::msg("no hand score"))??;
        let right = ones.next().ok_or_else(|| TractError::msg("no handedness"))??;
        let mut hand = Hand { score, right, image: Vec::with_capacity(21), world: Vec::with_capacity(21) };
        for k in 0..21 {
            let (gx, gy) = (points[k * 3] / HAND as f32 - 0.5, points[k * 3 + 1] / HAND as f32 - 0.5);
            hand.image.push([cx + (gx * c - gy * s) * size, cy + (gx * s + gy * c) * size, 1.0]);
            let q = &world[k * 3..k * 3 + 3];
            hand.world.push([q[0] * c - q[1] * s, q[0] * s + q[1] * c, q[2]]);
        }
        Ok(Some(hand))
    }
}
