#!/usr/bin/env bats
load test_helper

setup() {
  oh_sandbox
  base=$XDG_DATA_HOME/omarchohard-windows
  app=$base/lab
  exe="$HOME/Office Hours & 10% \$42.exe"
  entry=$APPS/omarchohard-win-lab.desktop
  touch "$exe"
  export WINESERVER=/wrong/server WINELOADER=/wrong/wine WINEPREFIX="$HOME/.wine"
  export WINEDLLPATH=bad WINEARCH=bad WAYLAND_DISPLAY=fixture DISPLAY=:99
  # shellcheck disable=SC2016 # The stub expands these at runtime.
  stub notify-send 'echo "$*" >>"$HOME/notices"'
  # shellcheck disable=SC2016 # The stub expands these at runtime.
  stub wineserver 'echo "$WINEPREFIX $*" >>"$HOME/server"'
  cat >"$STUBS/wine" <<'FIXTURE'
#!/bin/bash
set -eu
[[ $WINESERVER == "${0%/*}/wineserver" && $WINELOADER == "$0" && ! -v WINEARCH && ! -v WINEDLLPATH ]]
[[ $WINEDLLOVERRIDES == winemenubuilder.exe=d* ]]
printf '%s|%s|%s|%s|%s|%s\n' "$WINEPREFIX" "$#" "$*" "${LIBGL_ALWAYS_SOFTWARE:-}" "${DRI_PRIME:-}" "${__NV_PRIME_RENDER_OFFLOAD:-}" >>"$HOME/log"
[[ ! -e /proc/$$/fd/9 ]]
case $1 in
wineboot.exe)
  [[ ! -v DISPLAY && ! -v WAYLAND_DISPLAY && $WINEDLLOVERRIDES == *'mscoree,mshtml=d' ]]
  [[ ! -e $HOME/fail ]] || exit 4
  mkdir -p "$WINEPREFIX/drive_c/Program Files/App" "$WINEPREFIX/drive_c/windows" "$WINEPREFIX/dosdevices"
  ln -s / "$WINEPREFIX/dosdevices/z:"
  ln -s "$HOME" "$WINEPREFIX/drive_c/outside"
  touch "$WINEPREFIX/drive_c/Program Files/App/Launch.EXE" "$WINEPREFIX/drive_c/windows/system.exe"
  ;;
*)
  [[ $WINEDLLOVERRIDES == winemenubuilder.exe=d && $DISPLAY == :99 && $WAYLAND_DISPLAY == fixture && ! -e $HOME/broken ]]
  touch "$WINEPREFIX/drive_c/Program Files/App/Launch.lnk"
  ;;
esac
FIXTURE
  chmod +x "$STUBS/wine"
}

@test "one-time setup, discovery and pin keep app paths literal and other prefixes untouched" {
  "$OH" win setup lab "$exe"
  run "$OH" win list lab
  [ "$output" = "$app/prefix/drive_c/Program Files/App/Launch.EXE" ]
  "$OH" win pin lab "$exe"
  desktop-file-validate "$entry"
  grep -Fx Name=lab "$entry"
  grep -Fq " win run lab" "$entry"
  run grep -Fq "$exe" "$entry"
  [ "$status" -eq 1 ]
  "$OH" win run lab
  "$OH" win run other "$exe"
  grep -Fq "$app/prefix|1|$exe|" "$HOME/log"
  grep -Fq "$base/other/prefix|1|$exe|" "$HOME/log"
  [ "$(grep -c 'wineboot.exe' "$HOME/log")" = 2 ]
  [ ! -e "$HOME/.wine" ] && [ ! -e "$XDG_DATA_HOME/omarchohard/native" ]
  [ ! -e "$MIMEAPPS" ]
  [ "$(find "$APPS" -name '*.desktop' | wc -l)" = 1 ]
}

@test "a spaced MSI uses msiexec and a literal Windows path" {
  msi="$HOME/My setup.msi"
  touch "$msi"
  "$OH" win setup lab "$msi"
  grep -Fq "|3|msiexec.exe /i Z:${msi//\//\\}|" "$HOME/log"
  run "$OH" win pin lab "$msi"
  [ "$status" -ne 0 ]
}

@test "invalid input, unowned entries and symlinked state never invoke Wine" {
  for bad in . '..' '//etc' '../bad' '-a' 'a b' 'a;id'; do
    run "$OH" win run "$bad" "$exe"
    [ "$status" -ne 0 ]
  done
  run "$OH" win run lab https://example.org/app.exe
  [ "$status" -ne 0 ]
  mkdir -p "$APPS" "$app"
  echo unrelated >"$entry"
  run "$OH" win pin lab "$exe"
  [ "$status" -ne 0 ]
  run "$OH" win unpin lab
  [ "$status" -ne 0 ] && [ "$(cat "$entry")" = unrelated ]
  ln -s "$HOME" "$app/prefix"
  run "$OH" win run lab "$exe"
  [ "$status" -ne 0 ] && [ ! -e "$HOME/log" ]
}

@test "dry-run, missing targets, failed initialization and failed app can recover without erasing data" {
  OMARCHOHARD_DRY_RUN=1 "$OH" win pin lab "$exe"
  OMARCHOHARD_DRY_RUN=1 "$OH" win run lab "$exe"
  [ ! -e "$base" ] && [ ! -e "$HOME/log" ]
  "$OH" win pin lab "$exe"
  touch "$HOME/fail"
  run "$OH" win run lab
  [ "$status" -ne 0 ] && [ ! -e "$app/initialized" ]
  rm "$HOME/fail"
  touch "$HOME/broken"
  run "$OH" win run lab
  [ "$status" -ne 0 ] && [ -s "$HOME/notices" ]
  rm "$HOME/broken"
  "$OH" win run lab
  mv "$exe" "$HOME/new.exe"
  run "$OH" win run lab
  [ "$status" -ne 0 ]
  "$OH" win pin lab "$HOME/new.exe"
  "$OH" win run lab
  "$OH" win unpin lab
  [ ! -e "$entry" ] && [ ! -e "$app/target" ] && [ -e "$app/initialized" ]
  mv "$STUBS/wine" "$STUBS/old"
  run "$OH" win pin lab "$HOME/new.exe"
  [ "$status" -ne 0 ] && [[ $output == *"Restore wine"* ]]
  mv "$STUBS/old" "$STUBS/wine"
  rm "$app/runtime"
  run "$OH" win pin lab "$HOME/new.exe"
  [ "$status" -ne 0 ] && [[ $output == *"Missing runtime"* ]]
}

@test "warm starts the selected client with bounded persistence and graphics are per app" {
  unset __NV_PRIME_RENDER_OFFLOAD LIBGL_ALWAYS_SOFTWARE DRI_PRIME
  "$OH" win pin lab "$exe"
  "$OH" win warm lab
  [ -f "$app/initialized" ]
  [ "$(grep -c -F "$exe" "$HOME/log" || :)" = 0 ]
  "$OH" win run lab
  "$OH" win graphics lab software
  "$OH" win warm lab
  grep -Fxq "$app/prefix -p30" "$HOME/server"
  grep -Fq "$app/prefix|4|cmd.exe /d /c exit|1||" "$HOME/log"
  "$OH" win graphics lab mesa
  "$OH" win run lab
  grep -Fq "|$exe||1|" "$HOME/log"
  "$OH" win graphics lab nvidia
  "$OH" win run lab
  grep -Fq "|$exe|||1" "$HOME/log"
  run "$OH" win graphics lab broken
  [ "$status" -ne 0 ] && [ "$(cat "$app/graphics")" = nvidia ]
  OMARCHOHARD_DRY_RUN=1 run "$OH" win graphics lab software
  [[ $output == *software* ]] && [ "$(cat "$app/graphics")" = nvidia ]
  "$OH" win graphics lab auto
  "$OH" win run lab
  [[ $(tail -1 "$HOME/log") == *"|$exe|||" ]]
}

@test "simultaneous first launches initialize once and concurrent pin operations stay coherent" {
  "$OH" win run lab "$exe" &
  first=$!
  "$OH" win run lab "$exe"
  wait "$first"
  [ "$(grep -c 'wineboot.exe' "$HOME/log")" = 1 ]
  "$OH" win pin lab "$exe" &
  first=$!
  "$OH" win unpin lab
  wait "$first"
  if [ -f "$entry" ]; then
    desktop-file-validate "$entry"
    [ "$(cat "$app/target")" = "$exe" ]
  else
    [ ! -e "$app/target" ]
  fi
}

@test "reject ambiguous paths even if they point to a real file" {
  cd "$HOME"
  mkdir -p 'https:/example.org' dir
  touch App.exe 'https:/example.org/app.exe' 'dir\Setup.msi' dir/Setup.msi $'App.exe\n'
  ln -s $'App.exe\n' Linked.exe
  for bad in ./App.exe "https://example.org/app.exe" "$HOME/dir/../App.exe" "$HOME/Linked.exe" "$HOME/dir\\Setup.msi"; do
    run "$OH" win setup lab "$bad"
    [ "$status" -ne 0 ]
  done
  [ ! -e "$HOME/log" ]
}

@test "an incomplete system pair falls back to the existing project runtime" {
  wine=$XDG_DATA_HOME/omarchohard/wine
  mkdir -p "$wine/bin"
  cp "$STUBS/wine" "$wine/bin/"
  mv "$STUBS/wineserver" "$wine/bin/"
  grep '^OH_WINE_TAG=' "$OH_REPO_ROOT/lib/omarchohard/native.sh" | cut -d= -f2 >"$wine/.omarchohard-release"
  "$OH" win run lab "$exe"
  [ "$(cat "$app/runtime")" = "$wine/bin/wine" ]
}

@test "a redirected or missing Z drive cannot install a different MSI" {
  msi="$HOME/Payroll.msi"
  printf 'selected' >"$msi"
  "$OH" win run lab "$exe"
  other=$HOME/alternate
  mkdir -p "$other$HOME"
  printf 'unselected' >"$other$msi"
  link=$app/prefix/dosdevices/z:
  ln -sfn "$other" "$link"
  for state in redirected missing; do
    if [[ $state == missing ]]; then rm "$link"; fi
    run "$OH" win setup lab "$msi"
    [ "$status" -ne 0 ] && [[ $output == *"Z:"* ]]
    run grep -F msiexec.exe "$HOME/log"
    [ "$status" -eq 1 ]
  done
  ln -s / "$link"
  "$OH" win setup lab "$msi"
  grep -Fq 'msiexec.exe /i' "$HOME/log"
}
