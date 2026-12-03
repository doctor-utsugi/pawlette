//! ICC profiles, read far enough to soft-proof on a printer profile: the A2B and B2A
//! lookup tables in their four forms (lut8 `mft1`, lut16 `mft2`, lutAtoB `mAB `,
//! lutBtoA `mBA `), their curves (`curv`, `para`) and their colour tables, interpolated
//! as littleCMS does (tetrahedral on three inputs; a fourth input linear between two
//! tetrahedral lookups). The profile connection space may be Lab or XYZ.

pub struct Profile {
    pub space: [u8; 4],
    pub pcs: [u8; 4],
    tags: Vec<([u8; 4], usize, usize)>,
    data: Vec<u8>,
}

enum Curve {
    Gamma(f64),
    Table(Vec<f64>),
    Param(u16, [f64; 7]),
}

impl Curve {
    fn eval(&self, x: f64) -> f64 {
        let x = x.clamp(0.0, 1.0);
        match self {
            Curve::Gamma(g) => x.powf(*g),
            Curve::Table(t) => table(t, x),
            Curve::Param(kind, p) => {
                let (g, a, b, c, d, e, f) = (p[0], p[1], p[2], p[3], p[4], p[5], p[6]);
                let y = match kind {
                    0 => x.powf(g),
                    1 => if x >= -b / a { (a * x + b).max(0.0).powf(g) } else { 0.0 },
                    2 => if x >= -b / a { (a * x + b).max(0.0).powf(g) + c } else { c },
                    3 => if x >= d { (a * x + b).max(0.0).powf(g) } else { c * x },
                    _ => if x >= d { (a * x + b).max(0.0).powf(g) + e } else { c * x + f },
                };
                y.clamp(0.0, 1.0)
            }
        }
    }
}

fn table(t: &[f64], x: f64) -> f64 {
    if t.is_empty() {
        return x;
    }
    if t.len() == 1 {
        return t[0];
    }
    let p = x * (t.len() - 1) as f64;
    let i = (p.floor() as usize).min(t.len() - 2);
    let f = p - i as f64;
    t[i] + (t[i + 1] - t[i]) * f
}

/// A colour table: `grid` points along each of `inputs` axes, `outputs` values each, 0..1.
struct Clut {
    grid: Vec<usize>,
    outputs: usize,
    values: Vec<f64>,
}

impl Clut {
    fn at(&self, idx: &[usize]) -> usize {
        let mut o = 0;
        for (k, &i) in idx.iter().enumerate() {
            o = o * self.grid[k] + i;
        }
        o * self.outputs
    }

    /// Three inputs, tetrahedral: the cube round the point split in six by its diagonal.
    fn tetra(&self, lead: &[usize], v: [f64; 3], out: &mut [f64]) {
        let mut base = [0usize; 3];
        let mut f = [0f64; 3];
        let off = lead.len();
        for k in 0..3 {
            let n = self.grid[off + k];
            let p = v[k].clamp(0.0, 1.0) * (n - 1) as f64;
            base[k] = (p.floor() as usize).min(n.saturating_sub(2));
            f[k] = if n > 1 { p - base[k] as f64 } else { 0.0 };
        }
        let corner = |dx: usize, dy: usize, dz: usize| -> usize {
            let mut idx: Vec<usize> = lead.to_vec();
            idx.push((base[0] + dx).min(self.grid[off] - 1));
            idx.push((base[1] + dy).min(self.grid[off + 1] - 1));
            idx.push((base[2] + dz).min(self.grid[off + 2] - 1));
            self.at(&idx)
        };
        let (rx, ry, rz) = (f[0], f[1], f[2]);
        let c0 = corner(0, 0, 0);
        let c111 = corner(1, 1, 1);
        let (c1, c2, c3, a, b, c);
        if rx >= ry && ry >= rz {
            c1 = corner(1, 0, 0); c2 = corner(1, 1, 0); c3 = c111; a = rx; b = ry; c = rz;
        } else if rx >= rz && rz >= ry {
            c1 = corner(1, 0, 0); c2 = corner(1, 0, 1); c3 = c111; a = rx; b = rz; c = ry;
        } else if rz >= rx && rx >= ry {
            c1 = corner(0, 0, 1); c2 = corner(1, 0, 1); c3 = c111; a = rz; b = rx; c = ry;
        } else if ry >= rx && rx >= rz {
            c1 = corner(0, 1, 0); c2 = corner(1, 1, 0); c3 = c111; a = ry; b = rx; c = rz;
        } else if ry >= rz && rz >= rx {
            c1 = corner(0, 1, 0); c2 = corner(0, 1, 1); c3 = c111; a = ry; b = rz; c = rx;
        } else {
            c1 = corner(0, 0, 1); c2 = corner(0, 1, 1); c3 = c111; a = rz; b = ry; c = rx;
        }
        for o in 0..self.outputs {
            let v0 = self.values[c0 + o];
            out[o] = v0 + (self.values[c1 + o] - v0) * a + (self.values[c2 + o] - self.values[c1 + o]) * b
                + (self.values[c3 + o] - self.values[c2 + o]) * c;
        }
    }

    fn eval(&self, input: &[f64]) -> Vec<f64> {
        let mut out = vec![0.0; self.outputs];
        match input.len() {
            3 => self.tetra(&[], [input[0], input[1], input[2]], &mut out),
            4 => {
                // The first input linear between the two tetrahedral lookups round it.
                let n = self.grid[0];
                let p = input[0].clamp(0.0, 1.0) * (n - 1) as f64;
                let i = (p.floor() as usize).min(n.saturating_sub(2));
                let f = if n > 1 { p - i as f64 } else { 0.0 };
                let rest = [input[1], input[2], input[3]];
                let mut lo = vec![0.0; self.outputs];
                let mut hi = vec![0.0; self.outputs];
                self.tetra(&[i], rest, &mut lo);
                self.tetra(&[(i + 1).min(n - 1)], rest, &mut hi);
                for o in 0..self.outputs {
                    out[o] = lo[o] + (hi[o] - lo[o]) * f;
                }
            }
            1 | 2 => {
                // Few inputs: multilinear.
                let k = input.len();
                let mut base = vec![0usize; k];
                let mut fr = vec![0f64; k];
                for d in 0..k {
                    let n = self.grid[d];
                    let p = input[d].clamp(0.0, 1.0) * (n - 1) as f64;
                    base[d] = (p.floor() as usize).min(n.saturating_sub(2));
                    fr[d] = if n > 1 { p - base[d] as f64 } else { 0.0 };
                }
                for corner in 0..(1usize << k) {
                    let mut w = 1.0;
                    let mut idx = vec![0usize; k];
                    for d in 0..k {
                        let up = corner >> d & 1 == 1;
                        idx[d] = (base[d] + up as usize).min(self.grid[d] - 1);
                        w *= if up { fr[d] } else { 1.0 - fr[d] };
                    }
                    let at = self.at(&idx);
                    for o in 0..self.outputs {
                        out[o] += self.values[at + o] * w;
                    }
                }
            }
            _ => {}
        }
        out
    }
}

/// A lookup tag as stages: curves in, a matrix, curves, a colour table, curves out (the
/// order the tag type says; a stage left out is skipped).
pub struct Lut {
    a_to_b: bool, // mAB/mft: A curves, CLUT, M curves, matrix, B curves; mBA: the other way
    a: Vec<Curve>,
    clut: Option<Clut>,
    m: Vec<Curve>,
    matrix: Option<[f64; 12]>,
    b: Vec<Curve>,
    legacy_lab: bool, // lut16 and lut8 carry Lab in the version 2 encoding
    lut8: bool,
}

fn be16(d: &[u8], o: usize) -> Option<u16> {
    d.get(o..o + 2).map(|b| u16::from_be_bytes([b[0], b[1]]))
}

fn be32(d: &[u8], o: usize) -> Option<u32> {
    d.get(o..o + 4).map(|b| u32::from_be_bytes([b[0], b[1], b[2], b[3]]))
}

fn s15(d: &[u8], o: usize) -> Option<f64> {
    be32(d, o).map(|v| v as i32 as f64 / 65536.0)
}

/// A curve at `o` and its length in bytes (padded to four, as tags in mAB/mBA are).
fn curve(d: &[u8], o: usize) -> Option<(Curve, usize)> {
    match d.get(o..o + 4)? {
        b"curv" => {
            let n = be32(d, o + 8)? as usize;
            let c = if n == 0 {
                Curve::Gamma(1.0)
            } else if n == 1 {
                Curve::Gamma(be16(d, o + 12)? as f64 / 256.0)
            } else {
                let mut t = Vec::with_capacity(n);
                for i in 0..n {
                    t.push(be16(d, o + 12 + 2 * i)? as f64 / 65535.0);
                }
                Curve::Table(t)
            };
            Some((c, (12 + 2 * n + 3) & !3))
        }
        b"para" => {
            let kind = be16(d, o + 8)?;
            let count = [1, 3, 4, 5, 7].get(kind as usize).copied()?;
            let mut p = [1.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0];
            for i in 0..count {
                p[i] = s15(d, o + 12 + 4 * i)?;
            }
            Some((Curve::Param(kind, p), (12 + 4 * count + 3) & !3))
        }
        _ => None,
    }
}

fn curves(d: &[u8], mut o: usize, n: usize) -> Option<Vec<Curve>> {
    let mut out = Vec::with_capacity(n);
    for _ in 0..n {
        let (c, len) = curve(d, o)?;
        out.push(c);
        o += len;
    }
    Some(out)
}

impl Profile {
    pub fn parse(data: &[u8]) -> Option<Profile> {
        if data.len() < 132 || &data[36..40] != b"acsp" {
            return None;
        }
        let n = be32(data, 128)? as usize;
        let mut tags = Vec::new();
        for i in 0..n.min(200) {
            let at = 132 + 12 * i;
            let sig: [u8; 4] = data.get(at..at + 4)?.try_into().ok()?;
            let off = be32(data, at + 4)? as usize;
            let size = be32(data, at + 8)? as usize;
            if off.checked_add(size)? > data.len() {
                return None;
            }
            tags.push((sig, off, size));
        }
        Some(Profile { space: data[16..20].try_into().ok()?, pcs: data[20..24].try_into().ok()?, tags, data: data.to_vec() })
    }

    fn tag(&self, sig: &[u8; 4]) -> Option<&[u8]> {
        self.tags.iter().find(|t| &t.0 == sig).map(|t| &self.data[t.1..t.1 + t.2])
    }

    /// The A2B (device to PCS) or B2A table for `intent` (0 perceptual, 1 relative
    /// colorimetric, 2 saturation), falling back to the perceptual one as ICC says.
    pub fn lut(&self, to_pcs: bool, intent: u8) -> Option<Lut> {
        let names: [&[u8; 4]; 3] = if to_pcs { [b"A2B0", b"A2B1", b"A2B2"] } else { [b"B2A0", b"B2A1", b"B2A2"] };
        let t = self.tag(names[intent.min(2) as usize]).or_else(|| self.tag(names[0]))?;
        Lut::parse(t)
    }
}

impl Lut {
    fn parse(t: &[u8]) -> Option<Lut> {
        match t.get(0..4)? {
            b"mft1" | b"mft2" => {
                let wide = &t[0..4] == b"mft2";
                let (ni, no, g) = (*t.get(8)? as usize, *t.get(9)? as usize, *t.get(10)? as usize);
                if ni == 0 || no == 0 || g < 2 || ni > 8 {
                    return None;
                }
                let mut mtx = [0.0; 12];
                for i in 0..9 {
                    mtx[i] = s15(t, 12 + 4 * i)?;
                }
                let identity = [1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0];
                let has_matrix = mtx[..9].iter().zip(identity.iter()).any(|(a, b)| (a - b).abs() > 1e-6);
                let (n_in, n_out, mut o, size) = if wide {
                    (be16(t, 48)? as usize, be16(t, 50)? as usize, 52usize, 2usize)
                } else {
                    (256usize, 256usize, 48usize, 1usize)
                };
                let read = |o: usize| -> Option<f64> {
                    if size == 2 { be16(t, o).map(|v| v as f64 / 65535.0) } else { t.get(o).map(|&v| v as f64 / 255.0) }
                };
                let mut a = Vec::new();
                for _ in 0..ni {
                    let mut tb = Vec::with_capacity(n_in);
                    for _ in 0..n_in {
                        tb.push(read(o)?);
                        o += size;
                    }
                    a.push(Curve::Table(tb));
                }
                let cells = g.checked_pow(ni as u32)?.checked_mul(no)?;
                let mut values = Vec::with_capacity(cells);
                for _ in 0..cells {
                    values.push(read(o)?);
                    o += size;
                }
                let mut b = Vec::new();
                for _ in 0..no {
                    let mut tb = Vec::with_capacity(n_out);
                    for _ in 0..n_out {
                        tb.push(read(o)?);
                        o += size;
                    }
                    b.push(Curve::Table(tb));
                }
                // lut8/16: matrix (on XYZ input only), input tables, CLUT, output tables.
                Some(Lut {
                    a_to_b: true,
                    a,
                    clut: Some(Clut { grid: vec![g; ni], outputs: no, values }),
                    m: Vec::new(),
                    matrix: if has_matrix { Some(mtx) } else { None },
                    b,
                    legacy_lab: true,
                    lut8: !wide,
                })
            }
            sig @ (b"mAB " | b"mBA ") => {
                let a_to_b = sig == b"mAB ";
                let (ni, no) = (*t.get(8)? as usize, *t.get(9)? as usize);
                let off = |k: usize| be32(t, 12 + 4 * k).map(|v| v as usize);
                let (ob, omc, om, oc, oa) = (off(0)?, off(1)?, off(2)?, off(3)?, off(4)?);  // B, matrix, M, CLUT, A
                // B curves run on the PCS side: inputs of mBA, outputs of mAB.
                let pcs_n = if a_to_b { no } else { ni };
                let dev_n = if a_to_b { ni } else { no };
                let b = if ob != 0 { curves(t, ob, pcs_n)? } else { Vec::new() };
                let m = if om != 0 { curves(t, om, pcs_n)? } else { Vec::new() };
                let a = if oa != 0 { curves(t, oa, dev_n)? } else { Vec::new() };
                let matrix = if omc != 0 {
                    let mut mt = [0.0; 12];
                    for i in 0..12 {
                        mt[i] = s15(t, omc + 4 * i)?;
                    }
                    Some(mt)
                } else {
                    None
                };
                let clut = if oc != 0 {
                    let (cin, cout) = if a_to_b { (ni, no) } else { (ni, no) };
                    let grid: Vec<usize> = (0..cin).map(|k| t.get(oc + k).map(|&v| v as usize)).collect::<Option<_>>()?;
                    let precision = *t.get(oc + 16)? as usize;
                    let cells = grid.iter().try_fold(cout, |acc, &n| acc.checked_mul(n))?;
                    let mut values = Vec::with_capacity(cells);
                    for i in 0..cells {
                        values.push(if precision == 1 {
                            *t.get(oc + 20 + i)? as f64 / 255.0
                        } else {
                            be16(t, oc + 20 + 2 * i)? as f64 / 65535.0
                        });
                    }
                    Some(Clut { grid, outputs: cout, values })
                } else {
                    None
                };
                Some(Lut { a_to_b, a, clut, m, matrix, b, legacy_lab: false, lut8: false })
            }
            _ => None,
        }
    }

    /// Device or PCS values, as the encoding's 0..1, through the stages.
    pub fn eval(&self, input: &[f64]) -> Vec<f64> {
        let apply = |cs: &[Curve], v: Vec<f64>| -> Vec<f64> {
            if cs.is_empty() { v } else { v.iter().enumerate().map(|(i, &x)| cs.get(i).map_or(x, |c| c.eval(x))).collect() }
        };
        let mul = |mt: &[f64; 12], v: Vec<f64>, offset: bool| -> Vec<f64> {
            if v.len() != 3 {
                return v;
            }
            (0..3).map(|r| {
                let x = mt[3 * r] * v[0] + mt[3 * r + 1] * v[1] + mt[3 * r + 2] * v[2] + if offset { mt[9 + r] } else { 0.0 };
                x.clamp(0.0, 1.0)
            }).collect()
        };
        let clut = |v: Vec<f64>| -> Vec<f64> { self.clut.as_ref().map_or(v.clone(), |c| c.eval(&v)) };
        let mut v = input.to_vec();
        if self.legacy_lab || self.lut8 {
            // lut8/16: matrix, input tables, CLUT, output tables.
            if let Some(mt) = &self.matrix {
                v = mul(mt, v, false);
            }
            v = apply(&self.a, v);
            v = clut(v);
            return apply(&self.b, v);
        }
        if self.a_to_b {
            v = apply(&self.a, v);
            v = clut(v);
            v = apply(&self.m, v);
            if let Some(mt) = &self.matrix {
                v = mul(mt, v, true);
            }
            apply(&self.b, v)
        } else {
            v = apply(&self.b, v);
            if let Some(mt) = &self.matrix {
                v = mul(mt, v, true);
            }
            v = apply(&self.m, v);
            v = clut(v);
            apply(&self.a, v)
        }
    }

    /// Lab (L 0..100, a and b about 0) to this table's PCS input encoding, 0..1.
    pub fn lab_in(&self, lab: [f64; 3]) -> Vec<f64> {
        if self.lut8 {
            return vec![lab[0] / 100.0, (lab[1] + 128.0) / 255.0, (lab[2] + 128.0) / 255.0];
        }
        if self.legacy_lab {
            // Version 2's 16-bit Lab: L 100 at 0xFF00, a and b 0 at 0x8000.
            return vec![lab[0] * 652.80 / 65535.0, (lab[1] + 128.0) * 256.0 / 65535.0, (lab[2] + 128.0) * 256.0 / 65535.0];
        }
        vec![lab[0] / 100.0, (lab[1] + 128.0) / 255.0, (lab[2] + 128.0) / 255.0]
    }

    pub fn lab_out(&self, v: &[f64]) -> [f64; 3] {
        if v.len() < 3 {
            return [0.0; 3];
        }
        if self.legacy_lab && !self.lut8 {
            return [v[0] * 65535.0 / 652.80, v[1] * 65535.0 / 256.0 - 128.0, v[2] * 65535.0 / 256.0 - 128.0];
        }
        [v[0] * 100.0, v[1] * 255.0 - 128.0, v[2] * 255.0 - 128.0]
    }
}

const D50: [f64; 3] = [0.9642, 1.0, 0.8249];

fn lab_f(t: f64) -> f64 {
    if t > 216.0 / 24389.0 { t.cbrt() } else { (24389.0 / 27.0 * t + 16.0) / 116.0 }
}

fn lab_finv(t: f64) -> f64 {
    if t * t * t > 216.0 / 24389.0 { t * t * t } else { (116.0 * t - 16.0) * 27.0 / 24389.0 }
}

pub fn xyz_to_lab(x: [f64; 3]) -> [f64; 3] {
    let (fx, fy, fz) = (lab_f(x[0] / D50[0]), lab_f(x[1] / D50[1]), lab_f(x[2] / D50[2]));
    [116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz)]
}

pub fn lab_to_xyz(l: [f64; 3]) -> [f64; 3] {
    let fy = (l[0] + 16.0) / 116.0;
    [lab_finv(fy + l[1] / 500.0) * D50[0], lab_finv(fy) * D50[1], lab_finv(fy - l[2] / 200.0) * D50[2]]
}

/// sRGB (0..1) to XYZ adapted to D50 (Bradford), as an ICC sRGB profile has it.
pub fn srgb_to_xyz(c: [f64; 3]) -> [f64; 3] {
    let lin = |v: f64| if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) };
    let (r, g, b) = (lin(c[0]), lin(c[1]), lin(c[2]));
    [0.4360747 * r + 0.3850649 * g + 0.1430804 * b, 0.2225045 * r + 0.7168786 * g + 0.0606169 * b,
        0.0139322 * r + 0.0971045 * g + 0.7141733 * b]
}

pub fn xyz_to_srgb(x: [f64; 3]) -> [f64; 3] {
    let r = 3.1338561 * x[0] - 1.6168667 * x[1] - 0.4906146 * x[2];
    let g = -0.9787684 * x[0] + 1.9161415 * x[1] + 0.0334540 * x[2];
    let b = 0.0719453 * x[0] - 0.2289914 * x[1] + 1.4052427 * x[2];
    let gam = |v: f64| {
        let v = v.clamp(0.0, 1.0);
        if v <= 0.0031308 { 12.92 * v } else { 1.055 * v.powf(1.0 / 2.4) - 0.055 }
    };
    [gam(r), gam(g), gam(b)]
}

/// An XYZ PCS value to and from the 16-bit encoding's 0..1 (1.0 at 0x8000).
fn xyz_in(x: [f64; 3]) -> Vec<f64> {
    x.iter().map(|v| (v * 32768.0 / 65535.0).clamp(0.0, 1.0)).collect()
}

fn xyz_out(v: &[f64]) -> [f64; 3] {
    [v[0] * 65535.0 / 32768.0, v[1] * 65535.0 / 32768.0, v[2] * 65535.0 / 32768.0]
}

/// A soft proof: sRGB to the printer's device colours (B2A, `intent`) and back (A2B, relative
/// colorimetric), so what that press cannot print shows as it would print.
pub struct Proof {
    to_device: Lut,
    from_device: Lut,
    lab_pcs: bool,
}

impl Proof {
    pub fn new(profile: &Profile, intent: u8) -> Option<Proof> {
        if &profile.space != b"CMYK" && &profile.space != b"RGB " && &profile.space != b"GRAY" {
            return None;
        }
        Some(Proof { to_device: profile.lut(false, intent)?, from_device: profile.lut(true, 1)?, lab_pcs: &profile.pcs == b"Lab " })
    }

    pub fn device(&self, rgb: [f64; 3]) -> Vec<f64> {
        let xyz = srgb_to_xyz(rgb);
        let pcs = if self.lab_pcs { self.to_device.lab_in(xyz_to_lab(xyz)) } else { xyz_in(xyz) };
        self.to_device.eval(&pcs)
    }

    pub fn proof(&self, rgb: [f64; 3]) -> [f64; 3] {
        let dev = self.device(rgb);
        let back = self.from_device.eval(&dev);
        let xyz = if self.lab_pcs { lab_to_xyz(self.from_device.lab_out(&back)) } else { xyz_out(&back) };
        xyz_to_srgb(xyz)
    }

    /// The proof as a size³ table for a shader: RGB8, `size` blue slices of size×size side by
    /// side (x = red + blue × size, y = green).
    pub fn table(&self, size: usize) -> Vec<u8> {
        let mut out = vec![0u8; size * size * size * 3];
        let k = (size - 1) as f64;
        for b in 0..size {
            for g in 0..size {
                for r in 0..size {
                    let p = self.proof([r as f64 / k, g as f64 / k, b as f64 / k]);
                    let o = (g * size * size + b * size + r) * 3;
                    for c in 0..3 {
                        out[o + c] = (p[c] * 255.0).round().clamp(0.0, 255.0) as u8;
                    }
                }
            }
        }
        out
    }
}


/// An sRGB monitor profile (ICC v2.1: D50 white, the primaries adapted to D50, the sRGB curve
/// as a 256-entry table): what an exported picture carries to say its colours are sRGB.
pub fn srgb_profile() -> Vec<u8> {
    fn xyz(v: [f64; 3]) -> Vec<u8> {
        let mut t = b"XYZ \0\0\0\0".to_vec();
        for c in v {
            t.extend_from_slice(&((c * 65536.0).round() as i32).to_be_bytes());
        }
        t
    }
    let mut desc = b"desc\0\0\0\0".to_vec();
    let name = b"sRGB IEC61966-2.1\0";
    desc.extend_from_slice(&(name.len() as u32).to_be_bytes());
    desc.extend_from_slice(name);
    desc.extend_from_slice(&[0u8; 4 + 4 + 2 + 1 + 67]);  // no Unicode or ScriptCode name
    let mut cprt = b"text\0\0\0\0".to_vec();
    cprt.extend_from_slice(b"No copyright, use freely\0");
    let mut trc = b"curv\0\0\0\0".to_vec();
    trc.extend_from_slice(&256u32.to_be_bytes());
    for i in 0..256 {
        let v = i as f64 / 255.0;
        let lin = if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) };
        trc.extend_from_slice(&((lin * 65535.0).round() as u16).to_be_bytes());
    }
    let tags: Vec<(&[u8; 4], Vec<u8>)> = vec![
        (b"desc", desc),
        (b"cprt", cprt),
        (b"wtpt", xyz([0.9642, 1.0, 0.8249])),
        (b"rXYZ", xyz([0.4361, 0.2225, 0.0139])),
        (b"gXYZ", xyz([0.3851, 0.7169, 0.0971])),
        (b"bXYZ", xyz([0.1431, 0.0606, 0.7141])),
        (b"rTRC", trc.clone()),
        (b"gTRC", trc.clone()),
        (b"bTRC", trc),
    ];
    let mut body = Vec::new();
    let mut table = Vec::new();
    let mut at = 128 + 4 + 12 * tags.len();
    for (sig, data) in &tags {
        table.extend_from_slice(*sig);
        table.extend_from_slice(&(at as u32).to_be_bytes());
        table.extend_from_slice(&(data.len() as u32).to_be_bytes());
        body.extend_from_slice(data);
        while body.len() % 4 != 0 {
            body.push(0);
        }
        at = 128 + 4 + 12 * tags.len() + body.len();
    }
    let total = 128 + 4 + table.len() + body.len();
    let mut out = Vec::with_capacity(total);
    out.extend_from_slice(&(total as u32).to_be_bytes());
    out.extend_from_slice(&[0u8; 4]);  // no preferred CMM
    out.extend_from_slice(&[2, 0x10, 0, 0]);
    out.extend_from_slice(b"mntrRGB XYZ ");
    out.extend_from_slice(&[0, 0x07, 0, 1, 0, 1, 0, 0, 0, 0, 0, 0]);  // 2000-01-01, no date that matters
    out.extend_from_slice(b"acsp");
    out.extend_from_slice(&[0u8; 4 + 4 + 4 + 4 + 8 + 4]);  // platform, flags, maker, model, attributes, perceptual
    for c in [0.9642f64, 1.0, 0.8249] {
        out.extend_from_slice(&((c * 65536.0).round() as i32).to_be_bytes());
    }
    out.extend_from_slice(&[0u8; 4 + 16 + 28]);  // creator, id, reserved
    out.extend_from_slice(&(tags.len() as u32).to_be_bytes());
    out.extend_from_slice(&table);
    out.extend_from_slice(&body);
    out
}


/// A PNG with `profile` as its iCCP chunk, right after the header; the PNG as it was if it is
/// not one.
pub fn png_with_icc(png: &[u8], profile: &[u8]) -> Vec<u8> {
    use std::io::Write;
    if png.len() < 33 || &png[12..16] != b"IHDR" {
        return png.to_vec();
    }
    let mut z = flate2::write::ZlibEncoder::new(Vec::new(), flate2::Compression::default());
    let _ = z.write_all(profile);
    let packed = z.finish().unwrap_or_default();
    let mut chunk = b"iCCP".to_vec();
    chunk.extend_from_slice(b"sRGB\0\0");
    chunk.extend_from_slice(&packed);
    let mut out = png[..33].to_vec();
    out.extend_from_slice(&((chunk.len() - 4) as u32).to_be_bytes());
    out.extend_from_slice(&chunk);
    out.extend_from_slice(&crc32fast::hash(&chunk).to_be_bytes());
    out.extend_from_slice(&png[33..]);
    out
}


/// A JPEG with `profile` in an APP2 ICC_PROFILE segment right after its start; one segment
/// holds up to 65519 bytes, which every profile written here fits.
pub fn jpg_with_icc(jpg: &[u8], profile: &[u8]) -> Vec<u8> {
    if jpg.len() < 2 || jpg[0] != 0xFF || jpg[1] != 0xD8 || profile.len() > 65519 {
        return jpg.to_vec();
    }
    let mut out = jpg[..2].to_vec();
    out.extend_from_slice(&[0xFF, 0xE2]);
    out.extend_from_slice(&((2 + 12 + 2 + profile.len()) as u16).to_be_bytes());
    out.extend_from_slice(b"ICC_PROFILE\0");
    out.extend_from_slice(&[1, 1]);
    out.extend_from_slice(profile);
    out.extend_from_slice(&jpg[2..]);
    out
}
