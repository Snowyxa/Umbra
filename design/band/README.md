# Band drawing

How the dotted band on the Band page is made:

1. `fit.py` fits a 3D band model (`model.py`) to the outline of a reference photo
   (mask saved as `/tmp/mask.npy`). It searches the camera angle and the band's
   proportions until the outlines overlap (about 92% match). Result: `best.npy`.
2. `shade.py 1000` renders the model and saves depth, normals and lighting (`/tmp/fit/g.npz`).
   Set `PH=0.13` for the sensor height used in the app.
3. `CLEAR=1 SP=3 python3 stipple.py out.png` turns that into white dots:
   more dots where it's bright, a knit pattern on the fabric, stripes on the folded tail,
   and a dotted outline on every edge.

Scripts expect their files in `/tmp/fit`.

## Turning band (BandCloud.bin)

The Status tab shows the band turning slowly. It's a fixed cloud of dots on the model's surface:

1. `cloud.py` samples the surface, keeps more dots on metal, along a knit/rib pattern, and on edges.
2. `vis.py 0.75 120` works out which dots are hidden for each of 120 angles (every 3°).
3. `export.py` writes `Umbra/Resources/BandCloud.bin`, which `BandSpinner.swift` draws.
