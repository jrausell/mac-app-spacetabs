# Presentation video

The current presentation runs for 75.6 seconds at 1920 × 1080 and 30 fps. It alternates a 3D desk (a MacBook, a Mac mini, one monitor and then a second, vertical one) with close views of an illustrated macOS desktop. Short captions carry the explanation, so it also works without sound.

## Sequence

| Time | Scene |
| --- | --- |
| 0:00 | Too many windows on a MacBook; the camera enters the screen. |
| 0:05 | Looking for one window among many, then a click on SpaceTabs in the Dock. |
| 0:09 | Every window takes its place in a zone, one zone switches tabs, and the zones carry the words. |
| 0:15 | Back to the desk: MacBook, Mac mini, and a second monitor in portrait. |
| 0:27 | A new window is dragged into B and becomes a tab. |
| 0:34 | Tabs: switch inside one zone while the others keep their selection, then in every zone. |
| 0:45 | The same drag moves a window to the vertical monitor. |
| 0:50 | Focus and the window carousel, across both monitors, and back to the zones. |
| 0:59 | Resize, search, profiles, shortcuts and restore. |
| 1:05 | The desk at dusk, open source, and the closing card. |

## Render locally

Requirements: macOS with its system fonts, Google Chrome in `/Applications`, Node.js 22 or later, Blender 5.1, and FFmpeg with H.264 and WebP support.

```sh
docs/storyboard/film/render.sh
```

The result is `.local/presentation-film/out/SpaceTabs-Presentation.mp4`, a high-quality master of about 36 MB. Add `--assets` to also replace the smaller copies in `docs/assets`. Work files need about 3 GB in the ignored `.local/presentation-film/` directory.

3D frames that already exist are kept, which makes a second run much faster. After changing `desk.py` or anything shown on the 3D screens, delete the affected files in `.local/presentation-film/r3d/f/`.

| Source in [`film`](film) | Purpose |
| --- | --- |
| `common.js`, `common.css` | Illustrated apps, icons, zones, wallpaper, and timing helpers. |
| `ui.html` | Interface up to 0:15, captions for the 3D scene, and monitor pictures. |
| `ui2.html` | Interface from 0:27 to 1:05. Times, camera positions and captions are the lists at the top of the script. |
| `end.html` | Closing card. |
| `desk.py` | Desk, lighting, camera and 3D captions, rendered with Blender's EEVEE. |
| `music.py` | Original 100 BPM soundtrack and effects, synthesized with NumPy. |
| `jobs.mjs`, `shoot.mjs` | List the interface frames and capture them with headless Chrome. |
| `render.sh` | Runs every step and encodes the result. |

## What it does and does not show

The artwork is an explanatory illustration, not a recording or evidence of real macOS Accessibility, focus, or gesture behavior. Rendering does not change running windows, app settings, or Accessibility permissions.

No screenshots, third-party music, or video footage are used. App names such as Figma, Excalidraw, Slack, Spotify and Claude only illustrate everyday work; their icons and windows are original simplified drawings. Those names belong to their owners, who have no relationship with SpaceTabs.

## README media

The README shows `docs/assets/spacetabs-presentation.webp`, a silent looping preview at 800 pixels and 10 fps, and links `docs/assets/spacetabs-presentation.mp4`, the full video with sound. Both stay below 10 MB. Branding uses `Resources/icon-main-transparent.png`.

## Earlier version

The first 70-second presentation followed the [storyboard](README.md). Its renderer remains available as `render_desktop_video.py`, with `render_concept.py` and `desktop_art.py`; it needs Python 3 with Pillow and FFmpeg, and writes to `.local/presentation-desktop/`.
