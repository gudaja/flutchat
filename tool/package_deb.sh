#!/usr/bin/env bash
# Pakiet .deb (amd64) z gotowego wydania Linuksa.
#
#   tool/package_deb.sh KATALOG_WYJŚCIOWY [BUNDLE]
#
# Najpierw `flutter build linux --release`. Domyślny BUNDLE to
# build/linux/x64/release/bundle. Wersję bierze z pubspec.yaml (bez numeru po „+”);
# „-beta.2” zmienia na „~beta.2”, żeby 0.1.0 było dla apt nowsze niż 0.1.0-beta.2.
#
# Aplikacja trafia do /opt/flutchat, a do systemu: polecenie `flutchat`, wpis menu
# (także dla linków rocketchat://) i ikony. Zależności od bibliotek wylicza
# dpkg-shlibdeps z systemu, na którym idzie budowanie, więc pakiet działa na tej
# wersji dystrybucji i nowszych.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
[[ $# -ge 1 ]] || { sed -n '2,6p' "$0" >&2; exit 2; }
mkdir -p "$1"
out=$(cd "$1" && pwd)
bundle=${2:-build/linux/x64/release/bundle}
[[ -x $bundle/flutchat ]] || { echo "Brak $bundle/flutchat: najpierw flutter build linux --release" >&2; exit 1; }
[[ ! -e $bundle/data/flutter_assets/kernel_blob.bin ]] || { echo "$bundle to wersja debug" >&2; exit 1; }

version=$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' pubspec.yaml)
deb_version=${version/-/\~}
id=io.github.gudaja.flutchat
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
pkg=$work/debian/flutchat

install -d "$pkg/opt/flutchat" "$pkg/usr/bin" "$pkg/usr/share/applications" \
  "$pkg/usr/share/icons/hicolor/scalable/apps" "$pkg/usr/share/icons/hicolor/512x512/apps" \
  "$pkg/usr/share/doc/flutchat" "$pkg/DEBIAN"
cp -r "$bundle/." "$pkg/opt/flutchat/"
ln -s /opt/flutchat/flutchat "$pkg/usr/bin/flutchat"
install -m 644 "linux/packaging/$id.desktop" "$pkg/usr/share/applications/"
install -m 644 "linux/packaging/icons/$id.svg" "$pkg/usr/share/icons/hicolor/scalable/apps/"
install -m 644 "linux/packaging/icons/$id.png" "$pkg/usr/share/icons/hicolor/512x512/apps/"
install -m 644 LICENSE "$pkg/usr/share/doc/flutchat/copyright"
# Jednakowe prawa bez względu na umask budującego.
find "$pkg" -type d -exec chmod 755 {} +
find "$pkg/opt" -type f -exec chmod 644 {} +
chmod 755 "$pkg/opt/flutchat/flutchat"

# Biblioteki z paczki (`-l`) nie są zależnościami. libdartjni to część wtyczek dla
# Androida (wymaga Javy); na Linuksie aplikacja jej nie ładuje.
printf 'Source: flutchat\n\nPackage: flutchat\nArchitecture: amd64\n' >"$work/debian/control"
mapfile -t binaries < <(find "$pkg/opt/flutchat/flutchat" "$pkg/opt/flutchat/lib" \
  -type f ! -name 'libdartjni.so' ! -name 'libapp.so')
depends=$(cd "$work" && dpkg-shlibdeps -O --ignore-missing-info \
  -l"$pkg/opt/flutchat/lib" "${binaries[@]}" 2>"$work/shlibdeps.log" |
  sed -n 's/^shlibs:Depends=//p') || { cat "$work/shlibdeps.log" >&2; exit 1; }
[[ -n $depends ]] || { cat "$work/shlibdeps.log" >&2; exit 1; }

cat >"$pkg/DEBIAN/control" <<CONTROL
Package: flutchat
Version: $deb_version
Architecture: amd64
Maintainer: gudaja <509117+gudaja@users.noreply.github.com>
Installed-Size: $(du -sk "$pkg" | cut -f1)
Depends: $depends
Recommends: gnome-keyring | org.freedesktop.secrets, xdg-desktop-portal-gtk | xdg-desktop-portal-backend, pulseaudio-utils, ffmpeg
Section: net
Priority: optional
Homepage: https://github.com/gudaja/flutchat
Description: Rocket.Chat client
 Open-source desktop client for Rocket.Chat servers: rooms, threads, files,
 end-to-end encryption, several accounts and message history kept on the
 device. Not affiliated with Rocket.Chat Technologies Corp.
CONTROL
(cd "$pkg" && find . -type f ! -path './DEBIAN/*' -printf '%P\0' | sort -z | xargs -0 md5sum) >"$pkg/DEBIAN/md5sums"
chmod 644 "$pkg/DEBIAN/control" "$pkg/DEBIAN/md5sums"

deb=$out/flutchat-$version-linux-amd64.deb
dpkg-deb --root-owner-group -Zxz --build "$pkg" "$deb" >/dev/null
echo "$deb"
cd "$root"
