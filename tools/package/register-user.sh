#!/bin/sh
# Makes this user's desktop know Pawlette's drawings: .paw files open in Pawlette and file
# managers show their picture. For a build unpacked by hand (the .deb does it system-wide).
# Usage: tools/package/register-user.sh <path to pawlette.x86_64>
set -eu
here="$(cd "$(dirname "$0")" && pwd)"
app="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
mkdir -p "$data/mime/packages" "$data/thumbnailers" "$data/applications" "$data/icons/hicolor/scalable/apps" "$data/icons/hicolor/scalable/mimetypes" "$HOME/.local/bin"

cp "$here/pawlette-mime.xml" "$data/mime/packages/pawlette.xml"
cp "$here/pawlette-thumbnailer" "$HOME/.local/bin/"
mkdir -p "$data/pawlette"
cp "$here/pawlette-badge.png" "$data/pawlette/"
sed "s|^TryExec=.*|TryExec=$HOME/.local/bin/pawlette-thumbnailer|; s|^Exec=pawlette-thumbnailer|Exec=$HOME/.local/bin/pawlette-thumbnailer|" \
	"$here/pawlette.thumbnailer" > "$data/thumbnailers/pawlette.thumbnailer"
cp "$here/../../icons/pawlette.svg" "$data/icons/hicolor/scalable/apps/" 2>/dev/null || true
cp "$here/pawlette-file.svg" "$data/icons/hicolor/scalable/mimetypes/pawlette-drawing.svg"
cp "$here/pawlette-moodboard-file.svg" "$data/icons/hicolor/scalable/mimetypes/pawlette-moodboard.svg"
sed "s|^Exec=pawlette|Exec=\"$app\"|" "$here/pawlette.desktop" > "$data/applications/pawlette.desktop"

update-mime-database "$data/mime" >/dev/null 2>&1 || true
update-desktop-database "$data/applications" >/dev/null 2>&1 || true
xdg-mime default pawlette.desktop application/x-pawlette 2>/dev/null || true
xdg-mime default pawlette.desktop application/x-pawlette-moodboard 2>/dev/null || true
# Dolphin shows only the thumbnailers on its own list, once that list has been saved.
if command -v kreadconfig6 >/dev/null; then
	on=$(kreadconfig6 --file dolphinrc --group PreviewSettings --key Plugins)
	case ",$on," in
	,,|*,pawlette,*) ;;
	*) kwriteconfig6 --file dolphinrc --group PreviewSettings --key Plugins "$on,pawlette" ;;
	esac
fi
# File managers remember a file they could not make a picture of: forget those for drawings.
rm -rf "${XDG_CACHE_HOME:-$HOME/.cache}/thumbnails/fail"
