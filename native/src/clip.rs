//! Clip Studio Paint drawings (.clip): a chunked container, "CSFCHUNK" then
//! chunks of [8-byte tag][u64 BE size][body]: CHNKHead, many CHNKExta (each a
//! block of external data, named by a 40-byte id), CHNKSQLi (an SQLite
//! database holding the canvas and the layer tree) and CHNKFoot.
//!
//! A layer's pixels: Layer.LayerRenderMipmap -> Mipmap.BaseMipmapInfo ->
//! MipmapInfo.Offscreen -> Offscreen.BlockData, an external id found in
//! ExternalChunk with the CHNKExta's offset. That chunk holds blocks as the
//! .sut materials do (see sut.rs): [u32 size][u32 name length][UTF-16BE name]
//! [body]; a BlockDataBeginChunk's body is the tile's index, 12 bytes, a
//! has-data flag, the compressed length twice (BE, then LE) and a zlib stream
//! of a 256 x 256 tile: an alpha plane, then 4 bytes a pixel, B G R and a
//! fourth unused. Tiles run row by row over ceil(width / 256) columns.
//!
//! The layer tree runs from Canvas.CanvasRootFolder through
//! LayerFirstChildIndex and LayerNextIndex, bottom first. Folders keep a
//! render of their contents, so a folder can come across as one picture.
//! A vector layer's lines: VectorObjectList.VectorData (for LayerId) names
//! an external chunk whose body is the strokes one after another, each a
//! 92-byte head (u32 BE: its own size, 76, a point's size (88) twice, the
//! point count, flags, the bounding box; at 0x50 the brush size, f64) and
//! then its control points, each f64 x, f64 y (canvas pixels), a bounding
//! box, a u32, and f32s the first of which is the point's width (0..1, the
//! pressure as drawn). Worked out against a CSP drawing of known lines.
//!
//! The container layout follows the published notes of clipdecode and
//! clip-d; the tile layout was worked out against a real file's preview.

use std::io::Read;

pub struct ClipLayer {
    pub name: String,
    pub opacity: f32,
    pub blend: String,
    pub visible: bool,
    pub clipped: bool,
    pub x: i32,
    pub y: i32,
    pub width: usize,
    pub height: usize,
    pub rgba: Vec<u8>,
    pub vectors: Vec<ClipStroke>, // a vector layer's lines; empty for a raster one
    pub adjust: Option<ClipAdjust>, // a correction layer's settings, as Pawlette's adjustment layer takes them
}

/// A CSP correction layer as Pawlette's adjustment values: `kind` ("levels", "curves",
/// "hsv"), numbers and curve strings ("x,y;x,y;") by their names in Layer.adjust.
pub struct ClipAdjust {
    pub kind: String,
    pub numbers: Vec<(String, f32)>,
    pub texts: Vec<(String, String)>,
}

/// `Layer.FilterLayerInfo`: a u32 filter kind, a u32 length, then its settings, big-endian.
/// Hue/saturation/luminosity (4): three i32. Levels (2): groups of five u16 (input black,
/// midpoint, input white, output black, output white), RGB's first. Tone curve (3): blocks of
/// 130 bytes, a u16 point count and up to 32 u16 (x, y) points, RGB's then red, green, blue.
pub fn filter_adjust(blob: &[u8]) -> Option<ClipAdjust> {
    let be32 = |o: usize| blob.get(o..o + 4).map(|b| u32::from_be_bytes([b[0], b[1], b[2], b[3]]));
    let kind = be32(0)?;
    let body = blob.get(8..8 + (be32(4)? as usize).min(blob.len().saturating_sub(8)))?;
    let u16_at = |o: usize| body.get(o..o + 2).map(|b| u16::from_be_bytes([b[0], b[1]]) as f32);
    match kind {
        4 if body.len() >= 12 => {
            let i = |o: usize| i32::from_be_bytes([body[o], body[o + 1], body[o + 2], body[o + 3]]) as f32;
            Some(ClipAdjust { kind: "hsv".into(), texts: Vec::new(),
                // CSP's luminosity moves far less than its number reads as a scale of value: -27
                // matched its preview best barely changed, so it is taken gently.
                numbers: vec![("hue".into(), i(0) / 360.0), ("sat".into(), 1.0 + i(4) / 100.0), ("val".into(), 1.0 + i(8) / 700.0)] })
        }
        2 if body.len() >= 10 => {
            let (black, mid, white) = (u16_at(0)? / 65535.0, u16_at(2)? / 65535.0, u16_at(4)? / 65535.0);
            // The midpoint is where 50% grey lands: x^(1/gamma) = 0.5 there.
            let t = ((mid - black) / (white - black).max(0.0001)).clamp(0.01, 0.99);
            Some(ClipAdjust { kind: "levels".into(), texts: Vec::new(),
                numbers: vec![("lo".into(), black), ("hi".into(), white), ("gamma".into(), t.ln() / 0.5f32.ln())] })
        }
        3 => {
            let mut texts = Vec::new();
            for (b, key) in ["curve", "curve_r", "curve_g", "curve_b"].iter().enumerate() {
                let at = b * 130;
                let Some(count) = u16_at(at) else { break };
                let mut s = String::new();
                for k in 0..(count as usize).min(32) {
                    let (Some(x), Some(y)) = (u16_at(at + 2 + k * 4), u16_at(at + 4 + k * 4)) else { break };
                    s.push_str(&format!("{},{};", x / 65535.0, y / 65535.0));
                }
                if count >= 2.0 {
                    texts.push((key.to_string(), s));
                }
            }
            if texts.is_empty() { None } else { Some(ClipAdjust { kind: "curves".into(), numbers: Vec::new(), texts }) }
        }
        _ => None,
    }
}

pub struct ClipStroke {
    pub size: f32,
    pub points: Vec<(f32, f32)>,
    pub pressures: Vec<f32>,
}

/// The body of the external chunk at `offset` (a CHNKExta: tag, size, id
/// length, the 40-byte id, the body's size, the body).
fn external_body(data: &[u8], offset: usize) -> Option<&[u8]> {
    if offset + 72 > data.len() || &data[offset..offset + 8] != b"CHNKExta" {
        return None;
    }
    let size = be64(&data[offset + 64..]) as usize;
    data.get(offset + 72..offset + 72 + size)
}

/// A vector layer's strokes from its chunk body (see the notes at the top).
pub fn vector_strokes(body: &[u8]) -> Vec<ClipStroke> {
    let mut out = Vec::new();
    let mut at = 0usize;
    while at + 92 <= body.len() {
        let head = be32(&body[at..]) as usize;
        let point = be32(&body[at + 8..]) as usize;
        let n = be32(&body[at + 16..]) as usize;
        if head < 92 || point < 40 || at + head + n * point > body.len() {
            break;
        }
        let size = f64::from_be_bytes(body[at + 0x50..at + 0x58].try_into().unwrap()) as f32;
        let mut s = ClipStroke { size, points: Vec::with_capacity(n), pressures: Vec::with_capacity(n) };
        let mut p = at + head;
        for _ in 0..n {
            let x = f64::from_be_bytes(body[p..p + 8].try_into().unwrap()) as f32;
            let y = f64::from_be_bytes(body[p + 8..p + 16].try_into().unwrap()) as f32;
            let w = f32::from_be_bytes(body[p + 36..p + 40].try_into().unwrap());
            s.points.push((x, y));
            s.pressures.push(if w.is_finite() { w.clamp(0.0, 1.0) } else { 1.0 });
            p += point;
        }
        out.push(s);
        at = p;
    }
    out
}

pub struct ClipFile {
    pub width: usize,
    pub height: usize,
    pub layers: Vec<ClipLayer>, // bottom first
    pub notes: Vec<String>,
}

fn be64(p: &[u8]) -> u64 {
    u64::from_be_bytes(p[..8].try_into().unwrap())
}

fn be32(p: &[u8]) -> u32 {
    u32::from_be_bytes(p[..4].try_into().unwrap())
}

/// CSP's composite modes, as Pawlette's blends: the ones it has, else normal.
/// CSP's composite codes as blends; the table is in docs/clip-format.md.
fn blend_of(code: i64) -> (&'static str, bool) {
    match code {
        0 => ("normal", true), 1 => ("darken", true), 2 => ("multiply", true), 3 => ("color_burn", true),
        4 => ("linear_burn", true), 5 => ("subtract", true), 6 => ("darker_color", true), 7 => ("lighten", true),
        8 => ("screen", true), 9 => ("color_dodge", true), 10 => ("glow_dodge", true), 11 => ("add", true),
        12 => ("add_glow", true), 13 => ("lighter_color", true), 14 => ("overlay", true), 15 => ("soft_light", true),
        16 => ("hard_light", true), 17 => ("vivid_light", true), 18 => ("linear_light", true), 19 => ("pin_light", true),
        20 => ("hard_mix", true), 21 => ("difference", true), 22 => ("exclusion", true), 23 => ("hue", true),
        24 => ("saturation", true), 25 => ("color", true), 26 => ("luminosity", true), 36 => ("divide", true),
        30 => ("normal", true), // pass through, on a folder
        _ => ("normal", false),
    }
}

/// `data` is the whole file; `db_path` a writable place for its database.
/// `flatten_folders`: a folder comes across as its own render, one layer
/// (pass-through folders are opened, their layers mixing with what is below);
/// otherwise every layer with pixels comes across on its own.
pub fn read(data: &[u8], db_path: &str, flatten_folders: bool) -> Result<ClipFile, String> {
    if data.len() < 24 || &data[..8] != b"CSFCHUNK" {
        return Err("not a Clip Studio drawing".into());
    }
    let mut sqlite: Option<&[u8]> = None;
    let mut pos = 24usize;
    while pos + 16 <= data.len() {
        let tag = &data[pos..pos + 8];
        let size = be64(&data[pos + 8..]) as usize;
        if size > data.len() - pos - 16 {
            break;
        }
        if tag == b"CHNKSQLi" {
            sqlite = Some(&data[pos + 16..pos + 16 + size]);
        }
        if tag == b"CHNKFoot" {
            break;
        }
        pos += 16 + size;
    }
    let db_bytes = sqlite.ok_or("the drawing has no database")?;
    std::fs::write(db_path, db_bytes).map_err(|e| e.to_string())?;
    let result = read_db(data, db_path, flatten_folders);
    let _ = std::fs::remove_file(db_path);
    result
}

fn read_db(data: &[u8], db_path: &str, flatten: bool) -> Result<ClipFile, String> {
    let db = rusqlite::Connection::open_with_flags(db_path, rusqlite::OpenFlags::SQLITE_OPEN_READ_ONLY).map_err(|e| e.to_string())?;
    let (w, h, root): (f64, f64, i64) = db
        .query_row("SELECT CanvasWidth, CanvasHeight, CanvasRootFolder FROM Canvas", [], |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?)))
        .map_err(|e| format!("no canvas: {e}"))?;
    let (w, h) = (w.round() as usize, h.round() as usize);
    let mut ext = std::collections::HashMap::new();
    {
        let mut st = db.prepare("SELECT ExternalID, Offset FROM ExternalChunk").map_err(|e| e.to_string())?;
        let rows = st.query_map([], |r| {
            let id: Vec<u8> = match r.get_ref(0)? {
                rusqlite::types::ValueRef::Text(t) | rusqlite::types::ValueRef::Blob(t) => t.to_vec(),
                _ => Vec::new(),
            };
            Ok((id, r.get::<_, i64>(1)?))
        }).map_err(|e| e.to_string())?;
        for row in rows.flatten() {
            ext.insert(row.0, row.1 as usize);
        }
    }
    let mut out = ClipFile { width: w, height: h, layers: Vec::new(), notes: Vec::new() };
    let (mut skipped_adjust, mut skipped_other, mut odd_blend) = (0, 0, 0);
    // (layer id, inside a hidden folder, opacity of the folders above)
    let mut walk: Vec<(i64, bool, f32)> = Vec::new();
    let first: i64 = db.query_row("SELECT LayerFirstChildIndex FROM Layer WHERE MainId = ?", [root], |r| r.get(0)).unwrap_or(0);
    let siblings = |start: i64| -> Vec<i64> {
        let mut v = Vec::new();
        let mut k = start;
        while k != 0 && v.len() < 10000 {
            v.push(k);
            k = db.query_row("SELECT LayerNextIndex FROM Layer WHERE MainId = ?", [k], |r| r.get(0)).unwrap_or(0);
        }
        v
    };
    for k in siblings(first) {
        walk.push((k, false, 1.0));
    }
    let mut i = 0;
    while i < walk.len() {
        let (id, hidden_above, op_above) = walk[i];
        i += 1;
        let row = db.query_row(
            "SELECT LayerName, LayerType, LayerFolder, LayerComposite, LayerOpacity, LayerVisibility, LayerClip, LayerFirstChildIndex, \
             LayerRenderMipmap, LayerOffsetX, LayerOffsetY, LayerRenderOffscrOffsetX, LayerRenderOffscrOffsetY, LayerMasking, LayerLayerMaskMipmap, \
             LayerMaskOffscrOffsetX, LayerMaskOffscrOffsetY FROM Layer WHERE MainId = ?",
            [id],
            |r| Ok((r.get::<_, String>(0).unwrap_or_default(), r.get::<_, i64>(1).unwrap_or(0), r.get::<_, i64>(2).unwrap_or(0), r.get::<_, i64>(3).unwrap_or(0),
                    r.get::<_, i64>(4).unwrap_or(256), r.get::<_, i64>(5).unwrap_or(1), r.get::<_, i64>(6).unwrap_or(0), r.get::<_, i64>(7).unwrap_or(0), r.get::<_, Option<i64>>(8)?,
                    r.get::<_, i64>(9).unwrap_or(0), r.get::<_, i64>(10).unwrap_or(0), r.get::<_, i64>(11).unwrap_or(0), r.get::<_, i64>(12).unwrap_or(0),
                    r.get::<_, i64>(13).unwrap_or(0), r.get::<_, i64>(14).unwrap_or(0), r.get::<_, i64>(15).unwrap_or(0), r.get::<_, i64>(16).unwrap_or(0))),
        );
        let Ok((name, kind, folder, composite, opacity, visibility, clip, first_child, mipmap, ox, oy, rox, roy, masking, mask_mip, mox, moy)) = row else { continue };
        let visible = visibility & 1 != 0 && !hidden_above;
        let op = (opacity as f32 / 256.0).clamp(0.0, 1.0) * op_above;
        let is_folder = folder != 0;
        // CSP often keeps no render of a folder: then it is opened, or all inside it was lost.
        let folder_pixels = if is_folder && flatten && composite != 30 { mipmap.and_then(|m| layer_pixels(data, &db, &ext, m, w, h)) } else { None };
        if is_folder && (!flatten || composite == 30 || folder_pixels.is_none()) {
            // Opened: its layers take its place, in order, under its visibility and opacity.
            let kids = siblings(first_child);
            for (n, k) in kids.into_iter().enumerate() {
                walk.insert(i + n, (k, !visible, op));
            }
            continue;
        }
        if kind & 0x1000 != 0 {
            // A correction layer: levels, curves and hue/saturation come across; the rest is left out.
            let info: Option<Vec<u8>> = db.query_row("SELECT FilterLayerInfo FROM Layer WHERE MainId = ?", [id], |r| r.get(0)).ok();
            // Its layer mask: on a correction layer CSP's mask alpha is what it hides, as Pawlette's
            // masks do (against CSP's own previews, read the other way every file came out further off).
            let (mut mx, mut my, mut mw, mut mh, mut hide) = (0, 0, 0, 0, Vec::new());
            if masking & 1 != 0 && mask_mip != 0 {
                if let Some((x0, y0, w0, h0, mask)) = layer_pixels(data, &db, &ext, mask_mip, w, h) {
                    (mx, my, mw, mh) = (x0 + (ox + mox) as i32, y0 + (oy + moy) as i32, w0, h0);
                    hide = mask.chunks(4).flat_map(|p| [0, 0, 0, p[3]]).collect();
                }
            }
            match info.as_deref().and_then(filter_adjust) {
                Some(adjust) => out.layers.push(ClipLayer {
                    name: if name.is_empty() { format!("Layer {}", out.layers.len() + 1) } else { name },
                    opacity: op, blend: blend_of(composite).0.into(), visible, clipped: clip != 0,
                    x: mx, y: my, width: mw, height: mh, rgba: hide, vectors: Vec::new(), adjust: Some(adjust),
                }),
                None => skipped_adjust += 1,
            }
            continue;
        }
        // A vector layer: its lines, as well as the picture they make.
        let mut vectors = Vec::new();
        let vdata: Option<Vec<u8>> = db.query_row("SELECT VectorData FROM VectorObjectList WHERE LayerId = ?", [id], |r| {
            Ok(match r.get_ref(0)? {
                rusqlite::types::ValueRef::Text(t) | rusqlite::types::ValueRef::Blob(t) => t.to_vec(),
                _ => Vec::new(),
            })
        }).ok();
        if let Some(eid) = vdata {
            if let Some(&off) = ext.get(&eid) {
                if let Some(body) = external_body(data, off) {
                    vectors = vector_strokes(body);
                    for s in vectors.iter_mut() {
                        for p in s.points.iter_mut() {
                            p.0 += ox as f32;
                            p.1 += oy as f32;
                        }
                    }
                }
            }
        }
        if kind == 1584 || (mipmap.is_none() && vectors.is_empty()) {
            skipped_other += 1; // the paper, or nothing drawn
            continue;
        }
        let pixels = if folder_pixels.is_some() { folder_pixels } else { mipmap.and_then(|m| layer_pixels(data, &db, &ext, m, w, h)) };
        if pixels.is_none() && vectors.is_empty() {
            continue;
        }
        let (x, y, lw, lh, mut rgba) = pixels.unwrap_or((0, 0, 0, 0, Vec::new()));
        // A layer mask, on: what it hides goes out of the layer's alpha (the look kept, not the mask itself).
        if masking & 1 != 0 && mask_mip != 0 && !rgba.is_empty() {
            if let Some((mx, my, mw, mh, mask)) = layer_pixels(data, &db, &ext, mask_mip, w, h) {
                let (lx, ly) = (x + (ox + rox) as i32, y + (oy + roy) as i32);
                let (mx, my) = (mx + (ox + mox) as i32, my + (oy + moy) as i32);
                for py in 0..lh {
                    for px in 0..lw {
                        let (gx, gy) = (lx + px as i32 - mx, ly + py as i32 - my);
                        let keep = if gx >= 0 && gy >= 0 && (gx as usize) < mw && (gy as usize) < mh { mask[(gy as usize * mw + gx as usize) * 4 + 3] } else { 255 };  // no block kept there: the mask's clear, showing
                        let a = &mut rgba[(py * lw + px) * 4 + 3];
                        *a = (*a as u16 * keep as u16 / 255) as u8;
                    }
                }
            }
        }
        let (blend, known) = blend_of(composite);
        if !known {
            odd_blend += 1;
        }
        out.layers.push(ClipLayer {
            name: if name.is_empty() { format!("Layer {}", out.layers.len() + 1) } else { name },
            opacity: op,
            blend: blend.into(),
            visible,
            clipped: clip != 0,
            x: x + (ox + rox) as i32,
            y: y + (oy + roy) as i32,
            width: lw,
            height: lh,
            rgba,
            vectors,
            adjust: None,
        });
    }
    if skipped_adjust > 0 {
        out.notes.push(format!("adjustment layers left out: {skipped_adjust}"));
    }
    if odd_blend > 0 {
        out.notes.push(format!("layers whose blend mode Pawlette lacks, set to normal: {odd_blend}"));
    }
    let _ = skipped_other;
    Ok(out)
}

/// A layer's render, cropped to the tiles that hold anything: (x, y, w, h, RGBA).
fn layer_pixels(data: &[u8], db: &rusqlite::Connection, ext: &std::collections::HashMap<Vec<u8>, usize>, mipmap: i64,
                w: usize, h: usize) -> Option<(i32, i32, usize, usize, Vec<u8>)> {
    let base: i64 = db.query_row("SELECT BaseMipmapInfo FROM Mipmap WHERE MainId = ?", [mipmap], |r| r.get(0)).ok()?;
    let off: i64 = db.query_row("SELECT Offscreen FROM MipmapInfo WHERE MainId = ?", [base], |r| r.get(0)).ok()?;
    let (attribute, block_id): (Vec<u8>, Vec<u8>) = db.query_row("SELECT Attribute, BlockData FROM Offscreen WHERE MainId = ?", [off], |r| {
        let bytes = |k: usize| -> rusqlite::Result<Vec<u8>> {
            Ok(match r.get_ref(k)? {
                rusqlite::types::ValueRef::Text(t) | rusqlite::types::ValueRef::Blob(t) => t.to_vec(),
                _ => Vec::new(),
            })
        };
        Ok((bytes(0)?, bytes(1)?))
    }).ok()?;
    // The offscreen's own size and grid (a layer's may run past the canvas):
    // the Attribute's "Parameter" entry, as in the .sut materials.
    let param: Vec<u8> = "Parameter".bytes().flat_map(|b| [0, b]).collect();
    let (ow, oh, ocols) = match attribute.windows(param.len()).position(|x| x == &param[..]) {
        Some(p) if attribute.len() >= p + param.len() + 16 => {
            let q = &attribute[p + param.len()..];
            (be32(q) as usize, be32(&q[4..]) as usize, be32(&q[8..]) as usize)
        }
        _ => (w, h, w.div_ceil(256)),
    };
    let (w, h) = (ow, oh);
    let at = *ext.get(&block_id)?;
    if at + 72 > data.len() || &data[at..at + 8] != b"CHNKExta" {
        return None;
    }
    let size = be64(&data[at + 64..]) as usize;
    let body = data.get(at + 72..at + 72 + size)?;
    const TILE: usize = 256;
    let cols = ocols.max(1);
    let begin: Vec<u8> = "BlockDataBeginChunk".bytes().flat_map(|b| [0, b]).collect();
    let mut tiles: Vec<(usize, Vec<u8>)> = Vec::new();
    let mut pos = 0usize;
    while body.len() - pos >= 8 {
        let block_size = be32(&body[pos..]) as usize;
        let name_bytes = be32(&body[pos + 4..]) as usize * 2;
        if block_size < 8 || block_size > body.len() - pos || name_bytes > block_size - 8 || body[pos + 8..pos + 8 + name_bytes] != begin[..] {
            break;
        }
        let b = &body[pos + 8 + name_bytes..pos + block_size];
        if b.len() >= 28 && be32(&b[16..]) != 0 {
            let len = u32::from_le_bytes(b[24..28].try_into().unwrap()) as usize;
            if len <= b.len() - 28 {
                let mut raw = Vec::with_capacity(TILE * TILE * 5);
                if flate2::read::ZlibDecoder::new(&b[28..28 + len]).read_to_end(&mut raw).is_ok()
                        && (raw.len() == TILE * TILE * 5 || raw.len() == TILE * TILE) {  // colour, or a mask's one channel
                    tiles.push((be32(b) as usize, raw));
                }
            }
        }
        pos += block_size;
    }
    if tiles.is_empty() {
        return None;
    }
    let (mut c0, mut r0, mut c1, mut r1) = (usize::MAX, usize::MAX, 0, 0);
    for (idx, _) in &tiles {
        let (c, r) = (idx % cols, idx / cols);
        c0 = c0.min(c);
        r0 = r0.min(r);
        c1 = c1.max(c + 1);
        r1 = r1.max(r + 1);
    }
    let (x0, y0) = (c0 * TILE, r0 * TILE);
    let lw = (c1 * TILE).min(w) - x0;
    let lh = (r1 * TILE).min(h) - y0;
    let mut rgba = vec![0u8; lw * lh * 4];
    for (idx, raw) in &tiles {
        let (tx, ty) = (idx % cols * TILE, idx / cols * TILE);
        for y in 0..TILE {
            let gy = ty + y;
            if gy < y0 || gy >= y0 + lh {
                continue;
            }
            for x in 0..TILE {
                let gx = tx + x;
                if gx < x0 || gx >= x0 + lw {
                    continue;
                }
                let i = y * TILE + x;
                let o = ((gy - y0) * lw + gx - x0) * 4;
                if raw.len() == TILE * TILE {
                    rgba[o..o + 3].fill(255);
                    rgba[o + 3] = raw[i];
                    continue;
                }
                let c = TILE * TILE + i * 4;
                rgba[o] = raw[c + 2];
                rgba[o + 1] = raw[c + 1];
                rgba[o + 2] = raw[c];
                rgba[o + 3] = raw[i];
            }
        }
    }
    Some((x0 as i32, y0 as i32, lw, lh, rgba))
}

#[cfg(test)]
mod tests {
    /// CLIP_SAMPLE=path to a .clip: each layer it reads, saved as PNG-free PPM beside it.
    #[test]
    fn sample() {
        let Ok(path) = std::env::var("CLIP_SAMPLE") else { return };
        let data = std::fs::read(&path).unwrap();
        for flatten in [true, false] {
            let f = super::read(&data, &format!("{path}.db"), flatten).unwrap();
            println!("flatten={flatten}: {}x{}, {} layers, notes {:?}", f.width, f.height, f.layers.len(), f.notes);
            for l in &f.layers {
                println!("  {} op {:.2} {} vis {} clip {} at {},{} {}x{}", l.name, l.opacity, l.blend, l.visible, l.clipped, l.x, l.y, l.width, l.height);
            }
        }
    }
}

#[cfg(test)]
mod vector_tests {
    use super::*;

    /// Two strokes as CSP writes them: a head and its points each.
    #[test]
    fn reads_vector_strokes() {
        let mut body = Vec::new();
        for (n, size) in [(3usize, 10.0f64), (2, 4.5)] {
            let mut head = vec![0u8; 92];
            head[0..4].copy_from_slice(&92u32.to_be_bytes());
            head[4..8].copy_from_slice(&76u32.to_be_bytes());
            head[8..12].copy_from_slice(&88u32.to_be_bytes());
            head[12..16].copy_from_slice(&88u32.to_be_bytes());
            head[16..20].copy_from_slice(&(n as u32).to_be_bytes());
            head[0x50..0x58].copy_from_slice(&size.to_be_bytes());
            body.extend(head);
            for k in 0..n {
                let mut p = vec![0u8; 88];
                p[0..8].copy_from_slice(&(100.0 + k as f64 * 10.0).to_be_bytes());
                p[8..16].copy_from_slice(&(200.5f64).to_be_bytes());
                p[36..40].copy_from_slice(&(0.5f32 + k as f32 * 0.1).to_be_bytes());
                body.extend(p);
            }
        }
        let s = vector_strokes(&body);
        assert_eq!(s.len(), 2);
        assert_eq!(s[0].points.len(), 3);
        assert_eq!(s[0].points[2], (120.0, 200.5));
        assert!((s[0].pressures[1] - 0.6).abs() < 1e-6);
        assert_eq!(s[1].size, 4.5);
    }
}
