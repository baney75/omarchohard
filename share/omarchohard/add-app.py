"""Native setup and file selection. Regular launches never import GTK."""
import os
import re
import shutil
import stat
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

try:
    import gi

    gi.require_version("Gtk", "4.0")
    gi.require_version("Adw", "1")
    from gi.repository import Adw, Gio, GLib, Gtk
except (ImportError, ValueError):
    message = "Install python-gobject, gtk4 and libadwaita for the picker, or use omarchohard win pin."
    if shutil.which("notify-send"):
        subprocess.run(["notify-send", "Omarchohard", message], check=False)
    sys.exit(message)


def identity(info):
    if not stat.S_ISREG(info.st_mode):
        raise ValueError("Choose a regular file on this computer.")
    return info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns


def verify(info, expected):
    if identity(info) != expected:
        raise ValueError("The selected file changed. Choose it again in a new setup.")


def snapshot(source, dest, expected):
    # Keep the confirmed bytes private while the first run prepares Windows files.
    fd = os.open(source, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    src = os.fdopen(fd, "rb", buffering=0)
    created = False
    try:
        verify(os.fstat(fd), expected)
        with dest.open("xb") as out:
            created = True
            remaining = expected[2]
            while remaining:
                chunk = src.read(min(remaining, 1024 * 1024))
                if not chunk:
                    raise ValueError("The installer shrank during setup.")
                out.write(chunk)
                remaining -= len(chunk)
            if src.read(1):
                raise ValueError("The installer grew during setup.")
        verify(os.fstat(fd), expected)
        verify(source.lstat(), expected)
        return src
    except Exception:
        src.close()
        if created:
            dest.unlink(missing_ok=True)
        raise


def choose(parent, callback, folder=None, patterns=()):
    dialog = Gtk.FileDialog(modal=True, title="Choose a program" if patterns else "Open a file")
    if folder:
        dialog.set_initial_folder(Gio.File.new_for_path(str(folder)))
    if patterns:
        types = Gtk.FileFilter(name="Windows programs")
        for suffix in patterns:
            types.add_suffix(suffix)
        filters = Gio.ListStore.new(Gtk.FileFilter)
        filters.append(types)
        dialog.set_filters(filters)

    def finish(picker, result):
        try:
            callback(picker.open_finish(result).get_path() or "")
        except GLib.Error:
            callback(None)

    dialog.open(parent, None, finish)


class Setup(Adw.ApplicationWindow):
    def __init__(self, app, cli, document_app=None):
        super().__init__(application=app, title="Omarchohard", default_width=450)
        self.cli, self.document_app = cli, document_app
        self.busy = self.closed = self.installed = self.awaiting_finish = False
        self.path = self.retry = self.source = None
        self.pool = ThreadPoolExecutor(max_workers=1)
        self.connect("close-request", self.closing)
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(box)
        bar = Adw.HeaderBar()
        bar.add_css_class("flat")
        box.append(bar)
        body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14,
                       margin_start=26, margin_end=26, margin_bottom=26, margin_top=6)
        body.set_valign(Gtk.Align.CENTER)
        body.set_vexpand(True)
        box.append(Adw.Clamp(child=body, maximum_size=510, tightening_threshold=470))
        owl = Gtk.Image.new_from_file(str(Path(__file__).with_name("icons") / "omarchohard.svg"))
        owl.set_pixel_size(64)
        body.append(owl)
        self.heading = Gtk.Label(label="Add a Windows app", css_classes=["title-1"], wrap=True)
        body.append(self.heading)
        self.group = Adw.PreferencesGroup()
        body.append(self.group)
        self.file = Adw.ActionRow(title="Choose a program…", subtitle="Portable EXE or standalone EXE / MSI installer",
                                  activatable=True, use_markup=False, title_lines=2, subtitle_lines=2)
        self.file.add_suffix(Gtk.Image(icon_name="folder-open-symbolic"))
        self.file.connect("activated", self.browse)
        self.group.add(self.file)
        self.name = Adw.EntryRow(title="Launcher name", activates_default=True)
        self.group.add(self.name)
        self.mode = Adw.ComboRow(title="Open as", model=Gtk.StringList.new(["Portable app", "Installer"]))
        self.group.add(self.mode)
        self.status = Gtk.Label(wrap=True, justify=Gtk.Justification.CENTER, max_width_chars=44,
                                css_classes=["dim-label"])
        body.append(self.status)
        self.button = Gtk.Button(css_classes=["suggested-action", "pill"], halign=Gtk.Align.CENTER,
                                 width_request=190)
        self.spinner = Gtk.Spinner(halign=Gtk.Align.CENTER, visible=False)
        body.append(self.spinner)
        body.append(self.button)
        self.set_default_widget(self.button)
        self.button.connect("clicked", self.confirm)
        self.mode.connect("notify::selected", self.update)
        self.update()
        if document_app:
            self.heading.set_label(f"Open with {document_app}")
            self.name.hide()
            self.mode.hide()
            self.file.set_title("Choose a file…")
            self.file.set_subtitle("Open a local document in place")
            self.status.set_label("Changes are saved to the original file.")
            self.button.set_label("Open")

    def closing(self, *_):
        self.closed = True
        self.pool.shutdown(wait=False)
        if self.source:
            self.source.close()
        if self.busy:
            self.hide()
        return self.busy

    def update(self, *_):
        self.status.remove_css_class("error")
        self.status.set_label("Only add software you trust. It can access your files.")
        self.button.set_label("Run installer" if self.mode.get_selected() else "Add to launcher")
        self.button.set_sensitive(bool(self.path))

    def browse(self, *_):
        if self.awaiting_finish or self.busy:
            return
        if self.document_app:
            choose(self, self.selected)
        elif self.installed:
            choose(self, self.selected, self.directory / "prefix/drive_c", ["exe"])
        else:
            choose(self, self.selected, patterns=["exe", "msi"])

    def error(self, text):
        self.status.add_css_class("error")
        self.status.set_label(text)

    def selected(self, filename):
        if filename is None or self.awaiting_finish or self.busy:
            return
        try:
            if not os.path.isabs(filename):
                raise ValueError
            path = Path(filename).resolve(strict=True)
            info = identity(path.lstat())
            if not str(path).isprintable() or not os.access(path, os.R_OK):
                raise ValueError
            if not self.document_app:
                msi = path.suffix.lower() == ".msi" and not self.installed
                if (not msi and path.suffix.lower() != ".exe") or set(str(path)) & set(":\\"):
                    raise ValueError
                if not self.installed:
                    name = re.sub("[^A-Za-z0-9_-]+", "-", path.stem).strip("-_")
                    suggestion = re.sub(r"(?i)[-_](?:setup|installer|install)$", "", name)
                    self.name.set_text(suggestion[:48])
                    self.mode.set_selected(int(msi or bool(re.search("setup|install", name, re.I))))
                    self.mode.set_sensitive(not msi)
                self.update()
            self.path, self.info = path, info
            if self.document_app:
                self.status.remove_css_class("error")
                self.status.set_label("Changes are saved to the original file.")
            self.file.set_title(path.name)
            self.file.set_subtitle(str(path.parent))
            self.file.set_tooltip_text(str(path))
            self.button.set_sensitive(True)
        except (OSError, ValueError, RuntimeError):
            self.path = None
            self.button.set_sensitive(False)
            self.error("Choose a readable local file of the requested type.")

    def confirm(self, *_):
        if self.busy or self.closed:
            return
        if self.retry:
            action, self.retry = self.retry, None
            self.status.get_parent().remove(self.recovery)
            self.heading.set_label("Add a Windows app")
            self.launch(action)
            return
        if self.awaiting_finish:
            self.awaiting_finish = False
            self.installed = True
            self.heading.set_label("Add the installed app")
            self.group.show()
            self.group.set_sensitive(True)
            self.name.set_sensitive(False)
            self.mode.hide()
            self.mode.set_selected(0)
            self.file.set_title("Choose the installed EXE…")
            self.file.set_subtitle("Browse the app’s Windows drive")
            self.file.set_tooltip_text(None)
            self.status.set_label("Select the program you want to open from the launcher.")
            self.button.set_label("Add to launcher")
            self.button.set_sensitive(False)
            self.file.grab_focus()
            return
        if self.installed and not self.path:
            self.browse()
            return
        if not self.path:
            return
        if self.document_app:
            try:
                verify(self.path.lstat(), self.info)
            except (OSError, ValueError):
                self.error("The document changed. Choose it again.")
                self.button.set_sensitive(False)
                return
            device, inode, size, _, changed = self.info
            seconds, ns = divmod(changed, 1_000_000_000)
            stamp = f"{device}:{inode}:{size}:{seconds}.{ns:09d}"
            os.execve(self.cli, [self.cli, "win", "open", self.document_app, str(self.path)],
                      dict(os.environ, OMARCHOHARD_SELECTED_FILE=stamp))
        self.key = self.name.get_text()
        if not re.fullmatch("[a-zA-Z0-9][a-zA-Z0-9_-]{0,47}", self.key):
            self.error("Start with a letter or number. Use up to 48 letters, numbers, hyphens or underscores.")
            return
        if self.installed:
            self.launch("pin")
            return
        root = Path(os.getenv("XDG_DATA_HOME") or Path.home() / ".local/share") / "omarchohard-windows"
        self.directory = root / self.key
        try:
            if not root.is_absolute() or root.is_symlink() or not str(root).isprintable():
                raise OSError
            root.mkdir(mode=0o700, parents=True, exist_ok=True)
            self.directory.mkdir(mode=0o700)
        except FileExistsError:
            self.error("That name is already in use. Choose another launcher name.")
            return
        except OSError:
            self.error("Cannot create the app folder. Check your data directory and available space.")
            return
        self.install = bool(self.mode.get_selected())
        if self.install:
            self.copy = self.directory / self.path.name
            self.work("Saving a private copy of the installer…", snapshot,
                      (self.path, self.copy, self.info), "prepare")
        else:
            self.launch("prepare")

    def launch(self, action):
        try:
            if self.source:
                verify(os.fstat(self.source.fileno()), self.info)
            verify(self.path.lstat(), self.info)
        except (OSError, ValueError):
            self.failed("The selected file changed or disappeared.")
            return
        finally:
            if self.source and action == "setup":
                self.source.close()
                self.source = None
        args = [self.cli, "win", action, self.key]
        if action != "prepare":
            args.append(str(self.copy if action == "setup" else self.path))
        label = {"prepare": "Preparing this app for its first launch…",
                 "setup": "Follow the steps in the installer window.",
                 "pin": "Adding your launcher…"}[action]
        after_prepare = "setup" if self.install else "pin"
        self.work(label, subprocess.run, (args,), after_prepare if action == "prepare" else action + "-done")

    def work(self, label, func, args, next_step):
        self.busy = True
        self.group.set_sensitive(False)
        self.button.hide()
        self.button.set_sensitive(False)
        self.spinner.show()
        self.spinner.start()
        self.status.remove_css_class("error")
        self.status.set_label(label)
        job = self.pool.submit(func, *args)

        def poll():
            if not job.done():
                return True
            self.busy = False
            self.spinner.stop()
            self.spinner.hide()
            if self.closed:
                if next_step == "prepare" and not job.exception():
                    job.result().close()
                self.destroy()
                return False
            try:
                result = job.result()
                if next_step == "prepare":
                    self.source = result
                    self.launch("prepare")
                elif result.returncode:
                    if next_step in ("setup", "pin"):
                        self.retry = "prepare"
                        self.heading.set_label("Couldn’t prepare this app")
                        self.status.set_label("Check that Wine is installed and you have enough disk space. "
                                              "Your settings are saved.")
                        self.show_recovery()
                        self.button.set_label("Try again")
                        self.button.set_sensitive(True)
                        self.button.show()
                    else:
                        self.failed("Check the program requirements before trying again.")
                elif next_step == "pin-done":
                    self.heading.set_label("Ready to open")
                    self.finish(f"Find {self.key} in your app launcher.")
                elif next_step == "setup-done":
                    # A bootstrapper can exit before its child dialogs finish.
                    self.awaiting_finish, self.path = True, None
                    self.heading.set_label("Finish installation")
                    self.group.hide()
                    self.status.set_label("Complete every step in the installer. When its windows have closed, "
                                          "continue here to choose your app.")
                    self.button.set_label("Installation finished")
                    self.button.set_sensitive(True)
                    self.button.show()
                else:
                    self.launch(next_step)
            except (OSError, ValueError) as exc:
                self.failed(str(exc))
            return False

        GLib.timeout_add(75, poll)

    def failed(self, reason):
        self.heading.set_label("Couldn’t add this app")
        self.finish(f"{reason}\nYour original files are untouched by the launcher.")
        self.show_recovery()

    def show_recovery(self):
        self.recovery = details = Gtk.Expander(label="Resume from the terminal", halign=Gtk.Align.CENTER)
        commands = Gtk.Label(label=f"omarchohard win list {self.key}\nomarchohard win pin {self.key} /path/to/app.exe"
                                   f"\nomarchohard win setup {self.key} /path/to/setup.exe",
                             selectable=True, wrap=True, css_classes=["monospace"], margin_top=8)
        details.set_child(commands)
        self.status.get_parent().insert_child_after(details, self.status)

    def finish(self, message):
        self.group.hide()
        self.status.remove_css_class("dim-label")
        self.status.set_label(message)
        self.status.set_selectable(True)
        self.button.show()
        self.button.set_label("Close")
        self.button.set_sensitive(True)
        self.button.disconnect_by_func(self.confirm)
        self.button.connect("clicked", lambda *_: self.close())


if __name__ == "__main__":
    application = Adw.Application(application_id="com.dbaney.Omarchohard", flags=Gio.ApplicationFlags.NON_UNIQUE)
    application.connect("activate", lambda app: Setup(app, *sys.argv[1:]).present())
    sys.exit(application.run(sys.argv[:1]))
