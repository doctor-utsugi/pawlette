//! `line_art` engine: a whole-picture model (informative-drawings' generator) that gives the
//! lines of a drawing or a photo as dark on white. It normalises over the whole picture, so it
//! runs once on a copy no longer than `side`, never in tiles.

use std::io::Cursor;
use tract_onnx::prelude::*;

/// `rgba` (on white paper) as grey lines on white, opaque, at its own size.
pub fn run(model: &[u8], rgba: &[u8], w: usize, h: usize, side: usize) -> TractResult<Vec<u8>> {
    let f = (side as f32 / w.max(h) as f32).min(1.0);
    // Two halvings and two doublings inside: the sides must divide by 4.
    let (mw, mh) = (((w as f32 * f).round() as usize / 4).max(1) * 4, ((h as f32 * f).round() as usize / 4).max(1) * 4);
    let plan = tract_onnx::onnx()
        .model_for_read(&mut Cursor::new(model))?
        .with_input_fact(0, f32::fact([1, 3, mh, mw]).into())?
        .into_optimized()?
        .into_runnable()?;
    let mut input = vec![0f32; 3 * mw * mh];
    for j in 0..mh {
        let (y0, y1) = (j * h / mh, ((j + 1) * h / mh).max(j * h / mh + 1).min(h));
        for i in 0..mw {
            let (x0, x1) = (i * w / mw, ((i + 1) * w / mw).max(i * w / mw + 1).min(w));
            let mut sum = [0f32; 3];
            for y in y0..y1 {
                for x in x0..x1 {
                    let p = &rgba[(y * w + x) * 4..(y * w + x) * 4 + 4];
                    let a = p[3] as f32 / 255.0;
                    for c in 0..3 {
                        sum[c] += p[c] as f32 / 255.0 * a + (1.0 - a);
                    }
                }
            }
            let count = ((y1 - y0) * (x1 - x0)) as f32;
            for c in 0..3 {
                input[c * mw * mh + j * mw + i] = sum[c] / count;
            }
        }
    }
    let out = plan.run(tvec!(Tensor::from_shape(&[1, 3, mh, mw], &input)?.into()))?;
    let view = out[0].to_plain_array_view::<f32>()?;
    let grey = view.as_slice().filter(|g| g.len() == mw * mh).ok_or_else(|| TractError::msg("not one grey plane"))?;
    let at = |v: usize, n: usize, m: usize| -> (usize, usize, f32) {
        let s = ((v as f32 + 0.5) * m as f32 / n as f32 - 0.5).clamp(0.0, (m - 1) as f32);
        (s as usize, (s as usize + 1).min(m - 1), s.fract())
    };
    let mut result = vec![255u8; w * h * 4];
    for y in 0..h {
        let (y0, y1, fy) = at(y, h, mh);
        for x in 0..w {
            let (x0, x1, fx) = at(x, w, mw);
            let g = |x: usize, y: usize| grey[y * mw + x];
            let v = (g(x0, y0) * (1.0 - fx) + g(x1, y0) * fx) * (1.0 - fy) + (g(x0, y1) * (1.0 - fx) + g(x1, y1) * fx) * fy;
            let b = (v * 255.0).round().clamp(0.0, 255.0) as u8;
            result[(y * w + x) * 4..(y * w + x) * 4 + 3].fill(b);
        }
    }
    Ok(result)
}
