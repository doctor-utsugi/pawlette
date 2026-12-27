//! Pawlette - (c) 2026 Doctor Utsugi. All rights reserved. See LICENSE.
//! Clip Studio Paint sub tool files (.sut), read for their brushes.
//!
//! A .sut is an SQLite database as it stands. `Node` lists the sub tools and
//! points each at a `Variant` row, whose columns are the settings (which ones
//! exist depends on the CSP version). The tip shapes and paper textures sit in
//! `MaterialFile.FileData`, without the install path the variants name them
//! by, so variants and materials are paired by order of first use.
//!
//! A material is a bare PNG (older or hand-made files) or a tar holding
//! `icedata/layerData.xml` (says paper texture or brush pattern) and a
//! `data/*.layer`. The layer is a PNG-like chunk container (`\x89C2F`) around
//! a 1024-byte-page SQLite database whose first five pages are enciphered; the
//! rest come in plain, so their table leaf pages are walked by hand. The
//! picture is an Offscreen row (Attribute + BlockData of 256 px zlib tiles,
//! as in .clip, see clip.rs) or, failing that, the largest PNG blob found.

use std::borrow::Cow;
use std::collections::HashMap;
use std::io::Read;

use rusqlite::types::ValueRef;

const MAX_BRUSHES: usize = 1000;
/// Images one brush takes turns with, at most.
const MAX_TIPS: u32 = 32;
const MAX_TAR_ENTRIES: usize = 256;
const MAX_PNG_SIDE: u32 = 8192;
const MAX_GRID: u32 = 32;
const TILE: usize = 256;
const TILE_BYTES: usize = TILE * TILE;
/// Materials stop once this many pixels have been decoded.
const PIXEL_BUDGET: u64 = 256_000_000;
/// Bytes inflated or unpacked from PNGs over the whole file: bounds the work
/// a hostile file can ask for (zlib turns a few bytes into a whole tile).
const WORK_BUDGET: u64 = 2 << 30;
const MAX_RECORD_COLUMNS: usize = 4096;
const PAGE: usize = 1024;
/// The first page the layer file carries in plain form.
const FIRST_PAGE: u64 = 6;
const PNG_SIGNATURE: [u8; 8] = [0x89, b'P', b'N', b'G', 0x0D, 0x0A, 0x1A, 0x0A];
const C2F_SIGNATURE: [u8; 8] = [0x89, b'C', b'2', b'F', 0x0D, 0x0A, 0x1A, 0x0A];

/// One byte a pixel, rows top first.
#[derive(Clone, Debug, PartialEq)]
pub struct Gray {
    pub width: usize,
    pub height: usize,
    pub pixels: Vec<u8>,
}

/// A sub tool's settings, already in Pawlette's units.
#[derive(Clone, Debug, PartialEq)]
pub struct SutBrush {
    pub name: String,
    pub size: f64,
    pub hardness: f64,
    pub interval: f64,
    pub flow: f64,
    pub opacity: f64,
    /// Size fraction at zero pressure, when pressure drives the size.
    pub size_pressure: Option<f64>,
    pub opacity_pressure: bool,
    pub spray: bool,
    pub particle: f64,
    pub spray_density: i64,
    pub angle_random: f64,
    pub tip: Option<usize>,
    pub texture: Option<usize>,
    pub texture_density: f64,
    pub texture_scale: f64,
    pub texture_reverse: bool,
    pub watercolor: bool,
    /// Degrees the tip is turned by, and whether it turns with the line.
    pub direction: f64,
    pub along_line: bool,
    /// Pressure's curves for the size and the opacity, points from (0, 0) to (1, 1); empty when straight.
    pub size_curve: Vec<(f64, f64)>,
    /// The opacity's has its minimum worked in.
    pub opacity_curve: Vec<(f64, f64)>,
    /// Every image of the tip, when it has several; `tip` is the first.
    pub tips: Vec<usize>,
    pub dual_tip: Option<usize>,
    /// The PLAIN_COLUMNS the file gives a number for, as it has them.
    pub plain: Vec<(&'static str, f64)>,
}

/// Tips are density (255 paints); textures brightness (light lets paint through).
#[derive(Debug, Default)]
pub struct SutFile {
    pub brushes: Vec<SutBrush>,
    pub tips: Vec<Gray>,
    pub textures: Vec<Gray>,
    pub notes: Vec<String>,
}

/// A brush as read, with the material keys still to resolve.
struct Pending {
    brush: SutBrush,
    tip_keys: Vec<Vec<u8>>,
    texture_key: Option<Vec<u8>>,
    dual_tip_keys: Vec<Vec<u8>>,
    dual_texture_key: Option<Vec<u8>>,
}

pub fn read(path: &str) -> Result<SutFile, String> {
    let db = rusqlite::Connection::open_with_flags(path, rusqlite::OpenFlags::SQLITE_OPEN_READ_ONLY)
        .map_err(|e| format!("cannot open the file: {e}"))?;
    let pending = read_brushes(&db)?;
    if pending.is_empty() {
        return Err("the file holds no Clip Studio brush".into());
    }

    let mut tip_order = KeyOrder::default();
    let mut texture_order = KeyOrder::default();
    // The dual brush's images are in the file too, each brush's after its own.
    for p in &pending {
        p.tip_keys.iter().chain(&p.dual_tip_keys).for_each(|k| tip_order.add(k));
        p.texture_key.iter().chain(&p.dual_texture_key).for_each(|k| texture_order.add(k));
    }

    let mut out = SutFile::default();
    if tip_order.len() > 0 || texture_order.len() > 0 {
        let (tip_paths, texture_paths) = read_materials(&db, &mut out.tips, &mut out.textures);
        tip_order.match_paths(&tip_paths);
        texture_order.match_paths(&texture_paths);
    }

    let (mut missing_tips, mut missing_textures, mut dual_texture) = (0, 0, 0);
    for p in pending {
        let mut b = p.brush;
        let tip_of = |k: &Vec<u8>| tip_order.slot(k).filter(|&i| i < out.tips.len());
        b.tips = p.tip_keys.iter().filter_map(tip_of).collect();
        b.tip = b.tips.first().copied();
        b.dual_tip = p.dual_tip_keys.first().and_then(tip_of);
        b.texture = p.texture_key.as_ref().and_then(|k| texture_order.slot(k)).filter(|&i| i < out.textures.len());
        missing_tips += usize::from(b.tips.len() < p.tip_keys.len() || (b.dual_tip.is_none() && !p.dual_tip_keys.is_empty()));
        missing_textures += usize::from(p.texture_key.is_some() && b.texture.is_none());
        dual_texture += usize::from(p.dual_texture_key.is_some());
        out.brushes.push(b);
    }
    if missing_tips > 0 {
        out.notes.push(format!("brushes whose tip image is not in the file (a round tip stands in): {missing_tips}"));
    }
    if missing_textures > 0 {
        out.notes.push(format!("brushes whose paper texture is not in the file: {missing_textures}"));
    }
    if dual_texture > 0 {
        out.notes.push(format!("brushes whose second tip has a texture of its own, left out: {dual_texture}"));
    }
    if out.brushes.len() > 1 && (tip_order.guessed() || texture_order.guessed()) {
        out.notes.push(
            "the file does not say which image belongs to which brush: matched in the order the brushes use them".into(),
        );
    }
    Ok(out)
}

/// The images the brushes name, by install path, in order of first appearance.
#[derive(Default)]
struct KeyOrder {
    order: HashMap<Vec<u8>, usize>,
    /// Where each is among the file's images, when the file keeps their paths (not all versions do).
    found: HashMap<Vec<u8>, usize>,
}

impl KeyOrder {
    fn add(&mut self, key: &[u8]) {
        let next = self.order.len();
        self.order.entry(key.to_vec()).or_insert(next);
    }

    fn match_paths(&mut self, paths: &[String]) {
        for key in self.order.keys() {
            let units: Vec<u16> = key.as_chunks::<2>().0.iter().map(|&c| u16::from_le_bytes(c)).collect();
            let path = String::from_utf16_lossy(&units);
            let path = path.trim_end_matches('\0');
            if let Some(at) = paths.iter().position(|p| !path.is_empty() && p == path) {
                self.found.insert(key.clone(), at);
            }
        }
    }

    fn slot(&self, key: &[u8]) -> Option<usize> {
        if self.found.is_empty() { self.order.get(key).copied() } else { self.found.get(key).copied() }
    }

    fn guessed(&self) -> bool {
        self.found.is_empty() && self.order.len() > 1
    }

    fn len(&self) -> usize {
        self.order.len()
    }
}

/// The Variant columns read, all optional; PLAIN_COLUMNS besides.
const SETTING_COLUMNS: [&str; 33] = [
    "BrushSize",
    "BrushSizeUnit",
    "BrushHardness",
    "BrushInterval",
    "BrushAutoIntervalType",
    "BrushFlow",
    "Opacity",
    "BrushSizeEffector",
    "OpacityEffector",
    "BrushOpacityEffector",
    "BrushFlowEffector",
    "BrushUseSpray",
    "BrushSpraySize",
    "BrushSpraySizeSyncBrushSize",
    "BrushSprayDensity",
    "BrushRotation",
    "BrushRotationEffector",
    "BrushRotationRandomScale",
    "BrushRotationInSpray",
    "BrushRotationEffectorInSpray",
    "BrushRotationRandomInSpray",
    "BrushUsePatternImage",
    "BrushPatternImageArray",
    "TextureImage",
    "TextureDensity",
    "TextureScale",
    "TextureScale2",
    "TextureReverseDensity",
    "BrushUseWaterColor",
    "DualUsePatternImage",
    "DualPatternImageArray",
    "DualTextureImage",
    "UseDualBrush",
];

/// Settings handed over as the file has them: main.gd's _load_sut puts them in Pawlette's terms.
const PLAIN_COLUMNS: [&str; 41] = [
    "AntiAlias",
    "CompositeMode",
    "TextureCompositeMode",
    "TextureRotate",
    "TextureBrightness",
    "TextureContrast",
    "BrushThickness",
    "BrushVerticalThicknes",
    "BrushWaterColor",
    "BrushMixColor",
    "BrushMixAlpha",
    "BrushMixColorExtension",
    "BrushColorMixingMode",
    "BrushChangePatternColor",
    "BrushHueChange",
    "BrushSaturationChange",
    "BrushValueChange",
    "BrushChangeStrokeColor",
    "BrushStrokeHueChange",
    "BrushStrokeSaturationChange",
    "BrushStrokeValueChange",
    "BrushChangeColorTarget",
    "BrushUseWaterEdge",
    "BrushWaterEdgeAlphaPower",
    "BrushInOutType",
    "BrushUseIn",
    "BrushInLength",
    "BrushUseOut",
    "BrushOutLength",
    "DualSize",
    "DualRotationEffector",
    "DualRotationRandomScale",
    "DualBrushCompositeMode",
    "DualCompositeMode",
    "DualUseSpray",
    // Blobs: whether chance moves the amount, as 1 or 0.
    "BrushHueChangeEffector",
    "BrushSaturationChangeEffector",
    "BrushValueChangeEffector",
    // A blob too: the least paint at no pressure, when pressure drives it.
    "BrushMixColorEffector",
    "BrushInOutBySpeed",
    "BrushSprayBias",
];

fn read_brushes(db: &rusqlite::Connection) -> Result<Vec<Pending>, String> {
    let fail = |e: rusqlite::Error| format!("not a Clip Studio brush: {e}");
    // Column names come from the table's own rows: rusqlite panics on a
    // result column name that is not UTF-8, which a damaged schema can hold.
    let mut present = Vec::new();
    {
        let mut stmt = db.prepare("SELECT name FROM pragma_table_info('Variant')").map_err(fail)?;
        let mut rows = stmt.query([]).map_err(fail)?;
        while let Some(row) = rows.next().map_err(fail)? {
            if let Ok(ValueRef::Text(name)) = row.get_ref(0)
                && let Some(known) = SETTING_COLUMNS.iter().chain(&PLAIN_COLUMNS).find(|c| c.as_bytes() == name)
            {
                present.push(*known);
            }
        }
    }
    let select: String = present.iter().map(|c| format!(", v.\"{c}\"")).collect();
    let sql = format!(
        "SELECT n.NodeName{select} FROM Node AS n JOIN Variant AS v ON v.VariantID = n.NodeVariantID \
         ORDER BY n._PW_ID LIMIT {MAX_BRUSHES}"
    );
    let mut stmt = db.prepare(&sql).map_err(fail)?;
    let columns: HashMap<&str, usize> = present.iter().enumerate().map(|(i, c)| (*c, i + 1)).collect();
    let mut rows = stmt.query([]).map_err(fail)?;
    let mut out = Vec::new();
    while let Some(row) = rows.next().map_err(fail)? {
        let name = match row.get_ref(0) {
            Ok(ValueRef::Text(t)) => String::from_utf8_lossy(t).into_owned(),
            _ => String::new(),
        };
        out.push(brush_from(Settings { row, columns: &columns }, name));
    }
    Ok(out)
}

/// One Variant row, read by column name.
struct Settings<'r, 's> {
    row: &'r rusqlite::Row<'s>,
    columns: &'r HashMap<&'static str, usize>,
}

impl Settings<'_, '_> {
    fn value(&self, column: &str) -> Option<ValueRef<'_>> {
        self.row.get_ref(*self.columns.get(column)?).ok()
    }

    fn num(&self, column: &str, default: f64) -> f64 {
        match self.value(column) {
            Some(ValueRef::Integer(i)) => i as f64,
            Some(ValueRef::Real(r)) if !r.is_nan() => r,
            _ => default,
        }
    }

    fn has_num(&self, column: &str) -> bool {
        matches!(self.value(column), Some(ValueRef::Integer(_) | ValueRef::Real(_)))
    }

    fn flag(&self, column: &str) -> bool {
        self.num(column, 0.0) != 0.0
    }

    fn blob(&self, column: &str) -> Option<&[u8]> {
        match self.value(column)? {
            ValueRef::Blob(b) => Some(b),
            _ => None,
        }
    }
}

/// The bits of a rotation's or an effector's inputs.
const BY_PRESSURE: u32 = 0x10;
const ALONG_THE_LINE: u32 = 0x40;
const AT_RANDOM: u32 = 0x80;

fn brush_from(s: Settings, name: String) -> Pending {
    let unit = if s.num("BrushSizeUnit", 0.0) == 2.0 { 350.0 / 25.4 } else { 1.0 }; // millimetres, at CSP's usual 350 dpi
    let size = (s.num("BrushSize", 20.0) * unit).clamp(1.0, 2000.0);
    let spray = s.flag("BrushUseSpray");
    let (particle, spray_density) = if spray {
        let density = s.num("BrushSprayDensity", 1.0).round().clamp(1.0, 16.0) as i64;
        let across = if s.flag("BrushSpraySizeSyncBrushSize") { 100.0 } else { size }; // a percentage, or pixels
        ((s.num("BrushSpraySize", 0.0) / across).clamp(0.02, 1.0), density)
    } else {
        (0.0, 0)
    };
    let (mode_col, random_col, turn_col) = if spray {
        ("BrushRotationEffectorInSpray", "BrushRotationRandomInSpray", "BrushRotationInSpray")
    } else {
        ("BrushRotationEffector", "BrushRotationRandomScale", "BrushRotation")
    };
    let turned_by = s.num(mode_col, 0.0) as u32;
    let angle_random =
        if turned_by & AT_RANDOM != 0 { s.num(random_col, 100.0).clamp(0.0, 100.0) / 100.0 } else { 0.0 };
    let interval = match s.num("BrushAutoIntervalType", 0.0) as i64 {
        1 => 12.0,
        2 => 8.0,
        3 => 4.0,
        _ => s.num("BrushInterval", 10.0),
    };
    let pressure = |column: &str| s.blob(column).and_then(pressure_minimum);

    let size_pressure = pressure("BrushSizeEffector");
    let size_curve = size_pressure.and(s.blob("BrushSizeEffector")).map(pressure_curve).unwrap_or_default();
    let denser = ["OpacityEffector", "BrushOpacityEffector", "BrushFlowEffector"]
        .into_iter()
        .find_map(|c| pressure(c).map(|least| (least, s.blob(c).map(pressure_curve).unwrap_or_default())));
    let opacity_curve = denser.as_ref().map_or_else(Vec::new, |(least, curve)| {
        let line = vec![(0.0, 0.0), (1.0, 1.0)];
        let points = if curve.is_empty() { &line } else { curve };
        points.iter().map(|&(x, y)| (x, least + (1.0 - least) * y)).collect()
    });

    let images = |used: bool, column: &str| {
        if used { s.blob(column).map(reference_keys).unwrap_or_default() } else { Vec::new() }
    };
    let dual = s.flag("UseDualBrush");
    let texture_key = s.blob("TextureImage").and_then(reference_key);
    let has_texture = texture_key.is_some();
    let scale = if s.has_num("TextureScale2") { s.num("TextureScale2", 100.0) } else { s.num("TextureScale", 100.0) };

    let plain = PLAIN_COLUMNS
        .iter()
        .filter(|c| dual || !c.starts_with("Dual"))
        .filter_map(|&c| match s.value(c)? {
            ValueRef::Blob(b) if c == "BrushMixColorEffector" => pressure_minimum(b).map(|least| (c, least)),
            ValueRef::Blob(b) => Some((c, f64::from(u8::from(be32(b, 8)? & AT_RANDOM != 0)))),
            _ => s.has_num(c).then(|| (c, s.num(c, 0.0))),
        })
        .collect();

    let brush = SutBrush {
        name,
        size,
        hardness: s.num("BrushHardness", 100.0).clamp(0.0, 100.0) / 100.0,
        interval: interval.clamp(1.0, 1000.0) / 100.0,
        flow: s.num("BrushFlow", 100.0).clamp(0.0, 100.0) / 100.0,
        opacity: s.num("Opacity", 100.0).clamp(1.0, 100.0) / 100.0,
        size_pressure,
        opacity_pressure: denser.is_some(),
        spray,
        particle,
        spray_density,
        angle_random,
        tip: None,
        texture: None,
        texture_density: if has_texture { s.num("TextureDensity", 100.0).clamp(0.0, 100.0) / 100.0 } else { 0.0 },
        texture_scale: if has_texture { scale.clamp(1.0, 10000.0) / 100.0 } else { 0.0 },
        texture_reverse: has_texture && s.flag("TextureReverseDensity"),
        watercolor: s.flag("BrushUseWaterColor"),
        direction: s.num(turn_col, 0.0).rem_euclid(360.0),
        along_line: turned_by & ALONG_THE_LINE != 0,
        size_curve,
        opacity_curve,
        tips: Vec::new(),
        dual_tip: None,
        plain,
    };
    Pending {
        brush,
        tip_keys: images(s.flag("BrushUsePatternImage"), "BrushPatternImageArray"),
        texture_key,
        dual_tip_keys: images(dual && s.flag("DualUsePatternImage"), "DualPatternImageArray"),
        dual_texture_key: if dual { s.blob("DualTextureImage").and_then(reference_key) } else { None },
    }
}

fn be16(b: &[u8], at: usize) -> Option<u16> {
    Some(u16::from_be_bytes(b.get(at..at.checked_add(2)?)?.try_into().ok()?))
}

fn be32(b: &[u8], at: usize) -> Option<u32> {
    Some(u32::from_be_bytes(b.get(at..at.checked_add(4)?)?.try_into().ok()?))
}

fn le32(b: &[u8], at: usize) -> Option<u32> {
    Some(u32::from_le_bytes(b.get(at..at.checked_add(4)?)?.try_into().ok()?))
}

fn find(hay: &[u8], needle: &[u8], from: usize) -> Option<usize> {
    hay.get(from..)?.windows(needle.len()).position(|w| w == needle).map(|p| p + from)
}

fn utf16be(s: &str) -> Vec<u8> {
    s.encode_utf16().flat_map(u16::to_be_bytes).collect()
}

/// A pressure effector: the fraction left at zero pressure, when pressure
/// drives the setting.
fn pressure_minimum(blob: &[u8]) -> Option<f64> {
    let (header, flags, minimum) = (be32(blob, 0)?, be32(blob, 8)?, be32(blob, 12)?);
    (blob.len() >= 20 && header >= 20 && flags & BY_PRESSURE != 0 && minimum <= 100).then(|| minimum as f64 / 100.0)
}

/// The curve after an effector's header: a head of three words (12, how many points, 16), then the
/// points as two big-endian doubles each. Empty when there is none, or it makes no sense.
fn pressure_curve(blob: &[u8]) -> Vec<(f64, f64)> {
    let read = || {
        let header = be32(blob, 0)? as usize;
        let (length, count) = (be32(blob, 32)? as usize, be32(blob, header.checked_add(4)?)? as usize);
        if header < 36 || !(2..=16).contains(&count) || length != 12 + 16 * count {
            return None;
        }
        let at = header + 12;
        let double = |i: usize| Some(f64::from_be_bytes(blob.get(at + 8 * i..at + 8 * i + 8)?.try_into().ok()?));
        let points: Option<Vec<(f64, f64)>> = (0..count).map(|i| Some((double(2 * i)?, double(2 * i + 1)?))).collect();
        points.filter(|p| {
            p.iter().all(|&(x, y)| (0.0..=1.0).contains(&x) && (0.0..=1.0).contains(&y)) && p.is_sorted_by(|a, b| a.0 < b.0)
        })
    };
    read().unwrap_or_default()
}

/// Every image a reference lists, each as reference_key gives it.
fn reference_keys(blob: &[u8]) -> Vec<Vec<u8>> {
    let mut keys: Vec<Vec<u8>> = reference_key(blob).into_iter().collect();
    let count = be32(blob, 4).unwrap_or(0).min(MAX_TIPS);
    let mut at = 8;
    for _ in 1..count {
        let Some(next) = be32(blob, at).filter(|&n| n >= 8).and_then(|n| at.checked_add(n as usize)) else { break };
        at = next;
        let key = be32(blob, at + 4).and_then(|len| blob.get(at + 8..(at + 8).checked_add(len as usize)?));
        let Some(key) = key.filter(|k| !k.is_empty()) else { break };
        keys.push(key.to_vec());
    }
    keys
}

/// What a variant's material reference is matched by: the first entry's
/// install path, or the whole blob when the path's length makes no sense.
fn reference_key(blob: &[u8]) -> Option<Vec<u8>> {
    if blob.len() < 16 || be32(blob, 4)? == 0 {
        return None;
    }
    let len = be32(blob, 12)? as usize;
    Some(if len == 0 || len > blob.len() - 16 { blob.to_vec() } else { blob[16..16 + len].to_vec() })
}

/// What decoding may still cost, in bytes produced.
struct Work(u64);

impl Work {
    fn take(&mut self, bytes: usize) -> bool {
        let bytes = bytes as u64;
        if bytes > self.0 {
            return false;
        }
        self.0 -= bytes;
        true
    }
}

/// Fills the images in, and gives the install path the file keeps for each ("" without one).
fn read_materials(db: &rusqlite::Connection, tips: &mut Vec<Gray>, textures: &mut Vec<Gray>) -> (Vec<String>, Vec<String>) {
    let (mut tip_paths, mut texture_paths) = (Vec::new(), Vec::new());
    let Ok(mut stmt) = db
        .prepare("SELECT FileData, OriginalPath FROM MaterialFile ORDER BY _PW_ID")
        .or_else(|_| db.prepare("SELECT FileData, NULL FROM MaterialFile ORDER BY _PW_ID"))
    else {
        return (tip_paths, texture_paths);
    };
    let Ok(mut rows) = stmt.query([]) else { return (tip_paths, texture_paths) };
    let mut work = Work(WORK_BUDGET);
    let mut decoded = 0u64;
    while decoded <= PIXEL_BUDGET {
        let Ok(Some(row)) = rows.next() else { break };
        let Ok(ValueRef::Blob(data)) = row.get_ref(0) else { continue };
        let Some((material, pixels)) = material(data, &mut work) else { continue };
        decoded += pixels;
        let path = match row.get_ref(1) {
            Ok(ValueRef::Text(t)) => String::from_utf8_lossy(t).into_owned(),
            _ => String::new(),
        };
        match material {
            Material::Tip(g) => {
                tips.push(g);
                tip_paths.push(path);
            }
            Material::Texture(g) => {
                textures.push(g);
                texture_paths.push(path);
            }
        }
    }
    for t in textures.iter_mut() {
        t.pixels.iter_mut().for_each(|v| *v = 255 - *v);
    }
    (tip_paths, texture_paths)
}

enum Material {
    Tip(Gray),
    Texture(Gray),
}

/// A MaterialFile blob, with the pixel count it decoded to.
fn material(data: &[u8], work: &mut Work) -> Option<(Material, u64)> {
    if data.starts_with(&PNG_SIGNATURE[..4]) {
        let g = png_density(data, work)?;
        let n = (g.width * g.height) as u64;
        return Some((Material::Tip(g), n));
    }
    let entries = tar_entries(data);
    let texture = entries
        .iter()
        .find(|(name, _)| name.ends_with("icedata/layerData.xml"))
        .is_some_and(|(_, xml)| find(xml, b"PaperTexture", 0).is_some());
    let (_, layer) = entries.iter().find(|(name, _)| name.contains("data/") && name.ends_with(".layer"))?;
    let mut g = layer_image(c2f_pages(layer)?, work)?;
    let n = (g.width * g.height) as u64;
    let peak = u32::from(*g.pixels.iter().max()?);
    if peak == 0 {
        return None;
    }
    // CSP keeps soft tips faint; the densest pixel becomes full paint.
    for v in &mut g.pixels {
        *v = ((u32::from(*v) * 255 + peak / 2) / peak) as u8;
    }
    Some(if texture { (Material::Texture(g), n) } else { (Material::Tip(crop_to_ink(&g)), n) })
}

/// The smallest rectangle around every non-zero pixel.
fn crop_to_ink(g: &Gray) -> Gray {
    let (mut x0, mut y0, mut x1, mut y1) = (usize::MAX, usize::MAX, 0, 0);
    for (y, row) in g.pixels.chunks_exact(g.width.max(1)).enumerate() {
        if let (Some(a), Some(b)) = (row.iter().position(|&v| v != 0), row.iter().rposition(|&v| v != 0)) {
            (x0, x1, y0, y1) = (x0.min(a), x1.max(b), y0.min(y), y);
        }
    }
    if x0 == usize::MAX {
        return g.clone();
    }
    crop(g, x0, y0, x1 + 1 - x0, y1 + 1 - y0)
}

fn crop(g: &Gray, x: usize, y: usize, width: usize, height: usize) -> Gray {
    let mut pixels = Vec::with_capacity(width * height);
    for row in y..y + height {
        let start = row * g.width + x;
        pixels.extend_from_slice(&g.pixels[start..start + width]);
    }
    Gray { width, height, pixels }
}

/// The files of a tar archive (ustar, with pax `path` overrides), by name.
fn tar_entries(data: &[u8]) -> Vec<(String, &[u8])> {
    let mut out = Vec::new();
    let mut pax_path: Option<String> = None;
    let mut at = 0usize;
    for _ in 0..MAX_TAR_ENTRIES {
        let Some(header) = data.get(at..at + 512) else { break };
        if header[0] == 0 {
            break;
        }
        let Some(size) = octal(&header[124..136]) else { break };
        let start = at + 512;
        let Some(body) = usize::try_from(size).ok().and_then(|s| data.get(start..start.checked_add(s)?)) else { break };
        match header[156] {
            b'0' | 0 => {
                let name = pax_path.take().unwrap_or_else(|| {
                    let name = c_string(&header[..100]);
                    let prefix = c_string(&header[345..500]);
                    if &header[257..262] == b"ustar" && !prefix.is_empty() { format!("{prefix}/{name}") } else { name }
                });
                out.push((name, body));
            }
            b'x' => pax_path = pax_path_of(body).or(pax_path),
            _ => {}
        }
        at = start + body.len().div_ceil(512) * 512;
    }
    out
}

fn c_string(field: &[u8]) -> String {
    let end = field.iter().position(|&b| b == 0).unwrap_or(field.len());
    String::from_utf8_lossy(&field[..end]).into_owned()
}

/// A tar number field: octal digits up to a NUL or space.
fn octal(field: &[u8]) -> Option<u64> {
    let mut v = 0u64;
    for &b in field {
        match b {
            0 | b' ' => break,
            b'0'..=b'7' => v = v.checked_mul(8)?.checked_add(u64::from(b - b'0'))?,
            _ => return None,
        }
    }
    Some(v)
}

/// The `path` record of a pax extended header: records are "<len> key=value\n".
fn pax_path_of(body: &[u8]) -> Option<String> {
    let mut at = 0usize;
    let mut path = None;
    while at < body.len() {
        let space = find(body, b" ", at)?;
        let len: usize = std::str::from_utf8(&body[at..space]).ok()?.parse().ok()?;
        let record = body.get(space + 1..at.checked_add(len)?.checked_sub(1)?)?;
        if let Some(value) = record.strip_prefix(b"path=") {
            path = Some(String::from_utf8_lossy(value).into_owned());
        }
        if len == 0 {
            break;
        }
        at += len;
    }
    path
}

/// The plain pages of a C2F layer file: the `dATA` chunk carrying the most
/// whole pages after its 2-byte prefix (the enciphered one never fits).
fn c2f_pages(file: &[u8]) -> Option<&[u8]> {
    if !file.starts_with(&C2F_SIGNATURE) {
        return None;
    }
    let mut at = C2F_SIGNATURE.len();
    let mut best: Option<&[u8]> = None;
    while file.len() - at >= 12 {
        let len = le32(file, at)? as usize;
        let kind = &file[at + 4..at + 8];
        let Some(payload) = (at + 8).checked_add(len).and_then(|end| file.get(at + 8..end)) else { break };
        if file.len() - (at + 8 + len) < 4 {
            break;
        }
        if kind == b"TAIL" {
            break;
        }
        if kind == b"dATA" && len >= PAGE + 2 && (len - 2).is_multiple_of(PAGE) && best.is_none_or(|b| payload.len() > b.len()) {
            best = Some(payload);
        }
        at += 12 + len;
    }
    best.map(|p| &p[2..])
}

/// An SQLite varint: big-endian groups of 7 bits, the ninth byte whole.
fn varint(b: &[u8], at: usize) -> Option<(u64, usize)> {
    let mut v = 0u64;
    for i in 0..9 {
        let byte = *b.get(at + i)?;
        if i == 8 {
            return Some(((v << 8) | u64::from(byte), at + 9));
        }
        v = (v << 7) | u64::from(byte & 0x7F);
        if byte & 0x80 == 0 {
            return Some((v, at + i + 1));
        }
    }
    None
}

/// The pages of the layer database from page 6 on, `PAGE` bytes each.
struct Pages<'a>(&'a [u8]);

impl<'a> Pages<'a> {
    fn count(&self) -> usize {
        self.0.len() / PAGE
    }

    fn page(&self, number: u64) -> Option<&'a [u8]> {
        let index = usize::try_from(number.checked_sub(FIRST_PAGE)?).ok()?;
        self.0.get(index.checked_mul(PAGE)?..)?.get(..PAGE)
    }

    /// The payload of the table-leaf cell at `ptr` on `page`, its overflow
    /// chain followed.
    fn cell(&self, page: &'a [u8], ptr: usize, budget: &mut usize) -> Option<Cow<'a, [u8]>> {
        let (size, at) = varint(page, ptr)?;
        let (_rowid, at) = varint(page, at)?;
        if size > (self.count() * PAGE) as u64 {
            return None;
        }
        let size = size as usize;
        let local = local_payload(size);
        let here = page.get(at..at + local)?;
        if local == size {
            return Some(Cow::Borrowed(here));
        }
        if size > *budget {
            return None;
        }
        *budget -= size;
        let mut next = u64::from(be32(page, at + local)?);
        let mut out = Vec::with_capacity(size);
        out.extend_from_slice(here);
        while out.len() < size {
            let overflow = self.page(next)?;
            next = u64::from(be32(overflow, 0)?);
            let take = (size - out.len()).min(PAGE - 4);
            out.extend_from_slice(&overflow[4..4 + take]);
        }
        Some(Cow::Owned(out))
    }
}

/// How much of a table-leaf payload of `size` bytes stays on its page.
fn local_payload(size: usize) -> usize {
    let max = PAGE - 35;
    let min = (PAGE - 12) * 32 / 255 - 23;
    if size <= max {
        return size;
    }
    let k = min + (size - min) % (PAGE - 4);
    if k <= max { k } else { min }
}

/// A record's columns, each Some(bytes) when it is a BLOB.
fn record_blobs(payload: &[u8]) -> Option<Vec<Option<&[u8]>>> {
    let (header_len, mut at) = varint(payload, 0)?;
    let header_len = usize::try_from(header_len).ok()?;
    let header = payload.get(..header_len)?;
    let mut body = header_len;
    let mut columns = Vec::new();
    while at < header_len {
        if columns.len() >= MAX_RECORD_COLUMNS {
            return None;
        }
        let (kind, next) = varint(header, at)?;
        at = next;
        let len = match kind {
            0 | 8 | 9 => 0,
            1..=4 => kind,
            5 => 6,
            6 | 7 => 8,
            10 | 11 => return None,
            k => (k - 12) / 2,
        };
        let end = body.checked_add(usize::try_from(len).ok()?)?;
        let value = payload.get(body..end)?;
        columns.push((kind >= 12 && kind % 2 == 0).then_some(value));
        body = end;
    }
    Some(columns)
}

/// The picture in a layer database's pages: the Offscreen row with the most
/// tiles, else the largest PNG blob (thumbnails, mostly).
fn layer_image(pages: &[u8], work: &mut Work) -> Option<Gray> {
    let pages = Pages(pages);
    // Each page byte belongs to one cell in a sound file; this leaves room for
    // stale copies but not for cells sharing a chain over and over.
    let mut budget = pages.0.len() * 8 + (1 << 20);
    let mut offscreen: Option<(Gray, usize)> = None;
    let mut png: Option<Gray> = None;
    for index in 0..pages.count() {
        let page = &pages.0[index * PAGE..(index + 1) * PAGE];
        if page[0] != 0x0D {
            continue;
        }
        let cells = usize::from(be16(page, 3)?).min((PAGE - 8) / 2);
        let mut seen = [false; PAGE];
        for c in 0..cells {
            let ptr = usize::from(be16(page, 8 + 2 * c)?);
            if ptr >= PAGE || std::mem::replace(&mut seen[ptr], true) {
                continue;
            }
            let Some(payload) = pages.cell(page, ptr, &mut budget) else { continue };
            let Some(columns) = record_blobs(&payload) else { continue };
            if let (Some(Some(attribute)), Some(Some(blocks))) = (columns.get(4), columns.get(5))
                && let Some((g, tiles)) = offscreen_image(attribute, blocks, work)
                && offscreen.as_ref().is_none_or(|(_, best)| tiles >= *best)
            {
                offscreen = Some((g, tiles));
            }
            if offscreen.is_some() {
                continue;
            }
            for blob in columns.iter().flatten() {
                let Some((w, h)) = png_size(blob) else { continue };
                if png.as_ref().is_some_and(|b| w * h <= b.width * b.height) {
                    continue;
                }
                if let Some(g) = png_density(blob, work) {
                    png = Some(g);
                }
            }
        }
    }
    offscreen.map(|(g, _)| g).or(png)
}

/// Width and height from a PNG's header, when it is one of an allowed size.
fn png_size(data: &[u8]) -> Option<(usize, usize)> {
    if data.len() < 24 || !data.starts_with(&PNG_SIGNATURE) {
        return None;
    }
    let (w, h) = (be32(data, 16)?, be32(data, 20)?);
    (w <= MAX_PNG_SIDE && h <= MAX_PNG_SIDE).then_some((w as usize, h as usize))
}

/// A PNG as density: alpha when it has some, else darkness of the grey.
fn png_density(data: &[u8], work: &mut Work) -> Option<Gray> {
    let (w, h) = png_size(data)?;
    if !work.take(w * h * 4) {
        return None;
    }
    let mut decoder = png::Decoder::new(data);
    decoder.set_transformations(png::Transformations::EXPAND | png::Transformations::STRIP_16);
    let mut reader = decoder.read_info().ok()?;
    let mut buf = vec![0; reader.output_buffer_size()];
    let info = reader.next_frame(&mut buf).ok()?;
    if info.bit_depth != png::BitDepth::Eight || info.width > MAX_PNG_SIDE || info.height > MAX_PNG_SIDE {
        return None;
    }
    let (width, height) = (info.width as usize, info.height as usize);
    let (channels, pick): (usize, fn(&[u8]) -> u8) = match info.color_type {
        png::ColorType::Grayscale => (1, |p| 255 - p[0]),
        png::ColorType::GrayscaleAlpha => (2, |p| p[1]),
        png::ColorType::Rgba => (4, |p| p[3]),
        _ => return None,
    };
    let mut pixels = Vec::with_capacity(width * height);
    for y in 0..height {
        let row = buf.get(y * info.line_size..)?.get(..width * channels)?;
        pixels.extend(row.chunks_exact(channels).map(pick));
    }
    pixels.iter().any(|&v| v != 0).then_some(Gray { width, height, pixels })
}

/// The size and tile grid in an Offscreen Attribute's `Parameter` part.
fn offscreen_grid(attribute: &[u8]) -> Option<[usize; 4]> {
    let label = utf16be("Parameter");
    let mut from = 0;
    loop {
        let at = find(attribute, &label, from)?;
        from = at + 1;
        let end = at + label.len();
        if at < 4 || be32(attribute, at - 4) != Some(9) || attribute.len() < end + 16 {
            continue;
        }
        let v = [0, 4, 8, 12].map(|o| be32(attribute, end + o).unwrap_or(0));
        let [w, h, cols, rows] = v;
        let ok = v.iter().all(|&n| n > 0)
            && cols <= MAX_GRID
            && rows <= MAX_GRID
            && w <= cols * TILE as u32
            && h <= rows * TILE as u32;
        return ok.then(|| v.map(|n| n as usize));
    }
}

/// An Offscreen row's picture as density, with how many tiles it held.
fn offscreen_image(attribute: &[u8], blocks: &[u8], work: &mut Work) -> Option<(Gray, usize)> {
    let [width, height, cols, rows] = offscreen_grid(attribute)?;
    let stride = cols * TILE;
    let begin = utf16be("BlockDataBeginChunk");
    let mut canvas: Vec<u8> = Vec::new();
    let mut tiles = 0;
    let mut at = 0usize;
    while let Some(size) = be32(blocks, at) {
        let size = size as usize;
        let Some(block) = at.checked_add(size).and_then(|end| blocks.get(at..end)) else { break };
        if size < 8 {
            break;
        }
        at += size;
        let name_end = (be32(block, 4)? as usize).checked_mul(2).and_then(|n| n.checked_add(8));
        if name_end.and_then(|e| block.get(8..e)) != Some(&begin[..]) {
            continue;
        }
        let body = &block[8 + begin.len()..];
        let Some(tile) = tile_density(body, cols * rows, work) else { continue };
        if canvas.is_empty() {
            canvas = vec![0; stride * rows * TILE];
        }
        let (tx, ty) = (tile.0 % cols, tile.0 / cols);
        for (y, line) in tile.1.as_chunks::<TILE>().0.iter().enumerate() {
            let start = (ty * TILE + y) * stride + tx * TILE;
            canvas[start..start + TILE].copy_from_slice(line);
        }
        tiles += 1;
    }
    if tiles == 0 {
        return None;
    }
    let full = Gray { width: stride, height: rows * TILE, pixels: canvas };
    Some((crop(&full, 0, 0, width, height), tiles))
}

/// A BlockDataBeginChunk body: the tile's index and its 256 x 256 density.
fn tile_density(body: &[u8], tile_count: usize, work: &mut Work) -> Option<(usize, Vec<u8>)> {
    let field = |i: usize| be32(body, i * 4).map(|v| v as usize);
    let (index, raw_len, w, h, has_data, packed) = (field(0)?, field(1)?, field(2)?, field(3)?, field(4)?, field(5)?);
    if body.len() < 28
        || w != TILE
        || h != TILE
        || has_data == 0
        || (raw_len != TILE_BYTES && raw_len != 2 * TILE_BYTES)
        || index >= tile_count
        || packed > body.len() - 28
        || !work.take(raw_len)
    {
        return None;
    }
    let mut raw = Vec::with_capacity(raw_len);
    flate2::read::ZlibDecoder::new(&body[28..]).take(raw_len as u64).read_to_end(&mut raw).ok()?;
    if raw.len() == 2 * TILE_BYTES {
        // Dark paint: coverage, then grey.
        let (coverage, grey) = raw.split_at(TILE_BYTES);
        let density = coverage.iter().zip(grey).map(|(&a, &g)| (u32::from(a) * (255 - u32::from(g)) / 255) as u8);
        return Some((index, density.collect()));
    }
    (raw.len() == TILE_BYTES).then_some((index, raw))
}

#[cfg(test)]
mod tests {
    use super::*;
    use rusqlite::types::Value;
    use std::io::Write;
    use std::path::PathBuf;
    use std::sync::atomic::{AtomicUsize, Ordering};

    static SEQ: AtomicUsize = AtomicUsize::new(0);

    fn temp(tag: &str) -> PathBuf {
        let n = SEQ.fetch_add(1, Ordering::SeqCst);
        let p = std::env::temp_dir().join(format!("pawlette-sut-{}-{n}-{tag}", std::process::id()));
        let _ = std::fs::remove_file(&p);
        p
    }

    /// Deterministic noise.
    struct Rng(u64);

    impl Rng {
        fn next(&mut self) -> u64 {
            self.0 ^= self.0 << 13;
            self.0 ^= self.0 >> 7;
            self.0 ^= self.0 << 17;
            self.0
        }

        fn below(&mut self, n: usize) -> usize {
            (self.next() % n as u64) as usize
        }
    }

    fn close(a: f64, b: f64) -> bool {
        (a - b).abs() < 1e-9
    }

    fn be(words: &[u32]) -> Vec<u8> {
        words.iter().flat_map(|w| w.to_be_bytes()).collect()
    }

    fn reference(path: &str) -> Vec<u8> {
        let bytes: Vec<u8> = path.encode_utf16().flat_map(u16::to_le_bytes).collect();
        let mut out = be(&[0, 1, 0, bytes.len() as u32]);
        out.extend(bytes);
        out
    }

    fn effector(flags: u32, minimum: u32) -> Vec<u8> {
        be(&[20, 0, flags, minimum, 0])
    }

    fn encode_png(w: u32, h: u32, color: png::ColorType, depth: png::BitDepth, data: &[u8], trns: Option<&[u8]>, palette: Option<&[u8]>) -> Vec<u8> {
        let mut out = Vec::new();
        {
            let mut e = png::Encoder::new(&mut out, w, h);
            e.set_color(color);
            e.set_depth(depth);
            if let Some(p) = palette {
                e.set_palette(p.to_vec());
            }
            if let Some(t) = trns {
                e.set_trns(t.to_vec());
            }
            let mut wr = e.write_header().unwrap();
            wr.write_image_data(data).unwrap();
        }
        out
    }

    fn rgba_png(w: u32, h: u32, alpha: &[u8]) -> Vec<u8> {
        let data: Vec<u8> = alpha.iter().flat_map(|&a| [10, 20, 30, a]).collect();
        encode_png(w, h, png::ColorType::Rgba, png::BitDepth::Eight, &data, None, None)
    }

    fn zlib(data: &[u8]) -> Vec<u8> {
        let mut e = flate2::write::ZlibEncoder::new(Vec::new(), flate2::Compression::default());
        e.write_all(data).unwrap();
        e.finish().unwrap()
    }

    fn block(name: &str, body: &[u8]) -> Vec<u8> {
        let label = utf16be(name);
        let mut out = be(&[(8 + label.len() + body.len()) as u32, name.len() as u32]);
        out.extend(label);
        out.extend_from_slice(body);
        out
    }

    fn tile_block(index: u32, raw_len: u32, has_data: u32, z: &[u8]) -> Vec<u8> {
        let mut body = be(&[index, raw_len, 256, 256, has_data, z.len() as u32, z.len() as u32]);
        body.extend_from_slice(z);
        block("BlockDataBeginChunk", &body)
    }

    fn tile(index: u32, raw: &[u8]) -> Vec<u8> {
        let mut out = tile_block(index, raw.len() as u32, 1, &zlib(raw));
        out.extend(block("BlockDataEndChunk", &[]));
        out
    }

    fn attribute(w: u32, h: u32, cols: u32, rows: u32) -> Vec<u8> {
        let mut out = be(&[16, 40, 20, 20, 9]);
        out.extend(utf16be("Parameter"));
        out.extend(be(&[w, h, cols, rows, 33, 1, 4]));
        out.extend(be(&[9]));
        out.extend(utf16be("InitColor"));
        out.extend(be(&[20, 0, 0, 0, 4]));
        out
    }

    /// The plain pages (6 on) of a 1024-byte-page database holding these
    /// Offscreen rows and, in another table, these PNG blobs.
    fn layer_pages(offscreen: &[(Vec<u8>, Vec<u8>)], thumbs: &[Vec<u8>]) -> Vec<u8> {
        let path = temp("layer.db");
        {
            let db = rusqlite::Connection::open(&path).unwrap();
            db.execute_batch(
                "PRAGMA page_size=1024;
                 CREATE TABLE D1(a); CREATE TABLE D2(a); CREATE TABLE D3(a); CREATE TABLE D4(a);
                 CREATE TABLE Offscreen(_PW_ID INTEGER PRIMARY KEY, MainId, CanvasId, LayerId, Attribute BLOB, BlockData BLOB);
                 CREATE TABLE Thumb(_PW_ID INTEGER PRIMARY KEY, Kind, Image BLOB);",
            )
            .unwrap();
            let roots: Vec<i64> = db
                .prepare("SELECT rootpage FROM sqlite_schema WHERE name IN ('Offscreen', 'Thumb')")
                .unwrap()
                .query_map([], |r| r.get(0))
                .unwrap()
                .map(Result::unwrap)
                .collect();
            assert!(roots.len() == 2 && roots.iter().all(|&r| r >= 6), "{roots:?}");
            for (a, b) in offscreen {
                db.execute("INSERT INTO Offscreen(MainId, CanvasId, LayerId, Attribute, BlockData) VALUES (1, 1, 2, ?, ?)", (a, b))
                    .unwrap();
            }
            for t in thumbs {
                db.execute("INSERT INTO Thumb(Kind, Image) VALUES ('png', ?)", (t,)).unwrap();
            }
        }
        let file = std::fs::read(&path).unwrap();
        std::fs::remove_file(&path).unwrap();
        assert_eq!(u16::from_be_bytes([file[16], file[17]]), 1024);
        assert_eq!(file.len() % 1024, 0);
        file[5 * 1024..].to_vec()
    }

    fn chunk(kind: &[u8; 4], payload: &[u8]) -> Vec<u8> {
        let mut out = (payload.len() as u32).to_le_bytes().to_vec();
        out.extend_from_slice(kind);
        out.extend_from_slice(payload);
        out.extend(crc32fast::hash(payload).to_be_bytes());
        out
    }

    fn c2f(pages: &[u8]) -> Vec<u8> {
        let mut rng = Rng(77);
        let junk: Vec<u8> = (0..5130).map(|_| rng.next() as u8).collect();
        let mut data = vec![0, 0];
        data.extend_from_slice(pages);
        let mut out = C2F_SIGNATURE.to_vec();
        out.extend(chunk(b"HEAD", b"anything"));
        out.extend(chunk(b"dATA", &junk));
        out.extend(chunk(b"dATA", &data));
        out.extend(chunk(b"TAIL", &[]));
        out
    }

    fn tar_header(name: &str, size: usize, kind: u8, prefix: &str) -> Vec<u8> {
        let mut h = vec![0u8; 512];
        h[..name.len()].copy_from_slice(name.as_bytes());
        h[100..108].copy_from_slice(b"0000644\0");
        h[124..136].copy_from_slice(format!("{size:011o}\0").as_bytes());
        h[156] = kind;
        h[257..263].copy_from_slice(b"ustar\0");
        h[263..265].copy_from_slice(b"00");
        h[345..345 + prefix.len()].copy_from_slice(prefix.as_bytes());
        h[148..156].copy_from_slice(b"        ");
        let sum: u32 = h.iter().map(|&b| u32::from(b)).sum();
        h[148..156].copy_from_slice(format!("{sum:06o}\0 ").as_bytes());
        h
    }

    fn tar_entry(out: &mut Vec<u8>, name: &str, kind: u8, prefix: &str, data: &[u8]) {
        out.extend(tar_header(name, data.len(), kind, prefix));
        out.extend_from_slice(data);
        out.resize(out.len().div_ceil(512) * 512, 0);
    }

    fn tar(entries: &[(&str, &[u8])]) -> Vec<u8> {
        let mut out = Vec::new();
        tar_entry(&mut out, "pkg/", b'5', "", &[]);
        for (name, data) in entries {
            tar_entry(&mut out, name, b'0', "", data);
        }
        out.extend([0u8; 1024]);
        out
    }

    fn layer_xml(texture: bool) -> Vec<u8> {
        let kind = if texture { "PaperTexture" } else { "BrushPattern" };
        format!("<?xml version=\"1.0\"?><LayerData><Type>{kind}</Type></LayerData>").into_bytes()
    }

    /// The canvas of a 2 x 1 grid, as the reader should assemble it.
    fn canvas(tile0: Option<&[u8]>, tile1: Option<&[u8]>) -> Vec<u8> {
        let mut c = vec![0u8; 512 * 256];
        for (i, t) in [tile0, tile1].into_iter().enumerate() {
            if let Some(t) = t {
                for y in 0..256 {
                    c[y * 512 + i * 256..][..256].copy_from_slice(&t[y * 256..][..256]);
                }
            }
        }
        c
    }

    fn normalised(mut g: Gray) -> Gray {
        let peak = u32::from(*g.pixels.iter().max().unwrap());
        g.pixels.iter_mut().for_each(|v| *v = ((u32::from(*v) * 255 + peak / 2) / peak) as u8);
        g
    }

    struct Fixture {
        tip_tar: Vec<u8>,
        texture_tar: Vec<u8>,
        tip: Gray,
        texture: Gray,
    }

    /// A tip with two-plane tiles (one tile empty) and a one-plane texture,
    /// each a 300 x 200 picture over a 2 x 1 grid, with what they decode to.
    fn fixture() -> Fixture {
        let mut rng = Rng(12345);
        // Tip: tile 1 only, coverage noise in a box, grey falling across it.
        let mut two = vec![0u8; 2 * TILE_BYTES];
        let mut tip_tile = vec![0u8; TILE_BYTES];
        for y in 20..60 {
            for x in 10..40 {
                let a = (rng.next() % 200) as u8 + 2;
                let g = (x * 3) as u8;
                two[y * 256 + x] = a;
                two[TILE_BYTES + y * 256 + x] = g;
                tip_tile[y * 256 + x] = (u32::from(a) * (255 - u32::from(g)) / 255) as u8;
            }
        }
        // Grey alone paints nothing where there is no coverage.
        two[TILE_BYTES + 5] = 99;
        let mut blocks = tile_block(0, 2 * TILE_BYTES as u32, 0, &[]);
        blocks.extend(block("BlockDataEndChunk", &[]));
        blocks.extend(tile(1, &two));
        blocks.extend(block("BlockStatus", &be(&[12, 2, 4, 1, 1])));
        blocks.extend(block("BlockCheckSum", &be(&[12, 2, 4, 7, 7])));
        let pages = layer_pages(&[(attribute(300, 200, 2, 1), blocks)], &[rgba_png(4, 4, &[255; 16])]);
        let tip_tar = tar(&[("pkg/icedata/layerData.xml", &layer_xml(false)), ("pkg/data/x.layer", &c2f(&pages))]);
        let full = Gray { width: 512, height: 256, pixels: canvas(None, Some(&tip_tile)) };
        let tip = crop_to_ink(&normalised(crop(&full, 0, 0, 300, 200)));
        assert_eq!((tip.width, tip.height), (30, 40));

        // Texture: a ramp in tile 0, noise in tile 1, and bright pixels past
        // the picture's edge that must not count towards the peak.
        let t0: Vec<u8> = (0..TILE_BYTES).map(|i| ((i % 256 * 7 + i / 256 * 3) % 100) as u8).collect();
        let t1: Vec<u8> = (0..TILE_BYTES)
            .map(|i| if i % 256 < 44 && i / 256 < 200 { (rng.next() % 120) as u8 } else { 250 })
            .collect();
        let mut blocks = tile(0, &t0);
        blocks.extend(tile(1, &t1));
        let pages = layer_pages(&[(attribute(300, 200, 2, 1), blocks)], &[]);
        assert!(pages.len() > 4 * PAGE, "the rows should spill to overflow pages");
        let texture_tar = tar(&[("pkg/data/x.layer", &c2f(&pages)), ("pkg/icedata/layerData.xml", &layer_xml(true))]);
        let full = Gray { width: 512, height: 256, pixels: canvas(Some(&t0), Some(&t1)) };
        let mut texture = normalised(crop(&full, 0, 0, 300, 200));
        texture.pixels.iter_mut().for_each(|v| *v = 255 - *v);
        Fixture { tip_tar, texture_tar, tip, texture }
    }

    const VARIANT_COLUMNS: &str = "BrushSize, BrushHardness, BrushInterval, BrushFlow, Opacity, BrushSizeEffector BLOB, \
        BrushOpacityEffector BLOB, BrushFlowEffector BLOB, BrushUseSpray, BrushSpraySize, BrushSprayDensity, \
        BrushRotationEffector, BrushRotationRandomScale, BrushRotationEffectorInSpray, BrushRotationRandomInSpray, \
        BrushUsePatternImage, BrushPatternImageArray BLOB, TextureImage BLOB, TextureDensity, TextureScale, \
        TextureScale2, TextureReverseDensity, BrushUseWaterColor, UseDualBrush";

    fn int(v: i64) -> Value {
        Value::Integer(v)
    }

    fn real(v: f64) -> Value {
        Value::Real(v)
    }

    fn blob(v: Vec<u8>) -> Value {
        Value::Blob(v)
    }

    fn text(v: &str) -> Value {
        Value::Text(v.into())
    }

    /// A .sut: nodes (id, name, variant), variants (id, settings) and
    /// materials (id, data), each inserted in the order given.
    fn write_sut(
        variant_columns: &str,
        nodes: &[(i64, Value, i64)],
        variants: &[(i64, Vec<(&str, Value)>)],
        materials: Option<&[(i64, Value)]>,
    ) -> PathBuf {
        let path = temp("brush.sut");
        let db = rusqlite::Connection::open(&path).unwrap();
        db.execute_batch(&format!(
            "CREATE TABLE Node(_PW_ID INTEGER PRIMARY KEY, NodeName TEXT, NodeVariantID INTEGER);
             CREATE TABLE Variant(_PW_ID INTEGER PRIMARY KEY, VariantID INTEGER{variant_columns});"
        ))
        .unwrap();
        db.execute_batch("BEGIN").unwrap();
        for (id, name, variant) in nodes {
            db.execute("INSERT INTO Node VALUES (?, ?, ?)", (id, name, variant)).unwrap();
        }
        for (id, settings) in variants {
            let names: String = settings.iter().map(|(n, _)| format!(", {n}")).collect();
            let marks: String = settings.iter().map(|_| ", ?").collect();
            let values = std::iter::once(int(*id)).chain(settings.iter().map(|(_, v)| v.clone()));
            db.execute(&format!("INSERT INTO Variant(VariantID{names}) VALUES (?{marks})"), rusqlite::params_from_iter(values))
                .unwrap();
        }
        if let Some(materials) = materials {
            db.execute_batch("CREATE TABLE MaterialFile(_PW_ID INTEGER PRIMARY KEY, FileData BLOB)").unwrap();
            for (id, data) in materials {
                db.execute("INSERT INTO MaterialFile VALUES (?, ?)", (id, data)).unwrap();
            }
        }
        db.execute_batch("COMMIT").unwrap();
        path
    }

    fn full_sut(f: &Fixture) -> PathBuf {
        let mut l0 = reference("whole");
        l0[12..16].copy_from_slice(&[0, 0, 0, 0]);
        let nodes = [
            (5, Value::Null, 40),
            (3, text("Spray"), 20),
            (1, text("Pen"), 10),
            (4, text("Clamp"), 30),
            (2, text("Orphan"), 999),
        ];
        let variants = vec![
            (
                10,
                vec![
                    ("BrushSize", int(30)),
                    ("BrushHardness", int(50)),
                    ("BrushInterval", int(25)),
                    ("BrushFlow", real(80.0)),
                    ("Opacity", int(60)),
                    ("BrushSizeEffector", blob(effector(0x10 | 0x1, 30))),
                    ("BrushUseSpray", int(0)),
                    ("BrushRotationEffector", int(0x83)),
                    ("BrushRotationRandomScale", int(40)),
                    ("BrushUsePatternImage", int(1)),
                    ("BrushPatternImageArray", blob(reference("tips/a"))),
                    ("TextureImage", blob(reference("paper/one"))),
                    ("TextureDensity", int(70)),
                    ("TextureScale", int(999)),
                    ("TextureScale2", int(250)),
                    ("TextureReverseDensity", int(1)),
                    ("BrushUseWaterColor", int(0)),
                    ("UseDualBrush", int(1)),
                ],
            ),
            (
                20,
                vec![
                    ("BrushSize", int(100)),
                    ("BrushUseSpray", int(1)),
                    ("BrushSpraySize", int(10)),
                    ("BrushSprayDensity", real(7.6)),
                    ("BrushRotationEffector", int(2)),
                    ("BrushRotationRandomScale", int(50)),
                    ("BrushRotationEffectorInSpray", real(129.9)),
                    ("BrushRotationRandomInSpray", int(150)),
                    ("BrushUsePatternImage", int(1)),
                    ("BrushPatternImageArray", blob(reference("tips/b"))),
                    ("BrushFlowEffector", blob(effector(0x10, 0))),
                ],
            ),
            (
                30,
                vec![
                    ("BrushSize", int(5000)),
                    ("BrushHardness", int(-5)),
                    ("BrushInterval", int(0)),
                    ("BrushFlow", int(150)),
                    ("Opacity", int(0)),
                    ("BrushSizeEffector", blob(effector(0x08, 30))),
                    ("BrushOpacityEffector", blob(effector(0x10, 101))),
                    ("BrushFlowEffector", blob(vec![0, 0, 0, 20, 0, 0, 0, 0, 0, 0, 0, 0x10, 0, 0, 0, 5])),
                    ("BrushUsePatternImage", int(0)),
                    ("BrushPatternImageArray", blob(reference("tips/c"))),
                    ("BrushUseWaterColor", int(1)),
                    ("BrushUseSpray", int(1)),
                    ("BrushSpraySize", int(1)),
                    ("BrushSprayDensity", int(100)),
                    ("TextureImage", blob(l0)),
                    ("TextureScale", real(0.5)),
                    ("TextureDensity", text("abc")),
                ],
            ),
            (
                40,
                vec![
                    ("BrushSize", text("big")),
                    ("BrushUsePatternImage", int(1)),
                    ("BrushPatternImageArray", blob(reference("tips/c"))),
                    ("TextureImage", blob(reference("paper/one"))),
                    ("BrushHardness", Value::Blob(vec![1, 2])),
                ],
            ),
        ];
        let materials = [
            (4, blob(f.texture_tar.clone())),
            (2, blob(b"not a material at all".to_vec())),
            (1, blob(f.tip_tar.clone())),
            (3, blob(rgba_png(3, 2, &[0, 10, 255, 128, 0, 7]))),
            (5, Value::Null),
            (6, blob(tar(&[("pkg/icedata/layerData.xml", &layer_xml(false))]))),
        ];
        write_sut(&format!(", {VARIANT_COLUMNS}"), &nodes, &variants, Some(&materials))
    }

    fn expect_brush(b: &SutBrush, name: &str, nums: [f64; 5], size_pressure: Option<f64>, opacity_pressure: bool) {
        assert_eq!(b.name, name);
        let got = [b.size, b.hardness, b.interval, b.flow, b.opacity];
        assert!(got.iter().zip(nums).all(|(&g, e)| close(g, e)), "{name}: {got:?} vs {nums:?}");
        assert_eq!(b.size_pressure.map(|v| (v * 1e6).round()), size_pressure.map(|v| (v * 1e6).round()), "{name}");
        assert_eq!(b.opacity_pressure, opacity_pressure, "{name}");
    }

    #[test]
    fn reads_a_full_file() {
        let f = fixture();
        let path = full_sut(&f);
        let got = read(path.to_str().unwrap()).unwrap();
        std::fs::remove_file(&path).unwrap();

        assert_eq!(got.tips.len(), 2);
        assert_eq!(got.tips[0], f.tip);
        assert_eq!(*got.tips[0].pixels.iter().max().unwrap(), 255);
        assert_eq!(got.tips[1], Gray { width: 3, height: 2, pixels: vec![0, 10, 255, 128, 0, 7] });
        assert_eq!(got.textures.len(), 1);
        assert_eq!(got.textures[0], f.texture);
        assert_eq!((got.textures[0].width, got.textures[0].height), (300, 200));
        assert_eq!(*got.textures[0].pixels.iter().min().unwrap(), 0);
        for g in got.tips.iter().chain(&got.textures) {
            assert_eq!(g.pixels.len(), g.width * g.height);
        }

        let names: Vec<&str> = got.brushes.iter().map(|b| b.name.as_str()).collect();
        assert_eq!(names, ["Pen", "Spray", "Clamp", ""]);
        let [pen, spray, clamp, lost] = &got.brushes[..] else { panic!() };

        expect_brush(pen, "Pen", [30.0, 0.5, 0.25, 0.8, 0.6], Some(0.3), false);
        assert!(!pen.spray && pen.particle == 0.0 && pen.spray_density == 0);
        assert!(close(pen.angle_random, 0.4));
        assert_eq!((pen.tip, pen.texture), (Some(0), Some(0)));
        assert!(close(pen.texture_density, 0.7) && close(pen.texture_scale, 2.5) && pen.texture_reverse);
        assert!(!pen.watercolor);

        expect_brush(spray, "Spray", [100.0, 1.0, 0.1, 1.0, 1.0], None, true);
        assert!(spray.spray && close(spray.particle, 0.1) && spray.spray_density == 8);
        assert!(close(spray.angle_random, 1.0));
        assert_eq!((spray.tip, spray.texture), (Some(1), None));
        assert!(spray.texture_density == 0.0 && spray.texture_scale == 0.0 && !spray.texture_reverse);

        expect_brush(clamp, "Clamp", [2000.0, 0.0, 0.01, 1.0, 0.01], None, false);
        assert!(clamp.spray && close(clamp.particle, 0.02) && clamp.spray_density == 16);
        assert_eq!(clamp.angle_random, 0.0);
        assert_eq!((clamp.tip, clamp.texture), (None, None));
        assert!(close(clamp.texture_density, 1.0) && close(clamp.texture_scale, 0.01) && !clamp.texture_reverse);
        assert!(clamp.watercolor);

        expect_brush(lost, "", [20.0, 1.0, 0.1, 1.0, 1.0], None, false);
        assert_eq!((lost.tip, lost.texture), (None, Some(0)));
        assert!(close(lost.texture_density, 1.0) && close(lost.texture_scale, 1.0) && !lost.texture_reverse);

        assert_eq!(
            got.notes,
            [
                "brushes whose tip image is not in the file (a round tip stands in): 1",
                "brushes whose paper texture is not in the file: 1",
                "the file does not say which image belongs to which brush: matched in the order the brushes use them",
            ]
        );
    }

    #[test]
    fn missing_columns_and_tables_give_defaults() {
        let nodes = [(1, text("Bare"), 7), (2, blob(vec![b'x']), 7)];
        let path = write_sut("", &nodes, &[(7, vec![])], None);
        let got = read(path.to_str().unwrap()).unwrap();
        std::fs::remove_file(&path).unwrap();
        assert_eq!(got.brushes.len(), 2);
        assert_eq!(got.brushes[1].name, "");
        let want = SutBrush {
            name: "Bare".into(),
            size: 20.0,
            hardness: 1.0,
            interval: 0.1,
            flow: 1.0,
            opacity: 1.0,
            size_pressure: None,
            opacity_pressure: false,
            spray: false,
            particle: 0.0,
            spray_density: 0,
            angle_random: 0.0,
            tip: None,
            texture: None,
            texture_density: 0.0,
            texture_scale: 0.0,
            texture_reverse: false,
            watercolor: false,
            direction: 0.0,
            along_line: false,
            size_curve: vec![],
            opacity_curve: vec![],
            tips: vec![],
            dual_tip: None,
            plain: vec![],
        };
        assert_eq!(got.brushes[0], want);
        assert!(got.tips.is_empty() && got.textures.is_empty() && got.notes.is_empty());
    }

    #[test]
    fn references_without_materials_table() {
        let settings = vec![
            ("BrushUsePatternImage", int(1)),
            ("BrushPatternImageArray", blob(reference("a"))),
            ("TextureImage", blob(reference("b"))),
            ("TextureScale", int(300)),
        ];
        let path = write_sut(&format!(", {VARIANT_COLUMNS}"), &[(1, text("x"), 1)], &[(1, settings)], None);
        let got = read(path.to_str().unwrap()).unwrap();
        std::fs::remove_file(&path).unwrap();
        let b = &got.brushes[0];
        assert_eq!((b.tip, b.texture), (None, None));
        assert!(close(b.texture_scale, 3.0));
        assert_eq!(got.notes.len(), 2);
    }

    #[test]
    fn brush_count_is_capped() {
        let nodes: Vec<(i64, Value, i64)> = (1..=1005).map(|i| (i, text(&format!("b{i}")), 1)).collect();
        let path = write_sut("", &nodes, &[(1, vec![])], None);
        let got = read(path.to_str().unwrap()).unwrap();
        std::fs::remove_file(&path).unwrap();
        assert_eq!(got.brushes.len(), MAX_BRUSHES);
        assert_eq!(got.brushes[999].name, "b1000");
    }

    #[test]
    fn errors() {
        let missing = temp("missing.sut");
        assert!(read(missing.to_str().unwrap()).is_err());

        let junk = temp("junk.sut");
        std::fs::write(&junk, b"this is not an SQLite file, not even close, but long enough to look at").unwrap();
        let e = read(junk.to_str().unwrap()).unwrap_err();
        assert!(e.starts_with("not a Clip Studio brush"), "{e}");
        std::fs::remove_file(&junk).unwrap();

        let empty = temp("empty.sut");
        std::fs::write(&empty, b"").unwrap();
        assert!(read(empty.to_str().unwrap()).is_err());
        std::fs::remove_file(&empty).unwrap();

        let other = temp("other.sut");
        rusqlite::Connection::open(&other).unwrap().execute_batch("CREATE TABLE Variant(VariantID)").unwrap();
        let e = read(other.to_str().unwrap()).unwrap_err();
        assert!(e.starts_with("not a Clip Studio brush"), "{e}");
        std::fs::remove_file(&other).unwrap();

        let unmatched = write_sut("", &[(1, text("x"), 5)], &[(6, vec![])], None);
        assert_eq!(read(unmatched.to_str().unwrap()).unwrap_err(), "the file holds no Clip Studio brush");
        std::fs::remove_file(&unmatched).unwrap();
    }

    #[test]
    fn corrupt_files_never_panic() {
        let f = fixture();
        let path = full_sut(&f);
        let good = std::fs::read(&path).unwrap();
        std::fs::remove_file(&path).unwrap();
        let mut rng = Rng(99);
        let probe = temp("fuzz.sut");
        for i in 0..600 {
            let mut bytes = good.clone();
            if i % 4 == 0 {
                bytes.truncate(rng.below(bytes.len()));
            } else {
                for _ in 0..1 + rng.below(16) {
                    let at = rng.below(bytes.len());
                    bytes[at] = rng.next() as u8;
                }
            }
            std::fs::write(&probe, &bytes).unwrap();
            if let Ok(got) = read(probe.to_str().unwrap()) {
                for b in &got.brushes {
                    assert!(b.tip.is_none_or(|k| k < got.tips.len()));
                    assert!(b.texture.is_none_or(|k| k < got.textures.len()));
                }
                for g in got.tips.iter().chain(&got.textures) {
                    assert_eq!(g.pixels.len(), g.width * g.height);
                }
            }
        }
        let _ = std::fs::remove_file(&probe);
    }

    #[test]
    fn corrupt_materials_never_panic() {
        let f = fixture();
        let mut rng = Rng(4242);
        let pngs = [rgba_png(3, 2, &[0, 10, 255, 128, 0, 7]), encode_png(2, 2, png::ColorType::Grayscale, png::BitDepth::Eight, &[0, 50, 100, 200], None, None)];
        for good in [&f.tip_tar, &f.texture_tar, &pngs[0], &pngs[1]] {
            let step = (good.len() / 300).max(1);
            for len in (0..good.len()).step_by(step) {
                check_material(&good[..len]);
            }
            for _ in 0..300 {
                let mut bytes = good.clone();
                for _ in 0..1 + rng.below(8) {
                    let at = rng.below(bytes.len());
                    bytes[at] ^= 1 << rng.below(8);
                }
                check_material(&bytes);
            }
        }
        // The layer file's own pages, damaged where the records are.
        let layer = &tar_entries(&f.texture_tar)[0].1.to_vec();
        let start = C2F_SIGNATURE.len() + 12 + 8 + 12 + 5130 + 8 + 2;
        for _ in 0..300 {
            let mut bytes = layer.clone();
            for _ in 0..1 + rng.below(4) {
                let at = start + rng.below(bytes.len() - start - 12);
                bytes[at] = rng.next() as u8;
            }
            if let Some(pages) = c2f_pages(&bytes)
                && let Some(g) = layer_image(pages, &mut Work(WORK_BUDGET))
            {
                assert_eq!(g.pixels.len(), g.width * g.height);
            }
        }
    }

    fn check_material(data: &[u8]) {
        if let Some((Material::Tip(g) | Material::Texture(g), n)) = material(data, &mut Work(WORK_BUDGET)) {
            assert_eq!(g.pixels.len(), g.width * g.height);
            assert!(n >= (g.width * g.height) as u64);
        }
    }

    #[test]
    fn effector_blobs() {
        assert_eq!(pressure_minimum(&effector(0x10, 30)), Some(0.3));
        assert_eq!(pressure_minimum(&effector(0x10, 0)), Some(0.0));
        assert_eq!(pressure_minimum(&effector(0x10, 100)), Some(1.0));
        assert_eq!(pressure_minimum(&effector(0x10, 101)), None);
        assert_eq!(pressure_minimum(&effector(0x0F, 30)), None);
        assert_eq!(pressure_minimum(&be(&[19, 0, 0x10, 30, 0])), None);
        assert_eq!(pressure_minimum(&be(&[20, 0, 0x10, 30])), None);
        assert_eq!(pressure_minimum(&[]), None);
    }

    #[test]
    fn reference_keys() {
        let r = reference("C:/brush/tip.png");
        assert_eq!(reference_key(&r).unwrap(), r[16..].to_vec());
        assert_eq!(reference_key(&r[..15]), None);
        let mut none = r.clone();
        none[4..8].copy_from_slice(&[0; 4]);
        assert_eq!(reference_key(&none), None);
        let mut long = r.clone();
        long[12..16].copy_from_slice(&1000u32.to_be_bytes());
        assert_eq!(reference_key(&long).unwrap(), long);
        let bare = be(&[0, 1, 0, 0]);
        assert_eq!(reference_key(&bare).unwrap(), bare);
        let mut two = r.clone();
        two.extend(reference("second"));
        assert_eq!(reference_key(&two).unwrap(), r[16..].to_vec());
    }

    #[test]
    fn varints_and_local_sizes() {
        assert_eq!(varint(&[0x05], 0), Some((5, 1)));
        assert_eq!(varint(&[0x81, 0x00], 0), Some((128, 2)));
        assert_eq!(varint(&[0xFF; 9], 0), Some((u64::MAX, 9)));
        assert_eq!(varint(&[0x81], 0), None);
        assert_eq!(varint(&[1, 2], 2), None);
        assert_eq!(local_payload(989), 989);
        assert_eq!(local_payload(990), 103);
        assert_eq!(local_payload(2000), 980);
    }

    #[test]
    fn png_densities() {
        let mut w = Work(WORK_BUDGET);
        let gray = encode_png(2, 2, png::ColorType::Grayscale, png::BitDepth::Eight, &[0, 50, 255, 200], None, None);
        assert_eq!(png_density(&gray, &mut w).unwrap().pixels, [255, 205, 0, 55]);
        let white = encode_png(2, 1, png::ColorType::Grayscale, png::BitDepth::Eight, &[255, 255], None, None);
        assert_eq!(png_density(&white, &mut w), None);
        let rgb = encode_png(1, 1, png::ColorType::Rgb, png::BitDepth::Eight, &[1, 2, 3], None, None);
        assert_eq!(png_density(&rgb, &mut w), None);
        let keyed = encode_png(3, 1, png::ColorType::Grayscale, png::BitDepth::Eight, &[9, 0, 9], Some(&[0, 9]), None);
        assert_eq!(png_density(&keyed, &mut w).unwrap().pixels, [0, 255, 0]);
        let palette = encode_png(4, 1, png::ColorType::Indexed, png::BitDepth::Two, &[0b00_01_10_00], Some(&[0, 80, 255]), Some(&[0; 9]));
        assert_eq!(png_density(&palette, &mut w).unwrap().pixels, [0, 80, 255, 0]);
        let deep: Vec<u8> = [0x1234u16, 0xFFFF, 0x0000, 0x8000].iter().flat_map(|v| v.to_be_bytes()).collect();
        let deep = encode_png(2, 1, png::ColorType::GrayscaleAlpha, png::BitDepth::Sixteen, &deep, None, None);
        assert_eq!(png_density(&deep, &mut w).unwrap().pixels, [255, 128]);
        let mut huge = gray.clone();
        huge[16..20].copy_from_slice(&8193u32.to_be_bytes());
        assert_eq!(png_density(&huge, &mut w), None);
        assert_eq!(png_density(&gray, &mut Work(4)), None);
        assert_eq!(png_density(&gray[..23], &mut w), None);
        // A bare PNG material is a tip as decoded, not normalised.
        let Some((Material::Tip(g), 4)) = material(&gray, &mut w) else { panic!() };
        assert_eq!(g.pixels, [255, 205, 0, 55]);
    }

    #[test]
    fn tar_names() {
        let mut t = Vec::new();
        tar_entry(&mut t, "x.layer", b'0', "deep/data", b"one");
        tar_entry(&mut t, "PaxHeaders/y", b'x', "", b"29 path=long/data/real.layer\n12 mtime=12\n");
        tar_entry(&mut t, "short", b'0', "", b"two");
        tar_entry(&mut t, "link", b'2', "", b"");
        tar_entry(&mut t, "plain", 0, "", b"three");
        let names: Vec<_> = tar_entries(&t).into_iter().map(|(n, d)| (n, d.to_vec())).collect();
        assert_eq!(
            names,
            [
                ("deep/data/x.layer".to_string(), b"one".to_vec()),
                ("long/data/real.layer".into(), b"two".to_vec()),
                ("plain".into(), b"three".to_vec()),
            ]
        );
        // A size running past the end ends the listing.
        assert_eq!(tar_entries(&t[..512 * 5 + 1]).len(), 1);
        let mut bad = t.clone();
        bad[512 * 2 + 124] = b'9';
        assert_eq!(tar_entries(&bad).len(), 1);
        let mut many = Vec::new();
        for i in 0..300 {
            tar_entry(&mut many, &format!("f{i}"), b'0', "", b"z");
        }
        assert_eq!(tar_entries(&many).len(), MAX_TAR_ENTRIES);
    }

    #[test]
    fn c2f_chunks() {
        let page = |n: usize, fill: u8| {
            let mut v = vec![0, 0];
            v.extend(vec![fill; n * PAGE]);
            v
        };
        let mut file = C2F_SIGNATURE.to_vec();
        file.extend(chunk(b"dATA", &[7; 5130]));
        file.extend(chunk(b"dATA", &page(2, 1)));
        file.extend(chunk(b"dATA", &page(3, 2)));
        file.extend(chunk(b"dATA", &page(3, 3)));
        let mut tailed = file.clone();
        tailed.extend(chunk(b"TAIL", &[]));
        tailed.extend(chunk(b"dATA", &page(9, 4)));
        let got = c2f_pages(&tailed).unwrap();
        assert_eq!((got.len(), got[0]), (3 * PAGE, 2));
        // A length past the end stops the walk with what came before.
        let mut cut = file.clone();
        cut.extend(chunk(b"dATA", &page(9, 4)));
        cut.truncate(cut.len() - 10);
        assert_eq!(c2f_pages(&cut).unwrap()[0], 2);
        assert_eq!(c2f_pages(&file[..8]), None);
        assert_eq!(c2f_pages(b"\x89PNG\r\n\x1a\n"), None);
    }

    #[test]
    fn layers_without_offscreen_use_the_largest_png() {
        let small = rgba_png(2, 2, &[255; 4]);
        let big = rgba_png(3, 2, &[0, 10, 20, 0, 40, 0]);
        let same = rgba_png(2, 3, &[1; 6]);
        let pages = layer_pages(&[], &[small, big, same]);
        let g = layer_image(&pages, &mut Work(WORK_BUDGET)).unwrap();
        assert_eq!(g, Gray { width: 3, height: 2, pixels: vec![0, 10, 20, 0, 40, 0] });
        // As a tar tip it is normalised and cropped.
        let t = tar(&[("pkg/data/x.layer", &c2f(&pages))]);
        let Some((Material::Tip(g), 6)) = material(&t, &mut Work(WORK_BUDGET)) else { panic!() };
        assert_eq!(g, Gray { width: 2, height: 2, pixels: vec![64, 128, 255, 0] });
        assert!(layer_image(&layer_pages(&[], &[]), &mut Work(WORK_BUDGET)).is_none());
    }

    #[test]
    fn offscreen_with_most_tiles_wins() {
        let plane = |v: u8| vec![v; TILE_BYTES];
        let one = tile(0, &plane(10));
        let mut two = tile(0, &plane(20));
        two.extend(tile(1, &plane(30)));
        let mut later = tile(0, &plane(40));
        later.extend(tile(1, &plane(50)));
        let a = attribute(512, 10, 2, 1);
        let pages = layer_pages(&[(a.clone(), one), (a.clone(), two), (a.clone(), later)], &[rgba_png(9, 9, &[255; 81])]);
        let g = layer_image(&pages, &mut Work(WORK_BUDGET)).unwrap();
        assert_eq!((g.width, g.height, g.pixels[0], g.pixels[300]), (512, 10, 40, 50));
        // With no tile left decodable, the thumbnail stands in.
        let pages = layer_pages(&[(a, block("BlockStatus", &[0; 8]))], &[rgba_png(9, 9, &[255; 81])]);
        assert_eq!(layer_image(&pages, &mut Work(WORK_BUDGET)).unwrap().width, 9);
    }

    #[test]
    fn tiles() {
        let mut w = Work(WORK_BUDGET);
        let body = |index: u32, raw_len: u32, raw: &[u8]| {
            let z = zlib(raw);
            let mut b = be(&[index, raw_len, 256, 256, 1, z.len() as u32, z.len() as u32]);
            b.extend(z);
            b
        };
        let plane = vec![77u8; TILE_BYTES];
        assert_eq!(tile_density(&body(3, 65536, &plane), 4, &mut w).unwrap(), (3, plane.clone()));
        // A two-plane tile that inflates to one plane is kept as it is.
        assert_eq!(tile_density(&body(0, 131072, &plane), 4, &mut w).unwrap().1, plane);
        assert!(tile_density(&body(0, 131072, &plane[..1000]), 4, &mut w).is_none());
        assert!(tile_density(&body(0, 65536, &plane[..1000]), 4, &mut w).is_none());
        assert!(tile_density(&body(4, 65536, &plane), 4, &mut w).is_none());
        assert!(tile_density(&body(0, 65535, &plane), 4, &mut w).is_none());
        let mut lying = body(0, 65536, &plane);
        lying[20..24].copy_from_slice(&100_000u32.to_be_bytes());
        assert!(tile_density(&lying, 4, &mut w).is_none());
        let mut broken = body(0, 65536, &plane);
        broken.truncate(34);
        broken[20..24].copy_from_slice(&6u32.to_be_bytes());
        assert!(tile_density(&broken, 4, &mut w).is_none());
        assert!(tile_density(&body(0, 65536, &plane)[..27], 4, &mut w).is_none());
        assert!(tile_density(&body(0, 65536, &plane), 4, &mut Work(1000)).is_none());

        let mut two = vec![255u8; 2 * TILE_BYTES];
        two[TILE_BYTES..].fill(0);
        two[0] = 100;
        two[TILE_BYTES] = 100;
        two[1] = 0;
        two[TILE_BYTES + 1] = 255;
        let got = tile_density(&body(1, 131072, &two), 2, &mut w).unwrap().1;
        assert_eq!(&got[..3], &[60, 0, 255]);
    }

    #[test]
    fn attribute_grids() {
        assert_eq!(offscreen_grid(&attribute(300, 200, 2, 1)), Some([300, 200, 2, 1]));
        assert_eq!(offscreen_grid(&attribute(513, 200, 2, 1)), None);
        assert_eq!(offscreen_grid(&attribute(300, 0, 2, 1)), None);
        assert_eq!(offscreen_grid(&attribute(8192, 8192, 32, 32)), Some([8192, 8192, 32, 32]));
        assert_eq!(offscreen_grid(&attribute(300, 200, 33, 1)), None);
        let mut short = be(&[9]);
        short.extend(utf16be("Parameter"));
        short.extend(be(&[1, 1, 1]));
        assert_eq!(offscreen_grid(&short), None);
        // A label without its length is passed over for a later one.
        let mut later = utf16be("Parameter");
        later.extend(attribute(10, 10, 1, 1));
        assert_eq!(offscreen_grid(&later), Some([10, 10, 1, 1]));
    }

    #[test]
    fn hostile_pages_end() {
        let n = 4;
        let mut pages = vec![0u8; n * PAGE];
        // Page 6: a leaf whose cells all point at one spilling cell, its
        // chain running round page 7 for ever.
        pages[0] = 0x0D;
        pages[3..5].copy_from_slice(&0xFFFFu16.to_be_bytes());
        for c in 0..20 {
            pages[8 + 2 * c..10 + 2 * c].copy_from_slice(&[0x00, 0x40]);
        }
        let cell = 0x40;
        pages[cell..cell + 3].copy_from_slice(&[0x9F, 0x20, 0x01]); // payload 4000, rowid 1
        let local = local_payload(4000);
        pages[cell + 3 + local..cell + 7 + local].copy_from_slice(&7u32.to_be_bytes());
        pages[PAGE..PAGE + 4].copy_from_slice(&7u32.to_be_bytes());
        // Page 8: a leaf with pointers past the page and a cell too large.
        pages[2 * PAGE] = 0x0D;
        pages[2 * PAGE + 3..2 * PAGE + 7].copy_from_slice(&[0, 2, 0xFF, 0xFF]);
        pages[2 * PAGE + 9..2 * PAGE + 11].copy_from_slice(&[0x01, 0x00]);
        pages[2 * PAGE + 0x100..2 * PAGE + 0x105].copy_from_slice(&[0x84, 0x80, 0x80, 0x00, 0x01]);
        // Page 9 points its overflow at a page that is not there.
        pages[3 * PAGE] = 0x0D;
        pages[3 * PAGE + 3..3 * PAGE + 5].copy_from_slice(&[0, 1]);
        pages[3 * PAGE + 8..3 * PAGE + 10].copy_from_slice(&[0x00, 0x20]);
        pages[3 * PAGE + 0x20..3 * PAGE + 0x23].copy_from_slice(&[0x9F, 0x20, 0x01]);
        pages[3 * PAGE + 0x23 + local..3 * PAGE + 0x27 + local].copy_from_slice(&50u32.to_be_bytes());
        assert!(layer_image(&pages, &mut Work(WORK_BUDGET)).is_none());
        let mut plenty = usize::MAX;
        assert!(Pages(&pages).cell(&pages[3 * PAGE..4 * PAGE], 0x20, &mut plenty).is_none());
        assert_eq!(Pages(&pages).cell(&pages[..PAGE], cell, &mut 1_000_000).unwrap().len(), 4000);
        assert!(Pages(&pages).cell(&pages[..PAGE], cell, &mut 10).is_none());
    }

    #[test]
    fn records() {
        // Header: size 6, then NULL, int8, 2-byte blob, 1-char text, float.
        let rec = [6u8, 0, 1, 16, 15, 7, 42, 0xAB, 0xCD, b'z', 0, 0, 0, 0, 0, 0, 0, 0];
        let cols = record_blobs(&rec).unwrap();
        assert_eq!(cols, [None, None, Some(&[0xAB, 0xCD][..]), None, None]);
        assert!(record_blobs(&rec[..rec.len() - 1]).is_none());
        assert!(record_blobs(&[3, 10, 0]).is_none());
        assert!(record_blobs(&[9, 0]).is_none());
        let wide: Vec<u8> = [0xA7, 0x08].into_iter().chain(std::iter::repeat_n(0, 5000)).collect();
        assert!(record_blobs(&wide).is_none());
    }
}
