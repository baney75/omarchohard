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

@test "a stalled probe times out and does not block research checks" {
  stub busctl 'sleep 30'
  run "$OH" ready all
  [ "$status" -eq 1 ]
  [[ $output == *"Unknown:"* && $output == *"Found: Zotero"* ]]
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
  stub busctl 'touch "$HOME/invoked"'
  mkdir "$HOME/minimal"
  for name in bash readlink dirname; do
    ln -s "$(command -v "$name")" "$HOME/minimal/$name"
  done
  PATH=$HOME/minimal run "$OH" ready research
  [ "$status" -eq 1 ]
  [[ $output == *"lowriter"* && $output == *"Java missing"* ]]
}

@test "invalid arguments show usage only" {
  run "$OH" ready meetings extra
  [ "$status" -eq 2 ]
  run "$OH" ready typo
  [ "$status" -eq 2 ]
  [[ $output == Usage:* ]]
}
