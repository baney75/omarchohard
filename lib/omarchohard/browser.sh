# shellcheck shell=bash
# Browser detection, app windows, launch-or-focus and prewarm.

OH_PROFILE_NAME=Omarchohard
OH_CHROMIUM_FAMILY='google-chrome|chromium|brave|microsoft-edge|vivaldi|opera|helium|thorium|ungoogled'

# Print the executable of a desktop entry's Exec line (first word).
oh_desktop_exec_bin() {
  local id=$1 dir file
  for dir in "${XDG_DATA_HOME:-$HOME/.local/share}/applications" "$HOME/.nix-profile/share/applications" /usr/local/share/applications /usr/share/applications; do
    file=$dir/$id
    [[ -f $file ]] || continue
    sed -n 's/^Exec=\([^ ]*\).*/\1/p' "$file" | head -n1
    return 0
  done
  return 1
}

# Resolve the browser binary. Order: config `browser`, the default browser when
# it is Chromium based, then the first installed Chromium-family browser.
# Firefox has no app-window mode, so it is never chosen.
oh_browser_bin() {
  local choice default bin candidate
  choice=${OH_CFG[browser]}
  if [[ -n $choice && $choice != auto ]]; then
    command -v "$choice" 2>/dev/null || oh_die "configured browser '$choice' was not found"
    return 0
  fi
  # xdg-settings takes about 35 ms, so the answer is cached until the user's
  # mimeapps.list (where the default browser lives) changes.
  local cache=$OH_STATE_DIR/browser.cache list
  list=${XDG_CONFIG_HOME:-$HOME/.config}/mimeapps.list
  if [[ -s $cache && ! $list -nt $cache ]]; then
    read -r bin <"$cache" && [[ -f $bin && -x $bin ]] && printf '%s\n' "$bin" && return 0
  fi
  bin=$(oh_browser_resolve) || return 1
  local tmp
  if mkdir -p "$OH_STATE_DIR" && tmp=$(mktemp "$cache.XXXXXX"); then
    printf '%s\n' "$bin" >"$tmp" && mv -f "$tmp" "$cache" || rm -f "$tmp"
  fi
  printf '%s\n' "$bin"
}

oh_browser_resolve() {
  local default bin candidate
  default=$(xdg-settings get default-web-browser 2>/dev/null || true)
  if [[ $default =~ ^($OH_CHROMIUM_FAMILY) ]] && bin=$(oh_desktop_exec_bin "$default") && [[ -n $bin ]]; then
    command -v "$bin" 2>/dev/null && return 0
  fi
  for candidate in microsoft-edge-stable google-chrome-stable chromium brave helium-browser helium vivaldi-stable; do
    command -v "$candidate" 2>/dev/null && return 0
  done
  return 1
}

# Window class Chromium gives an --app window: chrome-<host>__<path>-<profile>.
oh_window_class_regex() {
  local url=$1 host path re
  host=${url#*://}
  path=${host#*/}
  host=${host%%/*}
  [[ $path == "$host" ]] && path=''
  re="${host//./\\.}__${path//\//_}"
  if [[ ${OH_CFG[profile]} == isolated ]]; then
    re+="-$OH_PROFILE_NAME"
  fi
  printf -v "$2" '(^|-)%s' "$re"
}

oh_focus_existing() {
  local re=$1 address
  oh_have hyprctl && oh_have jq || return 1
  local clients
  clients=$(hyprctl clients -j 2>/dev/null) || return 1
  [[ -n $clients && $clients != '[]' ]] || return 1
  address=$(jq -r --arg re "$re" 'first(.[] | select(.class | test($re))) | .address' <<<"$clients" 2>/dev/null) || return 1
  oh_focus_address "$address"
}

# Focus the window at a hyprctl address; 1 when there is none.
oh_focus_address() {
  local address=$1 reply
  [[ -n $address && $address != null ]] || return 1
  if oh_dry; then
    printf 'would run: hyprctl dispatch hl.dsp.focus({ window = "address:%s" })\n' "$address"
    return 0
  fi
  # Hyprland with the Lua config takes hl.dsp.focus; older builds take the
  # classic focuswindow. A rejected dispatch can still exit 0, so read the reply.
  reply=$(hyprctl dispatch "hl.dsp.focus({ window = \"address:$address\" })" 2>&1) &&
    [[ $reply != *[Ee]rror* && $reply != *[Ii]nvalid* ]] && return 0
  reply=$(hyprctl dispatch focuswindow "address:$address" 2>&1) &&
    [[ $reply != *[Ee]rror* && $reply != *[Ii]nvalid* ]]
}

# Open URL in an app window. With focus=1, raise an existing window instead.
oh_app_window() {
  local url=$1 focus=${2:-0} bin pattern
  local -a args
  bin=$(oh_browser_bin) || oh_die "no Chromium-based browser found. Install one: omarchy pkg add chromium"
  if ((focus)); then
    oh_window_class_regex "$url" pattern
    [[ ${OH_CFG[profile]} == isolated ]] || pattern+=-Default
    oh_focus_existing "${pattern}$" && return 0
  fi
  args=()
  if [[ ${OH_CFG[profile]} == isolated ]]; then
    args+=("--user-data-dir=$OH_DATA_DIR/browser" "--profile-directory=$OH_PROFILE_NAME")
  fi
  # Test-only hook: extra browser flags, split on spaces (the container tests
  # pass --no-sandbox here). Not a supported setting.
  if [[ -n ${OMARCHOHARD_BROWSER_FLAGS:-} ]]; then
    local -a extra
    read -r -a extra <<<"$OMARCHOHARD_BROWSER_FLAGS"
    args+=("${extra[@]}")
  fi
  args+=(--no-first-run --no-default-browser-check)
  if [[ ${3:-} == login ]]; then
    args+=(--new-window "$url")
  else
    args+=("--app=$url")
  fi
  oh_spawn "$bin" "${args[@]}"
}

# Explicit links can redirect to sign-in, even under a Microsoft launcher.
# Reserve app mode for ordinary Office URLs. A saved portal always wins.
oh_browser_link() {
  local url=$1 key
  [[ $url == https://* || $url == http://* ]] || oh_die "expected a web address"
  for key in "${!OH_CFG[@]}"; do
    if [[ $key == portal_* && $url == "${OH_CFG[$key]}" ]]; then
      oh_portal_valid "$url" "${key#portal_}" || oh_die "invalid portal address"
      oh_app_window "$url" 0 login
      return
    fi
  done
  if oh_office_url_allowed "$url"; then
    oh_app_window "$url" 0
  else
    oh_app_window "$url" 0 login
  fi
}

oh_launch() {
  oh_config_load
  local id=${1:-} url=${2:-}
  local web_id web_name web_url web_groups
  if ! oh_app_exists "$id"; then
    # Keep the optional catalog off the hot Office path.
    # shellcheck source=/dev/null
    declare -F oh_web_find >/dev/null || source "$OH_LIB/workspace.sh"
    oh_web_find "$id" || oh_app_require "$id"
    (($# == 1)) || oh_die "launch an app by name or use open URL separately"
    oh_web_resolve
    oh_app_window "$web_url" 0 login
    return
  fi
  if [[ -n $url ]]; then
    oh_browser_link "$url"
  else
    oh_app_window "$(oh_app_url "$id")" 1
  fi
}

oh_login() {
  oh_config_load
  local email web_id web_name web_url web_groups
  case ${1:-} in
  microsoft) shift ;;
  '' | --email) ;;
  *)
    (($# == 1)) || oh_die "login takes one provider. --email is for Microsoft only"
    if [[ $1 == google ]]; then
      web_url=https://accounts.google.com/
    else
      oh_web_find "$1" || oh_die "unknown sign-in provider. See omarchohard apps"
      oh_web_resolve
    fi
    oh_say "Check the address in your browser before signing in."
    oh_app_window "$web_url" 0 login
    return
    ;;
  esac
  email=$(oh_config_get email)
  while (($#)); do
    case $1 in
    --email)
      email=${2:?--email needs an address}
      shift
      ;;
    *) oh_die "unknown login option: $1" ;;
    esac
    shift
  done
  local url=https://m365.cloud.microsoft/
  if [[ -n $email ]]; then
    [[ $email =~ ^[^@[:space:]]+@[^@[:space:]]+$ ]] || oh_die "that does not look like an email address: $email"
    oh_config_set email "$email"
    url+="?login_hint=$(oh_urlencode_path "$email")"
  fi
  oh_say "Opening Microsoft sign-in in the same browser profile as your apps."
  oh_app_window "$url" 0 login
}

# Prewarm keeps one windowless browser resident so new app windows skip
# browser startup. Only for the isolated profile: the default profile belongs
# to the user's everyday browser, which is already resident when it is open.
OH_PREWARM_UNIT=omarchohard-prewarm.service

oh_prewarm() {
  oh_config_load
  local action=${1:-status} bin
  case $action in
  on)
    [[ ${OH_CFG[profile]} == isolated ]] ||
      oh_die "prewarm needs the isolated profile (omarchohard install --isolated). Your default browser profile is warm whenever the browser is open."
    bin=$(oh_browser_bin) || oh_die "no Chromium-based browser found"
    oh_require_line "$bin" "the browser path"
    oh_require_line "$OH_DATA_DIR" "the data folder"
    mkdir -p "$OH_UNIT_DIR"
    cat >"$OH_UNIT_DIR/$OH_PREWARM_UNIT" <<EOF
[Unit]
Description=omarchohard: keep the Microsoft 365 browser profile warm
After=graphical-session.target
PartOf=graphical-session.target

[Service]
ExecStart=$(oh_unit_arg "$bin") $(oh_unit_arg "--user-data-dir=$OH_DATA_DIR/browser") --profile-directory=$OH_PROFILE_NAME --no-first-run --no-default-browser-check --no-startup-window --keep-alive-for-test
Restart=on-failure
RestartSec=5

[Install]
WantedBy=graphical-session.target
EOF
    oh_run systemctl --user daemon-reload
    oh_run systemctl --user enable --now "$OH_PREWARM_UNIT"
    oh_ok "prewarm on (about 215 MB resident; apps open in about 0.2 s)"
    ;;
  off)
    # Nothing to undo without the unit, and no user manager may be running.
    if [[ -f $OH_UNIT_DIR/$OH_PREWARM_UNIT ]]; then
      oh_run systemctl --user disable --now "$OH_PREWARM_UNIT" 2>/dev/null || true
      rm -f "$OH_UNIT_DIR/$OH_PREWARM_UNIT"
      oh_run systemctl --user daemon-reload 2>/dev/null || true
    fi
    oh_ok "prewarm off"
    ;;
  status)
    if systemctl --user is-active --quiet "$OH_PREWARM_UNIT" 2>/dev/null; then
      echo "prewarm: on"
    else
      echo "prewarm: off"
    fi
    ;;
  *) oh_die "usage: omarchohard prewarm on|off|status" ;;
  esac
}

# Office Add-ins. The web apps run the same JavaScript add-ins as Office on
# Windows and Mac (Grammarly, Zotero, Mendeley, Adobe and others from the
# store), so they install from inside each app. COM and VSTO add-ins are
# Windows-only and need the desktop tier.
oh_addins() {
  oh_config_load
  local app=${1:-word}
  oh_app_require "$app"
  oh_say "In $(oh_app_name "$app"), choose Home, then Add-ins, to search the store and add one."
  oh_say "Add-ins follow your Microsoft account, so one added on Windows shows up here too."
  oh_say "Browser extensions from your browser work in these windows as well (shared profile)."
  oh_say "COM and VSTO add-ins are Windows-only; they run in desktop Office: omarchohard desktop check"
  oh_launch "$app"
}
