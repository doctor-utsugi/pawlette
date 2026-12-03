//! Photoshop's .psd, read: each pixel layer with its name, place, opacity,
//! blend mode, visibility and clipping, 8 bits per channel, RGB. Group
//! folders come in as folders (nested too: each layer says which folder
//! holds it); adjustment and text layers come in as the pixels Photoshop
//! stored for them.
//! Layout after Adobe's "Photoshop File Format Specification".

pub struct Layer {
    pub name: String,
    pub left: i32,
    pub top: i32,
    pub width: u32,
    pub height: u32,
    pub rgba: Vec<u8>,
    pub opacity: f32,
    pub blend: &'static str,
    pub visible: bool,
    pub clipped: bool,
    pub is_folder: bool, // a group: no pixels; the layers just before it (bottom first) are in it
    pub folder: i32,     // the index (in `layers`) of the folder holding this one, or -1
}

pub struct Doc {
    pub width: u32,
    pub height: u32,
    pub layers: Vec<Layer>, // bottom first
    pub notes: Vec<String>,
}

struct Reader<'a> {
    b: &'a [u8],
    at: usize,
}

impl<'a> Reader<'a> {
    fn need(&self, n: usize) -> Result<(), String> {
        if self.at + n > self.b.len() { Err("the file ends early".into()) } else { Ok(()) }
    }
    fn bytes(&mut self, n: usize) -> Result<&'a [u8], String> {
        self.need(n)?;
        let s = &self.b[self.at..self.at + n];
        self.at += n;
        Ok(s)
    }
    fn u8(&mut self) -> Result<u8, String> { Ok(self.bytes(1)?[0]) }
    fn u16(&mut self) -> Result<u16, String> { let s = self.bytes(2)?; Ok(u16::from_be_bytes([s[0], s[1]])) }
    fn i16(&mut self) -> Result<i16, String> { Ok(self.u16()? as i16) }
    fn u32(&mut self) -> Result<u32, String> { let s = self.bytes(4)?; Ok(u32::from_be_bytes([s[0], s[1], s[2], s[3]])) }
    fn i32(&mut self) -> Result<i32, String> { Ok(self.u32()? as i32) }
}

fn blend_of(key: &[u8]) -> &'static str {
    match key {
        b"mul " => "multiply",
        b"scrn" => "screen",
        b"over" => "overlay",
        b"lddg" => "add",
        b"lgCl" => "lighter_color",
        b"dkCl" => "darker_color",
        b"fsub" => "subtract",
        b"fdiv" => "divide",
        b"smud" => "exclusion",
        b"vLit" => "vivid_light",
        b"lLit" => "linear_light",
        b"pLit" => "pin_light",
        b"hMix" => "hard_mix",
        b"dark" => "darken",
        b"lite" => "lighten",
        b"idiv" => "color_burn",
        b"div " => "color_dodge",
        b"lbrn" => "linear_burn",
        b"sLit" => "soft_light",
        b"hLit" => "hard_light",
        b"diff" => "difference",
        b"hue " => "hue",
        b"sat " => "saturation",
        b"colr" => "color",
        b"lum " => "luminosity",
        b"pass" => "pass_through", // on a folder: its layers blend straight with what is below
        _ => "normal",
    }
}

struct Record {
    name: String,
    top: i32,
    left: i32,
    bottom: i32,
    right: i32,
    channels: Vec<(i16, u32)>,
    blend: &'static str,
    opacity: u8,
    clipped: bool,
    visible: bool,
    divider: u32, // lsct: 0 a plain layer, 1-2 a folder's start, 3 its end
}

pub fn read(b: &[u8]) -> Result<Doc, String> {
    let mut r = Reader { b, at: 0 };
    if r.bytes(4)? != b"8BPS" {
        return Err("not a Photoshop file".into());
    }
    let version = r.u16()?;
    if version != 1 {
        return Err("large documents (.psb) are not read".into());
    }
    r.bytes(6)?;
    let _channels = r.u16()?;
    let height = r.u32()?;
    let width = r.u32()?;
    let depth = r.u16()?;
    let mode = r.u16()?;
    if depth != 8 && depth != 16 {
        return Err(format!("{depth} bits per channel: 8 and 16 are read"));
    }
    let bps = depth as usize / 8; // bytes a sample; 16-bit samples keep their high byte
    if mode != 3 && mode != 1 {
        return Err("only RGB and greyscale documents are read".into());
    }
    let grey = mode == 1; // one channel, 0, for all three
    let skip = r.u32()? as usize; // colour mode data
    r.bytes(skip)?;
    let skip = r.u32()? as usize; // image resources
    r.bytes(skip)?;
    let _lmi = r.u32()?;
    let info_len = r.u32()? as usize;
    let mut notes = Vec::new();
    if info_len == 0 {
        return Ok(Doc { width, height, layers: Vec::new(), notes: vec!["no layers: only the flattened picture".into()] });
    }
    let count = (r.i16()? as i32).unsigned_abs() as usize;
    let mut records = Vec::with_capacity(count);
    for _ in 0..count {
        let (top, left, bottom, right) = (r.i32()?, r.i32()?, r.i32()?, r.i32()?);
        let n = r.u16()? as usize;
        let mut channels = Vec::with_capacity(n);
        for _ in 0..n {
            channels.push((r.i16()?, r.u32()?));
        }
        if r.bytes(4)? != b"8BIM" {
            return Err("a layer record is damaged".into());
        }
        let blend = blend_of(r.bytes(4)?);
        let opacity = r.u8()?;
        let clipped = r.u8()? == 1;
        let flags = r.u8()?;
        r.u8()?;
        let extra = r.u32()? as usize;
        let end = r.at + extra;
        r.need(extra)?;
        let mask = r.u32()? as usize;
        r.bytes(mask)?;
        let ranges = r.u32()? as usize;
        r.bytes(ranges)?;
        let len = r.u8()? as usize;
        let mut name = String::from_utf8_lossy(r.bytes(len)?).to_string();
        let pad = (4 - (len + 1) % 4) % 4;
        r.bytes(pad)?;
        let mut divider = 0;
        // Additional layer information: the Unicode name, folder markers.
        while r.at + 12 <= end {
            let sig = r.bytes(4)?;
            if sig != b"8BIM" && sig != b"8B64" {
                break;
            }
            let key: [u8; 4] = r.bytes(4)?.try_into().unwrap();
            let len = r.u32()? as usize;
            let start = r.at;
            r.need(len)?;
            match &key {
                b"luni" if len >= 4 => {
                    let chars = r.u32()? as usize;
                    let raw = r.bytes((chars * 2).min(len - 4))?;
                    let units: Vec<u16> = raw.chunks_exact(2).map(|c| u16::from_be_bytes([c[0], c[1]])).collect();
                    name = String::from_utf16_lossy(&units).trim_end_matches('\0').to_string();
                }
                b"lsct" | b"lsdk" if len >= 4 => divider = r.u32()?,
                _ => {}
            }
            r.at = start + len;
        }
        r.at = end;
        records.push(Record { name, top, left, bottom, right, channels, blend, opacity, clipped, visible: flags & 2 == 0, divider });
    }
    // The channel image data, layer by layer, channel by channel.
    let mut layers: Vec<Layer> = Vec::new();
    // Bottom first, a folder is its end marker, its layers, then its own
    // record: the layers met since a marker go in the folder that closes it.
    let mut open: Vec<Vec<usize>> = Vec::new();
    for rec in records {
        let w = (rec.right - rec.left).max(0) as usize;
        let h = (rec.bottom - rec.top).max(0) as usize;
        let mut rgba = vec![255u8; w * h * 4]; // no transparency channel: wholly opaque, as Photoshop shows it
        for &(id, len) in &rec.channels {
            let start = r.at;
            r.need(len as usize)?;
            let (cw, ch) = if id < -1 { (0, 0) } else { (w, h) }; // masks: their own size, not read
            if cw * ch > 0 && len >= 2 {
                let plane = channel(&mut r, cw, ch, bps, len as usize - 2)?;
                let slots: &[usize] = match id { 0 if grey => &[0, 1, 2], 0 => &[0], 1 => &[1], 2 => &[2], -1 => &[3], _ => &[] };
                for &slot in slots {
                    for (i, v) in plane.iter().enumerate() {
                        rgba[i * 4 + slot] = *v;
                    }
                }
            }
            r.at = start + len as usize;
        }
        if rec.divider == 3 {
            open.push(Vec::new());
            continue;
        }
        if rec.divider == 1 || rec.divider == 2 {
            let kids = open.pop().unwrap_or_default();
            let at = layers.len();
            for k in kids {
                layers[k].folder = at as i32;
            }
            layers.push(Layer {
                name: if rec.name.is_empty() { format!("Folder {}", at + 1) } else { rec.name },
                left: 0,
                top: 0,
                width: 0,
                height: 0,
                rgba: Vec::new(),
                opacity: rec.opacity as f32 / 255.0,
                blend: rec.blend,
                visible: rec.visible,
                clipped: false,
                is_folder: true,
                folder: -1,
            });
            if let Some(outer) = open.last_mut() {
                outer.push(at);
            }
            continue;
        }
        if w == 0 || h == 0 {
            continue;
        }
        if let Some(inner) = open.last_mut() {
            inner.push(layers.len());
        }
        layers.push(Layer {
            name: if rec.name.is_empty() { format!("Layer {}", layers.len() + 1) } else { rec.name },
            left: rec.left,
            top: rec.top,
            width: w as u32,
            height: h as u32,
            rgba,
            opacity: rec.opacity as f32 / 255.0,
            blend: rec.blend,
            visible: rec.visible,
            clipped: rec.clipped,
            is_folder: false,
            folder: -1,
        });
    }
    if !open.is_empty() {
        notes.push("a folder without its end came in open".to_string());
    }
    Ok(Doc { width, height, layers, notes })
}

/// One channel's plane: raw, or PackBits run-length encoded with a byte
/// count for each row first.
fn channel(r: &mut Reader, w: usize, h: usize, bps: usize, rest: usize) -> Result<Vec<u8>, String> {
    let compression = r.u16()?;
    let plane = match compression {
        0 => r.bytes(w * h * bps)?.to_vec(),
        1 => {
            let mut counts = Vec::with_capacity(h);
            for _ in 0..h {
                counts.push(r.u16()? as usize);
            }
            let mut out = Vec::with_capacity(w * h * bps);
            for n in counts {
                let row = r.bytes(n)?;
                let mut line = unpack_bits(row);
                line.resize(w * bps, 0);
                out.extend_from_slice(&line);
            }
            out
        }
        2 | 3 => {
            use std::io::Read;
            let mut plane = Vec::with_capacity(w * h * bps);
            flate2::read::ZlibDecoder::new(r.bytes(rest)?)
                .read_to_end(&mut plane)
                .map_err(|e| format!("a zip channel would not unpack ({e})"))?;
            plane.resize(w * h * bps, 0);
            if compression == 3 {
                // Prediction: every row holds the difference from the sample before it.
                for row in plane.chunks_exact_mut(w * bps) {
                    if bps == 1 {
                        for i in 1..w {
                            row[i] = row[i].wrapping_add(row[i - 1]);
                        }
                    } else {
                        for i in 1..w {
                            let before = u16::from_be_bytes([row[(i - 1) * 2], row[(i - 1) * 2 + 1]]);
                            let now = u16::from_be_bytes([row[i * 2], row[i * 2 + 1]]).wrapping_add(before);
                            row[i * 2..i * 2 + 2].copy_from_slice(&now.to_be_bytes());
                        }
                    }
                }
            }
            plane
        }
        c => return Err(format!("compression {c} is not known")),
    };
    Ok(if bps == 1 { plane } else { plane.chunks_exact(bps).map(|s| s[0]).collect() })
}

fn unpack_bits(src: &[u8]) -> Vec<u8> {
    let mut out = Vec::new();
    let mut i = 0;
    while i < src.len() {
        let n = src[i] as i8;
        i += 1;
        if n >= 0 {
            let len = n as usize + 1;
            out.extend_from_slice(&src[i..(i + len).min(src.len())]);
            i += len;
        } else if n != -128 {
            if i < src.len() {
                out.extend(std::iter::repeat_n(src[i], (1 - n as isize) as usize));
            }
            i += 1;
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn be16(o: &mut Vec<u8>, v: u16) { o.extend_from_slice(&v.to_be_bytes()); }
    fn be32(o: &mut Vec<u8>, v: u32) { o.extend_from_slice(&v.to_be_bytes()); }

    /// A 4x2 document with two layers: a red one, raw, half opaque and
    /// multiplied, named in Unicode; a 2x1 green one at (1, 1), RLE, hidden.
    fn sample() -> Vec<u8> {
        let mut o = Vec::new();
        o.extend_from_slice(b"8BPS");
        be16(&mut o, 1);
        o.extend_from_slice(&[0; 6]);
        be16(&mut o, 3);
        be32(&mut o, 2);
        be32(&mut o, 4);
        be16(&mut o, 8);
        be16(&mut o, 3);
        be32(&mut o, 0);
        be32(&mut o, 0);
        let mut recs = Vec::new();
        let mut data = Vec::new();
        // Layer 1: raw, 4x2, channels R G B A.
        for v in [0i32, 0, 2, 4] { be32(&mut recs, v as u32); }
        be16(&mut recs, 4);
        let plane = 8u32;
        for id in [0i16, 1, 2, -1] { be16(&mut recs, id as u16); be32(&mut recs, plane + 2); }
        recs.extend_from_slice(b"8BIMmul ");
        recs.extend_from_slice(&[128, 0, 0, 0]);
        let mut extra = Vec::new();
        be32(&mut extra, 0);
        be32(&mut extra, 0);
        extra.extend_from_slice(&[3, b'r', b'e', b'd']); // pascal, padded to 4
        extra.extend_from_slice(b"8BIMluni");
        be32(&mut extra, 4 + 2 * 3);
        be32(&mut extra, 3);
        for c in "Rot".encode_utf16() { be16(&mut extra, c); }
        extra.extend_from_slice(&[0, 0]); // pad the block to even
        be32(&mut recs, extra.len() as u32);
        recs.extend_from_slice(&extra);
        for v in [255u8, 0, 0, 200] {
            be16(&mut data, 0);
            data.extend_from_slice(&[v; 8]);
        }
        // Layer 2: RLE, 2x1 at (1,1), hidden.
        for v in [1i32, 1, 2, 3] { be32(&mut recs, v as u32); }
        be16(&mut recs, 3);
        // Each channel: compression, one row count, then a run of 2.
        for id in [0i16, 1, 2] { be16(&mut recs, id as u16); be32(&mut recs, 2 + 2 + 2); }
        recs.extend_from_slice(b"8BIMnorm");
        recs.extend_from_slice(&[255, 0, 2, 0]);
        let mut extra = Vec::new();
        be32(&mut extra, 0);
        be32(&mut extra, 0);
        extra.extend_from_slice(&[3, b'g', b'r', b'n']);
        be32(&mut recs, extra.len() as u32);
        recs.extend_from_slice(&extra);
        for v in [0u8, 255, 0] {
            be16(&mut data, 1);
            be16(&mut data, 2);
            data.extend_from_slice(&[0xFF, v]); // -1: repeat the next byte twice
        }
        let mut info = Vec::new();
        be16(&mut info, 2);
        info.extend_from_slice(&recs);
        info.extend_from_slice(&data);
        let mut lmi = Vec::new();
        be32(&mut lmi, info.len() as u32);
        lmi.extend_from_slice(&info);
        be32(&mut o, lmi.len() as u32);
        o.extend_from_slice(&lmi);
        o
    }

    #[test]
    fn reads_layers_raw_and_rle() {
        let doc = read(&sample()).unwrap();
        assert_eq!((doc.width, doc.height), (4, 2));
        assert_eq!(doc.layers.len(), 2);
        let red = &doc.layers[0];
        assert_eq!(red.name, "Rot");
        assert_eq!(&red.rgba[0..4], &[255, 0, 0, 200]);
        assert_eq!(red.blend, "multiply");
        assert!((red.opacity - 128.0 / 255.0).abs() < 1e-6 && red.visible);
        let green = &doc.layers[1];
        assert_eq!((green.left, green.top, green.width, green.height), (1, 1, 2, 1));
        assert_eq!(&green.rgba[0..4], &[0, 255, 0, 255]);
        assert!(!green.visible && green.name == "grn");
    }

    /// One written by ImageMagick (RLE, a merged picture before the layers).
    #[test]
    fn reads_a_file_another_program_wrote() {
        let doc = read(include_bytes!("../../tests/fixtures/layers.psd")).unwrap();
        assert_eq!((doc.width, doc.height, doc.layers.len()), (64, 48, 2));
        assert_eq!(doc.layers[0].name, "Red box");
        assert_eq!((doc.layers[0].left, doc.layers[0].top), (8, 6));
        assert_eq!(&doc.layers[0].rgba[0..4], &[255, 0, 0, 255]);
        assert_eq!(&doc.layers[1].rgba[0..4], &[0, 255, 0, 128]);
    }

    #[test]
    fn refuses_what_it_cannot_read() {
        assert!(read(b"hello").is_err());
        let mut s = sample();
        s[23] = 32; // 32 bits per channel
        assert!(read(&s).is_err());
    }
}
