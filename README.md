# SpaceTabs

> If you use X.com, check out my other projects at [captainx.team](https://captainx.team). Follow my open-source ideas and side projects on [X · @jrausell](https://x.com/jrausell).

<p align="center">
  <img src="Resources/icon-main-transparent.png" width="112" height="112" alt="SpaceTabs app icon">
</p>

<h2 align="center">Your windows. Your zones. Every monitor.</h2>

<p align="center">A native macOS window manager with independent tabs in every zone.</p>

<p align="center">
  <a href="#get-started">Get started</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#tab-spaces">Tab Spaces</a> ·
  <a href="#default-controls">Controls</a> ·
  <a href="#contributing">Contributing</a> ·
  <a href="#documentation">Documentation</a>
</p>

<p align="center">
  <a href="docs/assets/spacetabs-presentation.mp4">
    <picture>
      <source media="(prefers-reduced-motion: reduce)" srcset="docs/assets/readme-layout.svg">
      <img src="docs/assets/spacetabs-presentation.webp" width="960" alt="SpaceTabs animated presentation: drag windows into zones, switch independent tabs, move a window to a vertical monitor, and browse every window in the carousel">
    </picture>
  </a>
</p>

[Watch the full 75-second presentation with sound](docs/assets/spacetabs-presentation.mp4) · 1920 × 1080, 30 fps. *Animated illustration, not a screen recording.*

SpaceTabs gives each part of your desktop its own group of app windows. Keep notes on the left, your main work in B, and a terminal nearby. Switch tabs inside one zone while the other zones keep their selections. **Choose which windows become tabs, and keep your other apps working as usual.**

Built with **Swift, SwiftUI, AppKit, and the public macOS Accessibility API**. No third-party Swift packages. Your windows stay in their original apps, with the normal macOS menu bar and Dock.

**Status:** working prototype for macOS 15+. Source builds are available; public release preparation is in progress. The current source adds **experimental independent workspaces per monitor and macOS desktop**; real desktop validation is in progress. The source code is available under [GNU GPLv3](LICENSE).

## How it works

1. **Choose a layout.** Choose columns or stack two or three full-width rows.
2. **Assign your apps.** Put windows into a zone from Settings, or drag them onto a zone target.
3. **Switch within each zone.** Click a tab to bring its window forward. Other tabs stay open without being minimized.
4. **Bring your workspace back.** Choose SpaceTabs in Command-Tab or click its Dock icon to bring every zone's selected window forward, with final focus in B.

SpaceTabs uses one Dock and Command-Tab entry. After restoring your selected windows, it brings Settings to the front if you left its window open. Closed Settings stays closed; open it from the SpaceTabs menu or a zone's + button.

Rename a workspace with the pencil beside the Settings workspace selector; rename a profile from its **… → Rename…** menu.

For illustrated examples of profiles, workspaces, monitors, and macOS desktops, open **Settings → How To** or the question-mark button in the SpaceTabs menu. The menu groups desktops by monitor and offers actions for each workspace. See the [visual guide](docs/HOW_TO.md).

The bundled **SpaceTabs Desktop Menu** extension is experimental. **Its menu is not appearing on the maintainer’s iCloud-synced Desktop:** macOS can suppress Finder Sync menus in file-provider locations. Settings reports the iCloud limitation; use the menu bar panel or **Settings → Monitors and Desktops** to open, show, and restore workspaces. See [Desktop menu](docs/DESKTOP_MENU.md) for evidence, activation, and remaining tests.

## Tab Spaces

A tab space is a group of real app windows in one area of your desktop. The areas are called **zones**, labeled **A**, **B**, and **C**. Each zone has its own tabs and selected window: switch from an editor to a browser in B while your notes in A and terminal in C stay selected.

**Only the windows you choose become tabs.** Keep your other windows and apps independent and use them normally through the Dock, Command-Tab, or a click. You can assign an individual window without assigning every window from that app.

Choose from five layout templates:

| Template | Arrangement |
| --- | --- |
| **Two Rows** | A above B, initially 50/50. |
| **Three Rows** | A, B and C from top to bottom, initially equal. |
| **Two Columns** | A on the left, B on the right. |
| **A/C on the Left** | A above C on the left, with B on the right. |
| **A/C on the Right** | B on the left, with A above C on the right. |

**Resize the layout to suit your work.** Drag the vertical arrows to resize stacked rows, or the width handle to adjust columns. In either A/C template, drag the height handle to change the split between A and C. B remains the main zone in every template.

![SpaceTabs layout example: Notes and Finder in A, Editor and Browser in B, and Terminal and Messages in C](docs/assets/readme-layout.svg)

*Example: A/C on the Left. Colors and app names illustrate the layout; appearance is configurable.*

## Make the desktop yours

| Feature | What you can do |
| --- | --- |
| Independent tab groups | Keep several real app windows in each zone and switch them independently. |
| Five layout templates | Use two or three rows, two columns, or A/C on either side. B is always the main zone. |
| Visual resizing | Drag the width and height handles to adjust the layout. |
| Flexible tab bars | Keep bars fixed with reserved space, or let them float and hide. Customize colors and contrast. |
| Drag to organize | Reorder tabs, move them between zones, or assign a window with a modified drag. |
| Keyboard control | Customize shortcuts, navigate between zones, and search tabs and profiles. |
| Focused-window zoom | Temporarily expand the focused managed window, then restore its previous size. |
| Window carousel | Bring one window forward at 80% or full screen and slide through the others, then send them all back to their zones. |
| Workspaces and profiles | Separate tabs and layouts per monitor/desktop, saved assignments, and per-workspace Show/Restore. |
| Languages | Follow your Mac automatically, or choose English or Español in Settings. |
| Everyday options | Name zones, start at login, and inspect persistent problem logs when an app behaves differently. |

Assigning a closed app saves a rule without launching it. Compatible windows can join the assigned zone when you open that app.

### Add a second monitor

1. Click the SpaceTabs menu bar icon and find an empty desktop on the target monitor.
2. Choose **Create → New Workspace…**. Settings opens with the destination selected. Enter a name and choose a layout. A portrait display starts with **Two Rows** at 50/50.
3. Click **Create**. Hold **Control** and drag a window with the **right mouse button** into a highlighted zone. Release the button before Control to move and resize the window.

You can also start from an available profile. Each desktop has room for one workspace. Workspaces reopen when SpaceTabs starts; on a monitor with several desktops, choose **Open** on the first one. See the [two-monitor example](docs/HOW_TO.md#a-landscape-monitor-and-a-portrait-monitor) and [monitor guide](docs/MONITORS.md).

## Get started

### Requirements

- **macOS 15 or later.**
- **Xcode with Swift 6.** The reference toolchain is Xcode 26.3 / Swift 6.2.4.
- **Accessibility access** for the packaged SpaceTabs app to manage external windows.

### Build and open

From your local checkout:

```sh
Scripts/build-app.sh release
open dist/SpaceTabs.app
```

This packages SpaceTabs and its Settings helper. Use the packaged app as your normal installation so the manager and its Settings helper work together.

Without a configured certificate, builds use an ad hoc signature and macOS may ask for Accessibility access again after updates. For regular development, configure a stable identity using the [signing guide](SIGNING.md). If signing fails, the previous app in `dist` is kept.

To compile without packaging or a personal signing identity:

```sh
Scripts/build.sh release
```

### Set up your first workspace

1. Open SpaceTabs and grant Accessibility access when requested.
2. In **Settings → Apps**, assign open windows or installed apps to a zone.
3. In **Design**, choose a template and adjust the sizes for the selected workspace.
4. Tap **Control + Option + Command** together, then release all three to show the tab bars and switch tabs.
5. Optionally save a named snapshot in **Profiles**. Use **Release** when you want a window back outside the layout.

For an external screen, see [Profiles and monitors](docs/MONITORS.md). Use **Monitors and Desktops** to create a separate workspace on each monitor and desktop. Workspaces reopen at startup unless you turn that off in Settings → General.

## Default controls

`Control` is ⌃, `Option` is ⌥, `Shift` is ⇧, and `Command` is ⌘. Global shortcuts can be edited or disabled in **Shortcuts**.

| Action | Default control |
| --- | --- |
| Show tab bars | Tap and release Control + Option + Command |
| Search tabs and profiles | Control + Option + Space |
| Zoom or restore the focused managed window | Control + Option + Return |
| Open or leave the window carousel | Control + Option + F |
| Leave the window carousel | Control + Option + Escape |
| Change window in the carousel | Control + Option + Left / Right, or click a thumbnail |
| Switch between 80% and full screen in the carousel | Control + Option + Return |
| Focus A / B / C | Control + Option + 1 / 2 / 3 |
| Previous / next tab in the active zone | Control + Option + Left / Right |
| Move the selected tab to A / B | Control + Option + Shift + Left / Right |
| Move the selected tab to C | Control + Option + Shift + 3 |
| Release the selected window | Control + Option + Delete |
| Focus a neighboring zone | Control + Option + Command + arrow |
| Move to a neighboring zone | Control + Option + Command + Shift + arrow |
| Assign while dragging a normal window | Command + Shift + window drag |
| Assign from anywhere in a window | Control + right-button drag |
| Fill a window's own zone | Double-click its tab |
| Restore the selected windows in all zones | Command-Tab to SpaceTabs or click its Dock icon |

Control + right-drag is optional. Once SpaceTabs identifies the window, the outline follows the pointer and the highlighted zone shows its monitor and workspace. Release the right button to place the window or release Control first to cancel. Drop a managed window into a zone on another monitor to transfer its tab between open workspaces.

If SpaceTabs [rejects the drop](docs/TROUBLESHOOTING.md#a-drop-was-rejected), a short notice near the pointer explains what to try next. Normal right-click remains available. If the gesture does not respond, check the [mouse filter and permissions](docs/TROUBLESHOOTING.md#control--right-drag-does-nothing).

Tap and release Control + Option + Command together to show tabs with one hand. Typing, clicking, scrolling, or adding Shift cancels the tap. Existing custom shortcuts stay unchanged; choose **Modifiers only** in the shortcut editor to configure a modifier tap. Other apps can also observe these modifiers, so no combination is guaranteed exclusive.

Moving the pointer to the top edge reveals tabs only if that option is enabled. It is off by default.

## Language

SpaceTabs starts in your Mac’s preferred supported language, with English as the fallback. Change it in **Settings → General → Language**. English and Spanish are included; see [Localization](docs/LOCALIZATION.md) to add another language.

## macOS behavior and limits

SpaceTabs draws its own controls and positions real external windows. It does not embed another app inside its own window. macOS controls application activation, window ordering, native Spaces, and native full screen. Some apps impose minimum window sizes, reject AX notifications, or stop responding to Accessibility.

A SpaceTabs zone is different from a macOS Space. SpaceTabs does not create or move native Spaces, and does not hide desktops by moving windows off screen. Desktop behavior needs testing with your apps and display setup; automated tests cover the underlying policies and coordination.

## Contributing

**SpaceTabs is maintainer-led. Please get agreement on a change before opening a pull request.**

Useful bug reports and focused proposals are welcome. Include reproduction steps or a concrete use case, and search existing issues first. An issue is a proposal, not permission to start a PR; wait for explicit maintainer agreement on scope.

Unsolicited PRs, cosmetic-only changes, unrelated refactors, and bulk generated fixes may be closed without review. Contributions made mainly to collect a credit or contributor badge are not a fit for this project. AI-assisted work must be reviewed, understood, and tested by its author.

You are welcome to use, modify, and fork the code under [GNU GPLv3](LICENSE). Upstream inclusion and maintainer access are separate decisions. See [CONTRIBUTING.md](CONTRIBUTING.md) for the full policy and checks; coding agents should also read [AGENTS.md](AGENTS.md).

## Documentation

| Guide | What it covers |
| --- | --- |
| [Visual workspace guide](docs/HOW_TO.md) | Illustrated examples and the distinction between profiles and workspaces. |
| [Desktop right-click menu](docs/DESKTOP_MENU.md) | Enable the Finder extension and access workspace actions on each monitor. |
| [Profiles and monitors](docs/MONITORS.md) | Select a screen, save profiles, and handle disconnects and reconnects. |
| [Architecture](docs/ARCHITECTURE.md) | Source map, ownership, concurrency, and behavior contracts. |
| [Presentation video](docs/storyboard/VIDEO.md) | Scenes, sources, and how to render the animation and its original soundtrack. |
| [Localization](docs/LOCALIZATION.md) | Language selection, translation catalogs, and adding a language. |
| [Development](docs/DEVELOPMENT.md) | Toolchain, scripts, formatting, and CI. |
| [Configuration](docs/CONFIGURATION.md) | Local files, validation, compatibility, and data safety. |
| [Testing](docs/TESTING.md) | Automated checks and real-desktop scenarios. |
| [Troubleshooting](docs/TROUBLESHOOTING.md) | Permissions, focus, gestures, and useful diagnostics. |
| [Signing](SIGNING.md) | Stable app identity and local development certificates. |
| [Roadmap](docs/ROADMAP.md) | Proposed milestones and public-release preparation. |
| [Implementation plan](docs/IMPLEMENTATION_PLAN.md) | Ordered tasks, data migrations and desktop acceptance tests for each milestone. |
| [Changelog](CHANGELOG.md) | Source milestones and recent changes. |

## Author and license

Created and maintained by **Jorge Rausell**. Find more projects at [captainx.team](https://captainx.team) and follow [@jrausell](https://x.com/jrausell).

SpaceTabs source code is licensed under the **GNU General Public License, version 3 (GPLv3)**. See [LICENSE](LICENSE) for the full terms. Remaining asset and distribution checks are tracked in the [release roadmap](docs/ROADMAP.md).

If SpaceTabs helps you, [let me know how you use it](https://x.com/jrausell). A shout-out or link back is always appreciated, and entirely optional.

## Inspiration and related projects

These open-source projects are valuable references for macOS window management and helped inform the ideas behind SpaceTabs. Explore their approaches, options, and tradeoffs:

- [AeroSpace](https://github.com/nikitabobko/AeroSpace) — an i3-like tiling window manager for macOS.
- [Amethyst](https://github.com/ianyh/Amethyst) — automatic tiling for macOS, inspired by xmonad.
- [rift](https://github.com/acsandmann/rift) — a tiling window manager for macOS.
- [yabai](https://github.com/koekeishiya/yabai) — a macOS tiling window manager based on binary space partitioning. The repository now lives at [asmvik/yabai](https://github.com/asmvik/yabai).

Thank you to their maintainers and contributors. SpaceTabs focuses on independent tab groups inside visible zones; each project has its own design and implementation. See the [design research notes](docs/RESEARCH.md) for more context.
