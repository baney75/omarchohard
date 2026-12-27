#!/usr/bin/env bats
# Routing of files, web links and URL schemes. Dry run: commands are printed,
# nothing is launched.

load test_helper

WEB_ROOT=https://contoso-my.sharepoint.com/personal/me_contoso_com/Documents

setup() {
  oh_sandbox
  export OMARCHOHARD_DRY_RUN=1
}

with_onedrive() {
  mkdir -p "$HOME/OneDrive"
  cat >>"$XDG_CONFIG_HOME/omarchohard/config" <<CONF
onedrive_client=rclone
onedrive_dir=$HOME/OneDrive
onedrive_web_root=$WEB_ROOT
CONF
}

# The --app=URL argument of the last browser command in $output, unquoted.
app_url() {
  grep -o -- '--app=[^ ]*' <<<"$output" | tail -n1 | sed 's/^--app=//; s/\\//g'
}

@test "xdg-open routes .docx, .xlsx and .pptx to Word, Excel and PowerPoint" {
  oh_install_quiet
  run xdg-open "$FIXTURES/test.docx"
  [ "$status" -eq 0 ]
  [ "$(app_url)" = https://word.cloud.microsoft/ ]
  run xdg-open "$FIXTURES/test.xlsx"
  [ "$status" -eq 0 ]
  [ "$(app_url)" = https://excel.cloud.microsoft/ ]
  run xdg-open "$FIXTURES/test.pptx"
  [ "$status" -eq 0 ]
  [ "$(app_url)" = https://powerpoint.cloud.microsoft/ ]
}

@test "xdg-open of a fixture inside OneDrive opens it in place" {
  oh_install_quiet
  with_onedrive
  cp "$FIXTURES/test.xlsx" "$HOME/OneDrive/Budget.xlsx"
  run xdg-open "$HOME/OneDrive/Budget.xlsx"
  [ "$status" -eq 0 ]
  [ "$(app_url)" = "$WEB_ROOT/Budget.xlsx?web=1" ]
}

@test "mailto maps to an Outlook compose link" {
  oh_install_quiet
  run xdg-open 'mailto:ada@example.com?subject=Hi%20there&body=See%20you'
  [ "$status" -eq 0 ]
  [ "$(app_url)" = 'https://outlook.office.com/mail/deeplink/compose?to=ada@example.com&subject=Hi%20there&body=See%20you' ]
  run "$OH" open 'mailto:bob@example.com'
  [ "$(app_url)" = 'https://outlook.office.com/mail/deeplink/compose?to=bob@example.com' ]
}

@test "msteams links map to teams.microsoft.com" {
  oh_install_quiet
  run xdg-open 'msteams:/l/meetup-join/19%3ameeting_abc%40thread.v2/0'
  [ "$status" -eq 0 ]
  [ "$(app_url)" = 'https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc%40thread.v2/0' ]
  run "$OH" open 'msteams://teams.microsoft.com/l/chat/0/0?users=ada@example.com'
  [ "$(app_url)" = 'https://teams.microsoft.com/l/chat/0/0?users=ada@example.com' ]
}

@test "ms-word, ms-excel and ms-powerpoint ofe links open the document's web address" {
  oh_install_quiet
  run xdg-open 'ms-word:ofe|u|https://contoso.sharepoint.com/sites/team/Shared%20Documents/Plan.docx'
  [ "$status" -eq 0 ]
  [ "$(app_url)" = 'https://contoso.sharepoint.com/sites/team/Shared%20Documents/Plan.docx' ]
  run "$OH" open 'ms-excel:ofv|u|https://contoso.sharepoint.com/b.xlsx'
  [ "$(app_url)" = 'https://contoso.sharepoint.com/b.xlsx' ]
  run "$OH" open 'ms-powerpoint:ofe|u|https://contoso.sharepoint.com/c.pptx'
  [ "$(app_url)" = 'https://contoso.sharepoint.com/c.pptx' ]
}

@test "an Office link that is not https is refused" {
  run "$OH" open 'ms-word:ofe|u|file:///etc/passwd'
  [ "$status" -eq 1 ]
  [[ $output == *"unsupported Office link"* ]]
}

@test "OneDrive in-place address encodes space, # and e-acute" {
  with_onedrive
  mkdir -p "$HOME/OneDrive/My Docs #1"
  cp "$FIXTURES/test.docx" "$HOME/OneDrive/My Docs #1/résumé.docx"
  run "$OH" open "$HOME/OneDrive/My Docs #1/résumé.docx"
  [ "$status" -eq 0 ]
  [ "$(app_url)" = "$WEB_ROOT/My%20Docs%20%231/r%C3%A9sum%C3%A9.docx?web=1" ]
}

@test "a file outside OneDrive is copied into OneDrive/Omarchohard (dry run)" {
  with_onedrive
  mkdir -p "$HOME/Downloads"
  cp "$FIXTURES/test.pptx" "$HOME/Downloads/Talk Notes.pptx"
  run "$OH" open "$HOME/Downloads/Talk Notes.pptx"
  [ "$status" -eq 0 ]
  [[ $output == *"would copy: $HOME/Downloads/Talk Notes.pptx -> $HOME/OneDrive/Omarchohard/Talk Notes.pptx"* ]]
  [ "$(app_url)" = "$WEB_ROOT/Omarchohard/Talk%20Notes.pptx?web=1" ]
  # Dry run copies nothing.
  [ ! -e "$HOME/OneDrive/Omarchohard" ]
}

@test "a real outside-file copy leaves the original untouched and avoids clobbering" {
  unset OMARCHOHARD_DRY_RUN
  with_onedrive
  stub rclone 'exit 0'
  mkdir -p "$HOME/Downloads" "$HOME/OneDrive/Omarchohard"
  cp "$FIXTURES/test.docx" "$HOME/Downloads/Report.docx"
  printf 'different\n' >"$HOME/OneDrive/Omarchohard/Report.docx"
  before=$(sha256sum <"$HOME/Downloads/Report.docx")
  run "$OH" open "$HOME/Downloads/Report.docx"
  [ "$status" -eq 0 ]
  [ "$(sha256sum <"$HOME/Downloads/Report.docx")" = "$before" ]
  cmp "$HOME/Downloads/Report.docx" "$HOME/OneDrive/Omarchohard/Report (1).docx"
  [ "$(cat "$HOME/OneDrive/Omarchohard/Report.docx")" = different ]
  # The stub browser was started with the copy's address.
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    [ -s "$HOME/chromium.log" ] && break
    sleep 0.2
  done
  grep -qF -- "--app=$WEB_ROOT/Omarchohard/Report%20%281%29.docx?web=1" "$HOME/chromium.log"
}

@test "without OneDrive set up, a local file opens the app and says how to fix it" {
  run "$OH" open "$FIXTURES/test.docx"
  [ "$status" -eq 0 ]
  [[ $output == *"omarchohard onedrive setup"* ]]
  [ "$(app_url)" = https://word.cloud.microsoft/ ]
}

@test "template, slideshow and csv files route to their app by extension" {
  : >"$BATS_TEST_TMPDIR/Pitch.potm"
  : >"$BATS_TEST_TMPDIR/Show.ppsm"
  : >"$BATS_TEST_TMPDIR/Memo.dot"
  : >"$BATS_TEST_TMPDIR/Plan.xltm"
  : >"$BATS_TEST_TMPDIR/Sales.csv"
  run "$OH" open "$BATS_TEST_TMPDIR/Pitch.potm"
  [ "$(app_url)" = https://powerpoint.cloud.microsoft/ ]
  run "$OH" open "$BATS_TEST_TMPDIR/Show.ppsm"
  [ "$(app_url)" = https://powerpoint.cloud.microsoft/ ]
  run "$OH" open "$BATS_TEST_TMPDIR/Memo.dot"
  [ "$(app_url)" = https://word.cloud.microsoft/ ]
  run "$OH" open "$BATS_TEST_TMPDIR/Plan.xltm"
  [ "$(app_url)" = https://excel.cloud.microsoft/ ]
  run "$OH" open "$BATS_TEST_TMPDIR/Sales.csv"
  [ "$status" -eq 0 ]
  [ "$(app_url)" = https://excel.cloud.microsoft/ ]
}

@test "file:// URIs are decoded before routing" {
  with_onedrive
  mkdir -p "$HOME/OneDrive/A B"
  cp "$FIXTURES/test.xlsx" "$HOME/OneDrive/A B/x.xlsx"
  run "$OH" open "file://$HOME/OneDrive/A%20B/x.xlsx"
  [ "$status" -eq 0 ]
  [ "$(app_url)" = "$WEB_ROOT/A%20B/x.xlsx?web=1" ]
}

@test "launch uses the test-only browser flags hook" {
  OMARCHOHARD_BROWSER_FLAGS='--no-sandbox --ozone-platform=wayland' run "$OH" launch teams
  [ "$status" -eq 0 ]
  [[ $output == *"--no-sandbox --ozone-platform=wayland --no-first-run"*"--app=https://teams.cloud.microsoft/"* ]]
}

@test "every web app opens in the same browser profile, so one sign-in covers them all" {
  local ids id
  ids=$("$OH" launch notepad 2>&1 | sed -n 's/.*Apps: //p')
  [ "$(wc -w <<<"$ids")" -ge 6 ]
  for profile in shared isolated; do
    [ "$profile" = shared ] || printf 'profile=isolated\n' >>"$XDG_CONFIG_HOME/omarchohard/config"
    for id in $ids; do
      run "$OH" launch "$id"
      [ "$status" -eq 0 ]
      [[ $output == *--app=https://* ]]
      printf '%s\n' "${output%% --app=*}"
    done >"$BATS_TEST_TMPDIR/$profile"
    [ "$(sort -u "$BATS_TEST_TMPDIR/$profile" | wc -l)" -eq 1 ]
  done
  [ "$(grep -c user-data-dir "$BATS_TEST_TMPDIR/shared")" -eq 0 ]
  grep -qF -- "--user-data-dir=$XDG_DATA_HOME/omarchohard/browser" "$BATS_TEST_TMPDIR/isolated"
}

@test "launch of an unknown app fails with the app list" {
  run "$OH" launch notepad
  [ "$status" -eq 1 ]
  [[ $output == *"unknown app 'notepad'"*word* ]]
}

@test "Office links to hosts outside Microsoft 365 are refused and open nothing" {
  unset OMARCHOHARD_DRY_RUN
  oh_install_quiet
  for uri in \
    'ms-word:ofe|u|https://login-microsoftonline.evil.example/' \
    'ms-excel:ofv|u|https://evil.example/x.xlsx' \
    'ms-powerpoint:ofe|u|https://evil.example/x.sharepoint.com' \
    'onenote:https://evil.example/notebook' \
    'ms-word:ofe|u|https://user@contoso.sharepoint.com.evil.example/' \
    'ms-word:ofe|u|https://contoso.sharepoint.com.evil.example/' \
    'ms-word:ofe|u|https://contoso.sharepoint.com@evil.example/' \
    'ms-word:ofe|u|https://user@contoso.sharepoint.com/' \
    'ms-word:ofe|u|https://evil.example\x.sharepoint.com/' \
    'ms-excel:ofe|u|https://evilsharepoint.com/b.xlsx'; do
    run "$OH" open "$uri"
    [ "$status" -eq 1 ] || {
      echo "not refused: $uri"
      false
    }
    [[ $output == *"unsupported Office link"* ]]
  done
  run xdg-open 'ms-word:ofe|u|https://evil.example/'
  sleep 0.5
  [ ! -e "$HOME/chromium.log" ]
}

@test "Office links to Microsoft 365 hosts open, OneNote links included" {
  oh_install_quiet
  run "$OH" open 'ms-word:ofe|u|https://contoso.sharepoint.com:443/sites/a/Plan.docx'
  [ "$status" -eq 0 ]
  [ "$(app_url)" = 'https://contoso.sharepoint.com:443/sites/a/Plan.docx' ]
  run xdg-open 'onenote:https://contoso.sharepoint.com/sites/team/SiteAssets/Notebook'
  [ "$status" -eq 0 ]
  [ "$(app_url)" = 'https://contoso.sharepoint.com/sites/team/SiteAssets/Notebook' ]
  run "$OH" open 'ms-excel:ofv|u|https://onedrive.live.com/edit?id=1'
  [ "$(app_url)" = 'https://onedrive.live.com/edit?id=1' ]
  run "$OH" open 'ms-powerpoint:ofe|u|https://1drv.ms/p/abc'
  [ "$(app_url)" = 'https://1drv.ms/p/abc' ]
}

@test "with desktop Office preferred, an Office link still opens its document in the web app" {
  # shellcheck disable=SC2016
  stub winapps 'printf "%s\n" "$*" >>"$HOME/winapps.log"'
  mkdir -p "$XDG_CONFIG_HOME/winapps" "$XDG_DATA_HOME/omarchohard/vm"
  : >"$XDG_CONFIG_HOME/winapps/winapps.conf"
  : >"$XDG_DATA_HOME/omarchohard/vm/compose.yaml"
  printf 'open_with=desktop\n' >>"$XDG_CONFIG_HOME/omarchohard/config"
  run "$OH" open 'ms-word:ofe|u|https://contoso.sharepoint.com/Plan.docx'
  [ "$status" -eq 0 ]
  [ "$(app_url)" = 'https://contoso.sharepoint.com/Plan.docx' ]
  [[ $output != *winapps* ]]
}

@test "launch falls back to focuswindow when Hyprland rejects hl.dsp.focus" {
  unset OMARCHOHARD_DRY_RUN
  # shellcheck disable=SC2016
  stub hyprctl 'printf "%s\n" "$*" >>"$HOME/hyprctl.log"
case "$1" in
clients) echo "[{\"class\":\"chrome-word.cloud.microsoft__-Default\",\"address\":\"0xabc\"}]" ;;
dispatch) case "$2" in hl.dsp.*) echo "error: unknown dispatcher" ;; *) echo ok ;; esac ;;
esac'
  run "$OH" launch word
  [ "$status" -eq 0 ]
  grep -qx 'dispatch focuswindow address:0xabc' "$HOME/hyprctl.log"
  sleep 0.3
  [ ! -e "$HOME/chromium.log" ]
}

@test "web launcher skips unused modules and still focuses the isolated profile" {
  local root=$BATS_TEST_TMPDIR/minimal
  mkdir -p "$root/lib/omarchohard"
  cp "$OH_REPO_ROOT"/lib/omarchohard/{common,apps,browser,integrate,open}.sh "$root/lib/omarchohard/"
  printf 'profile=isolated\n' >>"$XDG_CONFIG_HOME/omarchohard/config"
  export OMARCHOHARD_ROOT=$root
  run "$OH" open --app word
  [ "$status" = 0 ]
  [[ $output == *--profile-directory=Omarchohard* ]]
  [ "$(app_url)" = https://word.cloud.microsoft/ ]
  stub hyprctl 'echo "[{\"class\":\"chrome-word.cloud.microsoft__-Omarchohard\",\"address\":\"0xabc\"}]"'
  run "$OH" open --app word
  [ "$status" = 0 ]
  [[ $output == *address:0xabc* && $output != *--app=* ]]
}
