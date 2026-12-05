#!/usr/bin/env python3
"""Builds the website's manual (one index.html) from manual/*.md, the files the app reads.

Usage: tools/manual/build_web.py <site folder>/manual
The page expects the site's sub.css and img/ one level above it; its pictures go to shots/ beside it.
"""
import html
import re
import shutil
import sys
from pathlib import Path

SOURCE = Path(__file__).resolve().parents[2] / "manual"
INTRO = "How to use Pawlette: drawing, tools, layers, comics, 3D, animation and files."


def inline(text):
    out = html.escape(text, quote=False)
    out = re.sub(r"\[([^\[\]]+)\]\(#([a-z0-9-]+)\)", r'<a href="#\2">\1</a>', out)
    return re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", out)


def parse(path):
    """(id, title, [(section id, title, html)]), the first section being the chapter's introduction."""
    chapter = path.stem.split("-", 1)[1]
    sections = [["ch-" + chapter, "", []]]
    title = chapter
    opened = ""

    def close():
        nonlocal opened
        if opened:
            sections[-1][2].append({"p": "</p>", "ul": "</ul>", "ol": "</ol>", "table": "</table></div>", "code": "</code></pre>"}[opened])
        opened = ""

    for line in path.read_text(encoding="utf-8").splitlines():
        if line.startswith("```"):
            if opened == "code":
                close()
            else:
                close()
                sections[-1][2].append('<pre class="scroll"><code>')
                opened = "code"
        elif opened == "code":
            sections[-1][2].append(html.escape(line, quote=False) + "\n")
        elif not line.strip() or line.startswith("<!--"):
            close()
        elif line.startswith("!["):
            close()
            alt, src = re.match(r"!\[(.*)\]\(img/([a-z0-9-]+\.png)\)", line).groups()
            if not (SOURCE / "img" / src).is_file():
                sys.exit(f"{path.name}: no picture {src}")
            sections[-1][2].append(f'<img class="shot" src="shots/{src}" alt="{html.escape(alt)}" loading="lazy">')
        elif line.startswith("# "):
            title = line[2:].strip()
        elif line.startswith("## "):
            close()
            head = re.match(r"## (.+) \{#([a-z0-9-]+)\}", line)
            if not head:
                sys.exit(f"{path.name}: heading without an anchor: {line}")
            sections.append([head[2], head[1], []])
        elif line.startswith("|"):
            if line.startswith("|---"):
                continue
            cells = [inline(c.strip()) for c in line.strip("|").split("|")]
            tag = "th" if opened != "table" else "td"
            if opened != "table":
                close()
                sections[-1][2].append('<div class="scroll"><table>')
                opened = "table"
            sections[-1][2].append("<tr>" + "".join(f"<{tag}>{c}</{tag}>" for c in cells) + "</tr>")
        else:
            item = re.match(r"(- |\d+\. )(.*)", line.strip())
            kind = "p" if not item else ("ul" if item[1] == "- " else "ol")
            if kind != opened:
                close()
                sections[-1][2].append(f"<{kind}>")
                opened = kind
            elif kind == "p":
                sections[-1][2].append(" ")
            sections[-1][2].append(inline(line.strip()) if kind == "p" else f"<li>{inline(item[2])}</li>")
    close()
    return chapter, title, [(i, t, "".join(body)) for i, t, body in sections]


def build():
    chapters = [parse(p) for p in sorted(SOURCE.glob("*.md"))]
    ids = [s[0] for c in chapters for s in c[2]]
    if len(ids) != len(set(ids)):
        sys.exit("two sections share an anchor")
    toc, main = [], []
    for chapter, title, sections in chapters:
        subs = "".join(f'<li><a href="#{i}">{html.escape(t)}</a></li>' for i, t, _ in sections[1:])
        toc.append(f'<li><a href="#ch-{chapter}">{html.escape(title)}</a><ul>{subs}</ul></li>')
        parts = [f'<article class="entry chapter" id="ch-{chapter}"><h2>{html.escape(title)}</h2>']
        for k, (anchor, head, body) in enumerate(sections):
            if k == 0:
                parts.append(f'<section data-intro>{body}</section>')
            else:
                parts.append(f'<section id="{anchor}"><h3>{html.escape(head)}</h3>{body}</section>')
        main.append("".join(parts) + "</article>")
    page = PAGE.replace("{intro}", INTRO).replace("{toc}", "".join(toc)).replace("{chapters}", "\n".join(main))
    missing = set(re.findall(r'href="#([a-z0-9-]+)"', page)) - set(ids) - {"top", "text"}
    if missing:
        sys.exit("links to anchors that do not exist: " + ", ".join(sorted(missing)))
    return page


PAGE = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Manual — Pawlette</title>
<meta name="description" content="{intro}">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=M+PLUS+Rounded+1c:wght@500;800&family=Nunito:wght@400;600;800&display=swap" rel="stylesheet">
<link rel="icon" type="image/svg+xml" href="../img/pawlette.svg">
<link rel="apple-touch-icon" href="../img/apple-touch-icon.png">
<link rel="stylesheet" href="../sub.css">
<style>
html { scroll-behavior: smooth; }
.wrap { max-width: 1060px; }
.manual { display: grid; grid-template-columns: 260px minmax(0, 1fr); gap: 24px; align-items: start; }
.toc { position: sticky; top: 12px; max-height: calc(100vh - 24px); overflow: auto; background: var(--card); border: 2px solid var(--line); border-radius: 22px; padding: 14px 16px; font-size: 15px; }
.toc input { width: 100%; font: 16px "Nunito", sans-serif; color: var(--ink); background: var(--bg); border: 2px solid var(--line); border-radius: 999px; padding: 9px 14px; }
.toc summary { cursor: pointer; font: 800 17px "M PLUS Rounded 1c", sans-serif; padding: 10px 0 4px; }
.toc ul { list-style: none; margin: 0; padding: 0; }
.toc > details > ul > li > a { display: block; margin-top: 8px; font-weight: 800; }
.toc ul ul { padding-left: 12px; }
.toc a { display: block; padding: 3px 0; color: var(--ink); text-decoration: none; }
.toc a:hover { color: var(--pink-deep); }
.chapter h2 { margin-top: 0; font-size: 28px; }
.chapter h3 { font-size: 20px; margin: 28px 0 4px; }
.chapter section { scroll-margin-top: 12px; }
.chapter { scroll-margin-top: 12px; }
.scroll { overflow-x: auto; }
.shot { display: block; max-width: 100%; height: auto; margin: 12px 0; border: 2px solid var(--line); border-radius: 12px; }
table { border-collapse: collapse; width: 100%; }
th, td { text-align: left; padding: 6px 12px 6px 0; border-bottom: 2px solid var(--line); vertical-align: top; }
pre { border: 2px solid var(--line); border-radius: 12px; padding: 12px 16px; font-size: 14px; line-height: 1.45; }
.none { color: var(--soft); }
.skip { position: absolute; left: -999px; }
.skip:focus { position: static; }
[hidden] { display: none !important; }
@media (max-width: 760px) {
  .manual { display: block; }
  .toc { position: static; max-height: none; margin-bottom: 18px; }
  .entry.chapter { padding: 20px 18px; }
}
</style>
</head>
<body>
<div class="wrap" id="top">
  <a class="skip" href="#text">Skip to the text</a>
  <header class="top">
    <a class="brand" href="../" aria-label="Pawlette, home">
      <img src="../img/pawlette.svg" alt="" width="38" height="38">
      <span>Pawlette</span>
    </a>
    <nav class="links" aria-label="Pages">
      <a class="opt" href="../#brushes">Brushes</a>
      <a href="./" aria-current="page">Manual</a>
      <a href="../news/">News</a>
      <a href="../#get">Get it</a>
    </nav>
  </header>

  <div class="title">
    <h1>Manual</h1>
    <p>{intro}</p>
  </div>

  <div class="manual">
    <nav class="toc" aria-label="Contents">
      <input type="search" id="search" placeholder="Search" aria-label="Search">
      <details id="contents" open>
        <summary>Contents</summary>
        <ul>{toc}</ul>
      </details>
    </nav>
    <main id="text">
      <p class="none" id="none" hidden>Nothing found</p>
{chapters}
    </main>
  </div>
  <footer><a href="#top">Contents</a></footer>
</div>
<script>
const contents = document.getElementById('contents');
const narrow = matchMedia('(max-width: 760px)');
contents.open = !narrow.matches;
contents.addEventListener('click', e => { if (narrow.matches && e.target.closest('a')) contents.open = false; });
const search = document.getElementById('search');
search.addEventListener('input', () => {
  const terms = search.value.toLowerCase().split(/\\s+/).filter(Boolean);
  let any = false;
  for (const chapter of document.querySelectorAll('.chapter')) {
    let shown = 0;
    for (const section of chapter.querySelectorAll('section')) {
      const heading = section.hasAttribute('data-intro') ? chapter.querySelector('h2') : section.querySelector('h3');
      const text = (heading.textContent + ' ' + section.textContent).toLowerCase();
      const hit = terms.every(t => text.includes(t));
      section.hidden = !hit;
      if (hit) shown++;
    }
    chapter.hidden = !shown;
    any = any || shown > 0;
  }
  document.getElementById('none').hidden = any;
});
document.addEventListener('click', e => {
  const link = e.target.closest('a[href^="#"]');
  if (link && search.value) { search.value = ''; search.dispatchEvent(new Event('input')); }
});
</script>
</body>
</html>
"""


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    (out / "index.html").write_text(build(), encoding="utf-8")
    shutil.copytree(SOURCE / "img", out / "shots", dirs_exist_ok=True, ignore=shutil.ignore_patterns("*.import"))
    print(out / "index.html")
