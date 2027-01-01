<!-- icon: save -->
# Files, export and sync

## Saving {#saving}

Press **Save** (Ctrl+S) to write the drawing to its file. Changes you have not saved are kept aside, so closing the app does not lose them. Closing a drawing's tab asks whether to save.

Drawings use Pawlette's own .can format. **Revert** goes back to the drawing as it was when you opened it, and **Save duplicate** keeps a copy in the gallery.

## Recovery {#recovery}

While you draw, Pawlette keeps recovery copies. If it did not close properly, it offers to recover the copy the next time it starts.

## Importing {#importing}

Import pictures, Photoshop files (.psd), Clip Studio drawings (.clip), SVG files, image sequences and movies. A **Reference image** window shows pictures to look at while you draw. They are not part of the drawing.

**OpenRaster (.ora)** is the layered format shared by Krita, GIMP, and MyPaint. **Open file** reads .ora files, and Export saves them, preserving layers, folders, opacity, and most blend modes.

## Save a copy {#save-copy}

To keep drawings somewhere safe or move them to another device, open the gallery, press the three dots of a drawing and choose **Save a copy...**. For several, choose **Select**, mark them and press **Save a copy...**: they go together in one zip file.

To bring them back, use **Open file...** in the gallery. A zip puts all its drawings in the gallery. Drawings with a name already taken get a number after it, so nothing is written over.

## Export {#export}

Choose **Export...** and then a format.

- **PNG**: sharp, keeps transparency; the usual choice for online art.
- **PNG black and white**: pure black and white by threshold, for line art for print.
- **JPG** and **WebP**: small files for sharing.
- **BMP** and **TGA**: for programs and games that ask for them.
- **PSD with layers**: to continue in another program. Masks, clipping and adjustment layers do not carry over.
- **OpenRaster** and **Clip Studio**: layered files for other drawing programs.
- **Print TIFF CMYK**, **Print PSD CMYK** (one flat layer) and **Print JPG CMYK**: for a print shop that wants CMYK.
- **PDF pages** (title, author, page range) and **Booklet PDF**: to read, send or fold and staple.
- **SVG vector layers**: lines that scale to any size, for logos and cutting.
- **Each page as PNG or JPG** in a zip, **Webtoon slices** (800 by 1280 to start) and **EPUB**: to publish comics.
- **Timelapse AVI or MP4**: replay of your drawing. Blend modes, masks and adjustments are not shown in it.
- **Animation GIF** (also transparent), **Animated PNG**, **Animated WebP** and **Animation video AVI or MP4**: to post a loop.
- **Frames** as PNG, JPEG or WebP in a zip, **sound WAV**, **Exposure sheet CSV** and **Timesheet XDTS**: to hand animation to editing software or a team.
- **Every page's text TXT**: to proofread or translate the dialogue.
- **Each layer comp PNG**, **Sprite sheet** (PNG and JSON) and **Each layer PNG**: variants and game assets.

The window also offers 25, 50, 75 or 100 percent, **Watermark**, **Embed sRGB profile** (keeps colours the same on other screens), **Keep preset** and, for comics, the finished size, with bleed or with crop marks. MP4 needs ffmpeg on a computer; on Android it is built in for timelapses.

## Printing {#printing}

**Print...** sends the page to a printer where the system allows it.

## Sync {#sync}

Pawlette can keep your drawings in step with a folder that another app carries between devices, such as Syncthing, Nextcloud or Dropbox. Turn it on in Settings > Files > Sync and choose the folder. If a drawing changed on both sides, both copies are kept. Pawlette itself uploads nothing. The Google Play version does not include sync.
