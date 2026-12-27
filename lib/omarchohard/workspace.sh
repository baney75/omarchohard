# shellcheck shell=bash
# Optional web apps never claim Office file handlers. The last column lists
# additive bundles. Empty URLs are local school or work settings.
OH_WEB_APPS='gmail|Gmail|https://mail.google.com/|student office google
drive|Google Drive|https://drive.google.com/|student office google teacher
docs|Google Docs|https://docs.google.com/document/|student office google teacher
sheets|Google Sheets|https://docs.google.com/spreadsheets/|student office google teacher
slides|Google Slides|https://docs.google.com/presentation/|student office google teacher
calendar|Google Calendar|https://calendar.google.com/|student office google teacher
meet|Google Meet|https://meet.google.com/|office google teacher
forms|Google Forms|https://docs.google.com/forms/|google teacher
keep|Google Keep|https://keep.google.com/|google
classroom|Google Classroom|https://classroom.google.com/|student google teacher
scholar|Google Scholar|https://scholar.google.com/|student
zotero|Zotero Library|https://www.zotero.org/mylibrary|student
overleaf|Overleaf|https://www.overleaf.com/project|student
zoom|Zoom|https://app.zoom.us/|student office
slack|Slack|https://app.slack.com/|office
notion|Notion|https://www.notion.so/|office
trello|Trello|https://trello.com/|office
canva|Canva|https://www.canva.com/|
github|GitHub|https://github.com/|
turbotax|TurboTax Online (US)|https://myturbotax.intuit.com/|
taxact|TaxAct Online (US)|https://www.taxact.com/|
quickbooks|QuickBooks Online|https://qbo.intuit.com/|
xero|Xero|https://login.xero.com/|
salesforce|Salesforce|https://login.salesforce.com/|
docusign|Docusign|https://apps.docusign.com/|
acrobat|Acrobat online|https://acrobat.adobe.com/|
matlab|MATLAB Online|https://matlab.mathworks.com/|
posit|Posit Cloud|https://posit.cloud/|
colab|Google Colab|https://colab.research.google.com/|
desmos|Desmos Graphing Calculator|https://www.desmos.com/calculator|
onshape|Onshape|https://cad.onshape.com/|
school|School portal||
work|Work portal||
canvas|Canvas||
moodle|Moodle||
blackboard|Blackboard||
exams|Exam support||
practice|Practice information||
loaners|Loaner booking||'
OH_STANDARD_WEB_APPS=$OH_WEB_APPS

oh_org_id() {
  local LC_ALL=C
  [[ $1 =~ ^org_[a-z]{1,24}$ ]]
}

# Only config keys become catalog rows. Resolve URLs separately at launch.
oh_web_catalog() {
  local key slug
  oh_config_load
  OH_WEB_APPS=$OH_STANDARD_WEB_APPS
  for key in "${!OH_CFG[@]}"; do
    [[ $key == portal_org_* ]] || continue
    oh_org_id "${key#portal_}" || continue
    slug=${key#portal_org_}
    OH_WEB_APPS+=$'\n'"${key#portal_}|${slug^} (work)||"
  done
}

oh_web_find() {
  oh_web_catalog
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
  local pattern="^https://(${label}[.])+[a-zA-Z]{2,63}(/(login|sso|my|dashboard|home))?/?$"
  [[ $1 =~ $pattern ]] && return 0
  oh_org_id "${2:-}" || return 1
  local store="^https://(${label}[.])+[a-zA-Z]{2,63}/Citrix/StoreWeb/?$"
  [[ $1 =~ $store ]]
}

oh_web_resolve() {
  [[ -n $web_url ]] && return 0
  web_url=${OH_CFG[portal_$web_id]:-}
  oh_portal_valid "$web_url" "$web_id" || oh_die "Set the official $web_name address with omarchohard portal $web_id https://portal.example.edu/"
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

# One folded corner, distinct outlines that still read without color or text.
oh_web_icon() {
  local glyph color=126151
  case $1 in
  gmail) color=943946 glyph='M13 20H51V46H13Z M13 21L32 35 51 21' ;;
  drive) glyph='M12 45V18H27L32 24H52V46H12Z M13 30H51' ;;
  docs) color=224c89 glyph='M18 13H37L46 22V51H18Z M37 14V23H46 M25 31H39 M25 39H35' ;;
  sheets) glyph='M14 17H50V47H14Z M14 27H50 M14 37H50 M26 18V46 M38 18V46' ;;
  slides) color=8c4215 glyph='M14 16H50V40H14Z M32 40V49 M22 51L32 46 42 51 M26 23L38 28 26 33Z' ;;
  calendar) color=224c89 glyph='M15 20H49V49H15Z M23 14V24 M40 14V24 M15 30H49 M24 39H25 M33 39H34' ;;
  meet) glyph='M12 21H37V44H12Z M37 29L51 22V43L37 36Z' ;;
  forms) color=593757 glyph='M16 17H48V49H16Z M22 26L25 29 30 23 M36 27H42 M23 38H28 M36 38H42' ;;
  keep) color=8c4215 glyph='M26 42Q25 38 21 34A14 14 0 1 1 43 34Q39 38 38 42Z M28 50H36' ;;
  classroom) glyph='M12 36V16H52V39H42 M26 32A6 6 0 1 0 38 32A6 6 0 1 0 26 32 M19 50C19 38 45 38 45 50Z' ;;
  scholar) color=8c4215 glyph='M11 26L32 16 53 26 32 36Z M20 31V43Q32 51 44 43V31 M52 27V42' ;;
  zotero) color=943946 glyph='M14 17H21V48H14Z M30 17V48 M37 20L45 18 52 46 44 48Z' ;;
  overleaf) glyph='M16 45Q10 16 49 15Q49 54 16 45Z M13 50L37 27 M24 39L24 29 M24 39H35' ;;
  zoom) color=224c89 glyph='M14 24A18 18 0 1 1 16 44L12 50 14 38Q11 31 14 24Z M23 26H34V37H23Z M34 31L42 27V37L34 32' ;;
  slack) color=593757 glyph='M26 15L20 49 M43 15L37 49 M15 26H49 M15 38H49' ;;
  notion) color=374151 glyph='M17 14H47V50H17Z M25 40V25L39 40V25' ;;
  trello) color=224c89 glyph='M14 17H50V48H14Z M23 25V39 M32 25V32 M41 25V36' ;;
  canva) color=593757 glyph='M16 41L40 17 48 25 24 49 14 51Z M34 23L42 31 M16 41L24 49' ;;
  github) color=374151 glyph='M23 21L12 32 23 43 M41 21L52 32 41 43 M36 16L28 48' ;;
  turbotax) color=224c89 glyph='M16 15H48V49H16Z M24 24H39 M23 36L29 42 41 30' ;;
  taxact) color=593757 glyph='M18 13H46V51L39 47 32 51 25 47 18 51Z M26 23H38 M26 32H35' ;;
  quickbooks) glyph='M13 17H51V47H13Z M24 17V47 M32 27H43 M32 37H39' ;;
  xero) color=224c89 glyph='M15 32A17 17 0 1 0 49 32A17 17 0 1 0 15 32 M24 32H40 M32 24V40' ;;
  salesforce) color=593757 glyph='M12 50H52 M18 42V36 M30 42V27 M42 42V19 M14 28L42 12H31' ;;
  docusign) color=8c4215 glyph='M12 43Q28 10 27 28L22 45 32 35 35 41 49 28 M13 50H51' ;;
  acrobat) color=943946 glyph='M18 13H36L46 23V51H18Z M36 13V23H46 M25 29H32 M25 36H40 M25 43H35' ;;
  matlab) color=8c4215 glyph='M12 33H52 M32 13V51 M12 33Q22 3 32 33T52 33' ;;
  posit) color=224c89 glyph='M13 14V50H51 M21 39H22 M24 25H25 M32 33H33 M37 19H38 M45 27H46' ;;
  colab) color=593757 glyph='M15 15H49V49H15Z M11 23H19 M11 32H19 M11 41H19 M30 25L24 32 30 39 M39 25L45 32 39 39' ;;
  desmos) glyph='M12 32H52 M32 13V51 M15 16Q32 76 49 16' ;;
  onshape) color=374151 glyph='M32 12L51 22V42L32 52 13 42V22Z M13 22L32 32 51 22 M32 32V52' ;;
  school) color=174644 glyph='M12 26L32 14 52 26Z M19 33V43 M32 33V43 M45 33V43 M13 50H51' ;;
  work) color=174644 glyph='M13 23H51V47H13Z M24 22V15H40V22 M13 33H51 M30 34V37H34V34' ;;
  canvas) color=943946 glyph='M23 18H16V51H48V18H41 M25 13H39V22H25Z M23 35L29 41 41 29' ;;
  moodle) color=8c4215 glyph='M12 18Q22 15 32 22Q42 15 52 18V46Q42 43 32 50Q22 43 12 46Z M32 22V50' ;;
  loaners) color=224c89 glyph='M15 16H49V40H15Z M15 40L10 48H54L49 40 M29 44H35' ;;
  practice) color=8c4215 glyph='M18 13H46V51H18Z M24 24H40 M24 33H35 M24 42H31' ;;
  exams) color=374151 glyph='M16 14H48V50H16Z M23 24H41 M23 32H33 M24 41L29 46L41 34' ;;
  org_*) color=224c89 glyph='M12 21H52V49H12Z M24 21V15H40V21 M12 31L32 36L52 31 M32 33V40' ;;
  blackboard) color=374151 glyph='M13 16H51V43H13Z M20 43L17 51 M44 43L47 51 M20 26H36 M20 34H30' ;;
  esac
  printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" rx="14" fill="#%s"/><path d="M42 0h8q14 0 14 14v8Z" fill="#76dfbf"/><path d="%s" fill="none" stroke="white" stroke-width="3.5" stroke-linecap="round" stroke-linejoin="round"/></svg>\n' "$color" "$glyph"
}

oh_web_sync() {
  oh_web_catalog
  local bin=$1 file tmp icon web_id web_name web_url web_groups
  mkdir -p "$OH_APPS_DIR" "$OH_ICON_DIR/scalable/apps"
  while IFS='|' read -r web_id web_name web_url web_groups; do
    file=$OH_APPS_DIR/omarchohard-$web_id.desktop
    icon=$OH_ICON_DIR/scalable/apps/omarchohard-$web_id.svg
    if ! oh_web_enabled "$web_id"; then
      if [[ -f $file ]] && grep -Fxq "Keywords=Omarchohard;$web_id;" "$file"; then rm -f -- "$file"; fi
      if [[ -f $icon && ! -e $file ]]; then rm -f -- "$icon"; fi
      continue
    fi
    oh_web_resolve
    tmp=$(mktemp "$OH_ICON_DIR/scalable/apps/.oh.XXXXXX")
    oh_web_icon "$web_id" >"$tmp"
    mv -fT "$tmp" "$icon"
    tmp=$(mktemp "$OH_APPS_DIR/.omarchohard.XXXXXX")
    oh_web_entry "$bin" >"$tmp"
    mv -fT "$tmp" "$file"
  done <<<"$OH_WEB_APPS"
  # An apps-only install must never trigger Office's handler registration.
  if [[ -n ${OH_CFG[workspace]:-} ]]; then
    mkdir -p "$OH_STATE_DIR"
    oh_version >"$OH_WEB_STAMP"
  else
    rm -f -- "$OH_WEB_STAMP"
  fi
}

oh_web_doctor() {
  oh_web_catalog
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
  oh_web_catalog
  local action=$1 key match ids=, out='' web_id web_name web_url web_groups
  shift
  for key in "$@"; do
    [[ $key =~ ^[a-z]+$ ]] || oh_org_id "$key" || oh_die "use a single app or bundle name per argument"
    if [[ $action == remove && $key == teacher ]]; then
      oh_die "Keep shared tools by removing individual apps. See omarchohard apps, then run omarchohard remove forms meet, for example."
    fi
    match=''
    while IFS='|' read -r web_id web_name web_url web_groups; do
      [[ $key == "$web_id" || " $web_groups " == *" $key "* ]] || continue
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
  [[ $action == repair ]] || oh_config_set workspace "$out"
  oh_web_sync "$(oh_bin_path)"
  oh_refresh_desktop_db
  oh_ok "School and work apps: ${out:-none}"
}

oh_portal() {
  local web_id web_name web_url web_groups
  [[ $# == 2 ]] && { oh_org_id "$1" || { oh_web_find "$1" && [[ -z $web_url ]]; }; } ||
    oh_die "usage: omarchohard portal school|work|exams|practice|loaners|canvas|moodle|blackboard|org_NAME HTTPS_URL"
  oh_portal_valid "$2" "$1" || oh_die "Use the HTTPS site root or /login, /sso, /my, /dashboard or /home. Never paste a temporary link."
  oh_config_load
  oh_config_set "portal_$1" "$2"
  oh_web_change add "$1"
}

oh_apps_menu() {
  oh_web_catalog
  local web_id web_name web_url web_groups label mark result
  local -a choices=("Student bundle" "Office bundle" "Google bundle") picked=()
  local -A ids=(["Student bundle"]=student ["Office bundle"]=office ["Google bundle"]=google ["Teacher bundle"]=teacher)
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
      [[ -n $web_url || -n ${OH_CFG[portal_$web_id]:-} ]] || continue
      label=$web_name
      [[ $mark == + ]] && label+=" (installed)"
      choices+=("$label")
      ids[$label]=$web_id
    else
      [[ -n $web_url ]] || web_groups="portal"
      printf '%s %-12s %-19s %s\n' "$mark" "$web_id" "$web_name" "$web_groups"
    fi
  done <<<"$OH_WEB_APPS"
  if [[ ${1:-} == pick ]]; then
    # Preserve existing numeric choices for scripted terminal users.
    choices+=("Teacher bundle")
    oh_ui_interactive || oh_die "Use a terminal or run omarchohard add student"
    oh_ui_open
    result=$(OH_PICK_SELECTED='' oh_ui_pick "Add apps to your launcher" "${choices[@]}") || return 1
    while IFS= read -r label; do [[ -z $label ]] || picked+=("${ids[$label]}"); done <<<"$result"
    ((${#picked[@]})) || return 0
    oh_web_change add "${picked[@]}"
  else
    oh_say "Run omarchohard apps pick or omarchohard add student. Other bundles include teacher, office and google. + means installed."
    oh_say "For your own portal, run omarchohard portal school https://portal.example.edu/"
  fi
}

oh_new() {
  oh_config_load
  case ${1:-} in
  doc | docs) oh_app_window https://docs.new/ 0 login ;;
  sheet | sheets) oh_app_window https://sheets.new/ 0 login ;;
  slide | slides) oh_app_window https://slides.new/ 0 login ;;
  *) oh_die "usage: omarchohard new doc|sheet|slides" ;;
  esac
}
