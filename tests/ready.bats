#!/usr/bin/env bats
# shellcheck disable=SC2016 # Expand variables only when the stub runs.
load test_helper

setup() {
  oh_sandbox
  export WAYLAND_DISPLAY=wayland-test
  stub systemctl '[ "$*" = "--user is-active --quiet pipewire.service" ] || exit 1; echo private-user'
  stub busctl '[ "$*" = "--user --auto-start=no call org.freedesktop.portal.Desktop /org/freedesktop/portal/desktop org.freedesktop.DBus.Properties Get ss org.freedesktop.portal.ScreenCast AvailableSourceTypes" ] || exit 1; echo "v u ${MASK-3}"'
  for tool in zotero lowriter java; do
    stub "$tool" 'touch "$HOME/invoked"'
  done
  cp "$XDG_CONFIG_HOME/omarchohard/config" "$HOME/before"
}

teardown() {
  cmp "$HOME/before" "$XDG_CONFIG_HOME/omarchohard/config"
  [[ ! -e $HOME/invoked && ! -e $HOME/chromium.log ]]
}

@test "ready checks local prerequisites without starting applications or revealing probe output" {
  run "$OH" ready
  [ "$status" -eq 0 ]
  [[ $output == *"Screen sharing advertised"* && $output == *"Window sharing advertised"* ]]
  [[ $output == *"Found: Zotero"* && $output == *"Found: Java"* && $output != *private* ]]
}

@test "one physical portal source is sufficient and a virtual-only source is not" {
  MASK=1 run "$OH" ready meetings
  [ "$status" -eq 0 ]
  [[ $output == *"Window sharing unavailable"* && $output != *Zotero* ]]
  MASK=2 run "$OH" ready meetings
  [ "$status" -eq 0 ]
  [[ $output == *"Screen sharing unavailable"* ]]
  MASK=4 run "$OH" ready meetings
  [ "$status" -eq 1 ]
  [[ $output == *"Check the ScreenCast backend"* ]]
}

@test "invalid or unavailable portal replies fail closed and remain private" {
  for mask in 4294967296 '' '3 private-user' 'a[1]' '-1'; do
    MASK="$mask" run "$OH" ready meetings
    [ "$status" -eq 1 ]
    [[ $output == *"Unknown: check xdg-desktop-portal"* && $output != *private* ]]
  done
  stub busctl 'echo private-error >&2; exit 1'
  run "$OH" ready meetings
  [ "$status" -eq 1 ]
  [[ $output != *private* ]]
}

@test "both probes use only the local login bus even with remote addresses inherited" {
  export DBUS_SESSION_BUS_ADDRESS="tcp:host=private.example,port=1234"
  export SYSTEMD_BUS_ADDRESS="unix:path=/tmp/other;$DBUS_SESSION_BUS_ADDRESS"
  export XDG_RUNTIME_DIR="/tmp/other"
  stub timeout '
    [ "$XDG_RUNTIME_DIR" = "/run/user/$(id -u)" ] || exit 1
    [ "$DBUS_SESSION_BUS_ADDRESS" = "unix:path=$XDG_RUNTIME_DIR/bus" ] || exit 1
    [ "$SYSTEMD_BUS_ADDRESS" = "$DBUS_SESSION_BUS_ADDRESS" ] || exit 1
    shift 3
    exec "$@"'
  run "$OH" ready meetings
  [ "$status" -eq 0 ]
  [[ $output != *private* ]]
}

@test "both deadlines are bounded independently and research checks still run" {
  stub timeout '
    [ "$1 $2 $3" = "-k 1 2" ] || exit 1
    echo "$4" >>"$HOME/probes"
    exit 124'
  run "$OH" ready all
  [ "$status" -eq 1 ]
  [ "$(cat "$HOME/probes")" = $'systemctl\nbusctl' ]
  [[ $output == *"inactive"* && $output == *"Unknown:"* && $output == *"Found: Zotero"* ]]
}

@test "inactive PipeWire and missing Wayland give targeted help" {
  stub systemctl 'exit 3'
  run "$OH" ready meetings
  [ "$status" -eq 1 ]
  [[ $output == *"status pipewire.service"* ]]
  unset WAYLAND_DISPLAY
  run "$OH" ready meetings
  [ "$status" -eq 1 ]
  [[ $output == *"Wayland terminal"* ]]
}

@test "missing citation launchers do not trigger desktop probes" {
  mkdir "$HOME/minimal"
  for name in timeout systemctl busctl; do
    stub "$name" ': >"$HOME/invoked"; exit 1'
    ln -s "$STUBS/$name" "$HOME/minimal/$name"
  done
  for name in bash readlink dirname; do
    ln -s "$(command -v "$name")" "$HOME/minimal/$name"
  done
  for missing in zotero lowriter java; do
    mkdir "$HOME/$missing"
    for tool in zotero lowriter java; do
      if [[ $tool != "$missing" ]]; then ln -s "$STUBS/$tool" "$HOME/$missing/$tool"; fi
    done
    PATH=$HOME/minimal:$HOME/$missing run "$OH" ready research
    [ "$status" -eq 1 ]
    [[ $output == *"Check:"* ]]
  done
}

@test "invalid arguments show usage only" {
  run "$OH" ready meetings extra
  [ "$status" -eq 2 ]
  run "$OH" ready typo
  [ "$status" -eq 2 ]
  [[ $output == Usage:* ]]
}
