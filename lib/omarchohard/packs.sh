# shellcheck shell=bash
# A pack is data only. Derive every prompt and every action from one snapshot.
oh_pack_read() {
  local file=$1
  [[ -f $file ]] || oh_die "Choose a local JSON file."
  # Reject duplicate keys before a JSON decoder can discard earlier values.
  /usr/bin/python3 -I -S - "$file" 2>/dev/null <<'PACK'
import json, re, sys

def unique(pairs):
    obj = dict(pairs)
    if len(obj) != len(pairs):
        raise ValueError
    return obj

def field(value, pattern):
    if not isinstance(value, str) or not re.fullmatch(pattern, value):
        raise ValueError
    return value

with open(sys.argv[1], "rb") as source:
    data = source.read(65537)
if len(data) > 65536:
    raise ValueError
pack = json.loads(data.decode("utf-8"), object_pairs_hook=unique)
if not isinstance(pack, dict) or pack.pop("format") != "omarchohard-apps-v1":
    raise ValueError
if pack.keys() - {"apps", "packages", "portals"}:
    raise ValueError
for kind, pattern in (("app", "[a-z]{1,32}"), ("portal", "[a-z_]{1,32}"),
                      ("package", "[a-z0-9][a-z0-9+._-]{0,63}")):
    entries = pack.get(kind + "s", [])
    if not isinstance(entries, list) or len(entries) > 64:
        raise ValueError
    seen = set()
    for entry in entries:
        suffix = ""
        if kind == "portal":
            if not isinstance(entry, dict) or entry.keys() != {"id", "url"}:
                raise ValueError
            suffix = "|" + field(entry["url"], "https://[A-Za-z0-9./-]{1,247}")
            entry = entry["id"]
        name = field(entry, pattern)
        if name in seen:
            raise ValueError
        seen.add(name)
        print(kind + "|" + name + suffix)
PACK
}

oh_pack_export() {
  local web_id web_name web_url web_groups
  [[ $# == 0 || ($# == 1 && $1 == --include-portals) ]] || oh_die "usage: omarchohard export [--include-portals]"
  oh_web_catalog
  while IFS='|' read -r web_id web_name web_url web_groups; do
    oh_web_enabled "$web_id" || continue
    if [[ -n $web_url ]]; then
      echo "$web_id"
    elif [[ $# == 1 ]]; then
      oh_web_resolve
      printf '%s|%s\n' "$web_id" "$web_url"
    fi
  done <<<"$OH_WEB_APPS" | jq -Rn '[inputs | split("|")] as $rows |
    {format:"omarchohard-apps-v1", apps:[$rows[] | select(length==1) | .[0]],
     portals:[$rows[] | select(length==2) | {id:.[0],url:.[1]}], packages:[]}'
}

oh_pack_revision() {
  if [[ -e $OH_CONFIG ]]; then sha256sum <"$OH_CONFIG"; fi
}

# Hold the directory lock through the last write, even when config is renamed.
oh_pack_lock() {
  mkdir -p "$OH_CONFIG_DIR"
  exec {pack_fd}<"$OH_CONFIG_DIR"
  flock -w 5 "$pack_fd" || oh_die "Another import is busy. Try again."
  [[ $(oh_pack_revision) == "$1" ]] || oh_die "Settings changed. Review the list again."
  OH_CFG_LOADED=0
  oh_config_load
}

oh_pack_import() {
  local file=${1:-} mode=${2:---choose} rows type id url label chosen web_id web_name web_url web_groups
  local -a choices=() packages=() apps=()
  local -A ids=() addresses=() native=()
  [[ $# -ge 1 && $# -le 2 && $mode =~ ^--(choose|preview|apply)$ ]] ||
    oh_die "usage: omarchohard import FILE [--preview|--apply]"
  [[ -x /usr/bin/python3 ]] || oh_die "Install Python to read local app lists."
  rows=$(oh_pack_read "$file") || oh_die "Invalid app pack. Use omarchohard-apps-v1, at most 64 KiB."
  [[ -n $rows ]] || {
    oh_say "No apps in this pack."; return 0
  }
  local revision
  revision=$(oh_pack_revision)
  oh_config_load
  while IFS='|' read -r type id url; do
    case $type in
    app)
      oh_web_find "$id" && [[ -n $web_url ]] || oh_die "Unknown web app: $id"
      label="$web_name ($id)"
      ;;
    portal)
      oh_org_id "$id" || { oh_web_find "$id" && [[ -z $web_url ]]; } || oh_die "Invalid portal name: $id"
      oh_portal_valid "$url" "$id" || oh_die "Invalid portal address for $id"
      [[ -z ${OH_CFG[portal_$id]:-} || ${OH_CFG[portal_$id]} == "$url" ]] ||
        oh_die "$id already has another address. Nothing changed."
      addresses[$id]=$url
      label="$id  $url"
      ;;
    package)
      label="Arch package: $id"
      native[$label]=1
      ;;
    *) oh_die "Unknown app list entry." ;;
    esac
    ids[$label]=$id
    choices+=("$label")
  done <<<"$rows"
  if oh_dry || [[ $mode == --preview ]] || { [[ $mode == --choose ]] && ! oh_ui_interactive; }; then
    printf '%s\n' "${choices[@]}"
    oh_say "Preview only. Use --apply to add the web apps. Native packages need confirmation in a terminal."
    return 0
  fi
  if [[ $mode == --apply ]]; then
    chosen=$(printf '%s\n' "${choices[@]}")
  else
    oh_ui_open
    chosen=$(OH_PICK_SELECTED='' oh_ui_pick "Choose apps to add. Space toggles, Enter confirms." "${choices[@]}") || return 1
  fi
  while IFS= read -r label; do
    [[ -n $label ]] || continue
    id=${ids[$label]}
    if [[ -n ${native[$label]:-} ]]; then packages+=("$id"); else apps+=("$id"); fi
  done <<<"$chosen"
  if (("${#packages[@]}")); then
    if [[ $mode == --apply ]]; then
      oh_say "Skipped native packages. Select them in an interactive import."
    else
      oh_say "Review these packages from your configured Arch repositories: ${packages[*]}"
      oh_ui_confirm "Install these packages with pacman?" no || return 0
      [[ $(oh_pack_revision) == "$revision" ]] || oh_die "Settings changed. Review the list again."
      oh_run sudo pacman -S --needed -- "${packages[@]}" || oh_die "Package installation failed. No web apps added. Correct the error and retry."
    fi
  fi
  (("${#apps[@]}")) || return 0
  oh_pack_lock "$revision"
  for id in "${apps[@]}"; do
    if [[ -n ${addresses[$id]:-} && -z ${OH_CFG[portal_$id]:-} ]]; then
      oh_config_set "portal_$id" "${addresses[$id]}"
    fi
  done
  oh_web_change add "${apps[@]}"
}

oh_pack_menu() {
  local choice file name url revision
  if oh_dry; then
    oh_say "Use omarchohard import FILE --preview to check an app list."; return 0
  fi
  oh_ui_interactive || oh_die "Use omarchohard add APP or omarchohard import FILE --preview"
  oh_ui_open
  choice=$(oh_ui_choose "Add software" "Choose apps" "Add a company web app" "Import an app list") || return 1
  case $choice in
  "Choose apps") oh_apps_menu pick ;;
  "Add a company web app")
    name=$(oh_ui_input "Short name (lowercase letters)" payroll) || return 1
    [[ -n $name ]] || return 0
    oh_org_id "org_$name" || oh_die "Use 1 to 24 lowercase letters."
    revision=$(oh_pack_revision)
    oh_config_load
    [[ -z ${OH_CFG[portal_org_$name]:-} ]] || oh_die "That name is already in use. Choose another."
    url=$(oh_ui_input "Official HTTPS home page" https://pay.example.org/) || return 1
    [[ -n $url ]] || return 0
    oh_pack_lock "$revision"
    oh_portal "org_$name" "$url"
    ;;
  "Import an app list")
    file=$(oh_ui_input "Local JSON file" /path/to/team.json) || return 1
    [[ -n $file ]] || return 0
    oh_pack_import "$file"
    ;;
  esac
}
