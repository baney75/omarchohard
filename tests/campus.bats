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
  # A real user installation must never intercept the browser fallback test.
  PATH=$STUBS /usr/bin/python3 -I -B "$helper" "$@"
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
  stub gio '/usr/bin/sleep 3; exit 1'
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

@test "find and launch an installed app by keyboard in an isolated Wayland session" {
  for dep in bwrap sway qs wtype gtk-launch; do
    command -v "$dep" >/dev/null || skip "native launcher test needs $dep"
  done
  # Never send input to the caller's desktop. Only the temporary compositor
  # socket and fixture application database exist inside this namespace.
  cat >"$HOME/shell.qml" <<'FIXTURE'
import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
ShellRoot {
    PanelWindow {
        TestCase { id: qt; when: false }
        QtObject { id: host; property bool sessionLocked: false; property int barSize: 36 }
        Loader {
            id: plugin
            onLoaded: item.bar = host
            source: "file:///src/campus/Campus.qml"
        }
        IpcHandler {
            target: "fixture"
            function reveal(): void { qt.mouseClick(plugin.item, 15, 15) }
            function find(): void { qt.mouseClick(qt.findChild(plugin.item.panel.contentItem, "find-apps"), 35, 16) }
            function lock(): void { host.sessionLocked = !host.sessionLocked }
            function state(): string {
                const f = plugin.item.finder
                return f.visible ? "open:" + qt.findChild(f.contentItem, "app-query").text : "closed"
            }
            function error(): string { return plugin.item.finder.error }
            function results(): string { return plugin.item.finder.results.map(r => r.id).join(",") }
        }
    }
}
FIXTURE
  cat >"$HOME/check" <<'CHECK'
set -euo pipefail
echo "tester:x:$(id -u):$(id -g):Test:/home/test:/bin/bash" >/etc/passwd
export XDG_RUNTIME_DIR=$(mktemp -d)
export XDG_DATA_HOME=$HOME/.local/share XDG_DATA_DIRS=$HOME/empty
mkdir "$XDG_DATA_DIRS"
ln -s /usr/bin/touch "$HOME/record"
mkdir -p "$XDG_DATA_HOME/applications"
for id in Lab Secret; do
  cat >"$XDG_DATA_HOME/applications/edu.$id.desktop" <<ENTRY
[Desktop Entry]
Name=Notebook $id
Type=Application
Exec=$HOME/record $HOME/$id
NoDisplay=$(if [[ $id == Secret ]]; then echo true; else echo false; fi)
ENTRY
done
echo 'swaybg_command -' >/tmp/config
sway -c /tmp/config &
for _ in {1..80}; do
  for socket in "$XDG_RUNTIME_DIR"/wayland-*; do [[ ! -S $socket ]] || break 2; done
  sleep .1
done
export WAYLAND_DISPLAY=${socket##*/}
qs -p "$HOME/shell.qml" &
call() { qs -p "$HOME/shell.qml" ipc call fixture "$1"; }
for _ in {1..80}; do
  if call reveal 2>/dev/null; then break; fi
  sleep .1
done
find_apps() { sleep .4; call find; sleep .4; }
find_apps
wtype -s 400 -d 60 notebook
[[ $(call results) == edu.Lab ]]
wtype -s 400 -M ctrl a -m ctrl -k BackSpace
[[ $(call state) == open: ]]
call lock
[[ $(call state) == closed ]]
call lock
call reveal
find_apps
wtype -s 400 -M ctrl z -m ctrl
[[ $(call state) == open: ]]
wtype -s 400 -d 55 edu.Lab.desktop
[[ $(call results) == edu.Lab ]]
unlink "$HOME/record"
wtype -s 400 -k Return
for _ in {1..50}; do
  [[ -z $(call error) ]] || break
  sleep .1
done
[[ $(call error) == "Could not open app."* ]]
ln -s /usr/bin/touch "$HOME/record"
wtype -s 400 -k Return
for _ in {1..50}; do
  [[ ! -f $HOME/Lab ]] || break
  sleep .1
done
test -f "$HOME/Lab"
test ! -f "$HOME/Secret"
CHECK
  timeout 35 bwrap --unshare-all --die-with-parent --clearenv --dev /dev --proc /proc --tmpfs /tmp \
    --ro-bind /usr /usr --symlink usr/bin bin --symlink usr/lib lib --symlink usr/lib lib64 \
    --ro-bind /etc/fonts /etc/fonts --ro-bind "$OH_REPO_ROOT" /src --bind "$HOME" /home/test \
    --setenv HOME /home/test --setenv PATH /usr/bin --setenv USER tester --setenv LANG C.UTF-8 \
    --setenv WLR_BACKENDS headless --setenv WLR_RENDERER pixman --setenv WLR_LIBINPUT_NO_DEVICES 1 \
    --setenv QT_QPA_PLATFORM wayland --setenv QT_QUICK_BACKEND software --chdir /home/test bash check
}
