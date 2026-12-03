//! Clip Studio files (.clip) written from scratch: raster layers, folders, vector layers (their
//! picture, and their lines in VectorObjectList) and correction layers (levels, tone curve,
//! hue/saturation/luminosity). Format notes: docs/clip-format.md. The vector and correction
//! layers are read back whole by clip.rs; that CSP itself opens them is still to be checked.

use std::io::Write;

/// One item of the layer list, bottom first; a folder holds what lies between its start and end.
pub enum ClipPart {
    Layer { name: String, rgba: Vec<u8>, opacity: f32, blend: String, visible: bool, clipped: bool, vectors: Vec<VectorLine> },
    Adjust { name: String, info: Vec<u8>, opacity: f32, blend: String, visible: bool, clipped: bool },
    FolderStart { name: String, opacity: f32, blend: String, visible: bool },
    FolderEnd,
}

/// A vector line as CSP keeps it: the brush size and each control point with its width (0..1).
pub struct VectorLine {
    pub size: f64,
    pub points: Vec<(f64, f64)>,
    pub widths: Vec<f32>,
}

/// The lines as VectorObjectList's external body: per line a 92-byte head (its size, 76, a
/// point's size twice, the count, flags, the bounding box, the brush size at 0x50), then its
/// points of 88 bytes (x, y, the point's box, a u32, the width and the rest as f32). clip.rs's
/// vector_strokes reads it back.
pub fn vector_body(lines: &[VectorLine]) -> Vec<u8> {
    let mut out = Vec::new();
    for l in lines {
        let n = l.points.len();
        if n == 0 {
            continue;
        }
        let (mut x0, mut y0, mut x1, mut y1) = (f64::MAX, f64::MAX, f64::MIN, f64::MIN);
        for &(x, y) in &l.points {
            x0 = x0.min(x);
            y0 = y0.min(y);
            x1 = x1.max(x);
            y1 = y1.max(y);
        }
        let r = l.size * 0.5;
        let mut head = vec![0u8; 92];
        head[0..4].copy_from_slice(&92u32.to_be_bytes());
        head[4..8].copy_from_slice(&76u32.to_be_bytes());
        head[8..12].copy_from_slice(&88u32.to_be_bytes());
        head[12..16].copy_from_slice(&88u32.to_be_bytes());
        head[16..20].copy_from_slice(&(n as u32).to_be_bytes());
        for (k, v) in [x0 - r, y0 - r, x1 + r, y1 + r].iter().enumerate() {
            head[24 + k * 8..32 + k * 8].copy_from_slice(&v.to_be_bytes());
        }
        head[0x50..0x58].copy_from_slice(&l.size.to_be_bytes());
        out.extend(head);
        for (k, &(x, y)) in l.points.iter().enumerate() {
            let w = l.widths.get(k).copied().unwrap_or(1.0);
            let pr = r * w as f64;
            let mut p = vec![0u8; 88];
            p[0..8].copy_from_slice(&x.to_be_bytes());
            p[8..16].copy_from_slice(&y.to_be_bytes());
            for (j, v) in [(x - pr) as f32, (y - pr) as f32, (x + pr) as f32, (y + pr) as f32].iter().enumerate() {
                p[16 + j * 4..20 + j * 4].copy_from_slice(&v.to_be_bytes());
            }
            p[36..40].copy_from_slice(&w.to_be_bytes());
            p[40..44].copy_from_slice(&1f32.to_be_bytes());
            out.extend(p);
        }
    }
    out
}

/// Correction layers' Layer.FilterLayerInfo, the inverse of clip.rs's filter_adjust.
pub fn levels_info(lo: f32, hi: f32, gamma: f32) -> Vec<u8> {
    let mut body = Vec::new();
    for g in 0..32 {
        let (b, w) = if g == 0 { (lo.clamp(0.0, 1.0), hi.clamp(0.0, 1.0)) } else { (0.0, 1.0) };
        let t = if g == 0 { 0.5f32.powf(gamma.max(0.01)) } else { 0.5 };
        let mid = b + t * (w - b);
        for v in [b, mid, w, 0.0, 1.0] {
            body.extend_from_slice(&((v * 65535.0).round() as u16).to_be_bytes());
        }
    }
    info(2, body)
}

pub fn curves_info(curves: &[Vec<(f32, f32)>]) -> Vec<u8> {
    let mut body = Vec::new();
    for b in 0..32 {
        let pts: Vec<(f32, f32)> = curves.get(b).cloned().filter(|c| c.len() >= 2).unwrap_or_else(|| vec![(0.0, 0.0), (1.0, 1.0)]);
        let mut block = vec![0u8; 130];
        let n = pts.len().min(32);
        block[0..2].copy_from_slice(&(n as u16).to_be_bytes());
        for (k, &(x, y)) in pts.iter().take(n).enumerate() {
            block[2 + k * 4..4 + k * 4].copy_from_slice(&((x.clamp(0.0, 1.0) * 65535.0).round() as u16).to_be_bytes());
            block[4 + k * 4..6 + k * 4].copy_from_slice(&((y.clamp(0.0, 1.0) * 65535.0).round() as u16).to_be_bytes());
        }
        body.extend(block);
    }
    info(3, body)
}

pub fn hsv_info(hue: f32, sat: f32, val: f32) -> Vec<u8> {
    let mut body = Vec::new();
    for v in [(hue * 360.0).round() as i32, ((sat - 1.0) * 100.0).round() as i32, ((val - 1.0) * 700.0).round().clamp(-100.0, 100.0) as i32] {
        body.extend_from_slice(&v.to_be_bytes());
    }
    info(4, body)
}

fn info(kind: u32, body: Vec<u8>) -> Vec<u8> {
    let mut out = Vec::with_capacity(body.len() + 8);
    out.extend_from_slice(&kind.to_be_bytes());
    out.extend_from_slice(&(body.len() as u32).to_be_bytes());
    out.extend(body);
    out
}

const TILE: usize = 256;

/// Pawlette's blend modes as CSP's LayerComposite codes (clip.rs's blend_of is its inverse).
pub fn composite_of(blend: &str) -> i64 {
    match blend {
        "darken" => 1, "multiply" => 2, "color_burn" => 3, "linear_burn" => 4, "subtract" => 5,
        "darker_color" => 6, "lighten" => 7, "screen" => 8, "color_dodge" => 9, "glow_dodge" => 10,
        "add" => 11, "add_glow" => 12, "lighter_color" => 13, "overlay" => 14, "soft_light" => 15,
        "hard_light" => 16, "vivid_light" => 17, "linear_light" => 18, "pin_light" => 19, "hard_mix" => 20,
        "difference" => 21, "exclusion" => 22, "hue" => 23, "saturation" => 24, "color" => 25,
        "luminosity" => 26, "pass_through" => 30, "divide" => 36,
        _ => 0,
    }
}

fn push_be32(out: &mut Vec<u8>, v: u32) {
    out.extend_from_slice(&v.to_be_bytes());
}

fn push_label(out: &mut Vec<u8>, s: &str) {
    push_be32(out, s.encode_utf16().count() as u32);
    for c in s.encode_utf16() {
        out.extend_from_slice(&c.to_be_bytes());
    }
}

fn utf16(s: &str) -> Vec<u8> {
    s.encode_utf16().flat_map(|c| c.to_be_bytes()).collect()
}

fn adler(compressed: &[u8]) -> u32 {
    let (mut a, mut b) = (1u32, 0u32);
    for byte in (compressed.len() as u32).to_le_bytes().iter().chain(compressed.iter()) {
        a = (a + *byte as u32) % 65521;
        b = (b + a) % 65521;
    }
    (b << 16) | a
}

/// An image halved for the next mipmap level, weighted by alpha so clear pixels do not darken edges.
fn halve(rgba: &[u8], w: usize, h: usize) -> (Vec<u8>, usize, usize) {
    let (nw, nh) = (w.div_ceil(2).max(1), h.div_ceil(2).max(1));
    let mut out = vec![0u8; nw * nh * 4];
    for y in 0..nh {
        for x in 0..nw {
            let (mut r, mut g, mut b, mut a, mut n) = (0u32, 0u32, 0u32, 0u32, 0u32);
            for (dx, dy) in [(0, 0), (1, 0), (0, 1), (1, 1)] {
                let (sx, sy) = (x * 2 + dx, y * 2 + dy);
                if sx < w && sy < h {
                    let i = (sy * w + sx) * 4;
                    let pa = rgba[i + 3] as u32;
                    r += rgba[i] as u32 * pa;
                    g += rgba[i + 1] as u32 * pa;
                    b += rgba[i + 2] as u32 * pa;
                    a += pa;
                    n += 1;
                }
            }
            let o = (y * nw + x) * 4;
            if a > 0 {
                out[o] = (r / a) as u8;
                out[o + 1] = (g / a) as u8;
                out[o + 2] = (b / a) as u8;
            }
            out[o + 3] = (a / n.max(1)) as u8;
        }
    }
    (out, nw, nh)
}

/// An offscreen's Attribute and external body (see docs/clip-format.md).
fn offscreen(rgba: &[u8], w: usize, h: usize) -> (Vec<u8>, Vec<u8>) {
    let (cols, rows) = (w.div_ceil(TILE).max(1), h.div_ceil(TILE).max(1));
    let mut body = Vec::new();
    let mut sizes = Vec::with_capacity(cols * rows);
    let mut sums = Vec::with_capacity(cols * rows);
    let mut raw = vec![0u8; TILE * TILE * 5];
    for row in 0..rows {
        for col in 0..cols {
            raw.iter_mut().for_each(|b| *b = 0);
            for ty in 0..TILE {
                let y = row * TILE + ty;
                if y >= h {
                    break;
                }
                for tx in 0..TILE {
                    let x = col * TILE + tx;
                    if x >= w {
                        break;
                    }
                    let s = (y * w + x) * 4;
                    let t = ty * TILE + tx;
                    raw[t] = rgba[s + 3];
                    let c = TILE * TILE + t * 4;
                    raw[c] = rgba[s + 2];
                    raw[c + 1] = rgba[s + 1];
                    raw[c + 2] = rgba[s];
                }
            }
            let mut z = flate2::write::ZlibEncoder::new(Vec::new(), flate2::Compression::new(6));
            z.write_all(&raw).unwrap();
            let comp = z.finish().unwrap();
            let start = body.len();
            push_be32(&mut body, 0);
            push_be32(&mut body, 19);
            body.extend_from_slice(&utf16("BlockDataBeginChunk"));
            push_be32(&mut body, (row * cols + col) as u32);
            body.extend_from_slice(&[0, 5, 0, 0, 0, 0, 1, 0, 0, 0, 1, 0]);
            push_be32(&mut body, 1);
            push_be32(&mut body, comp.len() as u32 + 4);
            body.extend_from_slice(&(comp.len() as u32).to_le_bytes());
            body.extend_from_slice(&comp);
            push_be32(&mut body, 17);
            body.extend_from_slice(&utf16("BlockDataEndChunk"));
            let size = (body.len() - start) as u32;
            body[start..start + 4].copy_from_slice(&size.to_be_bytes());
            sizes.push(size);
            sums.push(adler(&comp));
        }
    }
    for (name, values) in [("BlockStatus", vec![1u32; sizes.len()]), ("BlockCheckSum", sums)] {
        push_label(&mut body, name);
        push_be32(&mut body, 12);
        push_be32(&mut body, values.len() as u32);
        push_be32(&mut body, 4);
        for v in values {
            push_be32(&mut body, v);
        }
    }
    let mut parameter = Vec::new();
    push_label(&mut parameter, "Parameter");
    for v in [w as u32, h as u32, cols as u32, rows as u32] {
        push_be32(&mut parameter, v);
    }
    for v in [33u32, 1, 4, 5, 65536, 4, 1024, 1, 256, 65536, 256, 256, 8, 8, 0, 0] {
        push_be32(&mut parameter, v);
    }
    let mut init = Vec::new();
    push_label(&mut init, "InitColor");
    for v in [20u32, 0, 0, 0, 4] {
        push_be32(&mut init, v);
    }
    let mut blocks = Vec::new();
    push_label(&mut blocks, "BlockSize");
    for v in [12u32, sizes.len() as u32, 4] {
        push_be32(&mut blocks, v);
    }
    for s in &sizes {
        push_be32(&mut blocks, *s);
    }
    let mut attr = Vec::new();
    for v in [16u32, parameter.len() as u32, init.len() as u32, blocks.len() as u32] {
        push_be32(&mut attr, v);
    }
    attr.extend(parameter);
    attr.extend(init);
    attr.extend(blocks);
    (attr, body)
}

/// A LayerUuid in CSP's shape: 10 hex, 4-4-4, then 10.
fn uuid_text(seed: u64) -> String {
    let h = format!("{:016x}{:016x}", seed.wrapping_mul(0x9E3779B97F4A7C15), seed.rotate_left(29) ^ 0xD1B54A32D192ED03);
    format!("{}-{}-{}-{}-{}", &h[0..10], &h[10..14], &h[14..18], &h[18..22], &h[22..32])
}

struct Ids {
    next: std::collections::HashMap<&'static str, i64>,
}

impl Ids {
    fn take(&mut self, table: &'static str) -> i64 {
        let n = self.next.entry(table).or_insert(1);
        let v = *n;
        *n += 1;
        v
    }
}

/// The whole file. Each layer's RGBA is the canvas's size, straight alpha; `db_path` is scratch space.
pub fn write(width: usize, height: usize, dpi: f64, title: &str, parts: &[ClipPart], preview: &[u8], preview_w: u32, preview_h: u32,
             db_path: &str) -> Result<Vec<u8>, String> {
    let _ = std::fs::remove_file(db_path);
    let db = rusqlite::Connection::open(db_path).map_err(|e| e.to_string())?;
    db.execute_batch("PRAGMA journal_mode=DELETE;").map_err(|e| e.to_string())?;
    db.execute_batch(include_str!("clip_schema.sql")).map_err(|e| format!("schema: {e}"))?;
    let mut ids = Ids { next: std::collections::HashMap::new() };
    ids.next.insert("Layer", 2); // CSP's files keep 1 for the canvas
    let canvas_id = 1i64;
    let mut externals: Vec<(String, Vec<u8>)> = Vec::new();
    let mut seed = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_nanos() as u64).unwrap_or(1);
    let vector_salt = seed.rotate_left(17) ^ 0xA5A5_5A5A_C3C3_3C3C;
    let mut ext_id = || {
        seed = seed.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        format!("extrnlid{:016X}{:016X}", seed, seed.rotate_left(31) ^ 0x5851F42D4C957F2D)
    };

    // `rgba` None: a folder's or the root's render, which CSP leaves without data and draws from the layers inside.
    let mut render = |db: &rusqlite::Connection, ids: &mut Ids, externals: &mut Vec<(String, Vec<u8>)>, layer_id: i64, rgba: Option<&[u8]>|
            -> Result<(i64, i64), String> {
        let blank_canvas;
        let (rgba, kept) = match rgba {
            Some(px) => (px, true),
            None => {
                blank_canvas = vec![0u8; width * height * 4];
                (&blank_canvas[..], false)
            }
        };
        let mipmap = ids.take("Mipmap");
        let mut level_rgba = rgba.to_vec();
        let (mut lw, mut lh) = (width, height);
        let mut scale = 100.0f64;
        let mut infos: Vec<(i64, f64, i64)> = Vec::new();
        loop {
            let (attr, body) = offscreen(&level_rgba, lw, lh);
            let eid = ext_id();
            let off = ids.take("Offscreen");
            db.execute("INSERT INTO Offscreen(MainId, CanvasId, LayerId, Attribute, BlockData) VALUES(?1, ?2, ?3, ?4, ?5)",
                    rusqlite::params![off, canvas_id, layer_id, attr, eid.as_bytes()]).map_err(|e| e.to_string())?;
            if kept {
                externals.push((eid, body));
            }
            infos.push((ids.take("MipmapInfo"), scale, off));
            if lw.max(lh) / 2 < 64 {
                break;
            }
            let (next, nw, nh) = halve(&level_rgba, lw, lh);
            level_rgba = next;
            lw = nw;
            lh = nh;
            scale /= 2.0;
        }
        for (k, (info, s, off)) in infos.iter().enumerate() {
            let next = infos.get(k + 1).map(|n| n.0).unwrap_or(0);
            db.execute("INSERT INTO MipmapInfo(MainId, CanvasId, LayerId, ThisScale, Offscreen, NextIndex) VALUES(?1, ?2, ?3, ?4, ?5, ?6)",
                    rusqlite::params![info, canvas_id, layer_id, s, off, next]).map_err(|e| e.to_string())?;
        }
        db.execute("INSERT INTO Mipmap(MainId, CanvasId, LayerId, MipmapCount, BaseMipmapInfo) VALUES(?1, ?2, ?3, ?4, ?5)",
                rusqlite::params![mipmap, canvas_id, layer_id, infos.len() as i64, infos[0].0]).map_err(|e| e.to_string())?;
        // An empty atlas, flagged so CSP draws the thumbnails again.
        let (attr, body) = offscreen(&vec![0u8; 512 * 512 * 4], 512, 512);
        let eid = ext_id();
        let toff = ids.take("Offscreen");
        db.execute("INSERT INTO Offscreen(MainId, CanvasId, LayerId, Attribute, BlockData) VALUES(?1, ?2, ?3, ?4, ?5)",
                rusqlite::params![toff, canvas_id, layer_id, attr, eid.as_bytes()]).map_err(|e| e.to_string())?;
        externals.push((eid, body));
        let thumb = ids.take("LayerThumbnail");
        db.execute("INSERT INTO LayerThumbnail(MainId, CanvasId, LayerId, ThumbnailSmallerNeedRefresh, ThumbnailSmallNeedRefresh, \
                ThumbnailMiddleNeedRefresh, ThumbnailLargeNeedRefresh, ThumbnailLargerNeedRefresh, ThumbnailMiddle2xNeedRefresh, \
                ThumbnailLarger2xNeedRefresh, ThumbnailSmallerNeedRefresh1, ThumbnailSmallNeedRefresh1, ThumbnailMiddleNeedRefresh1, \
                ThumbnailLargeNeedRefresh1, ThumbnailLargerNeedRefresh1, ThumbnailMiddle2xNeedRefresh1, ThumbnailLarger2xNeedRefresh1, \
                ThumbnailDrewMode, ThumbnailFixMode, ThumbnailCanvasWidth, ThumbnailCanvasHeight, ThumbnailOffscreen, \
                ThumbnailColorTypeBlack, ThumbnailColorTypeWhite, ThumbnailPrewviewColorTypeBlack, ThumbnailPrewviewColorTypeWhite, \
                ThumbnailPrewviewColorTypeOpacity, ThumbnailPrewviewColorTypeImage, ThumbnailPrewviewColorTypeAlpha, \
                ThumbnailPrewviewMaskThreshold, ThumbnailDrewUseCanvasAspect0, ThumbnailDrewUseCanvasAspect1) \
                VALUES(?1, ?2, ?3, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 0, -1, ?4, ?5, ?6, 1, 1, 1, 1, 1, 2147483648, 2147483648, 2147483648, 1, 1)",
                rusqlite::params![thumb, canvas_id, layer_id, width as i64, height as i64, toff]).map_err(|e| e.to_string())?;
        Ok((mipmap, thumb))
    };

    struct Node {
        id: i64,
        children: Vec<usize>,
    }
    let root_id = ids.take("Layer");
    let mut nodes: Vec<Node> = vec![Node { id: root_id, children: Vec::new() }];
    let mut stack: Vec<usize> = vec![0];
    let mut seq = 0u64;
    let mut top_layer = root_id;
    let mut has_vectors = false;
    for part in parts {
        seq += 1;
        let parent = *stack.last().unwrap();
        match part {
            ClipPart::Adjust { name, info, opacity, blend, visible, clipped } => {
                let id = ids.take("Layer");
                let (mipmap, thumb) = render(&db, &mut ids, &mut externals, id, None)?;
                // As CSP's own correction layers: type 4098, special render 13, the settings blob.
                db.execute("INSERT INTO Layer(MainId, CanvasId, LayerName, LayerType, LayerLock, LayerClip, LayerMasking, LayerOpacity, \
                        LayerComposite, LayerFolder, LayerVisibility, LayerUuid, LayerRenderMipmap, LayerRenderThumbnail, SpecialRenderType, \
                        SetRenderThumbnailInfoType, DrawRenderThumbnailType, FilterLayerInfo) \
                        VALUES(?1, ?2, ?3, 4098, 0, ?4, 0, ?5, ?6, 0, ?7, ?8, ?9, ?10, 13, 20, 20, ?11)",
                        rusqlite::params![id, canvas_id, name, *clipped as i64, (opacity.clamp(0.0, 1.0) * 256.0).round() as i64,
                            composite_of(blend), if *visible { 3i64 } else { 2 }, uuid_text(seq ^ id as u64), mipmap, thumb, info]).map_err(|e| e.to_string())?;
                nodes.push(Node { id, children: Vec::new() });
                let me = nodes.len() - 1;
                nodes[parent].children.push(me);
                top_layer = id;
            }
            ClipPart::Layer { name, rgba, opacity, blend, visible, clipped, vectors } => {
                if rgba.len() != width * height * 4 {
                    return Err(format!("layer {name}: {} bytes, not the canvas's {}", rgba.len(), width * height * 4));
                }
                let id = ids.take("Layer");
                let (mipmap, thumb) = render(&db, &mut ids, &mut externals, id, Some(rgba))?;
                db.execute("INSERT INTO Layer(MainId, CanvasId, LayerName, LayerType, LayerLock, LayerClip, LayerMasking, LayerOpacity, \
                        LayerComposite, LayerFolder, LayerVisibility, LayerUuid, LayerRenderMipmap, LayerRenderThumbnail, \
                        LayerColorTypeBlackChecked, LayerColorTypeWhiteChecked) VALUES(?1, ?2, ?3, 1, 0, ?4, 0, ?5, ?6, 0, ?7, ?8, ?9, ?10, 1, 1)",
                        rusqlite::params![id, canvas_id, name, *clipped as i64, (opacity.clamp(0.0, 1.0) * 256.0).round() as i64,
                            composite_of(blend), *visible as i64, uuid_text(seq ^ id as u64), mipmap, thumb]).map_err(|e| e.to_string())?;
                if !vectors.is_empty() {
                    // Its lines too, as CSP's vector layers keep them (columns and table made on demand,
                    // as CSP's schema adds them: ParamScheme already names them).
                    if !has_vectors {
                        db.execute_batch("CREATE TABLE VectorObjectList(_PW_ID INTEGER PRIMARY KEY AUTOINCREMENT, MainId INTEGER DEFAULT NULL, \
                                CanvasId INTEGER DEFAULT NULL, LayerId INTEGER DEFAULT NULL, VectorData BLOB DEFAULT NULL); \
                                ALTER TABLE Layer ADD COLUMN VectorNormalType INTEGER DEFAULT NULL; \
                                ALTER TABLE Layer ADD COLUMN VectorNormalStrokeIndex INTEGER DEFAULT NULL;").map_err(|e| e.to_string())?;
                        has_vectors = true;
                    }
                    let vid = ids.take("VectorObjectList");
                    // its own id (the render's generator is borrowed): 40 characters as CSP's are
                    let eid = format!("extrnlid{:016X}{:016X}", vector_salt ^ (vid as u64).wrapping_mul(0x9E3779B97F4A7C15), (id as u64).wrapping_mul(0xD1B54A32D192ED03));
                    externals.push((eid.clone(), vector_body(vectors)));
                    db.execute("INSERT INTO VectorObjectList(MainId, CanvasId, LayerId, VectorData) VALUES(?1, ?2, ?3, ?4)",
                            rusqlite::params![vid, canvas_id, id, eid.as_bytes()]).map_err(|e| e.to_string())?;
                    db.execute("UPDATE Layer SET VectorNormalType = 0, VectorNormalStrokeIndex = ?1 WHERE MainId = ?2", rusqlite::params![vid, id])
                            .map_err(|e| e.to_string())?;
                }
                nodes.push(Node { id, children: Vec::new() });
                let me = nodes.len() - 1;
                nodes[parent].children.push(me);
                top_layer = id;
            }
            ClipPart::FolderStart { name, opacity, blend, visible } => {
                let id = ids.take("Layer");
                let (mipmap, thumb) = render(&db, &mut ids, &mut externals, id, None)?;
                db.execute("INSERT INTO Layer(MainId, CanvasId, LayerName, LayerType, LayerMasking, LayerOpacity, LayerComposite, \
                        LayerFolder, LayerVisibility, LayerUuid, LayerRenderMipmap, LayerRenderThumbnail) \
                        VALUES(?1, ?2, ?3, 0, 32, ?4, ?9, 17, ?5, ?6, ?7, ?8)",
                        rusqlite::params![id, canvas_id, name, (opacity.clamp(0.0, 1.0) * 256.0).round() as i64, *visible as i64,
                            uuid_text(seq ^ id as u64), mipmap, thumb, composite_of(if blend.is_empty() { "pass_through" } else { blend })]).map_err(|e| e.to_string())?;
                nodes.push(Node { id, children: Vec::new() });
                let me = nodes.len() - 1;
                nodes[parent].children.push(me);
                stack.push(me);
            }
            ClipPart::FolderEnd => {
                if stack.len() > 1 {
                    stack.pop();
                }
            }
        }
    }
    let (root_mip, root_thumb) = render(&db, &mut ids, &mut externals, root_id, None)?;
    db.execute("INSERT INTO Layer(MainId, CanvasId, LayerType, LayerMasking, LayerOpacity, LayerFolder, LayerVisibility, LayerUuid, \
            LayerRenderMipmap, LayerRenderThumbnail) VALUES(?1, ?2, 256, 32, 256, 1, 1, ?3, ?4, ?5)",
            rusqlite::params![root_id, canvas_id, uuid_text(root_id as u64 ^ 0xC11B), root_mip, root_thumb]).map_err(|e| e.to_string())?;
    for node in &nodes {
        if let Some(&first) = node.children.first() {
            db.execute("UPDATE Layer SET LayerFirstChildIndex = ?1 WHERE MainId = ?2", rusqlite::params![nodes[first].id, node.id])
                    .map_err(|e| e.to_string())?;
        }
        for w in node.children.windows(2) {
            db.execute("UPDATE Layer SET LayerNextIndex = ?1 WHERE MainId = ?2", rusqlite::params![nodes[w[1]].id, nodes[w[0]].id])
                    .map_err(|e| e.to_string())?;
        }
    }

    // Project and Canvas are CSP's templates from clip_schema.sql, given this drawing's values.
    db.execute("UPDATE Project SET ProjectName = ?1, ProjectCanvas = 1, DefaultPageWidth = ?2, DefaultPageHeight = ?3, DefaultPageResolution = ?4",
            rusqlite::params![title, width as f64, height as f64, dpi]).map_err(|e| e.to_string())?;
    db.execute("UPDATE Canvas SET MainId = 1, CanvasWidth = ?1, CanvasHeight = ?2, CanvasResolution = ?3, CanvasRootFolder = ?4, CanvasCurrentLayer = ?5",
            rusqlite::params![width as f64, height as f64, dpi, root_id, top_layer]).map_err(|e| e.to_string())?;
    let defaults: Vec<(String, String, rusqlite::types::Value)> = {
        let mut st = db.prepare("SELECT TableName, ColumnName, Value FROM _Defaults").map_err(|e| e.to_string())?;
        let rows = st.query_map([], |r| Ok((r.get(0)?, r.get(1)?, r.get(2)?))).map_err(|e| e.to_string())?;
        rows.flatten().collect()
    };
    for (table, column, value) in defaults {
        db.execute(&format!("UPDATE {table} SET {column} = ?1 WHERE {column} IS NULL"), [value]).map_err(|e| e.to_string())?;
    }
    db.execute_batch("DROP TABLE _Defaults;").map_err(|e| e.to_string())?;
    // CSP never leaves these NULL, and readers fail on it.
    for column in ["LayerLock", "LayerClip", "LayerMasking", "LayerComposite", "LayerType", "LayerFolder", "LayerVisibility",
                   "LayerNextIndex", "LayerFirstChildIndex", "LayerLayerMaskMipmap", "LayerLayerMaskThumbnail"] {
        db.execute(&format!("UPDATE Layer SET {column} = 0 WHERE {column} IS NULL"), []).map_err(|e| e.to_string())?;
    }
    db.execute("INSERT INTO CanvasItemBank(MainId) VALUES(1)", []).map_err(|e| e.to_string())?;
    db.execute("INSERT INTO AnimationCutBank(MainId) VALUES(2)", []).map_err(|e| e.to_string())?;
    db.execute("INSERT INTO CanvasPreview(MainId, CanvasId, ImageType, ImageWidth, ImageHeight, ImageData) VALUES(1, 1, 1, ?1, ?2, ?3)",
            rusqlite::params![preview_w as i64, preview_h as i64, preview]).map_err(|e| e.to_string())?;
    for (table, column) in [("Layer", "Layer"), ("Mipmap", "Mipmap"), ("MipmapInfo", "MipmapInfo"), ("Offscreen", "Offscreen"),
                            ("LayerThumbnail", "LayerThumbnail"), ("VectorObjectList", "VectorObjectList")] {
        let used = ids.next.get(column).copied().unwrap_or(1) - 1;
        if table == "VectorObjectList" && !has_vectors {
            continue;
        }
        db.execute("UPDATE ElemScheme SET MaxIndex = ?1 WHERE TableName = ?2", rusqlite::params![used.max(2), table]).map_err(|e| e.to_string())?;
    }
    db.execute("UPDATE ElemScheme SET MaxIndex = 2 WHERE TableName IN ('Canvas', 'Project', 'CanvasItemBank', 'AnimationCutBank', 'CanvasPreview')", [])
            .map_err(|e| e.to_string())?;

    let mut out = Vec::new();
    out.extend_from_slice(b"CSFCHUNK");
    out.extend_from_slice(&0u64.to_be_bytes());
    out.extend_from_slice(&24u64.to_be_bytes());
    let head_at = out.len();
    out.extend_from_slice(b"CHNKHead");
    out.extend_from_slice(&40u64.to_be_bytes());
    out.extend_from_slice(&256u64.to_be_bytes());
    out.extend_from_slice(&0u64.to_be_bytes());
    out.extend_from_slice(&16u64.to_be_bytes());
    out.extend_from_slice(&uuid_text(seed).replace('-', "").as_bytes()[..16]);
    for (eid, body) in &externals {
        let at = out.len();
        out.extend_from_slice(b"CHNKExta");
        out.extend_from_slice(&((8 + 40 + 8 + body.len()) as u64).to_be_bytes());
        out.extend_from_slice(&40u64.to_be_bytes());
        out.extend_from_slice(eid.as_bytes());
        out.extend_from_slice(&(body.len() as u64).to_be_bytes());
        out.extend_from_slice(body);
        // As text, as CSP writes it: it looks the id up and a blob never equals text.
        db.execute("INSERT INTO ExternalChunk(ExternalID, Offset) VALUES(?1, ?2)", rusqlite::params![eid, at as i64])
                .map_err(|e| e.to_string())?;
    }
    drop(db);
    let database = std::fs::read(db_path).map_err(|e| e.to_string())?;
    let _ = std::fs::remove_file(db_path);
    let sqlite_at = out.len() as u64;
    out[head_at + 24..head_at + 32].copy_from_slice(&sqlite_at.to_be_bytes());
    out.extend_from_slice(b"CHNKSQLi");
    out.extend_from_slice(&(database.len() as u64).to_be_bytes());
    out.extend_from_slice(&database);
    out.extend_from_slice(b"CHNKFoot");
    out.extend_from_slice(&0u64.to_be_bytes());
    let size = out.len() as u64;
    out[8..16].copy_from_slice(&size.to_be_bytes());
    Ok(out)
}
