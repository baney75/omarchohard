# School, research and office workflows on Omarchy

Use the [Nightly installer](../README.md#school-and-office-apps-nightly) for these commands. Pick just the tools you need with `omarchohard apps pick`. Removing a shortcut leaves your account and files alone.

## Students

Run `omarchohard add student` for Classroom, Google Drive, Docs, Calendar and research tools. For your course site, replace the example with the permanent HTTPS address from your school.

```sh
omarchohard portal canvas https://campus.instructure.com/
omarchohard login canvas
omarchohard launch canvas
```

Use `moodle` or `blackboard` in place of `canvas` if needed. Check the address before you sign in. Keep temporary login links out of your configuration. If your school requires a managed device, use one it approves. [Respondus LockDown Browser](https://support.respondus.com/hc/en-us/articles/4409607170459-What-are-the-computer-requirements-for-installations-of-Respondus-LockDown-Browser) does not list Linux. Arrange a supported device or a campus lab before exam day.

## Researchers

```sh
omarchohard add scholar zotero overleaf github
omarchohard ready research
```

The Zotero shortcut opens your web library. For local citations in Writer, check for [Zotero desktop, LibreOffice and Java](https://www.zotero.org/support/system_requirements). A launcher on PATH does not prove the integration works. If you use a sandboxed package, the launcher might be invisible to this check.

Open a blank Writer document. Use the Zotero toolbar to insert a citation, then add a bibliography. If the toolbar is absent, check the [word processor plugin](https://www.zotero.org/support/word_processor_plugin_installation) in Zotero settings. For a shared LaTeX project, run `omarchohard launch overleaf`.

## Instructors

```sh
omarchohard add classroom slides forms meet zoom
omarchohard new slides
omarchohard ready meetings
```

Run the check in your Omarchy session. It looks for an active PipeWire user service and asks the running [ScreenCast portal](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.ScreenCast.html) which sources it advertises. If either is missing, check the [Hyprland screen sharing guide](https://wiki.hypr.land/useful-utilities/screen-sharing/). An idle portal may start when you first try sharing. Run the check again afterward.

Try a private meeting before class. Confirm the selected screen or window, microphone and camera. [Zoom's desktop app on Wayland](https://support.zoom.com/hc/en/article?id=zm_kb&sysparm_article=KB0060596) limits sharing to a whole desktop or whiteboard. Close grade books and private chats before sharing the entire display.

## Office workers

```sh
omarchohard add office
omarchohard portal work https://login.example.org/
omarchohard login work
omarchohard launch slack
```

Replace the example with your company's permanent sign-in page. Finish MFA in the browser. Use the same browser profile for each app that shares your work login. Separate profiles keep separate sessions. A company can still require a specific browser or device. Check [Teams for Web browser support](https://learn.microsoft.com/en-us/microsoftteams/teams-client-web) before an important call.

## Reading the results

`omarchohard ready` runs both checks without opening an app or requesting screen access. Exit 0 means the selected prerequisites were found. For meetings, either a screen or a window is sufficient. Exit 1 means something is missing or could not be checked. Exit 2 means the arguments were invalid. Each service check has a two-second timeout and a one-second grace period. Use `omarchohard doctor` separately for launcher and file integration checks.
