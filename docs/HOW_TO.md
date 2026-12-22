# Workspaces and profiles, visually

Open **Settings → How To** or click the question mark in the menu bar panel for illustrated examples. The panel groups desktops by monitor. Choose **Create** on an empty row or **Open** on a closed workspace.

A **workspace** belongs to one desktop on one monitor. SpaceTabs saves its layout and window assignments automatically. A **profile** is a named snapshot you save explicitly. You can start with an empty workspace and save a profile later.

A desktop can have one workspace. Each real window can belong to one open workspace at a time. To use the same app in two workspaces at once, open two windows.

## One monitor for work

Choose **A/C on the Left**, then assign Notes to A, Terminal to C, and browser/VS Code windows to B. B has two window tabs, with one selected; switching B preserves A and C selections. Each app retains its own window chrome; SpaceTabs' tab strip is a separate control above the real window.

```text
Main monitor · Desktop 1 · Work workspace
┌──────────────────┬────────────────────────┐
│ A: Notes         │ B: Browser | VS Code    │
├──────────────────┤                        │
│ C: Terminal      │ Selected B window       │
└──────────────────┴────────────────────────┘
```

Optionally save this as a profile called Work. Subsequent workspace changes do not overwrite that named snapshot unless explicitly saved/replaced.

## A landscape monitor and a portrait monitor

On the BenQ card, choose **Create → New Workspace…** on the empty desktop. Settings opens **Monitors and Desktops** with that destination selected. Name the workspace Music & browsing, keep **Two Rows**, and click **Create**.

```text
DELL · Work                          BenQ · Music & browsing
┌───────────┬──────────────────┐      ┌─────────────────┐
│ A: Notes  │ B: Editor        │      │ A: Spotify      │
│           │    Chrome 1      │      │                 │
├───────────┤                  │      ├─────────────────┤
│ C: Shell  │                  │      │ B: Chrome 2     │
└───────────┴──────────────────┘      │                 │
                                      └─────────────────┘
```

Assign Spotify to A. Hold **Control** and drag the second Chrome window with the **right mouse button** into B on the BenQ. Release the button before Control. If that window already had a tab on the DELL, only its tab moves. The first Chrome window stays on the DELL.

The two rows each use half the available height. To add another row, select the BenQ workspace in Settings and choose **Design → Three Rows**. Drag the vertical arrows to resize the rows.

## One monitor, two macOS desktops

Create the desktops in Mission Control. Open Work on Desktop 1, switch to Desktop 2, then create another workspace or open Personal there. Their bars remain on their respective desktops while SpaceTabs runs.

```text
Same physical monitor
Desktop 1 → Work workspace      Desktop 2 → Personal workspace
```

Workspaces reopen when SpaceTabs starts, including their saved apps. A monitor with one desktop needs no action. With several desktops, choose **Open** on the desktop you are viewing; SpaceTabs opens another one when it can tell which desktop you moved to. Turn this off, or start SpaceTabs at login, in **Settings → General → Startup**.

## Focus on one window at a time

1. Press **Control + Option + F**. The window you are using grows to 80% of the screen and the desktop behind it dims. If the focused window is not in a zone, SpaceTabs starts with the managed window in front.
2. Press **Control + Option + Right** or **Left** to slide through the windows of every monitor. A strip at the top shows them all, grouped by monitor. Click a thumbnail to jump to it. A window from another monitor comes to the one you are using, and goes back when you move on or leave.
3. Press **Control + Option + Return** to fill the screen, and again to return to 80%.
4. Press **Control + Option + F** again or **Control + Option + Escape**, or click the dimmed desktop. Every window goes back to its place and the last one stays selected in its zone.

You can work in the enlarged window as usual. After the strip fades, move the pointer to the top of the dimmed desktop to show it again.

SpaceTabs explains once, when it starts, why it would like Screen Recording access: to show what is in your windows as they slide past. It is optional. Without it you see an outline of each app with its icon and name. To allow it later, choose **Settings → General → Window carousel → Allow Previews…** and allow SpaceTabs under Screen Recording. macOS may ask you to reopen SpaceTabs, and may ask again from time to time.

## Rename a setup

In Settings, use the pencil beside the workspace selector to rename that workspace. In Profiles, open a profile’s **… → Rename…** menu. Names are independent, limited to 60 characters, and saved without replacing layouts, assignments, or IDs. A workspace can be renamed while closed or on another desktop; no window activation is needed.

## Quick actions

| Action | Result |
| --- | --- |
| Show | Raise each zone's selected window without resizing it. |
| Restore Layout | Repair assigned window positions/sizes and retry missing assigned apps. |
| Show Tabs | Temporarily reveal the SpaceTabs controls. |
| Open | Reopen a closed workspace on its linked desktop. |
| Close workspace | Save it and release its windows, keeping apps running. |

Show and Restore are available for workspaces on the current desktop. Switch to the appropriate macOS desktop to work with another open workspace. See [Monitors](MONITORS.md) and [Configuration](CONFIGURATION.md) for identity and persistence limits.
