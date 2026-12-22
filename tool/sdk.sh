# Do wczytania (source): ustawia FLUTTER i DART na wersję z .fvmrc, jeśli jest zainstalowana przez fvm.
# Ustawione wcześniej zmienne mają pierwszeństwo; bez fvm zostaje flutter z PATH.
_sdk_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
_sdk_ver=$(sed -n 's/.*"flutter"[^"]*"\([^"]*\)".*/\1/p' "$_sdk_root/.fvmrc")
_sdk_bin=${FVM_CACHE_PATH:-$HOME/fvm}/versions/$_sdk_ver/bin
if [[ -x $_sdk_bin/flutter ]]; then
  : "${FLUTTER:=$_sdk_bin/flutter}" "${DART:=$_sdk_bin/dart}"
else
  : "${FLUTTER:=flutter}" "${DART:=dart}"
fi
