# Send feedback and Rate on Google Play (proposal)

Neither is built yet.

## Send feedback (Help menu, every platform)

Fields:

- **What is failing?** A line edit with typeahead over the tool names and the `ACTIONS` names
  of `main.gd`. Free text is accepted too.
- **What happened?** Required.
- **Attach a screenshot** and **Attach this drawing**: both off by default. The screenshot is
  taken before the panel opens, so the panel is not in it, and is previewed.
- Version, system and device model, shown in the panel before sending.

The repository and builds are public, so the app cannot hold a GitHub token. A small endpoint on
pawlette.art receives the form and holds it:

- It opens the issue in a **private** inbox repository. Reviewed reports are copied to the
  public repository by hand.
- GitHub's API cannot attach files to an issue. Attachments stay private, on the server or
  committed to the inbox repository, and the issue links to them.
- Limits: size per file (10 MB), requests per address per hour, plain-text fields only.
- Optional contact e-mail, only to answer.

Without a server, the fallback is opening `issues/new?title=&body=` in the browser: it needs a
GitHub account, makes the report public and cannot carry attachments.

Before shipping: the privacy page and Play's Data safety form must say what is sent. The
privacy page already needs this for Improve with AI and Local AI tools.

## Rate on Google Play (Google Play build only, `OS.has_feature("play")`)

- When: at least 5 sessions on different days and 3 saved drawings or exports; at start or
  after an export, never with a drawing in progress and never after a crash.
- Buttons: **Rate on Google Play**, **Not now** (ask again after 30 days, twice at most),
  **Don't ask again**.
- Opens `market://details?id=com.doctorutsugi.pawlette`, falling back to the https address.
- The stars are decoration. Asking for a score first and sending only happy users to the store
  is against Play policy.
- Alternative: Google's In-App Review sheet (rating without leaving the app). It needs a small
  Android plugin, shows under Google's own quota and must have no question of ours before it.

## Google Play: where it stands

Done: the "Google Play" export preset (`play` feature, AAB), `tools/release-play.sh`, and the
listing text, graphics and screenshots kept outside this repository.

Pending:

- The app is not published (the listing address answers 404).
- The AAB and screenshots are from October and out of date.
- One price in the listing notes still says the old figure.
- The closed test with 12 testers for 14 days.
- The privacy page update.
