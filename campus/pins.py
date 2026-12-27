"""Local plugin helper. Only fixed app IDs ever enter the private home."""
import fcntl
import json
import os
from pathlib import Path
import secrets
import shutil
import stat
import subprocess
import sys

APPS = {
    "microsoft": ("Microsoft 365", "https://m365.cloud.microsoft/"),
    "onedrive": ("OneDrive", "https://onedrive.cloud.microsoft/"),
    "outlook": ("Outlook", "https://outlook.cloud.microsoft/mail/"),
    "teams": ("Teams", "https://teams.cloud.microsoft/"),
    "school": ("School portal", None),
    "drive": ("Google Drive", "https://drive.google.com/"),
    "classroom": ("Classroom", "https://classroom.google.com/"),
    "scholar": ("Google Scholar", "https://scholar.google.com/"),
    "zotero": ("Zotero", "https://www.zotero.org/mylibrary"),
    "overleaf": ("Overleaf", "https://www.overleaf.com/project"),
}
DEFAULT = ["microsoft", "onedrive", "outlook"]
FILE = "campus-pins.json"
SAFE = os.O_NOFOLLOW | os.O_NONBLOCK


def check(fd, directory=False):
    info = os.fstat(fd)
    valid = stat.S_ISDIR(info.st_mode) if directory else stat.S_ISREG(info.st_mode) and info.st_nlink == 1
    if not valid or info.st_uid != os.geteuid() or info.st_mode & (0o022 if directory else 0o077):
        raise ValueError("Unsafe pins location")
    return fd


def read(folder):
    try:
        fd = os.open(FILE, os.O_RDONLY | SAFE, dir_fd=folder)
    except FileNotFoundError:
        return DEFAULT.copy()
    with os.fdopen(fd, "rb") as stream:
        check(fd)
        data = stream.read(1025)
    if len(data) > 1024:
        raise ValueError("Oversize pin file")
    pins = json.loads(data)
    if not isinstance(pins, list) or not all(type(p) is str and p in APPS for p in pins) or len(set(pins)) != len(pins):
        raise ValueError("Invalid pins")
    return pins


def update(folder, key, expected):
    with os.fdopen(os.open(".campus.lock", os.O_RDWR | os.O_CREAT | SAFE, 0o600, dir_fd=folder), "r+b") as lock:
        check(lock.fileno())
        fcntl.lockf(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        pins = read(folder)
        if ",".join(pins) != expected:
            return pins, "Pins changed on another computer. Try again."
        if key in pins:
            pins.remove(key)
        else:
            pins.append(key)
        name = ".pins-" + secrets.token_hex(12)
        fd = os.open(name, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600, dir_fd=folder)
        try:
            with os.fdopen(fd, "w") as out:
                json.dump(pins, out)
                out.flush()
                os.fsync(out)
            os.replace(name, FILE, src_dir_fd=folder, dst_dir_fd=folder)
        except OSError:
            os.unlink(name, dir_fd=folder)
            raise
        return pins, ""


def open_config(config):
    if not config.is_absolute() or ".." in config.parts or len(config.parts) < 2:
        raise ValueError()
    # Walk pinned directories. A symlink in an intermediate component must
    # never redirect a read or a write. Allow system-owned sticky /tmp.
    flags = os.O_DIRECTORY | SAFE | os.O_PATH
    fd = os.open("/", flags)
    try:
        for part in config.parts[1:]:
            child = os.open(part, flags, dir_fd=fd)
            os.close(fd)
            fd = child
            info = os.fstat(fd)
            if info.st_uid not in (0, os.geteuid()):
                raise ValueError()
            if info.st_mode & 0o022 and not (info.st_uid == 0 and info.st_mode & stat.S_ISVTX):
                raise ValueError()
        return check(fd, True)
    except BaseException:
        os.close(fd)
        raise


def load(args):
    config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    editing = len(args) == 3 and args[0] == "pin" and args[1] in APPS
    if not editing and args != ["view"]:
        raise ValueError()
    parent = open_config(config)
    try:
        if editing:
            try:
                os.mkdir("omarchohard", 0o700, dir_fd=parent)
            except FileExistsError:
                pass
        try:
            folder = os.open("omarchohard", os.O_DIRECTORY | SAFE, dir_fd=parent)
        except FileNotFoundError:
            if editing:
                raise
            return DEFAULT, ""
    finally:
        os.close(parent)
    try:
        check(folder, True)
        if editing:
            return update(folder, args[1], args[2])
        return read(folder), ""
    finally:
        os.close(folder)


def launch(key):
    setup = "In Nightly, run omarchohard portal school with your school HTTPS address."
    app = shutil.which("omarchohard")
    url = APPS[key][1]
    if app:
        if key == "microsoft":
            cmd = [app, "login"]
        elif key == "school":
            cmd = [app, "login", "school"]
        else:
            cmd = [app, "open", url]
    elif url:
        cmd = ["xdg-open", url]
    else:
        return setup
    try:
        if app:
            result = subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                    stderr=subprocess.DEVNULL, timeout=12)
            return "" if result.returncode == 0 else (setup if key == "school" else
                "Could not open " + APPS[key][0] + ". Check your browser and retry.")
        # xdg-open may exec a foreground browser. Only observe immediate
        # errors. The browser belongs to the user, even if the menu closes.
        child = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                 stderr=subprocess.DEVNULL, start_new_session=True)
        if child.wait(timeout=2) == 0:
            return ""
    except subprocess.TimeoutExpired:
        if not app:
            return ""
    except OSError:
        pass
    if key == "school":
        return setup
    return "Could not open " + APPS[key][0] + ". Check your browser and retry."


def main(args):
    if len(args) == 2 and args[0] == "open" and args[1] in APPS:
        return {"opened": args[1], "message": launch(args[1])}
    if args == ["menu"]:
        print(json.dumps(menu(None, "Loading pins...")), flush=True)
        args = ["view"]
    try:
        pins, message = load(args)
    except (OSError, ValueError, RecursionError):
        pins, message = None, "Pins unavailable. Check your home folder and reopen Campus."
    return menu(pins, message)


def menu(pins, message):
    order = pins if pins is not None else DEFAULT
    rows = [{"key": k, "name": APPS[k][0], "pinned": k in order} for k in order + [i for i in APPS if i not in order]]
    return {"rows": rows, "snapshot": None if pins is None else ",".join(pins), "message": message}


if __name__ == "__main__":
    print(json.dumps(main(sys.argv[1:])))
