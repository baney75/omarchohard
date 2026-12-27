#!/usr/bin/env bats
load test_helper

setup() {
  oh_sandbox
  cfg=$XDG_CONFIG_HOME/omarchohard/config
  printf 'profile=isolated\nemail=private@example.org\nchannel=nightly\n' >>"$cfg"
  export OMARCHOHARD_DRY_RUN=1
}

@test "everyday apps launch without installation or a Microsoft sign-in hint" {
  cp "$cfg" "$HOME/before"
  while read -r id url; do
    run "$OH" launch "$id"
    [ "$status" -eq 0 ]
    [[ $output == *--profile-directory=Omarchohard*"--new-window $url" ]]
    [[ $output != *--app=* && $output != *private* && $output != *login_hint* ]]
  done <<'URLS'
turbotax https://myturbotax.intuit.com/
taxact https://www.taxact.com/
quickbooks https://qbo.intuit.com/
xero https://login.xero.com/
salesforce https://login.salesforce.com/
docusign https://apps.docusign.com/
acrobat https://acrobat.adobe.com/
matlab https://matlab.mathworks.com/
posit https://posit.cloud/
colab https://colab.research.google.com/
desmos https://www.desmos.com/calculator
onshape https://cad.onshape.com/
URLS
  cmp "$HOME/before" "$cfg"
  [ ! -e "$MIMEAPPS" ] && [ ! -e "$APPS/omarchohard-turbotax.desktop" ]
}

@test "the picker and pins preserve personal settings and use rollback-compatible public URLs" {
  unset OMARCHOHARD_DRY_RUN
  "$OH" add docs
  cp "$cfg" "$HOME/before"
  export OMARCHOHARD_NO_GUM=1 OMARCHOHARD_TTY="$HOME/answers"
  : >"$OMARCHOHARD_TTY"
  run "$OH" apps pick
  [[ $output =~ ([0-9]+)\)\ TurboTax\ Online ]]
  echo "${BASH_REMATCH[1]}" >"$OMARCHOHARD_TTY"
  "$OH" apps pick
  file=$APPS/omarchohard-turbotax.desktop
  grep -Eq '^Exec=.* open "?https://myturbotax.intuit.com/"?$' "$file"
  cp "$file" "$HOME/pin"
  ids=(turbotax taxact quickbooks xero salesforce docusign acrobat matlab posit colab desmos onshape)
  "$OH" add "${ids[@]}"
  "$OH" add "${ids[@]}"
  for id in "${ids[@]}"; do
    desktop-file-validate "$APPS/omarchohard-$id.desktop"
    icon=$XDG_DATA_HOME/icons/hicolor/scalable/apps/omarchohard-$id.svg
    grep -Eq '<path d="M[0-9][^"]+" fill="none" stroke="white"' "$icon"
  done
  rm "$file"
  "$OH" apps repair
  cmp "$file" "$HOME/pin"
  "$OH" remove "${ids[@]}"
  cmp "$cfg" "$HOME/before"
  [ ! -e "$file" ] && [ ! -e "$MIMEAPPS" ] && [ ! -e "$HOME/chromium.log" ]
}

@test "single HTTPS shortcuts skip heavyweight modules and keep the link and refresh policy" {
  root=$HOME/minimal
  mkdir -p "$root/lib/omarchohard"
  cp "$OH_REPO_ROOT"/lib/omarchohard/{common,browser,integrate,open,workspace}.sh "$root/lib/omarchohard/"
  export OMARCHOHARD_ROOT=$root
  printf 'open_with=native\nportal_work=https://work.office.com/\n' >>"$cfg"
  for url in https://myturbotax.intuit.com/ https://work.office.com/; do
    run "$OH" open "$url"
    [ "$status" -eq 0 ]
    [[ $output == *"--new-window $url" ]]
  done
  run "$OH" open https://word.cloud.microsoft/
  [ "$status" -eq 0 ]
  [[ $output == *--app=https://word.cloud.microsoft/ ]]
  unset OMARCHOHARD_ROOT OMARCHOHARD_DRY_RUN
  "$OH" add turbotax
  rm "$APPS/omarchohard-turbotax.desktop"
  echo old >"$XDG_STATE_HOME/omarchohard/workspace-installed"
  OMARCHOHARD_DRY_RUN=1 "$OH" open https://myturbotax.intuit.com/
  [ -f "$APPS/omarchohard-turbotax.desktop" ]
}

@test "installed apps use one literal desktop ID with no implicit fallback or user commands" {
  cp "$cfg" "$HOME/before"
  # shellcheck disable=SC2016 # Expand fixture arguments in the child.
  stub gtk-launch 'printf "%s\n" "$@" >"$HOME/gtk"; [ "$2" != Missing.desktop ]'
  run "$OH" launch --installed org.example.Lab
  [ "$status" -eq 0 ]
  [[ $output == *"gtk-launch -- org.example.Lab.desktop" ]]
  [ ! -e "$HOME/gtk" ]
  unset OMARCHOHARD_DRY_RUN
  # shellcheck disable=SC2016 # Pass literal command syntax to the validator.
  for bad in '' ../local /tmp/file.desktop 'x;touch BAD' '$(id)' '-h' 'https://example.org' '..' 'app arg' $'x\nExec=env'; do
    run "$OH" launch --installed "$bad"
    [ "$status" -ne 0 ]
  done
  run "$OH" launch --installed Editor another
  [ "$status" -ne 0 ] && [ ! -e "$HOME/gtk" ]
  run "$OH" launch --installed Missing
  [ "$status" -ne 0 ] && [[ $output == *"Could not open"* ]]
  "$OH" launch --installed org.example.desktop.desktop
  [ "$(cat "$HOME/gtk")" = $'--\norg.example.desktop.desktop' ]
  "$OH" launch --installed org.example.Lab.desktop
  [ "$(cat "$HOME/gtk")" = $'--\norg.example.Lab.desktop' ]
  cmp "$HOME/before" "$cfg"
  [ ! -e "$HOME/chromium.log" ] && [ ! -e "$MIMEAPPS" ]
}

@test "mixed selections keep both the browser destination and the OneDrive document route" {
  mkdir -p "$HOME/OneDrive"
  printf 'onedrive_client=rclone\nonedrive_web_root=https://example.sharepoint.com/Documents\n' >>"$cfg"
  touch "$HOME/OneDrive/Lab.docx"
  run "$OH" open https://matlab.mathworks.com/ "$HOME/OneDrive/Lab.docx"
  [ "$status" -eq 0 ]
  [[ $output == *"--new-window https://matlab.mathworks.com/"*"https://example.sharepoint.com/Documents/Lab.docx"* ]]
}
