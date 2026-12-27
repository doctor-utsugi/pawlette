# Plan: nightly builds and an update channel

Status: done, from Pawlette 0.4.15 on. Line numbers as of `5b516b4`.

## What it does

1. CI builds the desktop app from `main` once a day and publishes it as a GitHub prerelease, but only
   when `main` holds something no stable or nightly version has.
2. Settings > Files > Updates lets the user pick **Stable versions** or **Nightlies too**. On Nightly the app offers
   the newest of both kinds; on Stable it works as today.

Desktop only: CI builds no Android package, so the setting is hidden on mobile.

## What is there today

- `.github/workflows/desktop.yml` builds Windows, macOS and Linux. It runs by hand or on a `v*` tag; on a
  tag its `release` job leaves a draft release with the files and `SHA256SUMS`.
- `update_check.gd` runs at launch (`boot.gd:56`). It reads GitHub's `releases/latest`, which never
  returns a prerelease, so installed versions will not see nightlies. It offers the release page: the
  app does not install anything itself, and that stays.
- `is_newer` compares dotted whole numbers. It cannot read a suffix.
- The version is `config/version` in `project.godot`. The desktop packaging steps read it from there.
- `itch.yml` runs on `release: published`, which includes prereleases.
- The feedback server cuts the version to 20 characters.

## Version numbers

`<config/version>-nightly.<run number>`, as in `0.4.15-nightly.12`: the nightly workflow's own run
number, which only goes up. Runs that build nothing use a number too, so there can be gaps. It fits the
feedback server's 20 characters, and the date goes in the release title.

Order: `0.4.15` < `0.4.15-nightly.12` < `0.4.15-nightly.13` < `0.4.16`. A nightly is what came after the
stable version it is named for: CI builds one only once that version is published and in its history. Debian's ordering agrees (the suffix reads as a package revision).

The git tag is the version with no `v`, so it never matches `desktop.yml`'s `v*`.

## CI

1. **`build.yml`** (new, `workflow_call`): the `windows`, `macos` and `linux` jobs moved out of
   `desktop.yml` unchanged, with two optional string inputs, `ref` and `version`. Each checkout takes
   `ref: ${{ inputs.ref }}` (empty: the default). When `version` is given, a step after the checkout runs
   `tools/package/set_version.py`.
2. **`tools/package/set_version.py`** (new): writes `config/version` in `project.godot`, and fails if
   that line is not there exactly once. For the macOS preset, whose bundle versions must be numbers,
   it writes `application/short_version` (the base) and `application/version` (base plus run number).
3. **`desktop.yml`**: a `build` job that calls `build.yml`, and the `release` job as it is, needing
   `build`. Its generated notes start from the previous `v*` tag, not from a nightly's.
4. **`nightly.yml`** (new): daily at 03:23 UTC and by hand, on `main` only, one run at a time.
   - `plan`: full checkout. The run ends there, successful, in two cases. HEAD has a `v*` or
     `*-nightly.*` tag: nothing new. Or the release `v<config/version>` is not published, or its tag is
     not in HEAD's history: the version was bumped and its release is still under way. Otherwise it outputs
     the version.
   - `build`: calls `build.yml` with the run's commit and that version.
   - `publish`: the files and `SHA256SUMS` as a prerelease, never "latest", titled
     `Pawlette nightly <date>`, its tag on the commit built, its notes
     the commit subjects since the nearest `v*` or `*-nightly.*` tag. Then all but the 7 newest nightlies are
     deleted with their tags.
   - The tag appears only when the release is published, so a night that fails is tried again the next.
5. **`itch.yml`**: skips prereleases. A release made with the workflow's own token starts no other
   workflow, so this only matters for one published by hand.

## The app

1. `settings.gd`: `"updates"` gains `"channel": "stable"`.
2. `update_check.gd`:
   - A nightly build that finds no channel stored stores `nightly` before its first check, so someone who
     downloads one by hand stays on Nightly, also after installing a stable version. Storing it is a
     change of channel, which starts the check (point 4), so `run` returns there.
   - Stable reads `releases/latest` as now. Nightly reads the release list (`releases?per_page=30`, up to
     4 MB), ignores drafts and tags that are neither `v1.2.3` nor `1.2.3-nightly.4`, and takes the newest.
   - `is_newer` understands the suffix, with the order above.
   - A nightly's dialog says it is one, and gives its date.
   - A newer check replaces one still waiting, so changing the setting twice asks once.
3. `settings_panel.gd`: an "Updates" card on the Files page with the Stable / Nightly choice, not on
   mobile and not in the Google Play build.
4. `main.gd` `_on_setting_changed`: a change of channel checks at once. The offer waits for the settings
   to close, as the check already waits for any modal.

Going back to Stable from a nightly offers nothing until the next stable version: an older app may not
read what a newer one saved. The manual says how to go back sooner (install the stable version by hand).

## Docs

`manual/13-interface.md` (File and key settings), `README.md` (nightlies, and `build.yml` instead of
`desktop.yml` for the build steps). The `publish-pawlette` skill finds its run with
`gh run list --limit 1`: it gets `--workflow desktop.yml`, since the newest run may be a nightly.

## Order

Parse check, commit, push, then run `nightly.yml` by hand for the first nightly. Check its files, that
`releases/latest` is still the stable version, and that a second run builds nothing. The setting reaches
stable users with the next stable version.
