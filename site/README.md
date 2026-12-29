# site

The public landing page, published by `.github/workflows/pages.yml` to
`https://jwcrystal.github.io/panelumi/`.

One page, no build step and no dependencies: `index.html` plus the app icon
converted from `Resources/AppIcon.icns`. Preview it with any static server:

```bash
python3 -m http.server 8000 --directory site
```

## Keeping it true

- **Copy is bilingual.** The HTML holds the Traditional Chinese; the English
  sits beside it in `data-en`. Edit both together, and use the app's own
  wording from `Resources/zh-Hant.lproj`. A visitor gets Chinese when the
  browser asks for it and English otherwise, and the choice made with the
  button in the header is remembered.
- **Colour lives in the tokens at the top of the page,** each written as
  `light-dark(light, dark)`. The page follows the system appearance; the
  **Dark Mode** row in the hero menu flips it for the current visit only.
- **The hero is a working mock.** `M` in the page script lists the rows shown,
  and says so on the page, because it is only part of the menu. The rows act
  on the page alone: hidden files, desktop icons, Dock, Screen Clean, Dark Mode
  and Night Shift change the drawing, the others change their subtitle.
- **The full list is `G`.** It mirrors the 18 switches in
  `Sources/PanelumiKit/SwitchCatalog.swift`, grouped. Change a switch there
  first, then here. "18" also appears in the hero, in the heading above the
  list and in the two description tags.
- **The commands in `BA` are the ones the app runs** (`FinderDefaults.swift`,
  `DockAutohideSwitch.swift`).
- **The editor picture is inline SVG.** Its toolbar follows
  `CaptureToolbarView` (`CaptureSession.swift`): the ten tools in
  `CaptureSession.Tool` order, then watermark, undo/redo, copy, save, pin and
  close. Redraw it by hand when the toolbar changes.
- **No version number appears on the page,** so a release does not need an
  edit here unless it changes behaviour the copy describes.

## Adding the demo video

The `#watch` section is hidden until there is something to show. Put the file
in `site/assets/`, replace the `.demo` placeholder with one of the two lines in
the comment above it, and remove `hidden` from the section. 16:10, 15 to 20
seconds: `⌥E`, drag a region, draw an arrow, `Enter`.

## Publishing

The repository's Pages source must be **GitHub Actions** (Settings › Pages).
The workflow deploys whenever a push to `main` touches `site/`, and can be run
by hand from the Actions tab.
