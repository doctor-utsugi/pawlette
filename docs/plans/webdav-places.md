# Plan: WebDAV folders in the gallery, and a new Add a folder window

Status: done, since Pawlette 0.4.6 (`43b3658`, 22 Dec 2026). Kept for the reasoning; line numbers as of Pawlette 0.4.5 (`bb5ae1e`).
Mockups: Claude Design canvas "Pawlette: Add a folder (tablet)".

## What users asked for

1. Add a folder on a WebDAV server (Nextcloud, ownCloud, Synology, Seafile, Koofr, a plain
   Apache/nginx share) from the gallery's *Add folder...*, and use it like any other place:
   browse, open, save, new drawings go there.
2. Fix the Add a folder window, which looks wrong on a tablet. This comes first, because the
   WebDAV tab lives in the same window.

## What is there today

- `gallery_panel.gd:198` *Add folder...* emits `add_place_requested`; `main.gd:17885` `_add_place`
  opens `FolderPicker` on Android and the system folder dialog elsewhere.
- A place is `{"path", "name"}` in settings `files/places`; `Document.place_roots` mirrors the
  paths. Everything that reads a place uses `DirAccess`/`FileAccess` on that path: the gallery
  listing (`gallery_panel.gd:296`), thumbnails (`Document.thumbnail_of`), save, delete, copy.
- `Sync.run` (`sync.gd`) is a two-way sync between two **local** folders, one level deep, with a
  state file, conflict copies and a `.trash` folder. Its rules are the ones WebDAV needs.
- No network code can speak WebDAV: Godot's `HTTPClient.Method` has no PROPFIND, MKCOL, MOVE or
  COPY. The Rust extension (`native/`, gdext 0.5) has no HTTP client yet.
- Android exports already ask for `permissions/internet`.

### Why the window looks wrong on a tablet

`FolderPicker.open` ends with `UiTheme.place(self, panel, "page")`. On Android `window_scale` is 0,
so "page" docks the panel over the whole `page_rect` (full width under the top bar). The content
inside is a fixed `520 * ui_scale` column and the list a fixed `min(460, h - 300)` height, so it
all sits in the top-left corner over a large empty dock, and the two bottom buttons are stretched
halves of 520 dp.

## Phase 1: the new Add a folder window (ships alone)

Rewrite `folder_picker.gd` as the canvas's "Proposal · This device":

- A centred dialog on every platform: `UiTheme.place(..., "dialog")` look, sized to the view minus
  40 dp a side, at most 800 dp wide. The folder list takes all height left (`SIZE_EXPAND_FILL`), never
  a fixed height.
- Head: title and a close button (44 dp). Under it a two-way switch, *This device* / *WebDAV
  server* (phase 3 adds the second; until then it is hidden).
- Path bar: *up* button plus breadcrumbs, each tappable, the last one bold.
- List: `GridContainer`, 2 columns when the dialog is wider than 640 dp, else 1. Rows 64 dp with
  folder icon, name and a count line ("24 drawings · 2 folders"). *New folder here...* is the last
  row and asks for the name with `RenamePanel`, instead of a field that is always showing.
- Footer: *Name in Places* field and a *Save new drawings here* switch; *Cancel* and a primary
  button that names the folder ("Add “Sketches”").
- On desktop, *This device* keeps the system dialog: the tab shows one *Choose a folder...*
  button. The dialog itself opens on desktop too, so WebDAV is reachable there.

Files: `folder_picker.gd` (rewrite), `main.gd` `_add_place` (open the dialog on every platform),
`ui_theme.gd` only if the dialog size needs a new `place` mode.

## Phase 2: WebDAV client in the Rust extension

A `WebDav` class in `native/src/webdav.rs`, exposed to GDScript:

- `connect(url, user, password) -> Dictionary`: PROPFIND Depth 0, maps errors to plain words
  (wrong password = 401, not found = 404, certificate, no network, not a WebDAV server).
- `list(path) -> Array[{name, dir, size, mtime, etag}]`: PROPFIND Depth 1.
- `get(path, local_file)`, `put(local_file, path)`, `mkcol(path)`, `delete(path)`,
  `move(from, to)`.
- Runs off the main thread (a worker thread per call, result through a signal), so the UI never
  waits on the network.

Crate: `ureq` 2 with `rustls` (ring backend), which takes custom methods (`ureq::request("PROPFIND",
url)`) and cross-builds with `cargo ndk` as the rest of `native/` does. `quick-xml` for the
multistatus replies. No tokio.

HTTPS only by default; plain `http://` only for a LAN address, with a warning line in the dialog.

## Phase 3: WebDAV places

A WebDAV place is a local mirror kept in step by a sync, so every reader of a place keeps working
with `DirAccess` unchanged:

- Settings entry: `{"path": "<user://dav/<id>> globalized", "name", "dav": {"url", "user", "root"}}`.
  `path` is the mirror; `Document.place_roots` gets it like any other place.
- Password: kept apart from settings, in `user://dav/<id>.key`, `ConfigFile.save_encrypted_pass`
  with a per-install random key. This only keeps it out of plain sight in backups; the dialog
  recommends an app password, which the user can revoke on the server. (Android Keystore through
  a plugin is a later improvement.)
- The dialog's WebDAV tab ("Proposal · WebDAV, connect" and "…, pick a folder" on the canvas):
  saved servers as chips, then address, user, password, *Connect*; then the same folder browser
  fed by `list`, *New folder here...* through `mkcol`.

### Sync for a WebDAV place

Generalise `Sync.run` over a small backend interface (local folder / WebDAV), and make it walk
subfolders, since places have them:

- Remote change detection by `etag` (fall back to `getlastmodified` when a server sends no etag),
  local by mtime plus content as today. State per place in `user://dav/<id>/.sync.cfg`.
- Same rules as now: changed on both sides keeps a conflict copy beside it, a deletion moves to
  `.trash`, nothing is overwritten unseen.
- When it runs: on opening the place in the gallery (pull the listing first, show the mirror at
  once), after a save inside the place (push that file and its `.png`), on *Sync now*, when the
  app comes back to the foreground. Never during a stroke.
- First sync of a big folder: download the `.png` thumbnails first, so the gallery fills fast,
  then the drawings. A card whose drawing has not arrived yet shows a small cloud badge and
  downloads it when opened.

### Gallery

- A WebDAV place's row: cloud icon, and a status line in place of the path: "Synced 2 min ago",
  "Offline · 3 to upload", "Wrong password".
- Its *...* menu gains *Sync now* and *Change password...*. *Remove from Places* asks first if
  something is still waiting to upload, then deletes the mirror (the server is not touched).

### Google Play build

`GalleryPanel.places_on()` is false on Play (no shared storage). A WebDAV place only uses
`user://`, so it could be offered there too. To decide with Doctor Utsugi.

## Order and size

1. Phase 1, the window: about a day. Useful alone and removes the tablet bug.
2. Phase 2, the Rust client: one to two days, plus the Android cross-build check.
3. Phase 3, places and sync: three to four days; most of it is the generalised `Sync`.

## Open questions

- Play build: WebDAV places yes or no.
- Self-signed certificates on home servers: refuse (simplest), or allow trusting one by its
  fingerprint after asking.
- Keep a copy of the whole place, or only what was opened (phase 3 says thumbnails first, drawings
  on demand after the first full sync)?
