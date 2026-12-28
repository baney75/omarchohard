#!/usr/bin/env bats
load test_helper

setup() {
  oh_sandbox
  cfg=$XDG_CONFIG_HOME/omarchohard/config
}

@test "separate organization apps survive repair and removal without taking over file defaults" {
  "$OH" portal org_payroll https://pay.example.org/
  "$OH" portal org_lab https://lab.example.edu/Citrix/StoreWeb/
  for name in payroll lab; do
    desktop-file-validate "$APPS/omarchohard-org_$name.desktop"
  done
  run "$OH" apps
  [[ $output == *"Payroll (work)"* && $output == *"Lab (work)"* && $output != *pay.example* && $output != *lab.example* ]]
  "$OH" remove org_payroll
  [ ! -e "$APPS/omarchohard-org_payroll.desktop" ]
  rm "$APPS/omarchohard-org_lab.desktop"
  "$OH" apps repair
  grep -Fq 'https://lab.example.edu/Citrix/StoreWeb/' "$APPS/omarchohard-org_lab.desktop"
  "$OH" add org_payroll
  "$OH" portal org_payroll https://new.example.org/login
  grep -Fq 'https://new.example.org/login' "$APPS/omarchohard-org_payroll.desktop"
  [ ! -s "$MIMEAPPS" ]
  [ ! -e "$HOME/chromium.log" ]
}

@test "organization launch, login and direct links preserve visible SSO and the selected profile" {
  printf 'email=person@example.edu\nprofile=isolated\nopen_with=native\n' >>"$cfg"
  url=https://company.microsoft.com/login
  "$OH" portal org_reports "$url"
  export OMARCHOHARD_DRY_RUN=1
  for action in login launch; do
    run "$OH" "$action" org_reports
    [ "$status" -eq 0 ]
    [[ $output == *--profile-directory=Omarchohard*--new-window*"$url"* && $output != *--app=* && $output != *person* ]]
  done
  run "$OH" open "$url"
  [[ $output == *--new-window*"$url"* && $output != *--app=* ]]
}

@test "organization names cannot collide with existing apps, paths or config keys" {
  cp "$cfg" "$HOME/before"
  for name in org_ org_abcdefghijklmnopqrstuvwxy org_Abc org_foo_ org_../word org_a2 org_--bad word github org_foo=bad; do
    run "$OH" portal "$name" https://intranet.example.org/
    [ "$status" -ne 0 ]
    cmp "$cfg" "$HOME/before"
  done
  "$OH" portal org_abcdefghijklmnopqrstuvwx https://intranet.example.org/
  [ -s "$APPS/omarchohard-org_abcdefghijklmnopqrstuvwx.desktop" ]
}

@test "only organization apps accept the Citrix landing page and never a callback" {
  url=https://staff.example.org/Citrix/StoreWeb
  for id in work school exams; do
    run "$OH" portal "$id" "$url"
    [ "$status" -ne 0 ]
  done
  for path in '/callback' '?code=private' '#private' '/..' '/%20' ' --flag' '/launch.ica'; do
    run "$OH" portal org_lab "$url$path"
    [ "$status" -ne 0 ]
    [[ $output != *private* ]]
  done
  "$OH" portal org_lab "$url"
  printf 'portal_org_lab=https://staff.example.org/Citrix/StoreWeb?code=private\n' >>"$cfg"
  run "$OH" launch org_lab
  [ "$status" -ne 0 ]
  [[ $output != *private* ]]
  [ ! -e "$HOME/chromium.log" ]
}

@test "Respondus support check never starts an exam, VM, service or browser" {
  "$OH" portal exams https://testing.example.edu/
  cp "$cfg" "$HOME/before"
  # shellcheck disable=SC2016
  stub docker 'touch "$HOME/docker.called"'
  run "$OH" ready respondus
  [ "$status" -eq 1 ]
  [[ $output == *"Unsupported:"*Linux*"Virtual machines"*"campus lab"* ]]
  [[ $output != *testing.example.edu* && $output == *"omarchohard launch exams"* ]]
  [ ! -e "$HOME/chromium.log" ]
  [ ! -e "$HOME/docker.called" ]
  [ ! -e "$HOME/systemctl.log" ]
  cmp "$cfg" "$HOME/before"
  OMARCHOHARD_DRY_RUN=1 run "$OH" launch exams
  [[ $output == *--new-window*https://testing.example.edu/* ]]
}
