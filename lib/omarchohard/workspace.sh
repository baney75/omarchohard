# shellcheck shell=bash
# Optional web apps never claim Office file handlers. The last column lists
# additive bundles. Empty URLs are local school or work settings.
OH_WEB_APPS='gmail|Gmail|https://mail.google.com/|student office google
drive|Google Drive|https://drive.google.com/|student office google
docs|Google Docs|https://docs.google.com/document/|student office google
sheets|Google Sheets|https://docs.google.com/spreadsheets/|student office google
slides|Google Slides|https://docs.google.com/presentation/|student office google
calendar|Google Calendar|https://calendar.google.com/|student office google
meet|Google Meet|https://meet.google.com/|office google
forms|Google Forms|https://docs.google.com/forms/|google
keep|Google Keep|https://keep.google.com/|google
classroom|Google Classroom|https://classroom.google.com/|student google
scholar|Google Scholar|https://scholar.google.com/|student
zotero|Zotero Library|https://www.zotero.org/mylibrary|student
overleaf|Overleaf|https://www.overleaf.com/project|student
zoom|Zoom|https://app.zoom.us/|student office
slack|Slack|https://app.slack.com/|office
notion|Notion|https://www.notion.so/|office
trello|Trello|https://trello.com/|office
canva|Canva|https://www.canva.com/|
github|GitHub|https://github.com/|
school|School portal||
work|Work portal||
canvas|Canvas||
moodle|Moodle||
blackboard|Blackboard||'

oh_web_find() {
  local row
  while IFS= read -r row; do
    [[ ${row%%|*} == "$1" ]] || continue
    IFS='|' read -r web_id web_name web_url web_groups <<<"$row"
    return 0
  done <<<"$OH_WEB_APPS"
  return 1
}

# Accept a home page, never a copied SSO callback or an argument to Exec.
oh_portal_valid() {
  local LC_ALL=C label='[a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?'
  local pattern="^https://(${label}[.])+[a-zA-Z]{2,63}(/[a-zA-Z0-9._/-]*)?$"
  [[ $1 =~ $pattern && $1 != */../* && $1 != */.. ]]
}

oh_web_resolve() {
  [[ -n $web_url ]] && return 0
  web_url=${OH_CFG[portal_$web_id]:-}
  oh_portal_valid "$web_url" || oh_die "Set the official $web_name address with omarchohard portal $web_id https://portal.example.edu/"
}

oh_web_enabled() { [[ ,${OH_CFG[workspace]:-}, == *",$1,"* ]]; }

# A plain open URL also works with 0.3.0 after a rollback. Never put a
# user-supplied title, a login hint, or a command from a portal in this file.
oh_web_entry() {
  local bin=$1
  oh_require_line "$bin" "the launcher path"
  printf '[Desktop Entry]\nType=Application\nName=%s\n' "$web_name"
  printf 'Exec=%s open %s\n' "$(oh_desktop_exec_arg "$bin")" "$(oh_desktop_exec_arg "$web_url")"
  printf 'Icon=omarchohard-%s\nTerminal=false\nCategories=Office;\nKeywords=Omarchohard;%s;\n' "$web_id" "$web_id"
}

oh_web_sync() {
  local bin=$1 file tmp icon web_id web_name web_url web_groups color letters
  mkdir -p "$OH_APPS_DIR" "$OH_ICON_DIR/scalable/apps"
  while IFS='|' read -r web_id web_name web_url web_groups; do
    file=$OH_APPS_DIR/omarchohard-$web_id.desktop
    icon=$OH_ICON_DIR/scalable/apps/omarchohard-$web_id.svg
    if ! oh_web_enabled "$web_id"; then
      if [[ -f $file ]] && grep -Fxq "Keywords=Omarchohard;$web_id;" "$file"; then rm -f -- "$file" "$icon"; fi
      continue
    fi
    oh_web_resolve
    # Separate names and colors even in a dock with no text labels.
    case $web_id in
    school | work | canvas | moodle | blackboard) color=174644 ;;
    docs | zoom | trello | calendar | forms) color=224c89 ;;
    slides | keep | scholar | zotero) color=8c4215 ;;
    slack | gmail | notion | github) color=593757 ;;
    *) color=126151 ;;
    esac
    letters=${web_id:0:2}
    tmp=$(mktemp "$OH_ICON_DIR/scalable/apps/.oh.XXXXXX")
    printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="14" fill="#%s"/><path d="M42 0h8q14 0 14 14v8Z" fill="#76dfbf"/><text x="32" y="43" font-family="sans-serif" font-size="28" font-weight="bold" text-anchor="middle" fill="white">%s</text></svg>\n' "$color" "${letters^}" >"$tmp"
    mv -fT "$tmp" "$icon"
    tmp=$(mktemp "$OH_APPS_DIR/.omarchohard.XXXXXX")
    oh_web_entry "$bin" >"$tmp"
    mv -fT "$tmp" "$file"
    # Uninstall covers these names. Keep the Office manifest absent on a
    # web-only install so updating cannot opt a user into Office handlers.
  done <<<"$OH_WEB_APPS"
}

oh_web_doctor() {
  local bin file web_id web_name web_url web_groups
  [[ -n ${OH_CFG[workspace]:-} ]] || return 0
  bin=$(oh_bin_path)
  while IFS='|' read -r web_id web_name web_url web_groups; do
    oh_web_enabled "$web_id" || continue
    file=$OH_APPS_DIR/omarchohard-$web_id.desktop
    if [[ -s $OH_ICON_DIR/scalable/apps/omarchohard-$web_id.svg ]] &&
      (oh_web_resolve && oh_web_entry "$bin") 2>/dev/null | cmp -s - "$file"; then
      oh_doc ok "$web_name" "launcher"
    else
      oh_doc fail "$web_name" "check your portal address or rerun omarchohard apps repair"
    fi
  done <<<"$OH_WEB_APPS"
}

oh_web_change() {
  local action=$1 key match ids=, out='' web_id web_name web_url web_groups
  shift
  oh_config_load
  for key in "$@"; do
    [[ $key =~ ^[a-z]+$ ]] || oh_die "use a single app or bundle name per argument"
    match=''
    while IFS='|' read -r web_id web_name web_url web_groups; do
      [[ $key == "$web_id" || " $web_groups " == *" $key "** ]] || continue
      ids+=$web_id,
      match=1
    done <<<"$OH_WEB_APPS"
    [[ -n $match ]] || oh_die "unknown app or bundle '$key'. See omarchohard apps"
  done
  while IFS='|' read -r web_id web_name web_url web_groups; do
    if [[ $ids == *",$web_id,"* ]]; then
      [[ $action == remove ]] && continue
    else
      oh_web_enabled "$web_id" || continue
    fi
    oh_web_resolve
    out+=${out:+,}$web_id
  done <<<"$OH_WEB_APPS"
  oh_config_set workspace "$out"
  oh_web_sync "$(oh_bin_path)"
  oh_refresh_desktop_db
  oh_ok "School and work apps: ${out:-none}"
}

oh_portal() {
  local web_id web_name web_url web_groups
  [[ $# == 2 ]] && oh_web_find "$1" && [[ -z $web_url ]] ||
    oh_die "usage: omarchohard portal school|work|canvas|moodle|blackboard HTTPS_URL"
  oh_portal_valid "$2" || oh_die "Use an HTTPS home page without credentials, query or fragment"
  oh_config_load
  oh_config_set "portal_$1" "$2"
  oh_web_change add "$1"
}

oh_apps_menu() {
  local web_id web_name web_url web_groups label mark result
  local -a choices=() picked=()
  oh_config_load
  case ${1:-list} in
  repair)
    oh_web_change repair; return
    ;;
  list | pick) ;;
  *) oh_die "usage: omarchohard apps [list|pick|repair]" ;;
  esac
  while IFS='|' read -r web_id web_name web_url web_groups; do
    mark=' '
    oh_web_enabled "$web_id" && mark='+'
    if [[ ${1:-} == pick ]]; then
      [[ -n $web_url || -n ${OH_CFG[portal_$web_id]:-} ]] && choices+=("$web_id  $web_name")
    else
      [[ -n $web_url ]] || web_groups="portal"
      printf '%s %-12s %-19s %s\n' "$mark" "$web_id" "$web_name" "$web_groups"
    fi
  done <<<"$OH_WEB_APPS"
  if [[ ${1:-} == pick ]]; then
    oh_ui_interactive || oh_die "Use a terminal or run omarchohard add student, office or google"
    oh_ui_open
    result=$(OH_PICK_SELECTED='' oh_ui_pick "Add apps to your launcher" "${choices[@]}") || return 1
    while IFS= read -r label; do [[ -z $label ]] || picked+=("${label%% *}"); done <<<"$result"
    ((${#picked[@]})) || return 0
    oh_web_change add "${picked[@]}"
  else
    oh_say "Run omarchohard apps pick or omarchohard add student, office or google. + means installed."
    oh_say "For your own portal, run omarchohard portal school https://portal.example.edu/"
  fi
}

oh_new() {
  oh_config_load
  case ${1:-} in
  doc | docs) oh_app_window https://docs.new/ ;;
  sheet | sheets) oh_app_window https://sheets.new/ ;;
  slide | slides) oh_app_window https://slides.new/ ;;
  *) oh_die "usage: omarchohard new doc|sheet|slides" ;;
  esac
}
