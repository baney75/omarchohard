# Open a Windows app on Omarchy

This experimental command runs Windows executables locally through Wine.
It needs a working Linux graphics session, a Wine installation with the
matching wineserver, and enough disk space for each app's Windows files.
Use a trusted installer or portable executable. A Wine prefix keeps settings
separate. **It does not restrict access to your files or network.**

## Add an app without the terminal

Choose **Add Windows App** from the setup shortcut’s actions, or run
`omarchohard win add`. The picker needs Python, python-gobject, GTK 4 and
libadwaita. Select the file, check the launcher name and choose how to open it.

* **Portable app** keeps the EXE in place. Adding it prepares its Windows
  files without running the EXE. Keep its folder where it is.
* **Installer** saves a private copy of a standalone EXE or MSI in the app
  folder. If setup needs neighboring files, use the terminal instructions
  below to run it in its original directory. Wait for every installer window
  to finish. Click **Installation finished**, select the installed program
  and add it to your launcher.
  Installers control the appearance and behavior of their own windows.

Closing during preparation stops the next step. Once the installer is running,
cancel in its own window. The app folder stays available for repair. Use
`win list` and `win pin` below to finish with the same name.

## Open a Linux document

Use **Open File** in the pinned shortcut’s actions, drag files onto the
shortcut where supported, or run `omarchohard win open Editor "$HOME/Documents/Notes.txt"`.
The app edits the original through Wine’s Z drive. Saving can overwrite
it. Omarchohard leaves file associations alone. Use local files with names
that Windows accepts and keep Z mapped to the Linux root.

## Portable program

Keep the program and its supporting files together. Pin the executable,
then prepare it while you do something else.

```sh
omarchohard win pin Editor "$HOME/Apps/Editor/Editor.exe"
omarchohard win warm Editor
```

Open **Editor** from the application menu, or run `omarchohard win run Editor`.
Warming prepares the Windows files without opening the editor. The first
launch can do that work instead. To try a program without a shortcut, run
`omarchohard win run Editor "$HOME/Apps/Editor/Editor.exe"`.

## Program with an installer

Use absolute file paths and one short name throughout. These examples use a fictional lab program.

```sh
omarchohard win setup Lab "$HOME/Downloads/Lab Setup.msi"
omarchohard win list Lab
```

An EXE installer works with the same command. Finish the vendor's setup,
then pin the main program using the full path printed by `win list`.
For example, with the default data directory:

```sh
omarchohard win pin Lab "$HOME/.local/share/omarchohard-windows/Lab/prefix/drive_c/Program Files/Lab/Lab.exe"
```

Use the same name for later updates. If a file moves, repeat `win pin`
with its new location. `omarchohard win unpin Lab` removes just the menu
entry and saved executable path. It preserves installed files, settings
and the Wine runtime choice.

## Speed and graphics

`win warm` starts the app's Wine session and asks the server to stay
available for 30 idle seconds. It uses memory during that time. It does
not create a login service. Opening the application can still take time.

Start with **auto**. To change a preference, close the application's
windows, let its previous session exit and run one of these commands.

| Command | What it requests |
| --- | --- |
| `omarchohard win graphics Lab auto` | Follow the desktop session's graphics settings. |
| `omarchohard win graphics Lab software` | Use Mesa software OpenGL to diagnose blank windows or driver failures. This uses CPU time and does not switch Vulkan apps to software. |
| `omarchohard win graphics Lab mesa` | Ask Mesa for the first nondefault GPU on a multi-GPU machine. |
| `omarchohard win graphics Lab nvidia` | Request NVIDIA PRIME offload with the NVIDIA GLX vendor on a configured hybrid system. |

`omarchohard win graphics Lab` shows the saved preference. The driver
determines what is available. These options do not install drivers, change
the desktop or benchmark your GPU. See [Mesa](https://docs.mesa3d.org/envvars.html)
and [NVIDIA PRIME](https://download.nvidia.com/XFree86/Linux-x86_64/525.78.01/README/primerenderoffload.html).

## Compatibility

Omarchohard looks for Wine on your path, then an existing Omarchohard
Office runtime. Each app keeps that runtime path and a separate prefix
under `$XDG_DATA_HOME/omarchohard-windows` (normally
`~/.local/share/omarchohard-windows`). This directory survives CLI removal. Restore the same runtime if it goes
missing. Initial setup skips the optional Mono and Gecko download dialogs.
If the program needs .NET, a particular browser component or a hardware
driver, check the vendor's requirements before continuing. Run the program
from a terminal for diagnostics.

The launcher does not certify TurboTax Desktop, QuickBooks Desktop,
proctoring software or your employer's device checks. Keep a supported
machine available for required workflows until you have verified your
specific version, sign-in, files, printing and updates.
