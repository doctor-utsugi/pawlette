# Send feedback and Rate on Google Play

Both are built into the app.

## Send feedback (Help menu, every platform)

`feedback_panel.gd`. Three kinds (something is broken, an idea, a question) and:

- **What is it about?** Optional free text, with suggestions from the tool and `ACTIONS` names.
- **What happened?** The only required field.
- **Screenshot** and **This drawing**: both off by default. The screenshot is taken before the
  panel opens. Drawings over 10 MB cannot be attached.
- Version, system and device model are listed in the panel. No name or e-mail is asked for.

It posts `multipart/form-data` to `https://pawlette.art/feedback/` (fields `kind`, `where`,
`known`, `what`, `platform`, `version`, `system`; files `screenshot`, `drawing`) and expects
`{"ok": true}` or `{"ok": false, "error": "..."}`.

## Feedback server

`feedback/index.php` on pawlette.art (kept with the website's sources, not here). It opens an
issue in the **private** repository `doctor-utsugi/pawlette-feedback`.

- Mail: a workflow in that repository has the Actions bot mention the owner on each new issue;
  GitHub does not mail anyone about what was opened with their own token.
- Labels: kind, platform, version and, when the topic is a known tool, the tool.
- Attachments stay out of git, which keeps everything forever: they live on the server outside
  the web root, behind an unguessable link in the issue, and are deleted after 90 days.
- Limits: 10 MB per file, 5 reports an hour per address, 100 a day in all, 2 GB of attachments.
- The token is fine-grained, with issues on that repository only, and lives on the server.
  Until it is there the endpoint answers that feedback is not open yet.

## Rate on Google Play (Google Play build only, `OS.has_feature("play")`)

`rate_prompt.gd`.

- When: at start, after 5 different days of use and 3 saves or exports; never after a crash.
- Buttons: **Rate on Google Play**, **Not now** (asked once more, 30 days later), **Don't ask
  again**.
- Opens `market://details?id=com.doctorutsugi.pawlette`, falling back to the https address.
- The stars are decoration. Asking for a score first and sending only happy users to the store
  is against Play policy.
- Not used: Google's In-App Review sheet, which needs an Android plugin and its own quota.

## Google Play: where it stands

Done: the "Google Play" export preset (`play` feature, AAB), `tools/release-play.sh`, and the
listing text, graphics and screenshots kept outside this repository.

Pending:

- The app is not published (the listing address answers 404).
- The AAB and screenshots are from October and out of date.
- One price in the listing notes still says the old figure.
- The closed test with 12 testers for 14 days.
- The Data safety form, which must declare what Send feedback sends.
