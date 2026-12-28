#!/usr/bin/env bats
load test_helper

setup() {
  oh_sandbox
  pack=$HOME/team.json
  cfg=$XDG_CONFIG_HOME/omarchohard/config
  cp "$cfg" "$HOME/before"
  export OMARCHOHARD_NO_GUM=1
  # shellcheck disable=SC2016
  stub sudo 'echo "$*" >>"$HOME/packages"; test -z "$FAIL"'
  printf '%s\n' '{"format":"omarchohard-apps-v1","apps":["docs","slack"],"portals":[{"id":"org_help","url":"https://help.example.org/"}],"packages":["libreoffice-fresh"]}' >"$pack"
}

@test "preview never enrolls a personal device or changes settings" {
  run "$OH" import "$pack" --preview
  [ "$status" = 0 ]
  [[ $output == *"Google Docs"*help.example.org*libreoffice-fresh* ]]
  cmp "$cfg" "$HOME/before"
  [ ! -e "$HOME/packages" ]
  [ ! -e "$APPS/omarchohard-docs.desktop" ]
}

@test "dry runs and terminal-free imports only preview the list" {
  export OMARCHOHARD_TTY=$HOME/answers
  printf '1,4\ny\n' >"$OMARCHOHARD_TTY"
  OMARCHOHARD_DRY_RUN=1 "$OH" import "$pack"
  OMARCHOHARD_DRY_RUN=1 "$OH" import "$pack" --apply
  run env -u OMARCHOHARD_TTY setsid -fw "$OH" import "$pack" </dev/null
  [ "$status" -eq 0 ]
  [[ $output == *"Preview only."* ]]
  cmp "$cfg" "$HOME/before"
  [ ! -e "$HOME/packages" ]
  [ ! -e "$APPS/omarchohard-docs.desktop" ]
}

@test "a portal configured during selection cannot be overwritten by the pack" {
  unset OMARCHOHARD_NO_GUM
  export OMARCHOHARD_TTY=$HOME/answers
  : >"$OMARCHOHARD_TTY"
  # shellcheck disable=SC2016
  stub gum 'echo portal_org_help=https://other.example.org/ >>"$XDG_CONFIG_HOME/omarchohard/config"; echo "org_help  https://help.example.org/"'
  run "$OH" import "$pack"
  [ "$status" -ne 0 ]
  [[ $output == *"Settings changed"* ]]
  grep -Fxq portal_org_help=https://other.example.org/ "$cfg"
  [ ! -e "$APPS/omarchohard-org_help.desktop" ]
}

@test "apply keeps existing settings and adds just web apps, with opt-in address export" {
  printf 'channel=nightly\nprofile=isolated\n' >>"$cfg"
  "$OH" add classroom
  "$OH" import "$pack" --apply
  cp "$cfg" "$HOME/applied"
  "$OH" import "$pack" --apply
  cmp "$cfg" "$HOME/applied"
  grep -qx profile=isolated "$cfg"
  grep -qx channel=nightly "$cfg"
  for id in docs classroom slack org_help; do desktop-file-validate "$APPS/omarchohard-$id.desktop"; done
  [ ! -e "$HOME/packages" ]
  [ ! -s "$MIMEAPPS" ]
  "$OH" export | jq -e '(.apps|sort) == ["classroom","docs","slack"] and .portals==[]'
  "$OH" export --include-portals | jq -e '.portals == [{"id":"org_help","url":"https://help.example.org/"}]'
  "$OH" remove docs slack org_help
  [ -f "$APPS/omarchohard-classroom.desktop" ]
}

@test "no actions run before the whole import passes validation" {
  for bad in '"apps":["docs","missing"]' '"apps":["docs","docs"]' '"packages":["-U"]' '"packages":["https://x"]' '"packages":["a;b"]' '"packages":["a\n"]' '"role":"kiosk"' '"run":"command"' '"portals":[{"id":"org_help","url":"https://a.org/?ticket=secret"}]'; do
    echo "{\"format\":\"omarchohard-apps-v1\",$bad}" >"$pack"
    run "$OH" import "$pack" --apply
    [ "$status" -ne 0 ]
    [[ $output != *secret* ]]
    cmp "$cfg" "$HOME/before"
  done
  head -c 65537 /dev/zero >"$pack"
  run "$OH" import "$pack" --apply
  [ "$status" -ne 0 ]
  [ ! -e "$HOME/packages" ]
}

@test "a pack cannot replace an existing company address" {
  "$OH" portal org_help https://old.example.org/
  cp "$cfg" "$HOME/before"
  run "$OH" import "$pack" --apply
  [ "$status" -ne 0 ]
  cmp "$cfg" "$HOME/before"
  [ ! -e "$APPS/omarchohard-docs.desktop" ]
}

@test "cancel and partial choice remain local" {
  export OMARCHOHARD_TTY=$HOME/answers
  printf '\n' >"$OMARCHOHARD_TTY"
  "$OH" import "$pack"
  cmp "$cfg" "$HOME/before"
  printf '2\n' >"$OMARCHOHARD_TTY"
  "$OH" import "$pack"
  grep -qx workspace=slack "$cfg"
  [ ! -e "$HOME/packages" ]
}

@test "native packages require confirmation and can retry after a failed transaction" {
  export OMARCHOHARD_TTY=$HOME/answers
  printf '1,4\nn\n' >"$OMARCHOHARD_TTY"
  "$OH" import "$pack"
  [ ! -e "$HOME/packages" ]
  printf '1,4\ny\n' >"$OMARCHOHARD_TTY"
  FAIL=1 run "$OH" import "$pack"
  [ "$status" -ne 0 ]
  cmp "$cfg" "$HOME/before"
  grep -qx 'pacman -S --needed -- libreoffice-fresh' "$HOME/packages"
  "$OH" import "$pack"
  grep -qx workspace=docs "$cfg"
}

@test "a changed file after preview cannot change the approved selection" {
  unset OMARCHOHARD_NO_GUM
  export OMARCHOHARD_TTY=$HOME/answers
  : >"$OMARCHOHARD_TTY"
  # shellcheck disable=SC2016
  stub gum 'echo invalid >"$HOME/team.json"; echo "Google Docs (docs)"'
  "$OH" import "$pack"
  grep -qx workspace=docs "$cfg"
  grep -qx invalid "$pack"
}

@test "add with no flags guides the user through a custom app or an import" {
  export OMARCHOHARD_TTY=$HOME/answers
  printf '2\npayroll\nhttps://pay.example.org/\n' >"$OMARCHOHARD_TTY"
  "$OH" add
  grep -Fq 'https://pay.example.org/' "$APPS/omarchohard-org_payroll.desktop"
  printf '3\n%s\n2\n' "$pack" >"$OMARCHOHARD_TTY"
  "$OH" add
  [ -f "$APPS/omarchohard-slack.desktop" ]
  [ ! -e "$HOME/packages" ]
}

@test "a manifest cannot hide entries behind newlines or duplicate JSON keys" {
  for field in '"packages":["ignored\napp|docs\nvalid"]' '"apps":["\ndocs"]' '"packages":["\nvalid"]' '"apps":["a\ndocs"]' '"portals":[{"id":"\norg_help","url":"https://help.example.org/"}]' '"portals":[{"id":"school","url":"a\nhttps://help.example.org/"}]' '"apps":["missing"],"apps":["docs"]' '"portals":[{"id":"school","id":"work","url":"https://help.example.org/"}]'; do
    printf '{"format":"omarchohard-apps-v1",%s}\n' "$field" >"$pack"
    run "$OH" import "$pack" --apply
    [ "$status" -ne 0 ]
    cmp "$cfg" "$HOME/before"
    [ ! -e "$APPS/omarchohard-docs.desktop" ]
  done
}

@test "valid JSON at the byte and list limits passes but one more is refused" {
  jq -cn '{format:"omarchohard-apps-v1",packages:[range(64)|"p\(.)"]}' >"$pack"
  printf '%*s' "$((65536 - $(wc -c <"$pack")))" '' >>"$pack"
  "$OH" import "$pack" --preview
  printf ' ' >>"$pack"
  run "$OH" import "$pack" --preview
  [ "$status" -ne 0 ]
  jq '.packages+=["one-more"]' "$pack" >"$HOME/long.json"
  run "$OH" import "$HOME/long.json" --preview
  [ "$status" -ne 0 ]
}

@test "two competing addresses cannot both win an import" {
  sed 's/help.example.org/other.example.org/' "$pack" >"$HOME/other.json"
  exec 8<"$XDG_CONFIG_HOME/omarchohard"
  flock -x 8
  "$OH" import "$pack" --apply 8<&- &
  first=$!
  "$OH" import "$HOME/other.json" --apply 8<&- &
  second=$!
  flock -u 8
  wins=0
  if wait "$first"; then wins=$((wins + 1)); fi
  if wait "$second"; then wins=$((wins + 1)); fi
  [ "$wins" = 1 ]
  [ "$(grep -c '^portal_org_help=' "$cfg")" = 1 ]
  grep -Fq "$(sed -n 's/^portal_org_help=//p' "$cfg")" "$APPS/omarchohard-org_help.desktop"
}

@test "a name taken while entering a company address stays with its original owner" {
  unset OMARCHOHARD_NO_GUM
  export OMARCHOHARD_TTY=$HOME/answers
  : >"$OMARCHOHARD_TTY"
  # shellcheck disable=SC2016
  stub gum 'case "$*" in
    choose*) echo "Add a company web app" ;;
    *"Short name"*) echo payroll ;;
    *) echo portal_org_payroll=https://other.example.org/ >>"$XDG_CONFIG_HOME/omarchohard/config"; echo https://pay.example.org/ ;;
  esac'
  run "$OH" add
  [ "$status" -ne 0 ]
  [[ $output == *"Settings changed"* ]]
  grep -Fxq portal_org_payroll=https://other.example.org/ "$cfg"
}
