//! `local_ai` engine, "erase": MI-GAN's network fills the marked pixels from what surrounds
//! them. The picture and its mask come in at the model's 512 px square.

use std::io::Cursor;
use tract_onnx::prelude::*;

pub const SIDE: usize = 512;

/// `rgba` with the pixels where `mask` is non-zero painted over. Alpha comes out opaque.
pub fn run(model: &[u8], rgba: &[u8], mask: &[u8]) -> TractResult<Vec<u8>> {
    let n = SIDE * SIDE;
    let plan = tract_onnx::onnx()
        .model_for_read(&mut Cursor::new(model))?
        .with_input_fact(0, f32::fact([1, 4, SIDE, SIDE]).into())?
        .into_optimized()?
        .into_runnable()?;
    let mut input = vec![0f32; 4 * n];
    for i in 0..n {
        let known = if mask[i] > 0 { 0.0 } else { 1.0 };
        input[i] = known - 0.5;
        for c in 0..3 {
            input[(c + 1) * n + i] = (rgba[i * 4 + c] as f32 / 127.5 - 1.0) * known;
        }
    }
    let out = plan.run(tvec!(Tensor::from_shape(&[1, 4, SIDE, SIDE], &input)?.into()))?;
    let view = out[0].to_plain_array_view::<f32>()?;
    let drawn = view.as_slice().filter(|m| m.len() == 3 * n).ok_or_else(|| TractError::msg("not a picture"))?;
    let mut result = rgba.to_vec();
    for c in 0..3 {
        let net = |i: usize| (drawn[c * n + i] * 0.5 + 0.5) * 255.0;
        let off: Vec<Option<f32>> = (0..n).map(|i| (mask[i] == 0).then(|| rgba[i * 4 + c] as f32 - net(i))).collect();
        let off = spread(&off, SIDE);
        for i in 0..n {
            if mask[i] > 0 {
                result[i * 4 + c] = (net(i) + off[i]).round().clamp(0.0, 255.0) as u8;
            }
        }
    }
    for i in 0..n {
        result[i * 4 + 3] = 255;
    }
    Ok(result)
}

/// Fills the unknown cells of a square grid smoothly from the known ones (pull-push).
/// The network's colours drift a little; this carries the drift at the edge into the hole.
fn spread(known: &[Option<f32>], side: usize) -> Vec<f32> {
    if side == 1 {
        return vec![known[0].unwrap_or(0.0)];
    }
    let half = side / 2;
    let coarse: Vec<Option<f32>> = (0..half * half)
        .map(|k| {
            let at = (k / half) * 2 * side + (k % half) * 2;
            let found: Vec<f32> = [at, at + 1, at + side, at + side + 1].iter().filter_map(|&i| known[i]).collect();
            (!found.is_empty()).then(|| found.iter().sum::<f32>() / found.len() as f32)
        })
        .collect();
    let coarse = spread(&coarse, half);
    let mut full: Vec<f32> = (0..side * side).map(|i| known[i].unwrap_or(coarse[(i / side / 2) * half + (i % side) / 2])).collect();
    for _ in 0..4 {
        for i in (0..side * side).filter(|&i| known[i].is_none()) {
            let (x, y) = (i % side, i / side);
            let sum = full[y * side + x.saturating_sub(1)] + full[y * side + (x + 1).min(side - 1)]
                + full[y.saturating_sub(1) * side + x] + full[(y + 1).min(side - 1) * side + x];
            full[i] = sum / 4.0;
        }
    }
    full
}
