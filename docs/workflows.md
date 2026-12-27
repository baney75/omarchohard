# School, research and office workflows on Omarchy

Use the [Nightly installer](../README.md#school-and-office-apps-nightly) for these commands. Pick just the tools you need with `omarchohard apps pick`. Removing a shortcut leaves your account and files alone.

## Students

Run `omarchohard add student` for Classroom, Google Drive, Docs, Calendar and research tools. For your course site, replace the example with the permanent HTTPS address from your school.

```sh
omarchohard portal canvas https://campus.instructure.com/
omarchohard login canvas
omarchohard launch canvas
```

Use `moodle` or `blackboard` in place of `canvas` if needed. Check the address before you sign in. Keep temporary login links out of your configuration. If your school requires a managed device, use one it approves. See [exam device requirements](#respondus-lockdown-browser) before a proctored test.

## Researchers

```sh
omarchohard add scholar zotero overleaf github
omarchohard ready research
```

The Zotero shortcut opens your web library. For local citations in Writer, check for [Zotero desktop, LibreOffice and Java](https://www.zotero.org/support/system_requirements). A launcher on PATH does not prove the integration works. If you use a sandboxed package, the launcher might be invisible to this check.

Open a blank Writer document. Use the Zotero toolbar to insert a citation, then add a bibliography. If the toolbar is absent, check the [word processor plugin](https://www.zotero.org/support/word_processor_plugin_installation) in Zotero settings. For a shared LaTeX project, run `omarchohard launch overleaf`.

## Instructors

```sh
omarchohard add teacher
omarchohard exam forms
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

## Exam preparation

Run `omarchohard exam` and use the arrow keys or type the number shown. Choose **Back** to leave. Use `omarchohard exam guide` for a quick checklist with no prompts. Neither opens a course until you choose one.

On a personal laptop, you can use a single tool without installing a bundle or enrolling the device. If the instructor allows a standard browser, open the course home with `omarchohard exam canvas`, `moodle`, `blackboard`, `school` or `classroom`. Check the address in the browser before signing in. The school controls redirects, sign-in and exam requirements. Opening a home page does not verify eligibility.

For practice, testing support and loaner reservations, substitute the permanent HTTPS home pages your school provides. These commands also create launcher shortcuts. Never save an attempt link, reservation token or sign-in callback.

```sh
omarchohard portal practice https://practice.example.edu/
omarchohard portal exams https://testing.example.edu/
omarchohard portal loaners https://loaners.example.edu/
omarchohard exam practice
```

**Teachers** can open Forms with `omarchohard exam forms` for ordinary quizzes or use their course site. For a restricted assessment, publish the required software, a practice assessment and a supported lab or loaner option ahead of time. Check accommodations with the testing office.

**Older laptops** can start with `omarchohard add classroom` alone. The teacher set adds eight shortcuts and starts no background service. If you already had Drive and Docs, undo the six other additions with `omarchohard remove sheets slides calendar meet forms classroom`.

## Respondus LockDown Browser

Run `omarchohard ready respondus` when a syllabus requires LockDown Browser. It returns 1 on Omarchy and explains the device requirement. It opens nothing. This check is separate from the general meeting and research checks.

[Respondus lists supported operating systems](https://support.respondus.com/hc/en-us/articles/4409607170459-What-are-the-computer-requirements-for-installations-of-Respondus-LockDown-Browser) and [rules out virtual machines](https://support.respondus.com/hc/en-us/articles/4409604116123-I-receive-a-warning-The-browser-cant-be-used-in-virtual-machine-software-such-as-Virtual-PC-VMWare-and-Parallels). Linux, Wine and virtual machines are unsupported. If the laptop already dual boots, ask whether the installed physical Windows system qualifies. Use only an approved device and follow your school's instructions. Confirm which devices your institution allows, reserve a campus lab or loaner and take the practice exam on that device.

Save your testing center's permanent support page if it has one. Use the support site, never a private exam link.

```sh
omarchohard portal exams https://testing.example.edu/
omarchohard launch exams
```

## Company software

Ask IT which route it supports for each application. An internal web tool, a published Windows application and a managed laptop have different requirements.

**Internal web tools.** Connect to the required company network first. Replace each example with an official home page. Use `org_` followed by 1 to 24 lowercase letters. Each app gets its own launcher and uses your selected browser profile. Your organization controls SSO, MFA and device compliance.

```sh
omarchohard portal org_payroll https://pay.example.org/
omarchohard portal org_inventory https://stock.example.org/sso
omarchohard login org_payroll
omarchohard launch org_inventory
omarchohard remove org_inventory
```

Removing a launcher keeps its local address for `omarchohard add org_inventory`. Repeating the portal command changes the address. Choose a short name you are comfortable seeing in the launcher. Addresses are stored locally in configuration and desktop entries. Never paste a private launch ticket, token or callback. If your app needs a deep link, save the main portal and select the app after signing in.

**Published applications.** If IT assigned you a desktop or application, use its approved web client. For [Windows App](https://learn.microsoft.com/en-us/windows-app/get-started-connect-devices-desktops-apps?pivots=azure-virtual-desktop&tabs=web-avd), the first example uses Microsoft's commercial cloud. For [Citrix Workspace for HTML5](https://docs.citrix.com/us/en/citrix-workspace-app-for-html5/citrix-workspace-app-for-html5.html), replace the second example with your organization's store. Browser access must be enabled by the administrator.

```sh
omarchohard portal org_windows https://windows.cloud.microsoft/
omarchohard portal org_citrix https://access.example.org/Citrix/StoreWeb/
omarchohard login org_citrix
```

**Local Windows software.** If IT permits a personal Windows VM and you have already configured desktop Office, `omarchohard desktop run "$HOME/Downloads/ApprovedInstaller.msi"` opens a trusted installer in that VM. Run `omarchohard desktop apps` afterward to rescan supported WinApps entries. Drivers, device certificates, security agents and hardware keys can require a managed machine. Use the company device when policy or the software requires it.

## Reading the results

`omarchohard ready` runs both checks without opening an app or requesting screen access. Exit 0 means the selected prerequisites were found. For meetings, either a screen or a window is sufficient. Exit 1 means something is missing or could not be checked. Exit 2 means the arguments were invalid. Each service check has a two-second timeout and a one-second grace period. Use `omarchohard doctor` separately for launcher and file integration checks.
