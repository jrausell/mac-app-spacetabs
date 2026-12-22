# Testing

Keep four results separate: compilation, automated tests, signed packaging, and real desktop behavior. Passing one does not prove the others.

## Automated checks

```sh
Scripts/lint.sh
Scripts/check-docs.py
Scripts/check-localizations.py
Scripts/test.sh
Scripts/build.sh release
```

Tests use Swift Testing. The scripts disable XCTest discovery and the SwiftPM sandbox where needed for local caches and socket-pair checks. Tests do not grant permissions, launch external apps, register login items, or move real windows.

The suite covers layout and coordinates, tab order and selection, placement verification and recovery, focus cancellation, refresh grouping, bounded process work, gesture policy, profile matching, migration, file validation, settings messages, transport framing, and peer identity checks.

Tests for AX behavior use fake backends behind the window-operation protocols. AppKit-level unit tests check coordination and the custom executor without exercising real external windows.

The workspace transfer test forces a registry write to fail after placement. It checks the notice when restoring the previous frame succeeds, then simulates a failed restore. In that case the source workspace must pause, keep its original frame for Release and show recovery advice. The destination must stay available.

## Optional local-listener test

```sh
SPACETABS_TEST_LOCAL_LISTENER=1 Scripts/test.sh
```

The default suite uses socket pairs for transport checks. The optional test binds a real local Unix socket. Restricted coding environments may reject that bind. Treat it as an unavailable integration check, not as proof that IPC works on the desktop.

CI enables the optional test. Test executables use an ad hoc linker signature so peer-validation tests have a code identity on both Intel and Apple Silicon. This does not use a developer certificate or update `dist`.

## Desktop checks

Use a disposable test document and normal app windows. Close both SpaceTabs processes, build the package, reopen it, and note the exact version and bundle path.

### Tabs and focus

- Open Settings, close its window, and reopen it. The same helper and selected page should return without another process launch. On a first launch, the window should render its connecting state before authentication finishes, then enable its controls after a snapshot arrives. Explicitly quit Settings to exercise the cold path. Quit the manager during startup and verify no orphan helper or socket remains; a disconnected helper should terminate.

- Assign windows from at least two different apps to A and B; include C in a three-zone template.
- Switch each group's tabs and check that the other groups keep their selection and geometry.
- Place two windows from the same app in different zones and verify that the requested window receives focus.
- Click tabs rapidly, open Settings during a pending action, and check that an older action does not steal focus.
- With fixed bars behind windows, click a visible group label, empty bar area, and app tab. All bars should temporarily come forward while the original tab click, double-click, or drag still works. Turn off **Show all tab bars when clicking a tab or group** and verify these clicks no longer raise other bars; Show Tabs should still work. Click an unmanaged app or a resize handle and verify neither triggers the click reveal.
- Verify only SpaceTabs has a Dock/Command-Tab entry, including on a cold Settings launch. Select SpaceTabs through either control. Selected windows should come forward first, ending the external-window sequence in B; if Settings is still open, it should then receive focus above them. With Settings closed, B should keep focus and Settings should stay closed. Repeat with Settings covered, hidden, and minimized, with no managed windows, and while management is paused or Accessibility is denied.
- Close Settings while a workspace restore is pending and verify the completion does not reopen it. Choose another app or tab while restoration is pending and verify the cancelled request does not later raise Settings. Explicitly open Settings from the menu or + button to reopen it; assigning apps there must preserve its focus.

### Modifier-only shortcuts

- Tap Control + Option + Command in different press/release orders. Show Tabs should run once, after all three are released, both in Settings and in another app. Confirm Accessibility access for global keyboard observation.
- Use the same modifiers with arrow keys, another letter, Shift, Fn, a click, a drag, or scrolling. Releasing them must not also show tabs. Hold a regular key or mouse button before pressing the modifiers and verify cancellation.
- Edit, disable, restore defaults, and relaunch with a modifier-only binding. Existing explicit Control + Option + T and custom bindings must remain intact. Check registration warnings, shortcut labels in English/Spanish, and ordinary key shortcuts.

### Geometry and zoom

- Check all five templates, both resize handles, and minimum proportions.
- Check fixed bars and auto-hide bars with the macOS menu bar and Dock set to visible and auto-hidden.
- Leave **Keep fixed tab bars above all windows** unchecked, cover a bar with an unmanaged app, and verify the app stays unobstructed. Show Tabs should raise bars and resize handles without activating SpaceTabs, then lower them after five seconds without hiding them. Hover, context menus, and tab dragging should hold the reveal; an outside click should lower it immediately. Changing appearance or layout during a reveal must not restart its timer. Check the setting and verify floating behavior; also check pause/resume and auto-hide.
- Restart with saved tabs and verify the bars show **Loading tabs…** during initial discovery, then only in zones actively recovering saved windows. Unmatched saved windows should stop loading and show **Saved windows unavailable** in otherwise empty zones. With unmatched saved windows still pending, select Terminal in C and verify A and B do not show loading. Later unrelated scans should not show startup loading again. Check that denied permissions, pause, blocked configuration, and failed recovery do not leave a spinner running.
- Include a display with negative coordinates or a vertical offset.
- Resize a managed window manually. A single tab click should preserve its size; double-click should fill the zone.
- Drag the column divider from 25% to 20% and verify the preview line shows Left 20% / Right 80%. Row dragging should show Top / Bottom percentages. Preview must not write external window frames. If an app rejects the new size, the prior layout settings should return and Settings should name the app that rejected it; verify rollback and release still work.
- Focus a window in B while A was selected earlier, then zoom. The focused B window must expand. Repeat the shortcut to restore its previous frame.
- Focus an unmanaged window and try zoom. It must not enlarge a different window in A.

### Drag gestures

- Test Command + Shift with a normal title-bar drag.
- Test Control + right-drag from a window's content. With two Chrome windows in one workspace, drag one to another monitor’s open workspace. Repeat after manually moving the window onto the other monitor. Check that the target follows the pointer, only the dropped tab changes ownership, and Release restores the original frame. An outline should follow the pointer after capture; the real window moves only on a valid drop.
- Try a quick drag that ends while capture is pending.
- Release Control before mouse-up. No assignment should happen, even if Control is pressed again before mouse-up.
- Start another gesture or click another app after a deferred drop. A late response must not assign the old window.
- Drop outside every zone. The original window should remain unchanged.
- Verify normal right-click with and without the optional gesture enabled.
- Check Diagnostics for raw right-button events, motion events, captures, and cancellation reasons.
- After changing a mouse filter or monitor, compare the manager's CPU time with the pointer still and moving. With auto-hide on, top-edge reveal off, bars hidden and no gesture in progress, moving the pointer should add almost nothing. Then check that Control + right-drag still shows its outline and that releasing Control cancels it.
- Drag tabs within and between groups. The destination and order should be clear and bars should remain visible during the drag.

### Window carousel

- Open it from each zone and from an unmanaged window. Step past both ends, hold the shortcut for fast steps, click thumbnails and toggle full screen. Only the last window should move. Leave with the shortcut and with a click outside, and compare every frame with the starting layout.
- Put two tabs in one zone and visit the one that is not selected. After moving on, the selected tab must be in front again. Leaving on the other tab must select it.
- Leave by switching to another app, changing desktop, pausing SpaceTabs and closing the enlarged window. The overlay must disappear and no window may stay enlarged once its desktop is visible.
- Repeat on the portrait display, with Reduce Motion, with a window that cannot resize, and with Screen Recording access on and off.
- With two or more monitors, step through the windows of all of them, starting from each monitor. Windows from another monitor must come to the one in use and return to their exact frame, also when a tab is clicked on another monitor or a display is disconnected in between.
- Without that access, start SpaceTabs and check that the explanation appears once, leaves focus where it was and only **Continue** leads to the macOS prompt. App outlines must keep the icon sharp and centred at every size, in light and dark appearance.

### Drop feedback

- Place the portrait monitor to the left of the main display with a vertical offset. With each language selected, drop near the shared edge and near a far corner on a monitor with a paused or missing workspace. Check the reason and next action fit on the release display. The notice must leave focus and clicks with the underlying app.
- Try a window that refuses a small zone. Check that the notice suggests a larger zone, the previous tab assignment survives and Release still restores the original frame. If rollback fails in a disposable setup, expect recovery advice instead.
- Wait four seconds for a notice to disappear. Repeat and start another gesture immediately. A delayed failure from the first gesture must not appear over the new one.
- Click without dragging or release the gesture keys early, then press them again before mouse-up. Neither gesture should assign a window or show a notice. A plain title-bar move across displays must stay quiet and preserve ownership. Repeat with Command + Shift after the outline appears and check for advice to use Control + right-drag across displays.

### Languages

- Switch between Automatic, English, and Español from General; the selected Settings page and unsaved text should remain in place.
- Check the main menu, status menu, Settings menu/window title, shortcuts, resize handles, tooltips, and quick switcher.
- Relaunch both apps and verify the saved override survives. With Automatic, test Spanish regional preferences and an unsupported language falling back to English.
- Verify profile names, zone names, app names, and document titles are unchanged.
- Test a packaged app outside its build directory with the build resources unavailable.
- Existing event history may retain its original language; new events should use the selected language.

### Profiles and lifecycle

- Close a managed window using its red close button while the app remains running. Its app should stay visible as a Pending placeholder unless another managed window of that app already occupies the zone. Click that pending tab: if the app provides one new compatible window, it should return to the zone. If it does not create a window, creates ambiguous windows, or does not restore the saved document, the assignment must remain pending with an explanation. Existing windows of the same app, including windows on other desktops, must not be adopted by the explicit reopen path. Change desktop/profile or pause during reopening; no late result may move a window. Test Remove Saved Assignment, both successful persistence and a rejected write. Opening an app independently is still subject to strict window matching and is not equivalent to requesting an explicit replacement through a pending tab.

- Close the middle tab of three managed windows, then quit the remaining apps. Their saved assignments and original ordering should remain pending across a SpaceTabs restart. Save or replace a disposable named profile while these windows are closed and verify its saved window count includes them. Reopen uniquely identifiable windows and verify matching tabs return to their saved positions; closing a known browser window must not adopt a different browser window showing its former page. Release a live window explicitly and verify it is not added back as pending. Forget Pending Windows explicitly removes pending records. Opening missing apps and recreating closed windows remain separate planned work.

- Save, apply, replace, and delete a profile. Include closed apps and ambiguous window titles.
- Open both native Profiles submenus and verify saved names, deletion/updates on reopen, and disabled actions during pause or busy work. Enable manual app opening for a profile, close an assigned app, then apply from the menu and Settings. Verify it opens in the background and joins the correct zone without stealing Settings focus. A running app must not open again. Verify the default-off option, older profiles, failed app paths, failed layout commits, cancellation by another profile, and automatic display switching. Specific browser windows must not become broad app assignments merely because they were saved in a profile.
- Open three Chrome windows across two displays and assign only one. Switch and close browser tabs inside it, then restart SpaceTabs while Chrome keeps running. The same window should recover even if its title and page URL changed. Closing that entire window must not cause a different Chrome window showing its former page to be assigned. Older unmatched sessions need one manual reassignment to record a window number.
- Link a profile to the current display setup, disconnect and reconnect a display, then restart without the previously selected display.
- Pause manually before a display or Space change. An automatic profile must not resume that pause.
- Change native Spaces, enter and leave native full screen, sleep and wake, and lock and unlock the session.
- Test an app that rejects AX notifications or temporarily stops responding. Other apps should remain usable.
- Release a window, release all, and quit. Check recovery of the original frames.

### Permissions and signing

- Build twice using the same certificate and verify actual Accessibility behavior across both builds.
- Check that the running bundle path is the package you intended to test.
- Test denied or revoked Accessibility access without deleting user configuration.
- Enable and disable launch at login only in your normal user session, then verify the system's reported state.

### Persistent diagnostics

- Verify both processes create local logs, then provoke a rejected resize or unavailable window. Check timestamps, source sites, operation IDs, typed error fields, and the affected PID/AX code where available. Replace the UI notice and restart; the earlier record must remain until rotation.
- Check **Copy Log History** and **Show Logs in Finder** in Settings. Verify they still work when the manager is unresponsive. Copy Full Diagnostics should include history alongside its live counters.
- In a disposable debug session, pause the manager main thread for more than three seconds and verify a single suspected-stall record is written before resuming. Resume and verify duration. A debugger pause is expected to trigger the detector and is not an app failure. Check the separate helper similarly, and ensure sleep/wake does not generate a stale stall warning.
- Force Quit a test process, relaunch, and check the missing shutdown marker. Quit normally and relaunch; there should be no interruption warning. Review rotation and permissions in temporary fixtures; never fill the user's production logs as a test.

Automated diagnostic tests use temporary directories and synthetic errors. They cover rotation, private files, rejected symlinks, retained history, interrupted versus clean sessions, source/error metadata, operation completion/slow-warning deduplication, heartbeat recovery, and scheduling gaps. They do not prove real-desktop hang detection or identify a real blocked stack.

## What to report

Record the toolchain, macOS version, apps, display setup, steps, observed behavior, and diagnostics. Avoid claiming that tests prove low CPU use or low latency on real apps.

Timing summaries show the most recent bounded samples, not a full benchmark. Use Instruments and the Accessibility signpost category for a performance investigation. Discovery can still wait for an individual synchronous AX call to time out.

The latest cleanup was checked locally with automated tests and release compilation. Gesture delivery, focus, display reconnection, permission persistence, and visual layout still require a graphical session.

### Interaction measurements

1. Follow the [reference run](IMPLEMENTATION_PLAN.md#reference-run) on a packaged build. Reset the measurement group before the deliberate clicks. Confirm counts follow the actions across both workspaces even when Settings shows just one workspace. Copy the figures before testing rapid clicks.
2. Verify keyboard and search selections change the older selection metric without increasing the physical click count. Compare a fast focus change, a delayed one and a rejected one. A rejected request must never supply a successful focus time.
3. Check that the highlighted destination names the correct monitor, workspace and zone when dragging between two B zones. Try custom names in English and Spanish. A quick successful drop can have a placement time without an outline time.
4. Release Control first, drop outside the zones and interrupt a pending drop with a new one. Check the cancellation, rejection and superseded counts. Delayed cleanup must leave the new capture valid. Verify an accepted transfer keeps its original Release frame.
5. Reset while an action is pending. Old completions must leave the new run empty. Copy Measurements should contain only labels, counts and timings. Check language changes and the narrowest Settings width.

Automated tests cover synthetic timestamps, bounded samples, skipped requests, delayed cleanup and scoped Settings resets. They cannot establish actual input delivery, screen presentation or macOS focus latency.

### Browser page and pending-tab regressions

- Use a Chrome window with many web tabs. Changing or closing its active web tab must not create additional SpaceTabs tabs. Distinct assigned native Chrome windows must remain independent. Test with the same URL in two windows and overlapping window frames.
- Load a profile containing many legacy browser titles/URLs. The zone must show at most one pending placeholder for that app, named after the app. Once that zone has a managed Chrome window, old Chrome pending references must not add visible tabs. Do not silently delete those recovery records. Other zones may independently retain their own pending app placeholder.
- Explicitly remove a grouped pending app and verify only that app’s pending assignments in that zone are removed; live windows and other zones are preserved. A rejected checkpoint must retain the assignments.

### Synchronizing an already-open saved app

- Keep Godot or Mail open with one ordinary unassigned window. Click its pending app placeholder. Verify a scoped refresh discovers the running app even if it is absent from the installed-app catalog, and that the existing window joins the saved zone without launching a duplicate.
- Open two native Chrome windows with several web tabs. Clicking Chrome Pending must present two native-window choices. Choose one; only that window should join the zone. The other window and other zones remain unchanged. Repeat with identical page titles and overlapping frames; unproven window identities must not be guessed.
- Close the selected window, assign it elsewhere, or change desktop while its chooser is open. A stale choice must not move it. Dismissing the chooser keeps the assignment pending. Other-desktop, already-managed, or unidentifiable windows must produce an actionable message near the tab.
- Provoke a placement or storage failure when replacing a pending slot. Retain the pending assignment after successful rollback; retain original release frames if recovery fails. Explicit synchronization must not relax automatic saved-window matching.

### Window sizing during app startup

- With fixed tab bars and a three-zone template, reopen Firefox from its pending app placeholder. Check the final top edge and height after startup, including when Firefox restores a previously full-height frame. Repeat with auto-hide: the target should then use the full zone content height.
- Confirm that only the recovered window is corrected during the bounded startup checks. Another zone must not resize or change selection. A later single tab click preserves manual geometry as before.
- During the startup check interval, resize a window, change tabs, change native desktop, pause, or edit the layout. The stale correction must stop. Test a short completed drag as well as a held mouse button.
- Simulated-backend tests cover a late full-monitor height overwrite, fixed-header clearance, unaffected neighboring windows, stale/manual geometry, and rollback when a startup correction is rejected. These tests do not prove Firefox’s actual startup timing.

### Overnight display and shortcut recovery

- With no automatic display profile, sleep and wake or lock/unlock the Mac and change monitor availability. Show Tabs and normal zone shortcuts should work again after the display/Space transition settles, without Resume or Reapply Layouts. The selected display must remain the intended physical monitor.
- Disconnect the selected monitor: controls should wait for it, not relocate to another screen. Reconnect it, including through a dock that changes its runtime display number, and check automatic control/shortcut recovery. A changed physical identity requires an explicit display choice.
- Pause manually before sleep/display changes; it must remain paused. Repeat after a genuine recovery failure. Temporary display recovery must not resume either pause.
- Change native desktops while monitor wake/reconnect notifications arrive in either order. No transition task may remain pending after both debounces finish. Wake alone must not reapply a linked profile or raise external windows.
- Automated tests cover stable display identity, no fallback to another monitor, missing/returning monitors, manual pause retention, both Space/display event orders, repeated wake coalescing, and Show Tabs routing after recovery. Actual global key delivery and overnight panel restoration still require the desktop check.


## Workspace isolation acceptance

Automated tests cover separate record checkpoints, legacy migration without overwriting the old session, unsupported/invalid registry rejection, shared manager identity, UUID/native-window alias ownership reservations, pending intent without live claims, desktop availability without membership changes, preserved manual pause, and rejection of stale/unscoped Settings commands. These tests do not verify AppKit desktop assignment or external AX behavior.

On the packaged app:

1. In the main native desktop, create a workspace on each monitor from the menu bar monitor cards. Assign different windows and verify independent zone membership and layouts.
2. Create/switch to another native desktop. Existing bars must stay behind. Create another workspace there; switch back and verify the original tabs, selections, and geometry.
3. Close a workspace and check that its row offers Open instead of Create. Try using its named profile on another desktop. It must remain unavailable until the association is removed.
4. Use separate windows of Chrome in two workspaces. Automatic assignment and pending recovery must skip windows owned by another workspace. When several unowned windows match, choose one explicitly.
5. Resize a managed window and close another with its red button. Restore only that workspace; verify geometry/header clearance and pending app recovery. Other workspaces must retain their state. Show should end in B.
6. Close a workspace and remove its desktop in Mission Control. Under Without a Desktop, move it to a free desktop, open it there, and check its saved slots.
7. Quit/relaunch SpaceTabs. With **Open workspaces when SpaceTabs starts** on, a workspace on a single-desktop monitor must reopen by itself and end with focus on the main display. With several desktops, none may open until the visible one is proven. Turn the setting off and relaunch: all must stay closed and be independently reopenable. Log out and in once with launch at login enabled.
8. Edit different zone names/appearance and switch Settings rapidly. Delayed controls from the previous snapshot must not change the newly selected workspace.
9. Test sleep/wake, monitor reconnect, full-screen apps, and manual pause. Confirm shortcuts recover, bars do not migrate, and pauses remain explicit.


### Transfer between two visible monitors

Use two Chrome windows showing the same page. Assign both to B on the landscape monitor and put Spotify in A on the portrait monitor. Control + right-drag one Chrome window to B on the portrait monitor. The preview should follow the pointer across monitors, including when both highlighted zones have the same letter. Verify that only the dropped window changes workspace, it fills the lower row, and Release restores its original frame. Repeat with Control released before mouse-up and check that neither assignment changes.

The automated transfer test uses synthetic windows and simulated placement. It checks pause rejection, failed placement, rollback after a rejected registry write, single ownership, and retention of the release frame. Physical input, actual Chrome resizing and focus still need desktop verification.

## Desktop Finder menu

Follow [Desktop menu acceptance](DESKTOP_MENU.md#verification) after packaging. Automated request/authorization, storage, dispatch, and plist tests do not prove extension registration, sandbox read access, Finder menu placement, Launch Services delivery, or native desktop targeting. Verify these separately before claiming the right-click integration works on a user's setup.


The integrated Finder extension no longer traps on worker-thread callbacks, but a real Desktop menu test on macOS 15.7.7 found no SpaceTabs entry on the maintainer's iCloud/File Provider Desktop. This remains a platform/integration limitation, not a passed acceptance test. See [the recorded findings](DESKTOP_MENU.md#confirmed-icloud-limitation). Settings IPC tests cover true, false, and unknown cloud status without reading a user's files.

## Visual guide and status dashboard

- Open the menu with workspaces on the current desktop, another desktop, and closed. Check monitor names, desktop numbers, state labels, scrolling, and the availability of Show and Restore Layout. Buttons must close the menu and target their own workspace. Merely opening the menu must not move windows or change focus.
- Open How To using the question mark, with Settings both open and closed. Check all three illustrated cases, including the portrait example, at minimum Settings size. Check English/Spanish and light/dark appearances without resetting the selected page.
- Ensure the guide distinguishes automatic workspace checkpoints from explicit profile saves and explains restart rebinding.
- Choose **Create → New Workspace…** on an empty portrait desktop with the helper stopped, already running behind another app, hidden, and minimized. Check that the form comes forward on Monitors and Desktops, accepts keyboard input and identifies the correct monitor and desktop. Cancel and verify no record was created. Change desktops while a draft is open and verify a stale submission cannot create a workspace.
- Create with Two Rows. Check equal heights, full width, independent tab bars and vertical resizing. Switch to Three Rows and resize both dividers. Confirm that neighboring workspaces are unchanged.

## Setup renaming

- Rename a workspace using the pencil beside the Settings selector, including a closed workspace and one on another desktop. Its header, picker, status menu, and Finder snapshot should use the new name. Rename a profile through its ellipsis menu and check the profile list and menus. Neither rename should change the other name, move windows, open apps, or resume a paused workspace.
- Cancel the rename sheet and submit blank, overlong, accented, and emoji names. Cancel/invalid input must leave the saved name unchanged; valid names survive restarting SpaceTabs. Automatic tests cover typed transport, stale context rejection, unchanged recipe/UUID/link data, snapshot propagation, validation, and failed writes.
