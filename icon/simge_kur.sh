#!/bin/sh
# Programı uygulama menüsüne simgesiyle ekler: ~/.local/share altına bir .desktop dosyası ve simge yazar, başka bir şeye
# dokunmaz. Program durduğu yerde kalır; klasör taşınırsa yeniden çalıştırılır. `simge_kur.sh kaldir` ikisini siler.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
share=${XDG_DATA_HOME:-$HOME/.local/share}
# Pencere kendini "Anthracite" diye tanıtır (X11 WM_CLASS, Wayland app_id); masaüstü dosyayı bu adla bulur.
entry=$share/applications/Anthracite.desktop
picture=$share/icons/hicolor/scalable/apps/anthracite.svg
if [ "${1:-}" = kaldir ]; then
  rm -f "$entry" "$picture"
  exit
fi
[ -x "$here/anthracite" ] || { echo "simge_kur.sh: program yanımda değil: $here/anthracite" >&2; exit 1; }
# In the quotes of Exec these four are escaped, and the backslash once more as in every value of the file.
program=$(printf '%s' "$here/anthracite" | sed -e 's/[\\"`$]/\\&/g' -e 's/\\/\\\\/g' -e 's/%/%%/g')
mkdir -p "$(dirname "$entry")" "$(dirname "$picture")"
cp "$here/anthracite.svg" "$picture"
cat > "$entry" <<X
[Desktop Entry]
Type=Application
Name=Anthracite
Comment=Markdown notları
Exec="$program"
Icon=anthracite
StartupWMClass=Anthracite
Categories=Office;TextEditor;
X
echo "Eklendi: $entry"
