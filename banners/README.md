# Launch window artwork

`banners.json` is a list; the app shows one entry per week, in order, and `default.svg` while the
list is empty. Put each picture in this folder, square, 920 x 920 px or larger, and add:

```json
{"file": "my-art.png", "title": "Title", "artist": "Name", "url": "https://...", "license": "CC BY-SA 4.0"}
```

Only add artwork whose licence or written permission allows showing it in a paid app. It must be
suitable for all ages. `default.svg` is part of Pawlette.
