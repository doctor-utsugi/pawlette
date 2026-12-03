# Comics, pages and text: what Pawlette lacks against CSP

Checked against docs/csp-comic-features.md. Group work, Teamwork, Clip Studio SHARE and WEBTOON
uploads, publisher presets and the Kindle format are out of scope (online services, or Japanese
publishers' house rules).

Already there: pages (add before/after, copy, delete, reorder, import, replace, spreads, cover,
templates), right or left binding, bleed, safe area, crop marks, folio, the story editor (find and
replace, import text), panels (rectangle, free shape, cut, divide into a grid, combine, adjust,
delete, rough border, gutters, border width, clip a folder to a panel), framing templates,
balloons (ellipse, box, square, rough, flash, cloud, thought, balloon pen, curved or straight
tails, balloon round text), text (vertical, ruby, tate-chu-yoko, arc, bold, italic, underline,
strike-through, colour and kerning per run, edge, background, line and letter spacing, condensed,
justify, wrap in a box, fonts imported, recent and favourite fonts), effect lines (speed, focus,
flash, stream; density, bands, jitter, widths, curve, bundles), tones (LPI, angle, patterns, move,
tone area, tones to grey, tone from a selection), and export (finished size, with bleed, with crop
marks, PDF, booklet, EPUB, webtoon slices, CMYK).

## Pages
- [x] Preflight check (CSP's binding list): trim and bleed set, text within 5 mm of the trim,
      folio outside it, pages of other sizes, colour pages in a grey book
- [x] Story information outside the bleed: work title, chapter, author, page number
- [x] Batch import: a picture a page (Pages > Import > Pictures from files: it was there)
- [x] Go to a page by number
- [x] Book preview: the pages turned as a bound book (spreads, right or left binding)

## Manuscript
- [x] Inner border (the panel layout guide) set per drawing, shown, and panels snap to it
- [x] Change canvas height: a band put in or taken out (webtoon gaps); what crosses the line stays put

## Panels
- [x] Ellipse and polygon panels
- [x] Extend a panel to the page edge (bleed) on one side
- [x] Polyline panel (corners tapped)

## Balloons
- [x] Line and fill: line only, fill only or both, fill opacity (line colour: the main colour, as drawn)
- [x] Toning: the balloon's fill laid over with dots (10 to 50%)
- [x] Balloons that overlap on a layer join into one outline (it was there; a joined balloon's extra tails now survive saving)
- [x] Tail width, and rounded tails
- [x] Sea urchin flash (spiky flash balloon)

## Text
- [x] Position in the box: top, middle or bottom (a box dragged with the Text tool keeps its height)
- [x] A font per kind of character (CSP's mixing font): Latin letters and digits in one face, the rest in another
- [x] Special characters list (♥ ♪ ★ … ‼ ⁉ 〜, and the like)
- [x] Write every page's text to a .txt file (Export; the story editor's import reads it back)
- [x] Font list showing each name in its own face, and the text in each face
- [x] Several text boxes picked and restyled together (picked with the object tool, else the layer's)

## Tones
- [x] More dot shapes: star, heart, flower, cross dots, sugar plum
- [x] Reflect layer opacity: the layer's opacity changes the dot size

## Export
- [x] Monochrome export at a threshold (CSP's duotone threshold)
- [x] Every page exported: a file each with a name prefix, a page range, spreads split
- [x] PDF with title and author, spreads split
- [x] Webtoon export: width and slice height chosen
