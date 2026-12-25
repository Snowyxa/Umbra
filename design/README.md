# Logo

**Mark:** the blade (Follow-through), mirrored and 10% taller. One blade swings down into the dark
and up again; light catches its edge. **Wordmark:** lowercase "umbra" in Comfortaa Medium (OFL), smooth
and round like the blade, close-set. The same font file the app uses on the startup screen and Profile.

## What it means

- **Umbra** is Latin for "shadow": the darkest part of a shadow.
- **The blade** is darkness that holds an edge of light: the shadow at the bottom is rest and
  recovery, the light rising up the tall tip is effort and getting stronger.

Main colours in the app (Ice): ink `#0B1218`, ice white `#EAF8FF`, ice blue `#7FE0FF`.
The main app icon is Navy. The others: Ice, Original, Sakura, Matcha, Silver, Gold (Eclipse) and Pearl
(Profile > Appearance). Picking a theme puts its icon on.

## Making the files

`python3 design/brand.py` (needs `pip install cairosvg pillow`) writes every logo file from
`source/`: the eight app icons and their previews, LogoMark, the wordmark, the SVGs here and
`app-icon-preview.png` (the icon SideStore shows). The SVGs hold the letters as paths, so no font is needed.
