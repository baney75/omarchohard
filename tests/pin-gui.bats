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
  if [[ -e $HOME/swap ]]; then
    mv "$HOME/swap" "$HOME/selected"
  fi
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
  for path in 'folder\twin' 'a:b' 'NUL.txt' 'com1' 'NUL .txt' 'COM1 .csv' 'COM¹.txt' 'lpt²' 'LPT³.csv' 'bad.' 'trail ' $'newline\n'; do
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

@test "a swapped document during preparation stops the entire batch" {
  touch "$HOME/selected"
  ln -s "$second" "$HOME/swap"
  run "$OH" win open Notes "$file" "$HOME/selected"
  [ "$status" -ne 0 ]
  [ -L "$HOME/selected" ]
  [ ! -e "$HOME/args" ]
}

@test "a picker handoff cannot silently change its document" {
  export OMARCHOHARD_SELECTED_FILE
  OMARCHOHARD_SELECTED_FILE=$(LC_ALL=C stat -Lc '%d:%i:%s:%.9Z' -- "$file")
  mv "$second" "$file"
  run "$OH" win open Notes "$file"
  [ "$status" -ne 0 ]
  [ ! -e "$state/initialized" ]
  [ ! -e "$HOME/args" ]
}

@test "GTK setup reaps workers, checks installer changes and waits for explicit completion" {
  command -v xvfb-run >/dev/null || skip "requires Xvfb"
  /usr/bin/python3 -I -c 'import gi; gi.require_version("Adw", "1")' || skip "requires PyGObject and libadwaita"
  export GDK_BACKEND=x11 GSK_RENDERER=cairo GSETTINGS_BACKEND=memory
  xvfb-run -a /usr/bin/python3 -I -B - "$OH_REPO_ROOT/share/omarchohard/add-app.py" <<'GTK'
import os, runpy, sys, time
from pathlib import Path
from unittest.mock import patch

gui = runpy.run_path(sys.argv[1], run_name="picker")
app = gui["Adw"].Application(application_id="com.dbaney.SetupTest", flags=gui["Gio"].ApplicationFlags.NON_UNIQUE)
app.register(None)
home = Path.home()
program, private = home / "Setup.exe", home / "private.exe"
program.write_bytes(b"old")
original = Path.open
def grow(path, *args, **kw):
    if path == private:
        with original(program, "ab") as f:
            f.write(b"unexpected")
    return original(path, *args, **kw)
with patch.object(Path, "open", grow):
    try:
        gui["snapshot"](program, private, gui["identity"](program.stat()))
        raise AssertionError("growing installer accepted")
    except ValueError as exc:
        assert "grew" in str(exc) and not private.exists()

runner = home / "runner"
runner.write_text("""#!/bin/sh
cd "$HOME" || exit 1
printf '%s' "$4" >"$2-arg"
if [ "$2" = prepare ]; then
  touch started
  while [ -f pause ]; do sleep .02; done
  [ ! -f fail ] || exit 1
elif [ "$2" = setup ]; then
  touch ran
  (while [ -f child ]; do sleep .02; done; touch finished) &
fi
""")
runner.chmod(0o700)
def wait(condition):
    deadline = time.monotonic() + 6
    while not condition():
        assert time.monotonic() < deadline
        gui["GLib"].MainContext.default().iteration(False)
        time.sleep(.005)
for case in ("Close", "Replace", "Retry"):
    pause = home / "pause"
    pause.touch()
    started = home / "started"
    w = gui["Setup"](app, str(runner))
    w.present()
    w.selected(str(program))
    w.name.set_text(case)
    w.confirm()
    wait(started.exists)
    if case == "Close":
        w.close()
    elif case == "Replace":
        program.unlink()
        program.write_bytes(b"replacement")
    else:
        (home / "fail").touch()
    pause.unlink()
    wait(lambda: not w.busy)
    assert not (home / "ran").exists()
    started.unlink()
    if case == "Retry":
        assert w.recovery.get_visible() and "win list Retry" in w.recovery.get_child().get_label()
        (home / "fail").unlink()
        child = home / "child"
        child.touch()
        try:
            w.confirm()
            wait(lambda: not w.busy)
            assert (home / "ran").exists() and w.awaiting_finish
            assert (home / "setup-arg").read_text() == str(w.directory / program.name)
            assert (w.directory / program.name).read_bytes() == program.read_bytes()
            w.browse()
            w.selected(str(program))
            assert w.path is None and not w.group.get_visible()
        finally:
            child.unlink()
        wait((home / "finished").exists)
        w.confirm()
        assert w.installed and not w.button.get_sensitive()
        installed = home / "App.exe"
        installed.touch()
        w.selected(str(installed))
        w.confirm()
        wait(lambda: not w.busy)
        assert (home / "pin-arg").read_text() == str(installed)
        assert w.heading.get_label() == "Ready to open"
    if case != "Close":
        w.close()

doc = gui["Setup"](app, str(runner), "Notes")
doc.selected(str(installed))
with patch.object(os, "execve") as launch:
    doc.confirm()
    assert launch.call_args.args[2]["OMARCHOHARD_SELECTED_FILE"].startswith(f"{installed.stat().st_dev}:{installed.stat().st_ino}:")
doc.close()
GTK
}
