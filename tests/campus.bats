#!/usr/bin/env bats
# shellcheck disable=SC2016 # Run these commands inside the isolated stub.
load test_helper

setup() {
  oh_sandbox
  helper=$OH_REPO_ROOT/campus/pins.py
  root=$XDG_CONFIG_HOME/omarchohard-campus
  mkdir -m700 "$root"
  record=$root/campus-pins.json
  first=microsoft,onedrive,outlook
}

campus() {
  python3 -I -B "$helper" "$@"
}

@test "the plugin root has a real bar widget and initial view is read-only" {
  jq -e '.schemaVersion == 1 and .kinds == ["bar-widget"] and .entryPoints.barWidget == "campus/Campus.qml"' "$OH_REPO_ROOT/manifest.json"
  test -s "$OH_REPO_ROOT/campus/Campus.qml"
  campus view | jq -e --arg first "$first" '.snapshot == $first and (.rows|length)==10'
  test ! -e "$record"
  test ! -e "$root/.campus.lock"
  test ! -e "$HOME/chromium.log"
}

@test "pinned IDs roam across private network homes but stay separate across users" {
  cp "$XDG_CONFIG_HOME/omarchohard/config" "$HOME/before"
  campus pin scholar "$first" | jq -e '.rows[3].key == "scholar" and .rows[3].pinned'
  test "$(stat -c %a "$record")" = 600
  jq -e '. == ["microsoft","onedrive","outlook","scholar"]' "$record"
  HOME=$BATS_TEST_TMPDIR/other-machine campus view | jq -e '.rows[3].pinned'
  mkdir -p "$BATS_TEST_TMPDIR/second-account/config"
  XDG_CONFIG_HOME=$BATS_TEST_TMPDIR/second-account/config campus view | jq -e '.rows[3].pinned == false'
  campus pin scholar "$first,scholar" | jq -e --arg first "$first" '.snapshot == $first'
  cmp "$HOME/before" "$XDG_CONFIG_HOME/omarchohard/config"
}

@test "two computers editing one snapshot preserve exactly one winner and surface the conflict" {
  campus pin scholar "$first" >"$HOME/a" &
  a=$!
  campus pin teams "$first" >"$HOME/b" &
  b=$!
  wait "$a"
  wait "$b"
  jq -es 'map(select(.message==""))|length==1' "$HOME/a" "$HOME/b"
  winner=$(jq -r 'select(.message=="")|.snapshot' "$HOME/a" "$HOME/b")
  for machine in one two; do
    HOME=$BATS_TEST_TMPDIR/$machine campus view | jq -e --arg winner "$winner" '.snapshot==$winner'
  done
}

@test "unsafe or damaged state never becomes a command or silently overwrites pins" {
  echo '["; touch /tmp/unwanted","https://example.org/"]' >"$record"
  chmod 600 "$record"
  cp "$record" "$HOME/before"
  campus pin teams "$first" | jq -e '.snapshot==null and .message!=""'
  cmp "$record" "$HOME/before"
  mv "$record" "$HOME/bad"
  ln -s "$XDG_CONFIG_HOME/omarchohard/config" "$record"
  campus view | jq -e '.snapshot==null'
  unlink "$record"
  chmod 500 "$root"
  campus pin teams "$first" | jq -e '.snapshot==null'
  chmod 700 "$root"
  campus pin teams "$first" | jq -e '.snapshot!=null'
}

@test "sign-in uses existing Omarchohard and a failed launch can be retried without exposing output" {
  stub omarchohard 'echo private >&2; printf "%s\n" "$*" >>"$HOME/actions"; exit "${RESULT:-0}"'
  RESULT=1 campus open school | jq -e '.message!="" and (.message|contains("private")|not)'
  campus open microsoft | jq -e '.message==""'
  campus open onedrive | jq -e '.message==""'
  campus open 'program;bad' | jq -e '.snapshot==null'
  diff -u <(printf '%s\n' 'login school' login 'open https://onedrive.cloud.microsoft/') "$HOME/actions"
}

@test "a stale edit is rejected even after the previous writer released the lock" {
  campus pin scholar "$first" | jq -e '.message==""'
  cp "$record" "$HOME/before"
  campus pin teams "$first" | jq -e --arg expected "$first,scholar" '.snapshot==$expected and .message!=""'
  cmp "$HOME/before" "$record"
}

@test "intermediate symlinks and writable configuration ancestors cannot redirect data" {
  mkdir -p "$HOME/store/config"
  ln -s "$HOME/store" "$HOME/alias"
  for path in "$HOME/alias/config" "$HOME/store/../store/config"; do
    XDG_CONFIG_HOME=$path campus view | jq -e '.snapshot==null'
    XDG_CONFIG_HOME=$path campus pin scholar "$first" | jq -e '.snapshot==null'
  done
  chmod 777 "$HOME/store"
  XDG_CONFIG_HOME=$HOME/store/config campus pin scholar "$first" | jq -e '.snapshot==null'
  test ! -e "$HOME/store/config/omarchohard-campus"
}

@test "a delayed rejection is visible and a successful GIO handoff is independent of browser lifetime" {
  stub gio 'sleep 3; exit 1'
  campus open onedrive | jq -e '.message!=""'
  stub gio 'printf "%s\n" "$@" >"$HOME/request"'
  campus open onedrive | jq -e '.message==""'
  diff -u <(printf 'open\nhttps://onedrive.cloud.microsoft/\n') "$HOME/request"
  campus open school | jq -e '.message|contains("Nightly")'
}

@test "private staging recovers from interrupted writes and replacement failures" {
  chmod 755 "$root"
  campus pin teams "$first" | jq -e '.snapshot==null'
  chmod 700 "$root"
  echo unfinished >"$root/.pins.tmp"
  chmod 600 "$root/.pins.tmp"
  campus pin teams "$first" | jq -e '.message==""'
  cp "$record" "$HOME/before"
  python3 -I -B - "$helper" "$first,teams" <<'PYTEST'
import runpy, sys
from unittest.mock import patch
main = runpy.run_path(sys.argv[1])["main"]
with patch("os.replace", side_effect=OSError):
    assert main(["pin", "teams", sys.argv[2]])["snapshot"] is None
PYTEST
  cmp "$record" "$HOME/before"
  test ! -e "$root/.pins.tmp"
  campus pin teams "$first,teams" | jq -e '.message==""'
}
