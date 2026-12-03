# The .clip format, as Pawlette reads and writes it

Worked out against Clip Studio Paint's own files, with the notes of
clipdecode, clip-d and clipfile-rs (MIT, github.com/Aodaruma/clipfile-rs).
Reading is `native/src/clip.rs`; writing is `native/src/clip_write.rs`.

## Container

`"CSFCHUNK"` `[u64 BE file size]` `[u64 24]`, then chunks, each
`[8-byte tag][u64 BE size][body]`:

| Chunk | Body |
|---|---|
| `CHNKHead` | 40 bytes: `[u64 256][u64 offset of CHNKSQLi][u64 16][16-byte id]` |
| `CHNKExta` | one per external object: `[u64 40][40-byte id "extrnlid" + 32 hex][u64 body size][body]` |
| `CHNKSQLi` | the SQLite database |
| `CHNKFoot` | empty |

`ExternalChunk(ExternalID, Offset)` maps each external id to the offset of its
`CHNKExta`. CSP stores `ExternalID` as text and `Offscreen.BlockData` as a blob
of the same characters; written as a blob, the id is never found and CSP reports
every layer's image as corrupted (checked on CSP for Android, 5 Oct 2026).

## Database

The writer uses the schema of a CSP 2023 file (16 tables, no layer comps);
CSP opens earlier versions' files and updates them. `tools/clip/schema.py`
extracts it into `native/src/clip_schema.sql`: the `CREATE TABLE`s, the
schema registry (`ElemScheme`, `ParamScheme`, `ExternalTableAndColumnName`),
template `Project` and `Canvas` rows (CSP fills all their columns with comic
and page defaults) and `_Defaults`, the values CSP writes in a plain layer's
and a thumbnail's other columns (the writer fills its rows with them and drops
the table). `ElemScheme.MaxIndex` is the last `MainId` per table.

CSP leaves optional columns NULL and writes 0 in a layer's own fields (lock,
clip, masking, sibling and child links); readers that expect integers fail on
NULLs there.

Layers: `Canvas.CanvasRootFolder` -> `LayerFirstChildIndex` -> `LayerNextIndex`,
bottom first. The root is `LayerType 256, LayerFolder 1, LayerMasking 32`; a
folder `LayerType 0, LayerFolder 17, LayerMasking 32`; a raster layer
`LayerType 1`. `LayerOpacity` is 0..256; `LayerVisibility` bit 0; `LayerClip` 1
for clipping to the layer below. `LayerComposite` codes (29 seen across 91
files by clipfile-rs):

| | | | | | |
|---|---|---|---|---|---|
| 0 normal | 1 darken | 2 multiply | 3 color burn | 4 linear burn | 5 subtract |
| 6 darker color | 7 lighten | 8 screen | 9 color dodge | 10 glow dodge | 11 add |
| 12 add glow | 13 lighter color | 14 overlay | 15 soft light | 16 hard light | 17 vivid light |
| 18 linear light | 19 pin light | 20 hard mix | 21 difference | 22 exclusion | 23 hue |
| 24 saturation | 25 color | 26 brightness | 30 pass through | 36 divide | |

## Pixels

`Layer.LayerRenderMipmap` -> `Mipmap(MipmapCount, BaseMipmapInfo)` ->
`MipmapInfo(ThisScale, Offscreen, NextIndex)`, 100%, 50%, ... down to about
64 px -> `Offscreen(Attribute, BlockData)`, `BlockData` an external id.
CSP leaves the smaller levels' and thumbnails' external ids without a chunk
and makes them again; the writer writes every level anyway.

`Attribute`: `[u32 16][u32 size of each of the three parts]`, then, each a
UTF-16BE label with its length first:

- `Parameter`: width, height, columns and rows of 256 px blocks, then the
  pixel layout; 8-bit RGBA is `33 1 4 5 65536 4 1024 1 256 65536 256 256 8 8 0 0`.
- `InitColor`: `20 0 0 0 4` for transparent.
- `BlockSize`: `12, count, 4`, then each block's record size.

The external body: one record per block, row by row,
`[u32 record size][u32 19]"BlockDataBeginChunk"[u32 index][0,5,0,0][u32 256][u32 256]`
`[u32 1][u32 length + 4][u32 LE length][zlib]` `[u32 17]"BlockDataEndChunk"`;
the zlib holds a 256 x 256 alpha plane, then 4 bytes a pixel, B G R and an
unused one. After the records, `BlockStatus` (1 each) and `BlockCheckSum`,
each `[label][u32 12][u32 count][u32 4][count x u32]`; the checksum is
Adler-32 over the compressed length (4 bytes LE) and the compressed bytes.

Vector layers: `VectorObjectList.VectorData` names an external body of
strokes, each a 92-byte head (its size, 76, a point's size twice, the point
count, flags, the bounding box; the brush size at 0x50, f64) and its control
points (f64 x, f64 y, a bounding box, a u32, f32s, the first the width 0..1).

## Correction layers

`Layer.LayerType` 4098 (0x1002) is a correction layer. Its settings are in
`Layer.FilterLayerInfo` (missing in older files): a big-endian u32 filter kind,
a u32 length, then the settings.

- 2, levels: 32 groups of five u16 (input black, midpoint, input white, output
  black, output white), the first RGB's. The midpoint is where 50% grey lands.
- 3, tone curve: 32 blocks of 130 bytes, each a u16 point count and up to 32
  u16 (x, y) points over 0..65535; the first block is RGB's, then red, green, blue.
- 4, hue/saturation/luminosity: three i32, hue in degrees, saturation and
  luminosity in -100..100. Luminosity moves far less than a scale of value would.

Correction layers usually come clipped (`LayerClip` 1) and often masked
(`LayerMasking` bit 0, `LayerLayerMaskMipmap`). On them the mask's alpha is
what is hidden: read the other way, every file checked against its
`CanvasPreview` came out further off.

## Writing vector and correction layers (not yet checked in CSP)

Pawlette writes a vector layer as a raster layer (its picture, so the file shows
it anyway) plus its lines: `CREATE TABLE VectorObjectList(MainId, CanvasId,
LayerId, VectorData)` and `Layer.VectorNormalType 0`, `VectorNormalStrokeIndex`
the row's id, as CSP's `ParamScheme` names them; the body is the stroke layout
above, the head's box and each point's box filled in. Correction layers go as
`LayerType 4098, SpecialRenderType 13`, `FilterLayerInfo` as read (levels 2,
tone curve 3, hue/saturation/luminosity 4); the other adjustments are left out,
no file having shown how CSP keeps them. Both read back whole through clip.rs;
whether CSP opens them is still to be seen.
