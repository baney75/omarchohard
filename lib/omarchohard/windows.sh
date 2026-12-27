# shellcheck shell=bash
# Trusted Windows applications. Prefixes separate app settings, not file access.

oh_win_file() {
  local file=$1
  oh_require_line "$file" "application path"
  [[ $file == /* && $file/ != */../* && $file/ != */./* ]] || oh_die "Choose an absolute local path without . or .. components."
  [[ -f $file && -r $file ]] || oh_die "No readable file at $file. Choose a local executable."
  IFS= read -r -d '' target < <(realpath -ez -- "$file") || oh_die "Cannot resolve $file"
  oh_require_line "$target" "resolved application path"
  [[ $target != *\\* && $target != *:* ]] || oh_die "The file path contains a Windows separator. Rename it first."
  case ${target,,} in
  *.exe) ;;
  *.msi) [[ $action == setup ]] || oh_die "Use win setup for an MSI installer." ;;
  *) oh_die "Choose a Windows .exe or use win setup for an .msi." ;;
  esac
}

# A prefix stays with one runtime even when an app is unpinned.
oh_win_runtime() {
  local runner
  if [[ -f $dir/runtime ]]; then
    runner=$(<"$dir/runtime")
  else
    [[ ! -e $dir/prefix && ! -e $dir/initialized ]] || oh_die "Missing runtime record for $id. Restore it before continuing."
    runner=$(type -P wine || true)
    if [[ $runner != /*/wine || ! -x ${runner%/*}/wineserver ]]; then
      # shellcheck source=/dev/null
      source "$OH_LIB/native.sh"
      oh_native_wine_ok || oh_die "Wine is missing. Install the Arch wine package and try again."
      runner=$OH_WINE
    fi
  fi
  oh_require_line "$runner" "Wine runtime path"
  [[ $runner == /*/wine && -f $runner && -x $runner && -f ${runner%/*}/wineserver && -x ${runner%/*}/wineserver ]] ||
    oh_die "Restore wine and wineserver in the same directory for $id ($runner)."
  export WINEPREFIX="$dir/prefix" WINESERVER="${runner%/*}/wineserver" WINELOADER="$runner"
  export WINEDLLOVERRIDES=winemenubuilder.exe=d
  unset WINEDLLPATH WINEARCH
  export WINEDEBUG=${WINEDEBUG:--all}
  if ! oh_dry && [[ ! -f $dir/runtime ]]; then
    printf '%s\n' "$runner" >"$dir/runtime.tmp"
    mv -T -- "$dir/runtime.tmp" "$dir/runtime"
  fi
}

# Limit graphics selection to this process. Auto inherits the device's session.
oh_win_graphics() {
  local mode=auto
  if [[ -f $dir/graphics ]]; then
    IFS= read -r mode <"$dir/graphics" || oh_die "Unreadable graphics setting for $id"
  fi
  if [[ $action == graphics && -n ${1:-} ]]; then mode=$1; fi
  case $mode in
  auto) ;;
  software | mesa | nvidia)
    unset DRI_PRIME __NV_PRIME_RENDER_OFFLOAD __GLX_VENDOR_LIBRARY_NAME LIBGL_ALWAYS_SOFTWARE
    unset __EGL_VENDOR_LIBRARY_FILENAMES GALLIUM_DRIVER __VK_LAYER_NV_optimus
    case $mode in
    software)
      export LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe __GLX_VENDOR_LIBRARY_NAME=mesa
      local mesa=/usr/share/glvnd/egl_vendor.d/50_mesa.json
      if [[ -f $mesa ]]; then export __EGL_VENDOR_LIBRARY_FILENAMES=$mesa; fi
      ;;
    mesa) export DRI_PRIME=1 ;;
    nvidia) export __NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia ;;
    esac
    ;;
  *) oh_die "Choose auto, software, mesa or nvidia." ;;
  esac
  if [[ $action == graphics && -n ${1:-} ]] && ! oh_dry; then
    printf '%s\n' "$mode" >"$dir/graphics.tmp"
    mv -T -- "$dir/graphics.tmp" "$dir/graphics"
    oh_say "Close existing windows for $id before reopening it."
  fi
  if [[ $action == graphics ]] || oh_dry; then oh_say "Graphics preference for $id: $mode"; fi
}

oh_win_pin() {
  local bin tmp icon=omarchohard
  if oh_dry; then
    printf 'would pin: %q as %s\n' "$target" "$id"
    return
  fi
  # shellcheck source=/dev/null
  source "$OH_LIB/integrate.sh"
  bin=$(oh_bin_path)
  oh_require_line "$bin" "launcher path"
  if [[ ! -f $OH_ICON_DIR/scalable/apps/omarchohard.svg && -f $OH_SHARE/icons/omarchohard.svg ]]; then
    icon=$OH_SHARE/icons/omarchohard.svg
    oh_require_line "$icon" "icon path"
  fi
  mkdir -p -- "$OH_APPS_DIR"
  tmp=$(mktemp "$OH_APPS_DIR/.oh-win.XXXXXXXX")
  {
    printf '[Desktop Entry]\nType=Application\nName=%s\n' "$id"
    printf 'Exec=%s win run %s -- %%F\n' "$(oh_desktop_exec_arg "$bin")" "$id"
    printf 'Terminal=false\nIcon=%s\nCategories=Utility;\nX-Omarchohard-Windows=%s\n' "$icon" "$id"
    printf 'Actions=OpenFile;\n\n[Desktop Action OpenFile]\nName=Open File…\nExec=%s win choose %s\n' "$(oh_desktop_exec_arg "$bin")" "$id"
  } >"$tmp"
  printf '%s\n' "$target" >"$dir/target.tmp"
  mv -T -- "$dir/target.tmp" "$dir/target"
  if [[ -f $entry && ! -L $entry ]] && grep -Fxq "X-Omarchohard-Windows=$id" "$entry"; then
    mv -T -- "$tmp" "$entry"
  else
    # An unrelated application can claim this name during preparation.
    # A hard link in the same directory publishes only if still vacant.
    if ! ln -T -- "$tmp" "$entry"; then
      rm -f -- "$tmp"
      oh_die "Could not publish $entry. Check for another launcher with this name."
    fi
    rm -f -- "$tmp"
  fi
  oh_ok "Pinned $id. Prepare it now with omarchohard win warm $id or open it from the launcher."
}

oh_win_gui() {
  if oh_dry; then
    oh_say "would open the Windows app picker"
    return
  fi
  if [[ ! -x /usr/bin/python3 || ! -f $OH_SHARE/add-app.py ]]; then
    oh_die "Install Python and reinstall Omarchohard to use the picker, or use win pin."
  fi
  exec /usr/bin/python3 -I -B "$OH_SHARE/add-app.py" "$OH_SELF" "$@"
}

oh_win_id() { [[ $1 =~ ^[a-zA-Z0-9][a-zA-Z0-9_-]{0,47}$ ]]; }

oh_win_document() {
  local file=$1 part stamp
  [[ $file == /* && -f $file && -r $file ]] || oh_die "Choose a readable local document by absolute path."
  stamp=$(LC_ALL=C stat -Lc '%d:%i:%s:%.9Z' -- "$file") || oh_die "Cannot identify the selected document."
  [[ -z ${OMARCHOHARD_SELECTED_FILE:-} || $stamp == "$OMARCHOHARD_SELECTED_FILE" ]] ||
    oh_die "The document changed after selection. Choose it again."
  oh_require_line "$file" "document"
  IFS= read -r -d '' file < <(realpath -ez -- "$file") || oh_die "Cannot resolve the selected document"
  oh_require_line "$file" "resolved document"
  [[ $file != *[\\:*\?\"\<\>\|]* ]] || oh_die "Rename the document to remove Windows-reserved characters."
  local -a parts
  IFS=/ read -ra parts <<<"$file"
  for part in "${parts[@]}"; do
    [[ $part != *[.\ ] && ! ${part^^} =~ ^(CON|PRN|AUX|NUL|(COM|LPT)([0-9]|¹|²|³))[[:space:]]*(\.|$) ]] ||
      oh_die "Rename the document to avoid a Windows-reserved name."
  done
  files+=("Z:${file//\//\\}")
  originals+=("$file")
  stamps+=("$stamp")
}

oh_windows() {
  local action=${1:-} id=${2:-} target='' LC_ALL=C
  local root=${XDG_DATA_HOME:-$HOME/.local/share}/omarchohard-windows dir entry path
  local -a files=() originals=() stamps=()
  local document index mapped
  if [[ $action == add && $# == 1 ]]; then
    oh_win_gui; return
  fi
  oh_win_id "$id" ||
    oh_die "Use win setup|list|pin|run|warm|unpin NAME. Choose a short name such as lab-tools."
  dir=$root/$id
  entry=$OH_APPS_DIR/omarchohard-win-$id.desktop
  if [[ $action == choose && $# == 2 ]]; then
    oh_win_gui "$id"
    return
  fi
  if [[ $action == open && $# == 2 ]]; then oh_die "Choose a document to open."; fi
  if [[ $action == run && ${3:-} == -- ]]; then
    shift 3
    set -- open "$id" "$@"
    action=open
  fi
  if [[ ($action == run || $action == open) && ! -t 2 ]] && ! oh_dry && oh_have notify-send; then
    trap 'rc=$?; if ((rc)); then notify-send -a Omarchohard "Could not open $id" "Check the selected files and required components. Run omarchohard win run $id for details." 2>/dev/null || :; fi' EXIT
  fi
  if [[ $action == open ]]; then
    shift 2
    for document in "$@"; do oh_win_document "$document"; done
    unset OMARCHOHARD_SELECTED_FILE
    set -- run "$id"
    action=run
  fi
  case $action:$# in
  setup:3 | pin:3 | run:3) oh_win_file "$3" ;;
  prepare:2 | graphics:2 | graphics:3 | run:2 | warm:2 | list:2 | unpin:2) ;;
  *) oh_die "Check omarchohard help for win $action usage." ;;
  esac
  umask 077
  oh_require_line "$root" "Windows apps folder"
  [[ $root == /* && ! -L $OH_DATA_DIR && ! -L $root && ! -L $dir ]] || oh_die "Unsafe Windows apps folder"
  if ! oh_dry; then
    [[ -d $dir || -n $target || $action == graphics && $# == 3 ]] || oh_die "No app named $id. Use win setup or win pin first."
    mkdir -p -- "$dir"
    exec 9<"$dir"
    flock -w 30 9 || oh_die "$id is busy. Try again after setup finishes."
  fi
  for path in prefix prefix/drive_c runtime runtime.tmp target target.tmp initialized graphics graphics.tmp; do
    [[ ! -L $dir/$path ]] || oh_die "Refusing linked app state: $path"
  done
  case $action in
  graphics)
    oh_win_graphics "${3:-}"
    return
    ;;
  list)
    path=$dir/prefix/drive_c
    [[ -d $path ]] || oh_die "Run win setup $id first."
    find "$path" -type d -iname windows -prune -o -type f -iname '*.exe' -print
    return
    ;;
  pin | unpin)
    if [[ -L $entry || -e $entry ]] && ! { [[ -f $entry && ! -L $entry ]] && grep -Fxq "X-Omarchohard-Windows=$id" "$entry"; }; then
      oh_die "Another launcher owns $entry"
    fi
    if [[ $action == unpin ]]; then
      oh_run rm -f -- "$entry" "$dir/target"
      return
    fi
    ;;
  run)
    if [[ -z $target ]]; then
      [[ -f $dir/target ]] || oh_die "Use win pin $id FILE.exe first."
      oh_win_file "$(<"$dir/target")"
    fi
    ;;
  esac
  oh_win_runtime
  if [[ $action == pin ]]; then
    oh_win_pin
    return
  fi
  oh_win_graphics
  if [[ ! -f $dir/initialized || ! -d $WINEPREFIX/drive_c ]]; then
    [[ $action != warm || -f $dir/target ]] || oh_die "Pin or install $id before warming it."
    if ! oh_dry; then
      oh_say "Preparing $id for the first time..."
      if [[ $action == run && ! -t 2 && -n ${DBUS_SESSION_BUS_ADDRESS:-} ]] && oh_have notify-send; then
        notify-send -a Omarchohard -t 4500 "Preparing $id" "First launch takes a little longer." 2>/dev/null || :
      fi
    fi
    # Only bootstrap runs without a display. Do not prompt to download Mono or
    # Gecko. The program itself can still use its installed components.
    oh_run env -u DISPLAY -u WAYLAND_DISPLAY "WINEDLLOVERRIDES=$WINEDLLOVERRIDES;mscoree,mshtml=d" \
      "$WINELOADER" wineboot.exe -i 9>&- || oh_die "Could not prepare $id. Check your Wine installation and retry."
    if ! oh_dry; then
      [[ -d $WINEPREFIX/drive_c ]] || oh_die "Wine did not create a drive for $id."
      # The first server inherited the display-less setup environment.
      # Wait for it to release the prefix before opening any GUI.
      timeout 45 "$WINESERVER" -w 9>&- || oh_die "Setup is still running. Retry $id when it finishes."
      touch "$dir/initialized"
    fi
  fi
  if [[ $action == prepare ]]; then return 0; fi
  for index in "${!originals[@]}"; do
    if oh_dry; then continue; fi
    document=${originals[index]}
    mapped=$WINEPREFIX/dosdevices/z:$document
    [[ $WINEPREFIX/dosdevices/z: -ef / ]] || oh_die "Check the Z: mapping before opening documents."
    for path in "$document" "$mapped"; do
      [[ -f $path && -r $path && $(LC_ALL=C stat -Lc '%d:%i:%s:%.9Z' -- "$path") == "${stamps[index]}" ]] ||
        oh_die "A selected document changed during launch. Choose it again."
    done
  done
  # Neither wineserver nor the GUI may hold the app's registration lock.
  exec 9>&-
  if [[ $action == warm ]]; then
    oh_run "$WINESERVER" -p30 || oh_die "Cannot warm the Wine server for $id"
    oh_run "$WINELOADER" cmd.exe /d /c exit || oh_die "Cannot start Wine for $id"
    return
  fi
  cd -- "${target%/*}/" || oh_die "Cannot enter the program directory"
  if [[ ${target,,} == *.msi ]]; then
    if ! oh_dry && [[ ! $WINEPREFIX/dosdevices/z: -ef / ]]; then
      oh_die "Z: does not map to the Linux root for $id. Restore the mapping before setup."
    fi
    oh_run "$WINELOADER" msiexec.exe /i "Z:${target//\//\\}" || oh_die "Installer failed for $id"
  else
    oh_run "$WINELOADER" "$target" "${files[@]}" || oh_die "$id exited with an error. Check the program requirements, including .NET, or try win graphics $id software."
  fi
  if [[ $action == setup ]]; then oh_say "Find the installed executable with omarchohard win list $id"; fi
}
