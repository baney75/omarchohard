#!/usr/bin/env bats
load test_helper

setup() {
  oh_sandbox
  # Wait for the browser stub so a detached launch cannot outlive an assertion.
  stub setsid 'exec /usr/bin/setsid --wait "$@"'
  cfg=$XDG_CONFIG_HOME/omarchohard/config
  printf 'profile=isolated\nchannel=nightly\n' >>"$cfg"
  export OMARCHOHARD_NO_GUM=1 OMARCHOHARD_TTY="$HOME/answers"
}

@test "teacher shortcuts are optional, repeatable and preserve earlier app choices" {
  "$OH" add docs drive
  cp "$cfg" "$HOME/before"
  "$OH" add teacher
  "$OH" add teacher
  grep -Fxq workspace=drive,docs,sheets,slides,calendar,meet,forms,classroom "$cfg"
  for id in drive docs sheets slides calendar meet forms classroom; do
    desktop-file-validate "$APPS/omarchohard-$id.desktop"
  done
  run "$OH" remove teacher
  [ "$status" -ne 0 ]
  [[ $output == *"individual apps"* ]]
  "$OH" remove sheets slides calendar meet forms classroom
  cmp "$cfg" "$HOME/before"
  [ ! -e "$MIMEAPPS" ]
  [ ! -e "$HOME/chromium.log" ]
  [ ! -e "$HOME/systemctl.log" ]
}

@test "teachers can select the bundle with the keyboard and open Forms in the chosen profile" {
  : >"$OMARCHOHARD_TTY"
  run "$OH" apps pick
  [[ $output =~ ([0-9]+)\)\ Teacher\ bundle ]]
  echo "${BASH_REMATCH[1]}" >"$OMARCHOHARD_TTY"
  "$OH" apps pick
  grep -q '^workspace=.*forms,classroom$' "$cfg"
  echo 11 >"$OMARCHOHARD_TTY"
  OMARCHOHARD_DRY_RUN=1 run "$OH" exam
  [ "$status" -eq 0 ]
  [[ $output == *"--profile-directory=Omarchohard"*"--new-window https://docs.google.com/forms/"* ]]
  OMARCHOHARD_DRY_RUN=1 run "$OH" exam classroom
  [[ $output == *"--new-window https://classroom.google.com/"* ]]
}

@test "exam guidance, empty input, cancel and Respondus never open a browser or write settings" {
  cp "$cfg" "$HOME/before"
  run "$OH" exam guide
  [ "$status" -eq 0 ]
  [[ $output == *"Linux, Wine"*"exam loaners"*"Teachers"* ]]
  guide=$output
  run env -u OMARCHOHARD_TTY setsid -f "$OH" exam </dev/null
  [ "$status" -eq 0 ]
  [ "$output" = "$guide" ]
  run "$OH" exam respondus
  [ "$status" -eq 1 ]
  [[ $output == *"Unsupported:"*"Virtual machines and Wine"*"practice test"* ]]
  for answer in '' 1 99; do
    echo "$answer" >"$OMARCHOHARD_TTY"
    "$OH" exam
  done
  echo 2 >"$OMARCHOHARD_TTY"
  run "$OH" exam
  [ "$status" -eq 1 ]
  [[ $output == *"Unsupported:"* ]]
  cmp "$cfg" "$HOME/before"
  [ ! -e "$HOME/systemctl.log" ]
  [ ! -e "$HOME/chromium.log" ]
}

@test "school testing resources resolve only selected home pages, including after failed setup" {
  for id in practice loaners exams school moodle canvas blackboard; do
    run "$OH" exam "$id"
    [ "$status" -ne 0 ]
    [[ $output == *"omarchohard portal $id "* ]]
    "$OH" portal "$id" "https://$id.example.edu/home"
    desktop-file-validate "$APPS/omarchohard-$id.desktop"
    OMARCHOHARD_DRY_RUN=1 run "$OH" exam "$id"
    [ "$status" -eq 0 ]
    [[ $output == *"--new-window https://$id.example.edu/home" ]]
  done
  echo 4 >"$OMARCHOHARD_TTY"
  OMARCHOHARD_DRY_RUN=1 run "$OH" exam
  [[ $output == *"--new-window https://loaners.example.edu/home" ]]
}

@test "direct attempt URLs, changed config and unknown exam targets never reach the browser" {
  cp "$cfg" "$HOME/before"
  for url in 'https://lms.example.edu/mod/quiz/attempt.php?attempt=42' 'https://campus.example.edu/courses/1/quizzes/2' 'https://user:pwd@example.edu/' 'https://example.edu/#token'; do
    cp "$HOME/before" "$cfg"
    run "$OH" portal practice "$url"
    [ "$status" -ne 0 ]
    printf 'portal_practice=%s\n' "$url" >>"$cfg"
    run "$OH" exam practice
    [ "$status" -ne 0 ]
    [[ $output == *"omarchohard portal practice "* && $output != *"$url"* ]]
    [ ! -e "$HOME/chromium.log" ]
  done
  run "$OH" exam org_test
  [ "$status" -ne 0 ]
  run "$OH" exam forms https://example.edu/
  [ "$status" -ne 0 ]
  [ ! -e "$HOME/chromium.log" ]
  cp "$HOME/before" "$cfg"
  "$OH" portal practice https://school.example.edu/home
  "$OH" exam practice
  grep -Fq -- '--new-window https://school.example.edu/home' "$HOME/chromium.log"
}
