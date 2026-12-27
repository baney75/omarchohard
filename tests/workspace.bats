#!/usr/bin/env bats
load test_helper

setup() {
  oh_sandbox
  cfg=$XDG_CONFIG_HOME/omarchohard/config
}

@test "bundles are additive and never claim user handlers or change Office choices" {
  oh_install_quiet --apps word,teams --no-mail
  cp "$MIMEAPPS" "$HOME/before"
  "$OH" add student
  grep -Fxq workspace=gmail,drive,docs,sheets,slides,calendar,classroom,scholar,zotero,overleaf,zoom "$cfg"
  "$OH" add slack
  "$OH" add office google
  "$OH" add student
  for id in gmail drive docs sheets slides classroom calendar meet keep forms slack zoom notion scholar overleaf zotero trello; do
    desktop-file-validate "$APPS/omarchohard-$id.desktop"
  done
  grep -Fxq apps=word,teams "$cfg"
  [ ! -e "$APPS/omarchohard-excel.desktop" ]
  cmp "$MIMEAPPS" "$HOME/before"
  "$OH" remove slack
  "$OH" install
  [ ! -e "$APPS/omarchohard-slack.desktop" ]
  [ -f "$APPS/omarchohard-classroom.desktop" ]
  "$OH" uninstall
  [ ! -e "$APPS/omarchohard-classroom.desktop" ]
}

@test "pick, list and repair missing apps without an interactive login" {
  oh_install_quiet
  printf '4 5\n' >"$HOME/answers"
  OMARCHOHARD_NO_GUM=1 OMARCHOHARD_TTY="$HOME/answers" "$OH" apps pick
  run "$OH" apps
  [[ $output == *'+ gmail'* && $output == *'+ drive'* && $output != *'+ docs'* ]]
  rm "$APPS/omarchohard-drive.desktop"
  run "$OH" doctor
  [ "$status" -ne 0 ]
  [[ $output == *"Google Drive"* ]]
  "$OH" apps repair
  "$OH" doctor
  [ ! -s "$HOME/chromium.log" ]
}

@test "school and Google sign-in share the selected profile but never the Microsoft hint" {
  printf 'email=person@example.edu\nprofile=isolated\nopen_with=native\n' >>"$cfg"
  "$OH" portal school https://campus.example.edu/sso
  desktop-file-validate "$APPS/omarchohard-school.desktop"
  grep -Fq ' open https://campus.example.edu/sso' "$APPS/omarchohard-school.desktop"
  export OMARCHOHARD_DRY_RUN=1
  for provider in google school slack; do
    run "$OH" login "$provider"
    [ "$status" -eq 0 ]
    [[ $output == *--profile-directory=Omarchohard*--new-window* && $output != *--app=* && $output != *person* && $output != *login_hint* ]]
  done
  run "$OH" login
  [[ $output == *--new-window*login_hint*person* ]]
  run "$OH" open --app classroom
  [[ $output == *--profile-directory=Omarchohard*--new-window*https://classroom.google.com/* ]]
  run "$OH" new sheet
  [[ $output == *--new-window*https://sheets.new/* ]]
  run "$OH" login google --email person@example.edu
  [ "$status" -ne 0 ]
}

@test "refuse unsafe portals and invalid batches before changing config" {
  cp "$cfg" "$HOME/before"
  for url in https://a.example/magic/abce.efg.xyz https://a.example/PrivateLink83 http://portal.example.edu https://name@evil.example https://portal.example.edu/?code=x https://portal.example.edu/#token https://portal.example.edu/%U $'https://a.example/\nExec=bad' 'https://a.example/ --flag'; do
    run "$OH" portal work "$url"
    [ "$status" -ne 0 ]
  done
  run "$OH" add student typo
  [ "$status" -ne 0 ]
  cmp "$cfg" "$HOME/before"
  printf 'portal_work=https://bad.example/ --flag\n' >>"$cfg"
  run "$OH" login work
  [ "$status" -ne 0 ]
  [ ! -e "$APPS/omarchohard-work.desktop" ]
}

@test "apps alone do not trigger an Office install on the next update" {
  "$OH" add gmail
  "$OH" doctor
  [ ! -f "$XDG_STATE_HOME/omarchohard/manifest" ]
  [ ! -e "$MIMEAPPS" ]
  [ -s "$XDG_DATA_HOME/icons/hicolor/scalable/apps/omarchohard-gmail.svg" ]
  rm "$APPS/omarchohard-gmail.desktop"
  "$OH" remove gmail
  [ ! -e "$XDG_DATA_HOME/icons/hicolor/scalable/apps/omarchohard-gmail.svg" ]
  "$OH" doctor
}

@test "apps-only update repairs launchers without installing Office or changing defaults" {
  printf '1\n' >"$HOME/answers"
  printf 'channel=dev\n' >>"$cfg"
  OMARCHOHARD_NO_GUM=1 OMARCHOHARD_TTY="$HOME/answers" "$OH" apps pick
  grep -q '^workspace=.*classroom' "$cfg"
  echo old >"$XDG_STATE_HOME/omarchohard/workspace-installed"
  rm "$APPS/omarchohard-classroom.desktop"
  "$OH" doctor
  [ -s "$APPS/omarchohard-classroom.desktop" ]
  [ ! -e "$MIMEAPPS" ]
  [ ! -e "$APPS/omarchohard-word.desktop" ]
  grep -Fxq channel=dev "$cfg"
}

@test "an open window from another profile never intercepts a launch" {
  export OMARCHOHARD_DRY_RUN=1
  for profile in default isolated; do
    printf 'profile=%s\n' "$profile" >>"$cfg"
    other=Default
    [[ $profile == isolated ]] || other=Omarchohard
    stub hyprctl "echo '[{\"class\":\"chrome-classroom.google.com__-$other\",\"address\":\"0xabc\"},{\"class\":\"chrome-word.cloud.microsoft__-$other\",\"address\":\"0xdef\"}]'"
    run "$OH" launch classroom
    [[ $output == *'--new-window https://classroom.google.com/'* && $output != *0xabc* ]]
    run "$OH" launch word
    [[ $output == *'--app=https://word.cloud.microsoft/'* && $output != *0xdef* ]]
  done
}

@test "direct links and Office overrides keep the address visible for sign-in and creation" {
  "$OH" portal work https://company.microsoft.com/login
  export OMARCHOHARD_DRY_RUN=1
  for url in https://accounts.google.com/ https://docs.new/ https://slides.new/ https://sheets.new/ https://classroom.google.com/ https://company.microsoft.com/login; do
    run "$OH" open "$url"
    [[ $status == 0 && $output == *"--new-window $url"* && $output != *--app=* ]]
    run "$OH" launch word "$url"
    [[ $status == 0 && $output == *"--new-window $url"* && $output != *--app=* ]]
  done
  run "$OH" launch word https://word.cloud.microsoft/
  [[ $output == *--app=https://word.cloud.microsoft/* ]]
}
