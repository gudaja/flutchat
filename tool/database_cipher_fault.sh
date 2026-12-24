#!/usr/bin/env bash
# Prawdziwe błędy zapisu i kolejność zapisu na dysk przy przełączaniu szyfrowania bazy (F-09).
#
#   tool/database_cipher_fault.sh
#
# Kompiluje tool/database_cipher_fault.c (cc) do katalogu tymczasowego i uruchamia
# test/storage/database_cipher_fault_child.dart z tą biblioteką w LD_PRELOAD: brak miejsca
# (ENOSPC), błąd we/wy (EIO), nieudane fsync i zmiana nazwy w każdym kroku w obie strony oraz
# utrwalenie podmiany przed usunięciem klucza. Tylko Linux.
set -euo pipefail

# shellcheck source=tool/sdk.sh
source "$(dirname "${BASH_SOURCE[0]}")/sdk.sh"
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf --one-file-system "$work"' EXIT
cc -shared -fPIC -O2 -Wall -o "$work/fault.so" "$root/tool/database_cipher_fault.c" -ldl
cd "$root"
status=0
F42_FAULT_CTL="$work/ctl" F42_TRACE="$work/trace" LD_PRELOAD="$work/fault.so" \
  "$FLUTTER" test --no-pub test/storage/database_cipher_fault_child.dart || status=$?
[[ -f "$work/ctl.wynik" ]] && cat "$work/ctl.wynik"
exit "$status"
