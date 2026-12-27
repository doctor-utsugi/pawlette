# Plan: movable panels, floating panels, workspace files, and drag to size the brush

Status: done from 9 Dec 2026 on (`91bf40b`), in `panels.gd` and `panel_frame.gd` rather than the files named below. Kept for the reasoning; line numbers refer to `main.gd` unless another file is named, as of 9 Dec 2026.

## What users asked for

1. **Arrange the workspace freely, as in Clip Studio Paint and Krita.** Put the colour picker anywhere, put the
   navigator bottom left, and float any panel over the canvas, the app's own and plugins' alike.
2. **Save the arrangement to a file** and load it on another machine, as CSP's workspace file does.
3. **Resize the brush with a held key and a drag**: CSP's Ctrl+Alt+drag, Krita's Shift+drag.

Every window that is a lasting palette (not a one-off dialog) must go through the same panel system, so that any of
them can dock left, dock right or float, and no panel has its own placement code.

## What is there today

- **Placed by hand.** The docks are top-level children of main, placed one by one in `_layout_docked` (23506):
  - The tool strip `tool_column` sits at one edge.
  - `rail` (tool settings and brush list) and `color_panel` share the side next to it.
  - `layer_panel` takes the other side.
  - `left_handed` swaps the sides.
  - `pose_shell.aux` (`AuxPanel`) adds a column beside the right dock while a 3D layer is in use, and it holds
    `SlidersPanel` (13277). It places itself and reads `left_handed` (`pose_shell.gd:643-650`).
- **DockSections (`dock_sections.gd`).** It reorders and folds six sections inside the layer dock only: navigator,
  info, quick, auto, size and materials. The layers list is not one of them. The order and folds are kept in
  `interface/dock_order` and `interface/dock_folds`.
- **Rail sections.** The rail's sections (`tool_sections.gd`) fold and hide, but they don't reorder or move.
- **Workspaces** (11895-11960) are a list of interface keys (`WORKSPACE_KEYS`) plus folds.
  - They are saved inside `settings.cfg`, with no export or import.
  - `interface/color_split` is dead (`settings.gd:43`).
- **Things that float over the canvas** each do it their own way:
  - **The fast palette** (`fast_palette.gd`) is a mode (`fast_on`) whose box can be dragged. Its spot isn't saved.
  - **Reference windows** (`reference_window.gd`): `_show_reference` (27581) opens a new one each time, and they can be
    dragged. They aren't saved.
- **Palettes in CSP, modal panels here.** History, pages, layer comps, light table, 3D objects, timesheet and sound
  are modal panels that take `modal` (for example 14411, 19684, 21724, 22377, 22924).
- **Compact mode reuses pieces.** It reuses the `rail` as its drawer (24477-24486) and has its own colour station
  (`compact_shell.gd:220`) and its own layer column.
- **`_over_ui` (3915)** keeps the pen from drawing under the UI. It checks a hard-coded list (3939) that also covers
  things that won't become panels: `top_panel`, `menu_panel`, `layer_menu`, `timeline`, `tab_bar`, `split_handle`,
  the edge grips, `_plugin_cancel` and `dev_panel`.
- **Plugins are data only** (`plugins.gd`).
  - They add actions with fixed `params` from the manifest (`plugins.gd:85`, 11400).
  - Those actions can be placed on toolbars.
  - They can't add panels or keep settings of their own.
  - No engine in `ENGINES` (`plugins.gd:11`) returns colours.
- **Modifier keys** (`_modifier_action` 3668, settings `modifiers`) map alt, ctrl, ctrl_shift and shift to an action.
  - Ctrl+Alt reads as ctrl.
  - Only keyboard keys count (`Input.is_key_pressed`).
  - Nothing resizes the brush.
- **Side-button size drag** (`_on_hover_buttons` 11165) already sizes the brush with a sideways drag.
  - The drag scales the size by `exp(dx / 160dp)`.
  - It is capped at 300 px, below `MAX_BRUSH_SIZE` (2000).
  - It only runs from pen hover events.
  - The compact size slider stops at `COMPACT_MAX_SIZE` = 300 (24433).

## Part 1. The panel system

### 1.1 Pieces

- **`PanelModule`** (new, `panel_module.gd`): one per palette. It gives:
  - `id`, `title` and `icon`;
  - `build() -> Control`, called once: the content, which then moves between hosts with `reparent()` and is never
    rebuilt;
  - `attach(host_kind)`, called after each move ("dock", "float" or "compact"), so the content can adjust
    (`relayout(width)` for its width);
  - `compact_view`, one of three values:
    - `"none"`, the default: the module isn't in compact mode, as today.
    - `"same"`: the content moves into the compact drawer. Only `tool_settings` and `brushes` use it, as the rail
      does today.
    - `"own"`: compact mode has a view of its own and the module stays out of the drawer. This is the case for
      `color`, `layers` and `pose_scene`, which `pose_shell.layout` places among the pills (15720-15724).
  - `min_size`, and whether it can float, dock, or both;
  - `save_state() -> Dictionary` and `load_state(d)` for state of its own;
  - `contextual`: shown only while its context holds, as the 3D panel while a 3D layer is in use. The workspace keeps
    its place either way.
- **`PanelRegistry`** (new, `panel_registry.gd`, held by main): every module by id. It answers:
  - `module(id)`;
  - `host_of(id)`;
  - `visible_rects()`.
- **`_over_ui`** asks the registry for the rects of every shown host, floating panels included. It keeps a fixed list
  for the parts that are not panels: the top bar, menu bar, layer menu, timeline (until Phase 5), tab bar, edge grips,
  the plugin cancel button and the dev panel. While the left side is still placed by hand (Phase 2), `rail`,
  `color_panel` and `tool_column` stay on that fixed list. Each phase moves only the parts that became modules.
- **Hosts**, all showing the same header (title, fold chevron, grip, a menu: Float / Dock left / Dock right / Hide):
  - **`DockColumn`**: a column of panels, one on each side of the canvas. It grows out of `DockSections`, keeping the
    fold animation (`Roll`), the drop line and the grip, and it takes drops from other columns and from floating
    panels.
    - Each panel gets a share of the column's height.
    - A panel can be given "fill", so it takes what is left. The layers list and the brush list need this, and a
      "fill" panel hands its inner list a fixed height so its own scroll is the only one.
    - A panel can also have a fixed height, which the user sets by dragging the edge between two panels.
  - **`FloatPanel`**: a panel over the canvas.
    - It has the header as a title bar, resize at the edges and corners, a collapse to the header alone, and snapping
      to the canvas edges and to other floating panels.
    - Its place is stored as a corner anchor plus an offset in dp, so it stays put when the window changes size. It
      is clamped into view on load and on resize.
    - Floating panels live in one `FloatLayer` that sits above the docks and the canvas but below sheets, modal
      panels, popups and the menu. It is added after the docks, at the end of the build block after the `ScrollMark`s
      (923-926), and `menu_panel` is moved above it right after (`move_child(menu_panel, -1)`). Modal panels, the
      layer menu and the fast bar are added later with `add_child`, so they land above it with nothing more. The two shells
      created late, `pose_shell` (15631) and `compact` (24396), are moved below it right after they are made
      (`move_child(shell, float_layer.get_index())`), so a floating panel stays above the 3D bar, the pills and the
      drawer.
    - Tab (`_toggle_panels`, 23843) hides them with everything else.
  - **`CompactDrawer`**: the phone and simple mode. It holds only the modules whose `compact_view` is `"same"`, and moves
    their content in as it does with the rail today, so compact mode looks the same. Floating stays off in compact mode on phones and is allowed on tablets
    in compact mode (Phase 4).
- **`Workspace`** (new, `workspace.gd`): the whole arrangement as data, with `to_dict()`, `from_dict()` and
  `migrate()`:

  ```json
  {"format": "pawlette-workspace", "version": 1,
   "strip": "left",
   "docks": {"strip_side":  {"width": "auto", "shown": true, "panels": [{"id": "tool_settings", "h": "fill"}, {"id": "color", "h": 320}]},
             "other_side": {"width": 280, "shown": true, "panels": [{"id": "navigator", "h": 200, "folded": false}, {"id": "layers", "h": "fill"}]}},
   "floating": [{"id": "brush_size", "anchor": "top_right", "offset": [24, 80], "size": [220, 160], "collapsed": false}],
   "hidden": ["info"],
   "modules": {"navigator": {}},
   "interface": {"ui_mode": "studio", "command_bar": ["undo", "redo"], "quick_access": [], "compact_tools": [], "compact_buttons": []}}
  ```

  - **Sizes are in dp**: widths, heights, offsets and sizes are divided by `ui_scale` when saved, so a file moves
    between screens. `"auto"` means today's automatic width (0 in `tools_width` and `layers_width`, `settings.gd:47`).
  - **Columns are named by their side of the strip**, not by left and right, so mirroring for left-handed use flips
    one value (`strip`).
  - **`interface` holds only `LAYOUT_FREE_KEYS`.** These are `WORKSPACE_KEYS` (11899) without the six that the
    columns now hold (`show_tools`, `show_layers`, `left_handed`, `tools_width`, `layers_width`, `dock_order`) and
    without the dead `color_split`.
  - **Unknown ids**, such as a plugin that isn't installed, are kept but not shown, so the file loses nothing.
  - **A missing known id** goes into its default dock.

### 1.2 Which windows become modules

Rule: a palette that stays open while you draw is a module. A dialog you answer and close is not.

| Module id | Today | Default place |
|---|---|---|
| `tools` | `tool_column` (2402) | the strip, at the `strip` edge |
| `tool_settings` | `rail` options (`_build_rail` 2329, `tool_sections.gd`) | strip side, fill |
| `brushes` | `brush_box` (3184) | strip side, with `tool_settings` as today (see 1.4) |
| `color` | `color_panel` / `color_station` (3322, 24097) | strip side, below; compact view own |
| `navigator` | layer dock section (8313) | other side |
| `info` | layer dock section (8345) | other side, folded |
| `quick_access`, `auto_actions`, `brush_size` | `quick_dock.gd` | other side |
| `materials` | `materials_dock.gd` | other side |
| `layers` | layer list and its toolbars (8284-8640) | other side, fill; compact view own |
| `pose_scene` | `pose_shell.aux` with `SlidersPanel` (`pose_shell.gd:643-650`, 13277) | other side, beside the layers; contextual (3D layer) |
| `history` | modal today (14411) | other side, hidden; becomes a palette |
| `layer_comps` | modal today | other side, hidden; becomes a palette |
| `timeline` | `_build_timeline` (20156) | stays at the bottom; becomes a module in Phase 5 |
| `plugin_panel:<id>/<panel>` | new | floating |

- **Floating panels with a special case:**
  - **The fast palette** becomes a FloatPanel. It is still shown and hidden by its mode (`fast_on`), and the workspace
    keeps only its spot and size, not whether it shows.
  - **Reference windows** become FloatPanels with one id per window (`reference#n`). They aren't saved in the
    workspace, because their pictures aren't kept.
- **These stay as they are:** the top bar and command bar, the menu bar, tabs, the radial menu, popup palettes, the
  cycle widget (a notice that fades in 1.6 s), sheets, and dialogs you answer and close (settings, export and so on).
- **Modal panels that stay modal for now:** pages, light table, 3D objects, timesheet and sound. Each can become a
  palette later by the same rule; history and layer comps go first because CSP keeps them open while you draw.

### 1.3 How it is laid out

- `_layout_docked` is rewritten to read the workspace:
  - It places the tool strip at the `strip` edge, then the strip-side `DockColumn`, the canvas and the other-side
    `DockColumn`, at the widths stored. The existing edge grips (`_edge_grip` 8925) change those widths.
  - Each column lays out its panels: fixed heights first, then "fill" panels share what is left.
  - A column with no panels takes no width.
- **`left_handed` stays as a setting.**
  - It is derived from `strip`: `strip == "right"`.
  - Its toggle (`settings_panel.gd:93`) flips `strip`.
  - Its readers (`pose_shell.gd:646` and the rest) keep working until they read the registry.
- **`show_tools` and `show_layers`** become the `shown` flags of the strip-side and other-side columns. Then
  `toggle_tools` hides the column next to the strip whichever side it is on, as today.
- `_toggle_dock` and `_show_docks` (23849) slide columns as they do the docks today.
- **The menu and sheets** always take the other side from the strip (`UiTheme.sheet_rect`), and only that column is
  hidden while the menu is open, as `layer_panel` is today (23627). The tools and colour stay in view.
- **Code that reaches into a dock by name** goes through `PanelRegistry.host_of(id)`:
  - `layers_focused` in `_input` (3960), which reads `layer_panel`;
  - `brush_panel.gd:534` and `compact_shell.gd:445`, which read `main.rail`.

### 1.4 Moving panels

- **Drag the header grip.** A ghost of the panel follows the pen. Drop targets:
  - **A column:** the drop line between panels shows where it lands, at the top, between two panels or at the bottom.
  - **The canvas:** it floats at the drop point.
  - **The column edges:** an empty column shows a target strip while a drag is under way, so it can be filled again.
- **Header menu:** Float, Dock left, Dock right and Hide, for users who don't drag.
- **Window menu** (desktop menu bar; in Settings > Interface on tablets): one check per module, plus "Reset workspace".
- **The brush list and tool settings** are one rail today. In Phase 3 they become two modules, so the brush list can
  be moved apart from the settings. Both stay in the strip-side column by default, in today's order.
- **Hiding a panel** keeps its last place, so showing it again puts it back where it was.
- **While a pen stroke is under way**, drags are refused, as other UI is today (`_over_ui` and `active`).

### 1.5 Workspaces, saving, and files

- **The current arrangement is saved in `settings.cfg`** under `interface/layout`, as `Workspace.to_dict()`.
  - It is written at most once a second while panels move.
  - It is also written right away in `_restart_interface` and on quit, since a theme or scale change reloads the
    scene at once (11970-11974).
- **Named workspaces** (`interface/workspaces`) store whole workspace dicts.
  - The four built-ins (`WORKSPACES` 11903) are rewritten as dicts with today's look.
  - `_apply_workspace` becomes: load the dict, move the content into its hosts, call `_layout`.
- **Export and import.** Settings > Interface > Workspaces gets "Export…" and "Import…", and so does the desktop menu
  under Window > Workspace.
  - **Export** writes `<name>.pawspace`: JSON with `format` and `version`.
  - **There is a checkbox "Include keys and shortcuts"**, which adds the `keys` section and `modifiers`.
    - The keys go through `use_key_preset`.
    - Modifiers are written to the `modifiers` section key by key, and only known actions are accepted.
  - **Import** checks `format`, refuses a newer `version` with a dialog, clamps sizes into the screen, and keeps
    unknown ids as 1.1 says. It reads only `LAYOUT_FREE_KEYS` from `interface`, never `theme`, `ui_scale` or
    `key_presets`. It adds the workspace to the list and asks whether to use it now.
  - **Android** uses the system file picker, as Export already does for images.
- **Migration**, run once in `Settings._migrate` (`settings.gd:304-325`):
  - `dock_order`, `dock_folds`, `tools_width`, `layers_width` (px to dp), `show_tools`, `show_layers`, `left_handed`
    and the rail's `hidden_sections` become the first `interface/layout`, which looks exactly like today.
  - Each workspace kept in `interface/workspaces` in the old form (`WORKSPACE_KEYS` plus `folds`) is converted the
    same way.
  - The old keys stay readable for one release and then go.
  - `color_split` is removed.

### 1.6 Plugin panels

- **The manifest gains a `panels` list.** Each panel has an `id`, a `title`, an `icon`, and `items`:
  - **Buttons** for the plugin's own actions.
  - **Declarative widgets** (slider, toggle, choice), each bound to a parameter key that the manifest's `panels`
    declares, with its type and range.
    - `plugins.gd` `valid` checks them at install time, as `_action_ok` (85) checks `out_scale` today.
    - Values go into a store of the plugin's own, `plugin_settings/<id>` in `settings.cfg`.
    - Only the declared keys are merged over the action's fixed `params`, clamped to their range again before each
      run.
    - `out_scale`, `model` and `prompt` can never be bound to a widget.
  - **A colour row**, showing the colours an action returned.
- **No plugin code runs in the UI.** Plugins stay data only.
- **A new engine, `palette`, returns a list of colours**, so a palette plugin can fill a colour row. Only a plugin
  that uses it gets one. Without it, the palette randomizer from the user's example can't be built.
- **Each panel registers as `plugin_panel:<id>/<panel>`**, apart from actions (`plugin:<id>/<action>`, 583 and
  10836), and floats by default. If its plugin is removed, the panel goes from the screen and stays in the workspace
  data, as 1.1 says.
- **`docs/plugin-system.md` and `plugins.gd` `valid` (35)** gain the `panels` schema and the `palette` engine.

## Part 2. Hold a key and drag to size the brush

- **A new modifier action, `resize_brush`.**
  - It is added to `keys_page.gd` `MODIFIER_ACTIONS` as "Size the brush (drag sideways)".
  - `_modifier_action` gains the `ctrl_alt` and `alt_shift` chords. The fullest chord wins, as now.
  - Default: `ctrl_alt` → `resize_brush`, as CSP has it. Ctrl+Alt was read as ctrl (Select) until now, so nothing
    else used it with the pen.
- **Modifiers by key set** live apart from the keys, in a new `Settings.PRESET_MODIFIERS` (set name → modifiers
  dict). `choose_key_preset` applies it after the keys.
  - The keys dict itself isn't changed, because `use_key_preset` and `current_key_preset` (`settings.gd:470-510`) read
    it as chord → action.
  - **A set touches only the chords it names**, and only those the user hasn't changed from the default. Picking
    Default puts back only what a set had changed.
  - **The user's own modifiers go into the "My keys" backup** that `choose_key_preset` already makes for custom keys
    (`settings.gd:483-494`), so picking a set never loses them.
  - The Krita set gets `shift` → `resize_brush`. The others keep the default.
- **What Shift does under Krita's set.**
  - Only brush-like tools take the size drag: the pen and brushes, the eraser, blur, smudge, the colour mixer and copy
    stamp, the tools 4131 treats as brushes.
  - Shift keeps its own job everywhere else: shapes, gradients, transform, smart shape, liquify's straight line and the
    rest.
  - **One place learns to step aside.** The straight-line preview while hovering (5466) is skipped only when the tool
    is brush-like and Shift means `resize_brush`. Liquify keeps its preview.
  - **The straight line from the last end (4509) needs no change.** It already requires `held_does == "none"`.
- **One size drag for every input.**
  - The side-button code (11150-11195) moves into `_size_drag_begin(at, eraser)`, `_size_drag_move(at)` and
    `_size_drag_end()`.
  - The side button, the modifier press (pen and mouse) and its motion and release all call these.
  - **Where the press is caught** in `_on_pen_down`: after the checks for the UI, a modal and the compact drawer
    (4414-4442), and before `hand_mode` and the eyedropper (4447, 4460). The cursor, hidden at 4405, is shown again
    for the outline.
  - **With the modifier**, the press draws nothing, and the size changes with the sideways drag as the side button
    does now: `exp(dx / 160dp)`, anchored at the press, with the outline from `cursor.show_at` and the number on the
    size slider.
  - **The cap** goes from 300 to `MAX_BRUSH_SIZE`. In compact mode it stays at `COMPACT_MAX_SIZE`, so it matches its
    slider.
  - **Letting go** of the key or of the pen ends it. A press with no movement leaves the size as it was.
- **For pads and compact mode**, a held action, `size_hold` ("Size the brush while held"), works as
  `transparent_hold` does: the next pen drag while it is held sizes the brush. It can be bound to any key or pad
  button. Touch gets nothing new.

## Phases

Each phase ends with the app as usable as before it. All phases parse-check and build. After a phase, the user decides
whether to try it on the tablet.

1. **Part 2, the size drag.** Small and on its own.
2. **Core pieces:**
   - `PanelModule`, `PanelRegistry`, `DockColumn` (from `DockSections`), `Workspace` with migration, and
     `_layout_docked` reading it.
   - `_over_ui` reads the registry plus its fixed list, with the left side still on that list.
   - The other side's six sections plus `layers` move first, with no change on screen.
3. **The strip side:**
   - `tools`, `tool_settings`, `brushes` and `color` become modules, and leave `_over_ui`'s fixed list.
   - `pose_scene` becomes a module.
   - Panels can now move between columns, with the header menu and the Window menu.
4. **Floating:**
   - `FloatPanel` and `FloatLayer`; any module can float.
   - The fast palette and reference windows move onto it.
   - Tablet compact mode allows floating.
5. **Workspace files:**
   - Export and import; the built-ins rewritten.
   - `timeline`, `history` and `layer_comps` become modules.
6. **Plugin panels** and the `palette` engine.

## Risks

- **Moving content between hosts must not rebuild it.** The brush list and the layer list are slow to build (the
  rail takes 1.3 s at start). Content is built once and moved with `reparent()`.
- **`_over_ui` mistakes cost strokes.** A panel the hit test doesn't know about lets the pen draw under it. Every host
  reports to the registry, and the fixed list only shrinks phase by phase.
- **Start-up time.** Building every module stays as fast as building it today. A hidden module is built lazily the
  first time it is shown.
- **QA hook and e2e** find buttons by `ui_name`. Those names stay the same.
