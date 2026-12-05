//! `matte` engine: a model that says how much of each pixel is the subject; the rest turns
//! clear. Only the painted box goes in, squeezed into the model's square.

use std::io::Cursor;
use tract_onnx::prelude::*;

/// `rgba` with its alpha cut to the model's mask. `mean` and `std` normalise each channel.
pub fn run(model: &[u8], rgba: &[u8], w: usize, h: usize, side: usize, mean: [f32; 3], std: [f32; 3]) -> TractResult<Vec<u8>> {
    let plan = tract_onnx::onnx()
        .model_for_read(&mut Cursor::new(model))?
        .with_input_fact(0, f32::fact([1, 3, side, side]).into())?
        .into_optimized()?
        .into_runnable()?;
    // A clear margin would make the picture's own rectangle look like the subject.
    let (mut left, mut top, mut right, mut bottom) = (w, h, 0, 0);
    for (n, p) in rgba.chunks_exact(4).enumerate() {
        if p[3] > 0 {
            let (x, y) = (n % w, n / w);
            (left, top, right, bottom) = (left.min(x), top.min(y), right.max(x + 1), bottom.max(y + 1));
        }
    }
    if right == 0 {
        return Ok(rgba.to_vec());
    }
    let (bw, bh) = (right - left, bottom - top);
    let mut input = vec![0f32; 3 * side * side];
    for j in 0..side {
        let (y0, y1) = (j * bh / side, ((j + 1) * bh / side).max(j * bh / side + 1).min(bh));
        for i in 0..side {
            let (x0, x1) = (i * bw / side, ((i + 1) * bw / side).max(i * bw / side + 1).min(bw));
            let mut sum = [0f32; 3];
            for y in y0..y1 {
                for x in x0..x1 {
                    let k = ((top + y) * w + left + x) * 4;
                    let p = &rgba[k..k + 4];
                    let a = p[3] as f32 / 255.0;
                    for c in 0..3 {
                        sum[c] += p[c] as f32 / 255.0 * a + (1.0 - a); // clear reads as white
                    }
                }
            }
            let count = ((y1 - y0) * (x1 - x0)) as f32;
            for c in 0..3 {
                input[c * side * side + j * side + i] = (sum[c] / count - mean[c]) / std[c];
            }
        }
    }
    let out = plan.run(tvec!(Tensor::from_shape(&[1, 3, side, side], &input)?.into()))?;
    let view = out[0].to_plain_array_view::<f32>()?;
    let mask = view.as_slice().filter(|m| m.len() == side * side).ok_or_else(|| TractError::msg("not a mask"))?;
    let low = mask.iter().copied().fold(f32::MAX, f32::min);
    let span = (mask.iter().copied().fold(f32::MIN, f32::max) - low).max(1e-6);
    let mut result = rgba.to_vec();
    let at = |v: usize, n: usize| -> (usize, usize, f32) {
        let s = ((v as f32 + 0.5) * side as f32 / n as f32 - 0.5).clamp(0.0, (side - 1) as f32);
        (s as usize, (s as usize + 1).min(side - 1), s.fract())
    };
    for y in 0..bh {
        let (y0, y1, fy) = at(y, bh);
        for x in 0..bw {
            let (x0, x1, fx) = at(x, bw);
            let m = |x: usize, y: usize| (mask[y * side + x] - low) / span;
            let upper = m(x0, y0) * (1.0 - fx) + m(x1, y0) * fx;
            let lower = m(x0, y1) * (1.0 - fx) + m(x1, y1) * fx;
            let alpha = &mut result[((top + y) * w + left + x) * 4 + 3];
            *alpha = (*alpha as f32 * (upper * (1.0 - fy) + lower * fy)).round() as u8;
        }
    }
    Ok(result)
}
