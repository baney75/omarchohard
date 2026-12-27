# shellcheck shell=bash
# Report prerequisites only. Keep device names, bus errors and paths private.
oh_ready_meetings() {
  local result=0 reply mask
  # Neither probe may follow an inherited remote or multi-address session bus.
  local -x XDG_RUNTIME_DIR="/run/user/$UID"
  local -x DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
  local -x SYSTEMD_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS"
  if [[ -z ${WAYLAND_DISPLAY:-} ]]; then
    echo "Unknown: run this in a Wayland terminal on your Omarchy desktop."
    return 1
  fi
  if timeout -k 1 2 systemctl --user is-active --quiet pipewire.service >/dev/null 2>&1; then
    echo "Found: PipeWire user service is active."
  else
    echo "Check: PipeWire status unavailable or inactive. Run systemctl --user status pipewire.service."
    result=1
  fi
  # Query only a running portal. Do not start it or ask to capture anything.
  if ! reply=$(timeout -k 1 2 busctl --user --auto-start=no call org.freedesktop.portal.Desktop \
    /org/freedesktop/portal/desktop org.freedesktop.DBus.Properties Get ss \
    org.freedesktop.portal.ScreenCast AvailableSourceTypes 2>/dev/null) ||
    [[ ! $reply =~ ^v\ u\ ([0-9]{1,10})$ ]] || ((10#${BASH_REMATCH[1]} > 4294967295)); then
    echo "Unknown: check xdg-desktop-portal and xdg-desktop-portal-hyprland, then try sharing in a test meeting."
    return 1
  fi
  mask=$((10#${BASH_REMATCH[1]}))
  if ((mask & 1)); then
    echo "Screen sharing advertised."
  else
    echo "Screen sharing unavailable."
  fi
  if ((mask & 2)); then
    echo "Window sharing advertised."
  else
    echo "Window sharing unavailable."
  fi
  if ((! (mask & 3))); then
    echo "Check the ScreenCast backend for your desktop portal."
    return 1
  fi
  echo "Test the picker in your meeting app. The app may offer fewer choices."
  return "$result"
}

oh_ready_research() {
  local result=0
  if type -P zotero >/dev/null || [[ -f /opt/zotero/zotero && -x /opt/zotero/zotero ]]; then
    echo "Found: Zotero desktop."
  else
    echo "Check: Zotero desktop not found on PATH or in /opt/zotero. The web library alone cannot insert citations in Writer."
    result=1
  fi
  if type -P lowriter >/dev/null; then
    echo "Found: LibreOffice Writer launcher."
  else
    echo "Check: LibreOffice Writer launcher (lowriter) missing from PATH."
    result=1
  fi
  if type -P java >/dev/null; then
    echo "Found: Java launcher."
  else
    echo "Check: Java missing from PATH. Select a compatible runtime in LibreOffice Advanced settings."
    result=1
  fi
  echo "Verify the Zotero toolbar in Writer by adding a citation and bibliography to a blank document."
  return "$result"
}

oh_ready() {
  local mode=${1-all} result=0
  if [[ $# == 1 && $mode == respondus ]]; then
    echo "Unsupported: Respondus LockDown Browser does not list Linux. Virtual machines and Wine are unsupported."
    echo "Arrange a supported device or campus lab with your instructor before the exam."
    echo "Use a school-approved physical device. Take the practice test there before exam day."
    echo "For loaner booking information, use omarchohard exam loaners."
    echo "If your school provides an exam support portal, use omarchohard launch exams."
    echo "https://support.respondus.com/hc/en-us/articles/4409607170459"
    return 1
  fi
  if (($# > 1)) || [[ $mode != meetings && $mode != research && $mode != all ]]; then
    echo "Usage: omarchohard ready [meetings|research|respondus|all]" >&2
    return 2
  fi
  if [[ $mode != research ]]; then oh_ready_meetings || result=1; fi
  if [[ $mode != meetings ]]; then oh_ready_research || result=1; fi
  return "$result"
}

oh_exam_guide() {
  cat <<'GUIDE'
Check your instructor's requirements before exam day.
Respondus LockDown Browser requires a supported device. Linux, Wine and
virtual machines are unsupported. Run omarchohard ready respondus for details.

  omarchohard exam practice   School practice instructions
  omarchohard exam loaners    Reserve a supported device through your school
  omarchohard exam exams      School testing support

Only for courses that allow a regular browser, open your course home with
  omarchohard exam school     Or use canvas, moodle, blackboard or classroom
Teachers can open Forms with omarchohard exam forms. For a restricted test,
publish a practice test and a lab or loaner option before the graded exam.
GUIDE
}

oh_exam() {
  local route=${1:-guide} choice web_id web_name web_url web_groups
  if (($# > 1)); then oh_die "Choose one action. See omarchohard exam guide."; fi
  if (($# == 0)) && oh_ui_interactive; then
    oh_ui_open
    choice=$(oh_ui_choose "Exam preparation. For restricted tests, check device requirements first." \
      "Back" "Device requirements for Respondus" "Practice instructions" "Book a loaner" "Testing support" \
      "School portal" "Canvas" "Moodle" "Blackboard" "Google Classroom" "Teachers: open Google Forms") || return 1
    case $choice in
    "Device requirements for Respondus") route=respondus ;;
    "Practice instructions") route=practice ;;
    "Book a loaner") route=loaners ;;
    "Testing support") route=exams ;;
    "School portal") route=school ;;
    Canvas | Moodle | Blackboard) route=${choice,,} ;;
    "Google Classroom") route=classroom ;;
    "Teachers: open Google Forms") route=forms ;;
    *) return 0 ;;
    esac
  fi
  case $route in
  guide) oh_exam_guide ;;
  respondus) oh_ready respondus ;;
  school | canvas | moodle | blackboard | classroom | forms | exams | practice | loaners)
    oh_web_find "$route" || oh_die "Missing school app. Run omarchohard update."
    oh_web_resolve
    oh_app_window "$web_url" 0 login
    ;;
  *) oh_die "Unknown exam action. See omarchohard exam guide." ;;
  esac
}
