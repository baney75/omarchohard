# The paper owl

The [launcher icon](../share/omarchohard/icons/omarchohard.svg) is the original source for the Omarchohard mark. The eyebrows and lower edges trace an open book. Two facing pages meet below a gold beak. The same silhouette works in the launcher, a browser tab and the project header.

Use the SVG on transparent backgrounds. Keep its square viewBox and leave at least one pupil radius of space on each side when pairing it with text. Use 16 pixels or more for a favicon, 32 to 48 for navigation and 72 or more for a standalone illustration. For a wordmark, set **omarcho** in bold lowercase sans and *hard* in a contrasting italic serif, with no space between them. Keep the name as accessible text.

| Part | Color |
| --- | --- |
| Face and pupils | `#123439` |
| Upper pages | `#54DAB0` |
| Left and right pages | `#0B8377` and `#20B596` |
| Eyes | `#FFF9E9` |
| Beak | `#FFB53E` |

Omarchohard is an independent project. Keep the owl separate from vendor marks. Use product names only to identify the software people can open. Leave space for the independence disclosure on descriptions of the project.

To export a transparent icon from the repository root, run

```sh
rsvg-convert -w 512 -h 512 share/omarchohard/icons/omarchohard.svg -o omarchohard.png
```
