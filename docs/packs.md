# Choose your own apps

Run `omarchohard add` in a terminal. Choose apps from the catalog, give an internal web app a short name and its official address, or open a local app list. Nothing starts at sign-in. You keep your browser profile and your existing launchers. No organization policy is imported.

## Use a list from work or school

1. The importer uses Python 3 from Arch. Save the JSON file and run `omarchohard import ~/Downloads/team.json`.
2. Check the destinations. Use Space and Enter to choose what to add. In the plain terminal enter the numbers you want. An empty selection changes nothing.
3. Native Arch packages have a separate confirmation. Check the package manager's transaction before proceeding. The list cannot add repositories or run an installer script.

Use `omarchohard import team.json --preview` to see the choices without making changes. With no terminal this is the default. Preview shows local addresses, so avoid pasting it into public logs. Use `--apply` for unattended web shortcuts only. A conflict stops the import before installation. Package installation happens first. A failure leaves the web settings alone. If desktop file creation is interrupted, retry the import or run `omarchohard apps repair`.

Remove shortcuts with `omarchohard remove slack org_help`. This keeps saved portal addresses for reuse. Remove system packages separately with the package manager after checking dependencies.

## Share a list

```sh
omarchohard export > apps.json
omarchohard export --include-portals > team.json
```

The first command exports known web app IDs only. The second includes enabled local portal addresses. Review those before sharing. Neither command exports credentials, browser data or a list of installed system packages. Administrators and agents can add optional repository package names by hand.

```json
{
  "format": "omarchohard-apps-v1",
  "apps": ["drive", "docs", "slack"],
  "portals": [{"id": "org_help", "url": "https://support.example.org/"}],
  "packages": ["libreoffice-fresh"]
}
```

Use permanent HTTPS home pages. Each list accepts up to 64 distinct entries. The file must fit in 64 KiB. A managed device profile is a different format and cannot be imported here.
