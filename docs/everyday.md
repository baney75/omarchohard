# Everyday apps on Omarchy

Open an app once with `omarchohard launch turbotax`. To keep it in your
desktop launcher, run `omarchohard add turbotax` or choose it in
`omarchohard apps pick`. These commands use the optional app catalog in
the development build. Stable 0.3.0 does not include that catalog.

| Task | App IDs | What opens |
| --- | --- | --- |
| Prepare a US return | `turbotax`, `taxact` | TurboTax Online sign-in or TaxAct's US site |
| Run a business | `quickbooks`, `xero`, `salesforce` | QuickBooks Online, Xero or Salesforce sign-in |
| Sign and review documents | `docusign`, `acrobat` | Docusign or Acrobat on the web |
| Analyze data | `matlab`, `posit`, `colab` | MATLAB Online, Posit Cloud or Google Colab |
| Graph or design | `desmos`, `onshape` | Desmos Graphing Calculator or Onshape |

The browser shows the address and uses your chosen profile. Check the
address before signing in. Omarchohard supplies no account details, does
not upload local files and does not enroll the computer. A shared browser
profile can already be signed in. Use only an account and services approved
for the files you handle. Your school or company may require its own login
page, license or managed device.

## If an app is missing

- **Already installed on Linux?** Open it from the system menu or use Find
  installed apps in the optional Campus bar. For scripts or a key binding,
  use the desktop file ID, for example
  `omarchohard launch --installed org.zotero.Zotero` for the Zotero Flatpak.
  The `.desktop` suffix is optional. GTK resolves the entry. This command
  accepts no executable paths or extra arguments.
- **Website or internal service?** Use `omarchohard open https://portal.example.edu/`
  with the official address. Pin the company homepage with
  `omarchohard portal work https://portal.example.org/`. Avoid copying a
  sign-in redirect or a link with a token.
- **Windows-only program?** On a configured Windows guest,
  `omarchohard desktop run "$HOME/Downloads/YourInstaller.exe"` opens a trusted
  installer in Windows. Use this only when the vendor supports the environment.
  The guest can access shared files. On a low-memory laptop, an approved
  remote desktop can keep that workload off the laptop. Some exams and
  managed software require a supported physical device.

## Before moving a workflow

A web edition can differ in license, file formats, offline support and
add-ins. Check [TurboTax Online](https://ttlc.intuit.com/turbotax-support/en-us/help-article/product-system-requirements/turbotax-online-system-requirements/L7zfcGG5b_US_en_US)
and [Desktop](https://turbotax.intuit.com/personal-taxes/cd-download/tta-system-requirements/)
separately. A desktop purchase does not make the Linux shortcut a desktop
installation. Check [TaxAct requirements](https://support.taxact.com/support/932/system-requirements)
and [QuickBooks requirements](https://quickbooks.intuit.com/learn-support/en-us/help-article/product-system-requirements/system-requirements-quickbooks-online-accountant/L3nbfnOxn_US_en_US)
before moving an existing workflow. [Adobe's supported systems](https://helpx.adobe.com/acrobat/web/get-set-up/learn-the-basics/technical-requirements.html)
do not list Linux for Acrobat web. For complex forms, test a blank copy
before relying on it. Onshape needs working WebGL graphics.

Run `omarchohard apps repair` to recreate missing shortcuts, or
`omarchohard remove turbotax` to unpin one. Removing a shortcut leaves
browser sessions alone. After reverting to 0.3.0, existing links can open
in an app window without the address bar. For sensitive sign-ins on that
version, navigate directly in a regular browser.
