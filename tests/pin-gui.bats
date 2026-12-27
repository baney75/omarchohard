#!/usr/bin/env bats
load test_helper

setup() {
  oh_sandbox
  exe="$HOME/Notes.exe"
  file="$HOME/Fall term & 45% résumé.txt"
  second="$HOME/研究.txt"
  touch "$exe" "$file" "$second"
  stub wineserver 'exit 0'
  cat >"$STUBS/wine" <<'RUNNER'
#!/bin/bash
set -eu
if [[ $1 == wineboot.exe ]]; then
  mkdir -p "$WINEPREFIX/drive_c" "$WINEPREFIX/dosdevices"
  ln -s / "$WINEPREFIX/dosdevices/z:"
else
  printf '%s\0' "$@" >"$HOME/args"
fi
RUNNER
  chmod +x "$STUBS/wine"
  "$OH" win pin Notes "$exe"
  state=$XDG_DATA_HOME/omarchohard-windows/Notes
}

@test "desktop launch works with zero or multiple local files and leaves associations alone" {
  entry=$APPS/omarchohard-win-Notes.desktop
  desktop-file-validate "$entry"
  grep -F ' win run Notes -- %F' "$entry"
  grep -F ' win choose Notes' "$entry"
  "$OH" win run Notes --
  printf '%s\0' "$exe" | cmp - "$HOME/args"
  "$OH" win run Notes -- "$file" "$second"
  printf '%s\0' "$exe" "Z:${file//\//\\}" "Z:${second//\//\\}" | cmp - "$HOME/args"
  [ ! -e "$MIMEAPPS" ]
}

@test "a missing or ambiguous document aborts the entire batch before Wine starts" {
  mkdir "$HOME/folder"
  touch "$HOME/folder/twin"
  for path in 'folder\twin' 'a:b' 'NUL.txt' 'com1' 'bad.' 'trail ' $'newline\n'; do
    touch "$HOME/$path"
    run "$OH" win open Notes "$file" "$HOME/$path"
    [ "$status" -ne 0 ]
  done
  ln -s "$HOME/"$'newline\n' "$HOME/link"
  for path in "$HOME/link" "$HOME/missing" "$HOME/folder" relative; do
    run "$OH" win open Notes "$file" "$path"
    [ "$status" -ne 0 ]
  done
  [ ! -e "$state/initialized" ]
  [ ! -e "$HOME/args" ]
}

@test "redirecting Z cannot open a different file and restoring it recovers" {
  "$OH" win prepare Notes
  [ ! -e "$HOME/args" ]
  ln -sfn "$HOME" "$state/prefix/dosdevices/z:"
  run "$OH" win open Notes "$file"
  [ "$status" -ne 0 ]
  [ ! -e "$HOME/args" ]
  ln -sfn / "$state/prefix/dosdevices/z:"
  "$OH" win open Notes "$file"
  printf '%s\0' "$exe" "Z:${file//\//\\}" | cmp - "$HOME/args"
}

@test "dry runs never open GTK or start Wine" {
  export OMARCHOHARD_DRY_RUN=1
  "$OH" win add
  "$OH" win choose Notes
  "$OH" win open Notes "$file"
  [ ! -e "$state/initialized" ]
  [ ! -e "$HOME/args" ]
}
