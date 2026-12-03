# Clip Studio Paint: comics, pages and text features

Inventory of what Clip Studio Paint (CSP) offers for comics, multi-page works and text: page
management, manuscript settings, frames, balloons, text, effect lines, screentones, print/digital
export and webtoons. It covers the current feature set (from the Ver. 5.x user guide) and what
was added between Ver. 1.9 (2019) and Ver. 5.1.x (2026).

Conventions:

- "(EX)" = EX only. "(EX/PRO)" = not in DEBUT. The user guide says frames, balloons, screentones,
  speed lines and focus lines are all missing from DEBUT.
- From Ver. 5.0, "Sub Tool" became "Tool", "Tool Property" became "Tool Settings" and "Sub Tool
  Detail" became "Advanced Tool Settings". This file uses whichever name the source used.
- "(unverified)" = asked for in the brief, but no official CELSYS page found that confirms it. In
  most cases that means CSP has no such dedicated feature.

## Sources

Release notes (official CELSYS):

- Ver. 5.x: https://www.clipstudio.net/en/dl/release_note/latest/
- Ver. 4.x: https://www.clipstudio.net/en/dl/release_note/v4/
- Ver. 3.1 to 3.2: https://www.clipstudio.net/en/dl/release_note/v3/
- Ver. 3.0: https://www.clipstudio.net/en/dl/release_note_old/v3/
- Ver. 2.x: https://www.clipstudio.net/en/dl/release_note/v2/
- Ver. 1.x: the live site no longer has this page, so it was read from a Wayback Machine snapshot of the official URL:
  https://web.archive.org/web/20230301/https://www.clipstudio.net/en/dl/release_note/

Feature chart: https://www.clipstudio.net/en/functional_list_ver/

Official user guide (help.clip-studio.com, manual_en, Ver. 5.0 edition):

- New canvas / project types: https://help.clip-studio.com/en-us/manual_en/210_file/Creating_a_New_Canvas.htm
- Canvas Properties / page / project settings: https://help.clip-studio.com/en-us/manual_en/210_file/Change_canvas_size_and_settings.htm
- Change canvas size/height: https://help.clip-studio.com/en-us/manual_en/210_file/Change_canvas_size.htm
- Export (single layer), export settings, watermark: https://help.clip-studio.com/en-us/manual_en/210_file/Exporting_files.htm
- Print: https://help.clip-studio.com/en-us/manual_en/210_file/Print.htm
- Batch import: https://help.clip-studio.com/en-us/manual_en/210_file/Import_image_file_to_canvas.htm
- Page management chapter: https://help.clip-studio.com/en-us/manual_en/570_pages/ (Management_Files_and_Page_Files, Page_Manager, Opening_a_page, Binding_list, Use_Story_Editor, Exporting_multi-page_projects, Group_work, Teamwork)
- Comics and webtoons chapter: https://help.clip-studio.com/en-us/manual_en/540_comic/ (Frames_and_Panels, Balloons, Screentones, Speed_lines_and_Focus_lines, Webtoons)
- Text chapter: https://help.clip-studio.com/en-us/manual_en/480_text/ (Adding_text, Text_settings, Editing_text, Managing_fonts, Vertical_text_and_readings)
- Settings glossary: https://help.clip-studio.com/en-us/manual_en/810_subtools/ (B: Balloon, Balloon tail; C: Circular text, Create balloon, Create frame, Cut border; D: Drawing interval/position; E: Edit settings, Editing Properties; F: Focus lines, Font, Font list, Frame Border; L: Line space/alignment; R: Reading; S: Speed lines; T: Text, Text list)
- Layer properties (Tone effect, expression color): https://help.clip-studio.com/en-us/manual_en/180_layers/Layer_properties.htm

Official TIPS by ClipStudioOfficial (tips.clip-studio.com):

- Balloon tool: https://tips.clip-studio.com/en-us/articles/863
- Sound effects lettering (Monochrome Manga Guide #10): https://tips.clip-studio.com/en-us/articles/509
- Specific features for manga and comics: https://tips.clip-studio.com/en-us/articles/9950

---

## Works and pages

Multi-page structure (EX):

- A multi-page work is a management folder holding one management file (.cmc) plus one .clip file per page.
- You create it with New > Multiple pages, or it is created when you add or duplicate a page, import a page, go to the next page, use Batch import or Continuous scan, or switch the project to multiple pages. Each of these opens the "Create story folder" dialog.
- The guide warns against editing the page files directly in the OS file browser. Always go through the Page Manager.

Page Manager (Story window):

- Opened by opening the .cmc file, or with Story > Page Manager.
- Shows one thumbnail per page. Book projects are laid out horizontally, webtoon projects vertically.
- Multi-select pages with Ctrl (individual) or Shift (range).
- Move pages by drag and drop, several at once. Story > Page Reordering sets whether that needs Ctrl+drag or a plain drag (added 1.10.10).
- Duplicate Page (menu, or Alt+drag), several pages at once. When Page Reordering is set to Ctrl+drag, duplicating is Ctrl+Alt+drag (2.3.0).
- Add Page: inserts a page after the selection. It takes its resolution and expression color from the project settings.
- Add Page (Advanced): sets the number of pages and every per-page setting (the full comic settings). Its layout was updated in 4.2.0. Its Color profile setting is EX.
- Spread and cover parity: if adding, duplicating or deleting pages would break a two-page spread or the cover layout, blank pages are added automatically, or the delete is refused.
- Import Page(s): imports .clip files, several at once (1.9.4). Picking a .cmc opens a page-range dialog (1.9.4). PDF files can be imported, and so can ComicStudio .cst files (Windows and Intel Macs only).
- Drag pages between two Page Manager windows to copy them into another work (1.9.4).
- Replace page: swaps a page for another file. Spread-for-spread and single-for-single only. Clears any group-work assignment on that page.
- Combine Pages turns two pages into a spread. Its dialog has Align crop marks, Gap and Delete empty layers.
- Split Pages turns a spread back into two pages.
- Combine and Split can run on several pages at once (4.0.0). Neither is available in webtoon projects.
- Delete Page: needs an even selection count when the work has spreads or a cover.
- Sort page file names: renames the page files to match the page order; spreads become e.g. "page0006-page0007.clip". Not available for group-work files.
- Thumbnail size: +/- buttons, a slider, and Fit to Navigator.
- Page Manager Layout: shown as a Tab, or docked Left/Right/Top/Bottom. Auto-scroll keeps the current page in view (1.10.5).
- View: Page-by-page or Webtoon (1.10.5). Webtoon reading direction is Right-to-left or Left-to-right (1.10.5).
- In Webtoon view, page numbers appear at the top right (1.10.10), and View > Scroll Bar can hide the scroll bar (1.10.10).
- 3D Preview for Binding button (see Print and digital export).

Opening and navigating pages:

- Double-tap a thumbnail or use Open page with new tab. Open page reuses the current tab.
- First Page, Last Page, Previous Page, Next Page, Specific Page (a page-number dialog).
- Preferences > File > Page Management controls how pages are saved when you switch between them.

Binding list (Story > Binding process):

- Show binding list: a tabular view with columns for page role (cover, inside cover, body), Confirm, Printing file name and Memo.
- Confirm column flags problems such as:
  - trim size or bleed width missing, or different from the project
  - cover/body expression color mismatch, or color body pages in a mono book
  - spine width set to 0 mm
  - layers whose expression color cannot be reproduced at the page's basic color
  - folio outside the trim border
  - text outside or within 5 mm of the trim border
  - resolution different from the project
- Print file name settings: prefix and suffix for the cover, back cover and body files. The default name is the page number, e.g. "01.psd".
- Memo: a per-page comment, exported for the print vendor.
- Allow cover pages to be moved: toggles whether the front and back covers can be reordered.

Story Editor (Story > Edit text > Open Story Editor):

- Lists every text and balloon-text item of every page, page by page, in text fields. Hidden layers are left out.
- Opening it erases each page's undo history.
- New text field: Shift+Enter, Enter twice, or Edit text > New text. Each new field becomes a text layer on the page.
- Split a field with Shift+Enter. Merge with Backspace or Delete (macOS: Delete or fn+Delete).
- Move text fields within a page or to another page by Ctrl-select and drag; Alt+drag duplicates; Delete text removes them.
- Moved text keeps its Story Editor order on the canvas (4.1.0).
- Apply Tool Settings to text: pushes the current Text tool settings onto the selected fields.
- Find and Replace across all pages: Ignore case, search direction, Replace and Replace all.
- Preferences > Story Editor (named "Edit text" until 4.1.0):
  - view/layout, body page font, reading (ruby) font
  - new-text properties
  - line breaks/spacing rules
  - horizontal or vertical direction
- Smaller additions:
  - 1.9.4: saves all open pages when you close it
  - 1.9.9: better visibility in the dark UI
  - 1.10.0: Select All, plus Home/End to jump within a field
  - 1.11.0: usable on Teamwork-shared projects
  - 4.1.0: you can cancel a long paste

Work settings and batch operations:

- Change page settings (EX): edits the selected pages, several at once if they share settings. Multi-page changes cannot be undone.
- Change project settings (EX): edits every page.
  - You can switch the project type, raise the page count (never lower it), and turn the cover on or off.
  - Turning the cover on asks "Set existing pages as cover pages?".
  - Story info/folio can be reset across all pages ("Reset setting changes page by page").
- Batch import (EX, File > Import): one image per page.
  - Options: Start page, Import as raster layer (otherwise an image material layer), Set as draft layer.
  - You place the image on the first-page preview.
- File > Batch process (EX): runs an action on many pages. It moved from the Story menu to the File menu in old 1.x.
- Apply layer comps (EX, Story menu, 4.2.0): applies one layer comp to many pages.
- Group work (Windows/macOS, EX): an administrator folder and work folders, member assignment, reflect/discard/update, conflict resolution, log, member comments.
- Teamwork (EX, 1.10.10): cloud-shared multi-page projects with per-page assignment, sync and deactivation. Works on PC, tablet and phone.
- Story information is printed outside the bleed and kept out of the print area. Fields: story name, number of stories, subtitle, author, page number with start number. Each field has a selectable position.
- Its position and size, once you change them with the Object tool, survive later page and number changes (3.2.0).

## Manuscript settings

Project types in the New dialog:

- Illustration
- Webtoon
- Comic
- Printing of fanzine
- Show all comic settings
- Animation

Comic project:

- Trim size (W/H) chosen from default sizes. Bleed width 5 mm or 3 mm.
- Resolution: 600 or 1200 dpi in Monochrome; 350 or 600 dpi in Color or Gray.
- Basic expression color: Color, Gray or Monochrome.
- Default frequency: the screentone LPI used for Gray/Mono work.
- Template material (page templates).
- Align crop marks with Gap, for spreads.
- Color profile.
- Fanzine check.
- Multiple pages and cover settings.
- Story information and folio.
- Record timelapse.
- The unit is fixed to px in this type.

Printing of fanzine: unit fixed to mm, fixed default sizes, 3 or 5 mm bleed. The English build only has the "General purpose" vendor settings.

Show all comic settings:

- Unit: cm, mm, in, px or pt.
- Canvas size (this is the final size when Comic settings is off).
- Trim size with a free bleed width.
- Inner border (renamed from "Default border" in 2.0.0), set by size with X/Y offset, or by margins.
- Align crop marks.
- Safety margin with a width per side (added in 1.8.4, before the 1.9 range).

Borders shown on the canvas:

- Paper size: the whole canvas.
- Inner border: the purple panel-layout guide.
- Trim border: the crop marks, renamed from "Binding (finish) size" in 2.0.0.
- Bleed border.
- Safety margin.

Multiple pages (EX):

- Number of pages, counting the covers.
- Page view mode: Page-by-page or Webtoon.
- Combine into two-page spreads.
- Binding point: Left (Western) or Right (manga).
- Start page: From Right or From Left.
- New multi-page works default to left binding with the first page on the right (1.10.0).

Cover page (EX):

- Its own resolution, expression color, template and paper color.
- Cover page layout: Spread or separate pages.
- Specify spine width, or let CSP estimate it from page count and paper. The pixivFactory spine table was updated in 1.12.7.

Folio, i.e. printed page numbers (EX), never placed on covers:

- Start number, color, edges with width, position.
- Format: text before and after the number.
- Gap from inner border, font, size.
- Blind folio: hidden numbers in the gutter, with no font or size options.
- Folio and work information re-position automatically when Canvas Properties changes (3.1.0).

Other canvas settings:

- Paper color.
- Default frequency for tones.
- Color profile per canvas (4.2.0): Working profile, Embedded profile (the RGB source for a CMYK preview), "Apply only to pages with color as basic expression color".
- Canvas Properties: Delete border lines for printing, or Add border lines for printing to turn any canvas into a comic page.
- View > Crop marks/Inner border settings. Its Align crop marks range was widened in 4.0.0.
- Change canvas height (Edit menu, 2.0.0): insert or remove a vertical band at a set position. Meant for webtoon gaps.
- Publisher presets under Show all comic settings:
  - Kodansha (1.9.1)
  - KADOKAWA and Shogakukan (1.10.10)
  - Shogakukan presets renamed (1.12.0)
  - Shueisha presets merged into one (4.0.0)
- Snapping: View > Snap > Snap to canvas edge/inner border, Snap frames to canvas edge/inner border, and snapping to the trim margin and bleed border (4.0.0).
- Units for text: points or Q (Preferences > Ruler/Unit > Text unit).
- Crop marks and vector paths stay visible when "Display settings for editing" is set to Fast (4.1.0).

## Frames/panels

Creating frames:

- Layer > New Layer > Frame Border folder: one frame the size of the inner border.
  - Dialog options: Draw border, Line width, Anti-aliasing (None/Weak/Medium/Strong), Left page/Right page on spreads (EX).
- Each frame border folder contains a layer mask, so whatever you draw inside is clipped to the frame.
- Comic tool > Create frame group:
  - Rectangle frame. Its Figure setting can be switched to Ellipse or Polygon.
  - Polyline frame.
  - Frame border pen: freehand frame shape.
  - Rough rectangle: a hand-drawn-looking frame (3.1.0, EX/PRO).
- Create frame settings:
  - Draw border.
  - How to add: Create a new folder, or Add to selected folder.
  - Raster layer: auto-creates a raster layer inside the folder.
  - Fill inside the frame: a white fill layer.
- Frames snap to the inner border, the trim margin and the canvas. This is governed by View > Snap and by "Enable snapping" on the tool.
- Frame templates: drag from Material > Manga material. You can register your own frame border folders as template materials.
- Template import keeps layers that use Reflect opacity edge effects (5.1.4 fix).
- Smart Shape (5.0.0) works with the Frame border pen. The 5.0.4 fixes refer to Continuous curve, Polyline, Straight line and Curve from the Smart Shape launcher.

Dividing frames:

- Cut border tools: Divide frame border and Divide frame folder.
- Shape of division: Straight line, Polyline or Spline. Also Snap angle, and add/delete control points while drawing.
- Dividing method:
  - Divide frame folder and duplicate inside layer
  - Divide frame folder and create empty folder
  - Divide not folder but frame border
- Gutters:
  - Separate vertical and horizontal gutters for straight cuts. Defaults changed to 2.0 mm vertical and 5.0 mm horizontal in 3.1.0.
  - A single Gap value for polyline or spline cuts.
  - Or "Space of frame border in Preferences", which uses Preferences > Ruler/Unit > Frame border.
- Layer > Ruler/Frame > Divide frame border equally:
  - vertical and horizontal counts
  - Fit to Side Direction of Frame
  - Divide folder: Duplicate Layer, Create empty folder, or Do not change

Editing frames (Object tool):

- Resize the whole frame or one side, drag corners to reshape, rotate (Shift = 45° steps), move.
- Keep gutters aligned: All, Horizontal & adjacent, or None (renamed from "Move with another frame border" in 1.8.6).
- Triangle icon: extends a frame to the canvas edge, or removes the gutter to the next frame.
- Edit > Transform works on frames, except Mesh Transformation.
- Correct line tools adjust the thickness and shape of frame lines.
- Frame Border settings with the folder selected:
  - Draw border on/off (a ruler-only invisible frame)
  - Main/Sub color
  - Snap lines to selected frame borders (renamed in 4.0.0)
  - Hide overlapping frame borders
- Border width = Brush Size. Default 0.5 mm for the frame tools (3.1.0).
- Line style comes from the Brush shape: pen, dotted, waved and so on. Color can be changed when the border's expression color is Color.
- Object tool can select and drag frame borders together with other layers (4.1.0).

Combining and deleting frames:

- Layer > Ruler/Frame > Combine frames across folders: Combine border, Combine only folder, or Create common folder.
- Within one folder, the selected frames are merged.
- Delete frame: Delete with layer, or Delete only border.

Using frames:

- Layers inside the folder are masked to the frame. Put layers above the folder to break out of the frame.
- A frame works as a ruler. Toggle with the ruler icon, or Layer > Ruler/Frame border > Show ruler / Link ruler to layer. Those two work on locked layers since 3.0.0.

## Balloons

Tools (Comic tool > Balloon group, EX/PRO):

- Ellipse balloon. Its Figure setting changes the shape.
- Rounded balloon (1.9.1).
- Rectangle balloon (2.3.0).
- Rough rounded balloon (3.1.0).
- Curve balloon: Straight line, Spline, Quadratic Bezier or Cubic Bezier (TIPS 863).
- Balloon pen: freehand outline. It works with Smart Shape (5.0.4 fixes) and can draw balloons outside the canvas (5.0.4).
- Balloon tail.
- Flash group: Flash and "Sea urchin flash", which are flash balloons.

Create balloon settings:

- Line/Fill: Create fill, Create line, or Create both line and fill.
- Line color and Fill color: Main, Sub or User color.
- Fill opacity (not on mono layers).
- How to add: Create new layer, or Add to selected layer.
- Toning: a gray, toned balloon layer.
- Combine with the text in the drawing area: drawing a balloon over existing text merges them into one balloon layer.

Tails:

- Type: Normal or Rounded.
- How to bend: Straight line, Polyline or Spline. Curved tails come from Polyline or Spline.
- Add/delete control points while drawing.
- Width of tail.
- To attach a tail, drag from inside the balloon outward.

Flash balloons:

- The Flash tools create focus-lines layers, edited like focus lines.
- Settings: Gap of line (distance), Length, Uneven reference position, Height.

Balloon materials:

- Material > Manga materials > Balloon. Drag one in and you get a balloon layer.
- Thought/cloud balloons come from Curve balloon or these materials. No dedicated "thought balloon" tool was found (unverified).

Editing balloons (Object tool):

- Bounding box, plus vector control points on the outline.
- Transform modes. "Move control points & Scale/Rotate" is the default.
- Tails are edited separately by clicking inside the tail.
- Shift-move and Shift-rotate snap to 45°.
- Overlapping balloons on the same layer merge into one shape ("Combining balloons"). This is how connected balloons are built. No separate "connect" command was found (unverified).
- Balloon settings when selected: Line/Fill, Line color, Fill color, Fill opacity. Thickness = Brush Size.
- Resizing a balloon repositions its text but does not change the font size.
- Text inside a balloon is part of the balloon layer.
- Redraw vector line can edit balloon outlines. The All layers option covers balloon layers too.

Balloon-related options added recently:

- Exclude balloon layers on the Select layer tool, and on reference tools such as Fill and Eyedropper (5.1.0).
- Object tool's selectable "Text/Balloon" split into separate Text and Balloon options (5.1.0).

Not found:

- Balloon inner padding or text margin setting (unverified).
- Auto-fit text to balloon: text wraps in its own box, and "Combine with the text" merges, but no auto-fit was found (unverified).
- Balloon styles beyond Figure, brush shape and materials (unverified).

## Text and typography

Text tool basics:

- Click to type with an auto-sized box, or drag a box. A dragged box turns on "Wrap text at frame" (2.0.0).
- Launcher under the text: OK and Cancel. On Android it also has Undo, Redo, Cut, Copy and Paste.
- Text layers. Several text boxes can live on one layer.
- Text direction: Horizontal or Vertical. Western text is rotated 90° in vertical mode.
- Text direction can be changed while editing (3.1.2).
- Maximum font size 1000 pt (1.9.1).

Font settings:

- Font, Size (pt or Q).
- Horizontal ratio and Vertical ratio.
- Kerning: Metrics (font data) or Manual (per caret position). Added in 2.3.0.
- Character spacing (letter spacing).
- Condense text.
- Style: Bold, Italic, Underline, Strikethrough. Underline and strikethrough are not available in vertical text.
- Outline: light or bold (a stroked glyph).
- Color: per selected characters (1.9.5).
- TateChuYoko per character.
- OpenType features: Ligatures (2.0.0; moved to this group in 3.0.0) and Contextual alternates (3.0.0).
- Variable fonts are supported, with weight fixes in 3.0.0.

Mixing font:

- Per character type (alphabet, kana, kanji, numbers and so on): its own font and a size %.
- New, Change and Delete are in Advanced Tool Settings > Font.

Line space/alignment:

- Alignment: left/center/right, or top/center/bottom for vertical text.
- Wrap text at frame.
- Justify (2.3.0): fills lines to the box edges when wrapping is on.
- Position in frame: up/center/bottom, or left/center/right. It is remembered across restarts (5.0.0).
- Line space by length (pt) or by percentage.

Text category:

- Anti-aliasing: on, off, or Canvas setting.
- Auto TateChuYoko: None, 1, 2, 3 or 4 letters.
- Use half-width punctuation marks.
- Wrap text at frame.
- Align frames.
- Edge (text outline/stroke) with Edge color.
- Background color with Opacity (text background).

Ruby/furigana (Reading group):

- Reading setting: a popup to enter or delete the reading.
- Reading font, Reading size (%).
- Reading position: Top, Center or End align.
- Adjust reading.
- Space between reading and main text.
- Reading space: Even 1, Even 2, Even 3 or Free, with Character space when Free.
- Readings scale along with the text when you resize it (1.9.1).

Transforming text:

- Rotation angle, Skew horizontal/vertical, Flip horizontal/vertical (1.9.1).
- Keep aspect ratio (1.9.1). Mode: Scale, Scale/Rotate or Scale/Rotate/Skew.
- Edit > Transform > Skew works on text layers.
- Perspective and mesh transforms need the text rasterized first.

Circular text (3.0.0):

- Radius, Direction (counter-clockwise puts the text inside the circle), Space evenly.
- On-canvas handles for start point, mid point and end point.
- Overflow lines and superscript are hidden in circular mode.

Not found:

- Text along an arbitrary path (unverified).
- Warp or arc presets (unverified). Only circular text exists.

Multiple text and editing behaviour (2.0.0):

- Select several text boxes with the Text or Object tool (Shift-click or drag) to move, transform or restyle them together.
- Editing Properties > Apply to: New only, or Selected text.
- Operation > Drag: Create text box or Select text.
- Selection mode: Add to selection.
- Edit settings > How to add: Create layer always, Add to selected text, or Auto detect where to insert (into a nearby balloon or text).
- Text list: insert special characters by category and font.
- Compatibility: pins the text engine version (2.3.0 and 3.0.0 added).
- Better line breaking with Wrap at frame (2.0.0).
- Faster typing of long strings (2.0.0).
- Canvas scrolls to follow the caret (1.10.10).
- Snapping of text boxes to other objects (4.0.0).

Fonts:

- Windows and macOS use the OS fonts. iPad uses bundled fonts plus "Add font from device" (system font picker, 1.9.4). Android and Chromebook use bundled fonts only.
- Add font from files (.otf/.ttf, PRO/EX, 1.11.6).
- Font list: search box (2.1.0). Up to 10 Recently used fonts (2.1.0).
- Font list display modes:
  - Display font name: plain.
  - Display font name in specific font: each name in its own font.
  - Display text in specific font: previews the selected text in every font.
- Custom font lists (Font list settings: create, rename, duplicate, delete, check fonts). These are the "favorite fonts" mechanism.
- Bundled "Clip Studio Comic" handwritten comic font (3.0.0).
- Fonts can be included in the cloud settings backup (1.12.7).

Text export:

- Batch export "Write text to file": all balloon and text-layer text into one .txt file, in Story Editor order.
- PSD/PSB export keeps text layers as Photoshop text layers (EX/PRO, 1.12.0).

Not found:

- Spell check (unverified).
- CSV or script import of dialogue (unverified).
- A dedicated script/dialog layer type (unverified). The Story Editor fills that role.
- Text styles or paragraph styles beyond tool presets (unverified). Custom Text sub tools act as saved styles.

## Effect lines and sound effects

Comic tool groups:

- 3.1.0 merged the old Balloon, Frame border and Figure > Focus lines/Speed lines groups into one Comic tool.

Speed lines:

- Comic tool > Speed lines group, or draw by hand along a Parallel line ruler.
- Settings:
  - Destination layer: Draw on editing layer, Always create speed lines layer, or Draw on speed lines layer.
  - Toning.
  - Use parallel line ruler for center.
  - Make curve.
  - Angle.
- On a speed lines layer: Main/Sub color and Angle.
- Editing: blue reference line (position/range), red shape line (direction/thickness/spacing), bounding box. Add or remove control points for curved or polyline lines.

Focus/concentration lines:

- Tools: Scattered focus lines, Dense focus lines, Brightness, Burst, Dark focus lines (curved). Or use a Radial line / radial curve ruler.
- Settings:
  - Destination layer, Toning.
  - Use radial line ruler for center.
  - Make curve.
  - Fill center, with Fill opacity.
  - Line color and Fill color.
- Editing: reference line, shape line, a draggable center point, bounding box.

Shared line settings:

- Drawing interval:
  - Gap of line, by angle or distance
  - Disarray
  - Grouping, with its own Disarray
  - Gap between groups
  - Maximum number of lines (speed lines)
- Drawing position:
  - Length, with Disarray
  - Extend lines: past the frame, or to the crop marks or canvas edge
  - Reference position: start/middle/end for speed lines, inner/middle/outer for focus lines
  - Gap from reference position
  - Uneven reference position, with Number and Height (spiky flash edges)
- Line style and taper come from the brush settings.

Stream lines and flash:

- "Saturated line" and "stream line" layers are the older names for focus and speed line layers (1.9.1 notes).
- Flash balloons are the Flash group (see Balloons).

Recent changes to effect lines:

- Align/distribute works per object on speed/focus line layers (2.0.1).
- Focus lines with Extend lines reach past the frame even when the center is very close to the reference line (5.1.0).
- Smart Shape with a tool whose output is Focus lines or Speed lines no longer adds a layer per edit (5.0.4).

Sound effects/onomatopoeia:

- There is no dedicated SFX tool (unverified as a gap). Official TIPS 509 letters SFX by hand:
  - Pen on raster layers in a folder, filled white with Fill "Refer only to editing layer".
  - Layer Properties > Border effect > Edge for the outline (thickness and color).
  - Edit > Outline Selection with "Draw outside".
- Text with Edge, Outline and Background color, plus rotate/skew transforms, also works for typed SFX.
- Border effect Edge "Reflect opacity" (5.1.0) and Watercolor edge "Vivid" (5.1.0) are layer effects usable on lettering.

## Screentones

Creating tones:

- Make a selection, then Layer > New Layer > Tone or "New Tone" in the selection launcher. This opens Simple Tone Settings and creates a Fill layer masked to the selection.
- Simple Tone Settings:
  - Frequency (lines per inch, i.e. LPI)
  - Density
  - Type
  - Angle
  - Size and Factor (Noise type only)
  - "If there are tones with the same settings, combine them into one"
- Pattern types: Circle, Square, Lozenge, Line, Cross, Ellipse, Noise, Sugar plum, Asterisk, Star, Carrot, Cherry (round/mid/thin), Flower (round/mid/thin), Clover (round/thin), Ninja star, Diamond, Heart, Clubs, Spades.
- Material palette > Monochromatic pattern > Basic: ready-made tone materials.

Tone layer effect (Layer Properties > Tone), works on any layer:

- Frequency.
- Density: Use color of image, Use brightness, or Use specified density on fill layers.
- Reflect layer opacity: opacity changes dot size.
- Posterization.
- Dot settings (type), Angle, Size, Factor.
- Dot position X/Y.
- Area color.
- This is how gray art or gradients become dot gradients ("tone conversion").
- Quality of line tones with gradients improved in 1.9.4.

Editing tones:

- Move tone pattern tool: shifts the dots.
- Edit the tone layer's mask to cut or add tone.
- Change frequency, angle and type later in Layer Properties.

Tone areas:

- View > Show Tone Area: Show Selected Tone Area, Show All Tone Areas, Include Image Material Area.
- Colored by the Area color.

Toned elements:

- "Toning" option on balloons, speed lines and focus lines.

Expression color:

- Per layer Color, Gray or Monochrome, plus the canvas Basic expression color and Default frequency.
- Converting to Monochrome has a preview with Color threshold, Alpha threshold and Reflect layer opacity.
- Display decrease color.

Convert to lines and tones (EX):

- Turns images and 3D into lines plus tones.
- Presets and a reorganized UI (3.1.0).
- Brush shape for vector output (feature chart, 4.0).
- 3D Lines Mode "Standard" vs "Compatible with Ver. 4.1" (4.2.0).
- Faster preview (5.0).

Tone curve:

- Tone Curve is a tonal correction (Edit > Tonal Correction), not a screentone feature. Graph visibility improved in 4.1.0.

Tones on export:

- Export "Duotone (Toning)" renders dots at the canvas Default frequency.
- Advanced color settings > Frequency: "Depend on export scale" or "Follow layer settings".
- "Enable tone effect for layer".
- EPUB "Do not make tone gray" keeps the dots. The default grays tones for e-readers.

Not found:

- Tone pattern distortion, as in old Manga Studio, was "under development" in 1.9.1. No later release adds it (unverified).

## Print and digital export

Export (Single Layer) settings, also used by Batch export:

- Formats: BMP, JPEG, PNG, WebP, TIFF, Targa, PSD, PSB.
- Preset; Preview rendering result on output.
- Output image: include drafts, crop marks, inner border, text, story information, folio, camera paths, safety margins.
- Export range (EX): Entire page, Crop to crop marks (without bleed), Crop to bleed marks (with bleed), Selection. These were renamed from All pages / Inside of crop mark / To offset of crop mark in 2.0.0.
- Expression color:
  - Auto detect appropriate color depth
  - Duotone (Threshold): 50% binarize
  - Duotone (Toning)
  - Gray
  - RGB color
  - CMYK color (JPEG, TIFF, PSD, PSB, and PDF in EX)
- Embed ICC profile.
- Advanced color settings: crop marks/inner border/safety margin color (as displayed, cyan or black), tone frequency handling, Enable tone effect for layer.
- Output size: Scale ratio, Specify output size, or Specify resolution (72 to 1200 dpi).
- Process when scaling: For illustration or For comic, with Rasterize mode Fast or Prefer quality.
- Watermark and Noise pattern (3.0+). Watermark settings: image, blending mode, opacity, tiling, Set as cover page/back cover page.
- Export presets with an Edit preset dialog.

Multiple pages (File > Export multiple pages, EX):

- Batch export:
  - Formats: BMP, JPEG, PNG, WebP, TIFF, Targa, PSD, PSB, PDF.
  - Export folder and File prefix with sequential numbering.
  - Combine and export image (merge PSD layers).
  - Write text to file.
  - Page range: All, Only cover page, Only body pages, each with a sub-range. Only body pages is pre-filled from the Page Manager selection; its UI changed in 5.0.0.
  - Split spread pages: spreads become two files.
  - Watermark across all pages (4.0.0).
  - Export layer comps (4.2.0): multiple comps go into one folder each, with options "Pages without layer comps" and "Include layer comp in file names".
- PDF:
  - Export multiple pages > .pdf, Win/mac since 1.10.5.
  - Same Batch dialog, plus Title, Subtitle, Author, Keyword.
  - Page layout: Single Page, Single Page Continuous, Two-Up, Two-Up Continuous.
  - Compression: ZIP, or JPEG Highest/High/Medium/Low (1.10.5).
  - Split spread pages (1.10.5).
  - Embed ICC profile and CMYK expression color (5.0.0).
- 3D Preview for Binding: page turning, angle, zoom, Saddle stitch vs Side stitch, page number. Not for webtoon projects.
- Export fanzine printing data:
  - PSD output, Binding (finish) size, Bleed width, resolution per expression color, page range including the inside covers, comment for the print vendor.
  - Runs pre-flight errors: trim, bleed 3 to 5 mm, folio required, folio starting at 1, cover required, standard sizes, color drafts in the body, mixed resolutions (moiré warning).
  - Shows a 3D preview before output.
  - "Open exporting destination of fanzine printing data".
- EPUB:
  - Export settings for EPUB data: Output size, Width/Height, Quality (10 levels), Do not make tone gray.
  - Export EPUB data: title, author, metadata.
  - Advanced settings: publisher, date, identifier, Export back cover page, "Insert a blank page so the last pages will be a two-page spread", Export for Kindle format (1.9.1).
  - Export cover page and back cover page (1.10.10).
- Kindle (.mobi) export:
  - Removed on macOS in 1.9.1 and on Windows in 4.0.0, together with Kindle type in the Projects screen. Use EPUB "Export for Kindle format" instead.
- Clip Studio SHARE print submission can combine TIFF and PDF (1.10.5) and split spreads (1.9.4).

Print (File > Print Settings / Print):

- Actual size, Scale according to paper size, or Pixel size.
- Dual page (imposed for folding) or Spread, for multiple pages (EX).
- Rotate paper 90°.
- Output image, Export range, Expression color, Advanced color settings, Process when scaling.
- EX can print a page range. Spreads with "For comics" no longer print small (3.1.0).

Other:

- Export vectors as SVG (1.13.0).
- Import PDF with "Import annotations as image" (EX, 1.13.0). PDF import on all devices (EX, 1.11.6).
- Layer comps: export single (3.0+), batch (4.2.0).

## Webtoon

- Webtoon project type (Use of work: Webtoon, 1.10.5, EX/PRO). The unit is px.
- Page settings (EX): split the work by "Number of page divisions" (canvas height / page height) or by "Number of pages".
- On-screen area (webtoon): View > Show on-screen area, plus On-screen area settings for the phone aspect ratio (1.10.5).
  - Off-screen areas are grayed out.
  - Hidden when the canvas is rotated or a spread is shown.
  - Fill outside the webtoon view area (1.12.0).
  - The guideline also shows in Fast display mode (4.1.0).
  - No scroll border when the whole canvas fits (1.10.10).
- Page Manager Webtoon view and reading direction (1.10.5). Story > Change basic work settings > Webtoon (1.10.5).
- Change canvas height: insert or remove a band (2.0.0).
- Export webtoon (File > Export webtoon, 1.10.5):
  - Formats: JPG or PNG. Name with serial numbers.
  - Output size: Scale ratio, or Specify width.
  - Page range (EX).
  - Export pages separately (EX), Export as one continuous page (EX), or Divide vertically by a pixel height.
  - Embed ICC profile (1.12.7). Embeds the project RGB profile (4.2.0).
- WIP webtoon preview on a smartphone via Companion mode (1.12.0).
  - Spreads are split vertically in Webtoon view (1.12.0).
  - Works from before 1.10.3 supported (2.3.0).
- Upload to WEBTOON CANVAS from Clip Studio (1.12.7). Upload of vertical-scroll works to Clip Studio SHARE (1.10.5). "Send to Clip Studio SHARE (webtoon)".

## Version history table

| Version | Date | Comic / page / text changes |
|---|---|---|
| 1.9.1 | 2019-07-17 | Text rotate/skew/flip and Keep aspect ratio; max font size 1000 pt; readings and edges scale with text; Rounded balloon; Kodansha presets; EPUB "Export for Kindle format"; .mobi export removed on macOS; Transform Mode setting for text, saturated line and stream line layers |
| 1.9.4 | 2019-09-26 | Import Page: multiple files, from .cmc with page range; drag pages between Page Managers; save all pages on closing the Story Editor; better gradient line tones; iPad system font picker; SHARE print data splits spreads |
| 1.9.5 | 2019-12-05 | Text Color option in Sub Tool Detail |
| 1.9.9 | 2020-04-09 | Ctrl-edit control points while drawing curves (applies to Balloon tools); Story Editor dark-UI visibility |
| 1.10.0 | 2020-09-30 | Default multi-page: left binding, first page on right; Story Editor Select All and Home/End; faster "For comic" scaling and 3D binding preview |
| 1.10.5 | 2020-12-10 | Webtoon project type, Export webtoon, on-screen area, Page Manager Page-by-page/Webtoon view and reading direction, Auto-scroll; PDF export (Win/mac) with Split spread pages and Compression; SHARE TIFF+PDF; Record timelapse in work settings |
| 1.10.10 | 2021-05-27 | Teamwork (cloud multi-page); EPUB cover and back cover export; Story > Page Reordering; KADOKAWA and Shogakukan presets; Page Manager scroll bar toggle; canvas follows text caret; webtoon page numbers |
| 1.11.0 | 2021-09-28 | Story Editor available in Teamwork projects |
| 1.11.6 | 2021-12-14 | Add font from files (.otf/.ttf); PDF import on all devices (EX) |
| 1.12.0 | 2022-05-26 | PSD/PSB export keeps text layers; WIP webtoon preview on smartphone; Fill outside webtoon view area; webtoon preview splits spreads; ICC profile name in export dialog |
| 1.12.7 | 2022-09-28 | Embed ICC Profile in Export webtoon; upload to WEBTOON CANVAS; pixivFactory spine width update; fonts in cloud backup |
| 1.13.0 | 2022-12-06 | PDF import "Import annotations as image" (EX); SVG vector import/export |
| 2.0.0 | 2023-03-14 | Text tool overhaul: multi-select/transform, drag-to-create wrapped text box, better line breaks, Ligatures, Compatibility, Apply to, How to add; Change canvas height; "Trim size" and "Inner border" renames; PDF export range renames |
| 2.0.1 | 2023-04-18 | Per-object align/distribute on speed and focus line layers; ruby kept on copy |
| 2.1.0 | 2023-07-27 | Font name search; 10 recently used fonts |
| 2.3.0 | 2023-12-05 | Kerning (Metrics/Manual); Justify; Rectangle balloon; Ctrl+Alt drag duplicates pages; Compatibility 2.3.0 |
| 3.0.0 | 2024-03-14 | Circular text; Clip Studio Comic font; OpenType Contextual alternates; Ligatures moved to OpenType group; watermark, layer comps and export presets (feature chart); PDF export from an open spread shows Batch dialog |
| 3.1.0 | 2024-07-30 | Comic tool group (balloons, frames, speed/focus lines merged); Rough rectangle frame; Rough rounded balloon; gutter defaults 2/5 mm; frame brush default 0.5 mm; Convert to lines and tones UI and presets (EX); folio auto-reposition; spread print fix |
| 3.2.0 | 2024-12-03 | Story info edits survive page changes; watermark position with partial page range |
| 3.2.2 | 2025-01-28 | Android picker filter for .cmc; iOS 18 downloaded fonts in font list |
| 4.0.0 | 2025-03-12 | Object/text snapping (View > Snap incl. frames to canvas/inner border); Combine/Split Pages on multiple pages; Batch export watermark; Shueisha presets merged; wider Align crop marks range; Kindle export removed on Windows |
| 4.1.0 | 2025-07-29 | "Edit text" pref renamed Story Editor; Story Editor ordering and paste fixes; frames multi-select with Object tool; webtoon guideline and crop marks in Fast display |
| 4.2.0 | 2025-12-02 | Batch export with layer comps; Story > Apply layer comps; color profile in New, Change page and Change project settings and in Add Page (Advanced); Add Page (Advanced) layout; Export webtoon embeds project RGB profile; 3D Lines Mode in Convert to lines and tones |
| 5.0.0 | 2026-03-11 | Smart Shape (incl. Balloon pen and Frame border pen); PDF export Embed ICC profile and CMYK (EX); Batch export page range UI; Text "Position in frame" persists |
| 5.0.4 | 2026-04-21 | Smart Shape fixes for Balloon pen and Frame border pen; balloons can be drawn outside the canvas |
| 5.1.0 | 2026 (page says 2026-03-13) | Exclude balloon layers on Select layer, Fill and Eyedropper; Object tool Text and Balloon split; Edge "Reflect opacity"; Watercolor edge "Vivid"; focus-line Extend fix; batch import with cover spread fixes; Story Editor moves locked/hidden text |
| 5.1.4 | 2026-09-08 | Frame border template materials with Reflect opacity edge layers can be imported; otherwise Smart Shape and Sub View changes only |
| 5.1.5 | 2026-10-05 | Fixes only (files with specific color profiles) |

Dates come from the official release notes. Feature-chart groupings (2.0 / 3.0 / 4.0 / 5.0) are
the perpetual-licence bundles, so a "3.0" chart item may have shipped in a 2.x subscriber update
(for example kerning and justify shipped in 2.3.0).
