# Workspaces, profiles, and monitors

The current source has an experimental workspace coordinator. Each open workspace has its own tabs, pending assignments, layout, names, appearance, pause state, and controls. It shares the Accessibility service and app catalog with the other workspaces. Native desktop and multiple-monitor interaction still require the acceptance checks in [Testing](TESTING.md).

## Create a workspace on another monitor or desktop

1. Switch to the macOS desktop you want to use on the target monitor.
2. Click the SpaceTabs menu bar icon or open **Settings → Monitors and Desktops**. Find the monitor card and an empty desktop row.
3. Choose **Create → New Workspace…**. If SpaceTabs asks which desktop is showing, confirm only when you are on that desktop. SpaceTabs cannot switch macOS desktops for you.
4. Settings opens with the monitor and desktop already selected. Enter a name, choose a design, check the preview, and click **Create**. **Cancel** leaves the desktop empty.
5. Assign windows in **Apps** or drag them to the new zones. Use the workspace picker to check which setup you are editing before changing **Design** or **Profiles**.

For a quick setup, choose **Default** or an available saved profile under **Create with Profile**. The custom form starts with an empty layout. Saving a reusable named profile is a separate step.

Each desktop on a monitor can have one workspace, including when that workspace is closed. If the row shows **Open**, the desktop is already assigned. Use another empty desktop or add one in Mission Control. If the panel asks where an existing workspace is open, identify its desktop first.

## Use a portrait display

**New Workspace…** suggests **Two Rows** on a portrait display and **Two Columns** on a landscape display. Both row templates are also available in **Design → Templates and Sizes** on any display. Changing a monitor's orientation leaves the saved template intact.

| Design | Initial layout | Resize |
| --- | --- | --- |
| Two Rows | A above B, each using half the available height | Drag the arrow on B's bar to move the boundary. |
| Three Rows | A, B and C from top to bottom, initially equal | The arrow on B's bar sets A's height. The arrow on C's bar divides the remaining height between B and C. |

Each row spans the usable width. Fixed tab bars reserve space inside each row. Double-click a divider to reset its split. Switching to a two-zone design moves C's tabs and app rules into A. B remains the last zone focused by **Show** when it has a selected window.

## Move a window between monitors

Open both workspaces on their visible desktops and make sure neither is paused. Hold **Control**, press the **right mouse button** inside the window, and drag the outline to the desired zone on the other monitor. Release the mouse button first. Releasing Control first cancels the gesture.

Moving a window with its normal title bar can leave it on the new monitor while its tab still belongs to the old workspace. In that case, start the same Control + right-drag on the window where it is now and drop it into the intended zone. The highlighted zone at release determines the destination.

A successful transfer resizes the window, moves its tab and retains its original frame for **Release**. Other windows of the same app stay assigned to their own zones. To keep Chrome in both workspaces, use two separate Chrome windows. Browser tabs inside one window move together.

## Profiles and saved workspace state

SpaceTabs saves accepted workspace changes automatically. **Profiles** saves a named snapshot of the layout, appearance, zone names, app rules and window assignments. Choosing a profile in an open workspace applies it there. A named profile already linked to another workspace is unavailable, even when that workspace is closed. The menu identifies the workspace using it.

Closing an external app or window preserves its slot. Click its **Pending** tab to synchronize an existing window or reopen its app. If several unassigned windows match, choose one. SpaceTabs cannot recreate browser pages or unsaved documents.

## Show, restore, close or delete

- **Show** brings each zone's selected window forward without resizing it.
- **… → Restore Layout** reapplies the layout and retries pending assignments. The native **Workspaces** menu calls this action **Restore**.
- **Workspaces → [workspace] → Close workspace** saves the workspace and releases its windows. The apps keep running and the desktop stays assigned.
- **… → Delete Workspace** removes the workspace and frees the desktop. Its named profile stays available.

## Restarting SpaceTabs

The first migration copies the legacy session into a Main workspace and preserves `layout.json` and named profiles. SpaceTabs then saves workspaces in `workspaces.json`.

SpaceTabs reopens each saved workspace at startup when it can prove which desktop is visible, for example on a monitor with a single desktop. Otherwise click **Open** on the monitor card for the desktop you are viewing. Change this in **Settings → General → Startup**. If a desktop disappears, look under **Without a Desktop**. Use **Move To** on a closed workspace to choose a free desktop, or delete it.

SpaceTabs reads the macOS desktop list from an undocumented preferences file. It never writes that file. If the list is unavailable, the panel reports this instead of guessing desktop identities. While running, SpaceTabs uses AppKit windows to track which open workspaces are visible. See the [desktop probe](DESKTOP_PROBE.md).

## Display changes and wake

A missing display temporarily suspends its workspace without clearing a manual pause or redirecting it onto another monitor. Display identity uses the physical display UUID; changing runtime display numbers does not select an unrelated screen. Wake renews shortcuts; display and desktop transitions debounce before controls resume. Neither event launches closed apps or automatically raises their windows.

macOS may relocate windows when a monitor disconnects. Reconnect, sleep, full-screen transitions, and changes to “Displays have separate Spaces” need real desktop validation. Legacy display-setup profile links remain stored but do not automatically replace workspace instances. Use explicit workspace opening while this behavior is validated. The display picker is fixed for a workspace; create or open it on the intended monitor instead.

Workspace storage is bounded to 16 records. See the [workspace model](WORKSPACE_MODEL.md) for planned profile changes.
