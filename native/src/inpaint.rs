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
    for i in (0..n).filter(|&i| mask[i] > 0) {
        for c in 0..3 {
            result[i * 4 + c] = ((drawn[c * n + i] * 0.5 + 0.5) * 255.0).round().clamp(0.0, 255.0) as u8;
        }
    }
    for i in 0..n {
        result[i * 4 + 3] = 255;
    }
    Ok(result)
}
