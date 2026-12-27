# Campus on the Omarchy bar

Campus is an optional shortcut menu for people with their own Linux account. Click **Campus**, open **Microsoft 365** and sign in through the university. Complete any MFA in the browser. Open **OneDrive** for school files. The provider decides which apps can reuse a login. Campus never asks for a password.

## Open an app outside the list

Choose **Find installed apps**. Type part of a name or desktop ID. Use the arrow keys to choose a result and press Enter, or click it. Escape closes search. If an app fails to open, check the installation and try again in the same search.

Campus reads the desktop entries on this computer. Apps installed by campus IT or a package manager can appear without a catalog update. For a missing app, check that it has a visible desktop entry in the current session. Search runs locally and clears on close or lock. Machine-specific results stay out of the roaming pin file.

## Install, update or remove

Use an Omarchy release with [shell plugins](https://github.com/omacom/omarchy/blob/quattro/manual/32-shell-plugins.md), Quickshell, GIO, GTK 3 (for `gtk-launch`) and Python 3. Review the repository before enabling it. Plugins execute as your account.

```sh
omarchy plugin add https://github.com/baney75/omarchohard.git --enable
```

Choose a bar section if prompted. The plugin works without installing the Office bundle. It uses the installed Omarchohard browser profile when available and otherwise opens public links in the default browser. To add **School portal**, use the optional Nightly CLI and replace the example with your university's permanent HTTPS address.

```sh
omarchohard portal school https://portal.example.edu/
```

Use `omarchy plugin update omarchohard.campus` for plugin updates. Use `omarchy plugin remove omarchohard.campus` to remove the widget. Neither changes your Omarchohard release channel. Removal leaves your pins and browser data in place.

## Between computers

Choose **Pin** to move an app to the top. Reopen Campus to see changes. The only saved data is a list of app IDs in `$XDG_CONFIG_HOME/omarchohard-campus/campus-pins.json`, normally under `~/.config`. Files in OneDrive stay in the student's Microsoft account. Browser profiles and session tokens are outside the pin file.

- With local homes, pins stay on each computer. There is no enrollment or background sync.
- With one private campus home mounted on several computers, each login reads the same pins. Use storage with working POSIX locks and atomic renames. A concurrent edit can cause a warning. Reopen Campus and repeat the change.
- Use a separate, local browser profile per OS user and machine. Never share a generic lab login or copy a browser profile between computers. Keep replicated folders such as OneDrive out of the configuration path. If storage is unavailable, reconnect it before editing pins. Check folder ownership and access before retrying. Preserve a damaged file for recovery.

## Campus IT pilot

Provision individual Linux sessions first. For Active Directory, use the institution's existing [SSSD setup](https://wiki.archlinux.org/title/SSSD) or its approved equivalent. For an Entra-only campus, [Microsoft's Linux broker](https://learn.microsoft.com/en-us/entra/identity/devices/whats-new-linux) supports specific distributions. Arch is outside that support matrix. A third-party login provider such as [Himmelblau](https://himmelblau-idm.org/docs/introduction/) requires separate evaluation and approval. The plugin does not configure PAM or device compliance. Keep an independent recovery login.

Use two test accounts on two lab machines. Confirm the first user's pins follow them, the other user sees separate pins, and a logout closes the session. Test the university portal, MFA, OneDrive file access and any conditional access policy in each account. Use a public kiosk profile instead of this plugin for anonymous visitors.
