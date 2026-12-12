# Plasma Depth Wallpaper

A KDE Plasma 6 wallpaper that gives ordinary pictures depth. A depth-estimation model works out
how far away every pixel is; a shader then slides each pixel in proportion to its depth while
the view slowly sways and leans toward the pointer. Near ground moves a lot, cliffs a little,
the sky hardly at all.

Live weather and time of day are drawn *inside* the picture, between its far and near parts:

- rain and snow in two layers, one behind the landscape and one in front of it
- fog behind the peaks and ground mist in front
- lightning that flashes behind the landscape and turns it to silhouette
- a warm tint at sunrise and sunset, and a dark blue grade at night

Pictures rotate on a timer. No pictures are included: bring your own.

## Requirements

- KDE Plasma 6 (developed on Plasma 6.8, Qt 6.11, Fedora)
- [uv](https://docs.astral.sh/uv/) for the tools; it fetches their Python dependencies on first run
- ImageMagick (`magick`) for `depthclock-add`
- A GPU. With software rendering the pictures are shown flat.

## Install

```sh
git clone https://github.com/bkovaluk/plasma-depth-wallpaper
cd plasma-depth-wallpaper && ./install.sh
```

This links the wallpaper into `~/.local/share/plasma/wallpapers` and the tools into
`~/.local/bin`. Then right-click the desktop, choose *Configure Desktop and Wallpaper*, and
pick the wallpaper type **Depth**.

## Adding pictures

```sh
mkdir -p ~/Pictures/DepthClock/inbox
cp some-landscape.jpg ~/Pictures/DepthClock/inbox/
depthclock-add
```

`depthclock-add` prepares everything in the inbox and files the originals under `inbox/done`.
The first run downloads the depth model (about 99 MB) to `~/.cache/depthclock`. For each
picture it writes the picture itself, a depth map (`.depth.png`), and a cut-out of everything
that is not sky (`.fg.png`).

Landscapes with open sky work best. If the cut between sky and land is wrong, set it by hand
with `depthcut -t 0.2 picture.jpg` (0 to 1; higher keeps only nearer things in front). The
value is remembered for that picture.

## Tuning

`depthclock-edit` opens the scene full screen:

| Key | Does |
|-----|------|
| `←` `→` | previous / next picture |
| `A` `D` | pan a picture that is wider than the screen |
| `X` | weather and day/night effects on or off for this picture |
| `W` `T` | try out each kind of weather and time of day (not saved) |
| `Esc` | save and quit |

The wallpaper settings hold the picture folder, the rotation interval, the depth strength,
a switch for each effect, and a city. Weather and sun times come from
[Open-Meteo](https://open-meteo.com/), which is sent only the city name and then that city's
coordinates. With no city set there is no weather and sunrise and sunset use fixed times.

## How it is put together

- `package/` is the Plasma wallpaper: `Scene.qml` is the whole scene, `depth.frag` the parallax
  shader (rebuild `depth.frag.qsb` with Qt's `qsb --qt6` after editing it).
- `tools/depthcut` makes the depth map and cut-out with
  [Depth Anything V2 Small](https://huggingface.co/onnx-community/depth-anything-v2-small).
- `tools/preview` renders one frame to a PNG without touching the desktop.
- `tools/make-fog.py` regenerates the tileable fog texture.

The tool and folder names say "depthclock" because the first version tucked a clock behind
the landscape.
