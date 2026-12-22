# SpaceTabs implementation plan

Use the [roadmap](ROADMAP.md) to choose a milestone and this checklist to implement it. The baseline is the unreleased source at `f799c93`. Tasks stay open until their acceptance checks pass. The [architecture](ARCHITECTURE.md), [configuration guide](CONFIGURATION.md) and [monitor guide](MONITORS.md) describe current behavior.

## Order of work

1. Reproduce the desktop problems, measure them and fix the first failure with a regression test. Keep that run as the comparison for each milestone.
2. Generalize the existing layout tree. Prove that the five templates still behave identically before enabling arbitrary splits. Keep profile sharing out of this migration.
3. Separate reusable profiles from workspace state, then coordinate restores across displays. Use the same ownership checks for placement rules and the overview.
4. Add short onboarding and distribution checks as soon as a candidate is available. Refine them after the interaction model settles. Optional previews and automatic updates can ship independently.

Work through the numbered tasks in order within each section. Each task should leave the existing controls usable. Record the change, automated coverage and desktop evidence before checking it off. If a hardware case is untested, leave it open.

## 0.9 Reliability

The first deliverable is a trustworthy answer to “where did my window go?”. Start with the existing [transfer test](TESTING.md#transfer-between-two-visible-monitors) and [wake checks](TESTING.md#overnight-display-and-shortcut-recovery).

### Reference run

Use disposable windows with the packaged release build. Record the commit, bundle path, signing identity type, Mac, macOS build, apps, display scaling and relative positions. Repeat the same run before and after each fix.

| Step | Exercise | Expected result |
| --- | --- | --- |
| 1 | On a landscape DELL, choose A/C on the Left. Put Notes in A, an editor and Chrome in B, and Terminal in C. Place a portrait BenQ to the left with a vertical offset. Start New Workspace there from the menu with Settings closed, covered, hidden and minimized. Cancel the first drafts. | The form is frontmost, accepts typing and identifies the BenQ. Only Create saves a record. Two Rows starts at 50/50. Put Spotify above and a second Chrome window below. |
| 2 | Show the same page in both Chrome windows. Alternate 100 deliberate tab selections across both displays, then issue a separate burst of rapid selections. | Only the intended native window receives focus. Other zones retain their selections. The final request wins the burst. Show finishes in B when available. |
| 3 | Make 20 Control + right-drag transfers in both directions. Include a normal title-bar move across displays before assigning, a quick drop and two zones named B. Separately cancel by releasing Control first and by starting a newer action during capture. | The pointer determines the target at release. One window moves and resizes, its sibling stays put and cancelled drops make no assignment. Release restores the original frame after repeated transfers. Reassign the released window before continuing. |
| 4 | Test the modifier tap alone and with arrow keys. Switch native desktops, enter and leave full screen, lock and unlock, sleep overnight, then unplug and reconnect the portrait display. Repeat while paused. | The tap fires once on clean release, shortcuts recover, controls stay on their desktops, and paused work stays paused. Wake never raises windows. |
| 5 | Relaunch SpaceTabs with Chrome running. Open each workspace on its desktop. Change a browser page, close an entire window, then try a replacement with an identical title. | The surviving native window retains its identity. An unresolved slot stays pending until safely resolved. No duplicate or guessed assignment. |
| 6 | Repeat the relevant cases on one screen. Include a slow app, a minimum-size refusal and an unavailable permission in a disposable setup. | Other apps remain usable. A rejection explains how to recover. A failed operation retains the last accepted assignment and Release state. |

### Tasks

**In progress.** R1 has shared, resettable [interaction measurements](TROUBLESHOOTING.md#measure-tab-clicks-and-drops). R2 labels each highlighted destination and explains [rejected drops](TROUBLESHOOTING.md#a-drop-was-rejected) near the release point. Automated tests cover timing boundaries, capture lifetime, cancellation, recovery advice and notice placement on an offset portrait display. The packaged desktop run still needs latency measurements and [drop feedback checks](TESTING.md#drop-feedback) on both displays.

- [ ] **R1 — Measure the baseline.** Extend the bounded samples in `AppModel+Selection`, `TimingStatistics` and diagnostics. Separate input to first feedback, wait for the app, verified focus, and drop to verified frame. Count accepted, rejected, cancelled and superseded requests separately. Record event counts without titles, URLs or keystrokes. Keep instrumentation local.
- [ ] **R2 — Explain the drop.** After capture, show the monitor, workspace, zone and intended action next to the outline. For an unavailable desktop, paused workspace, stale window or rejected size, show a short reason and a safe next action at the target. Clear it on the next gesture. Keep intentional cancellation quiet. A normal title-bar move by itself must leave ownership unchanged.
- [ ] **R3 — Diagnose input and focus.** Expose permission state, registration failures and a live shortcut test with a menu fallback. Modifier-only taps are passive, so another listener cannot be detected reliably. Verify Settings activation on cold and warm starts, stale draft rejection and cancellation of old focus requests after new input.
- [ ] **R4 — Exercise recovery.** Trace display availability, anchor visibility, pause cause and shortcut renewal separately. Cover both notification orders and a changed runtime display number. Add failing-backend tests for a delayed AX capture, refused resize, failed registry write and failed rollback. Preserve original frames and pause only affected work when recovery fails.
- [ ] **R5 — Repeat and review.** Re-run the reference cases and [workspace isolation tests](TESTING.md#workspace-isolation-acceptance). Add a regression to the relevant gesture, browser identity, Settings, transition or isolation suite for each reproducible defect. Track days of normal use without a repair in Settings. Aim for 30 days and record every exception.

### Measurement and exit

For each run, report successful attempts out of total attempts, cancellations, wrong targets, silent failures and lost release frames. The last three counts must be zero. Every deliberate valid transfer must succeed on the reference apps. A rejected operation must leave a clear recovery path.

Report median and 95th percentile for the deliberate selections with responsive apps. Use Reset Measurements before each run and copy the results before the rapid burst. Use Release to confirmed focus for single clicks. The older Tab selection metric mixes selection paths. List slow-app timeouts and missed requests beside successful timings. Measure average CPU for the manager and helper over five idle minutes with Instruments, and verify zero periodic full-window scans.

Initial targets are visible feedback within 100 ms and verified focus within 200 ms at the 95th percentile, with average idle CPU below 1% of one core combined. These are proposed budgets. Record the baseline first and document any change to a target with its measurement and hardware. Investigate regressions before enabling new behavior by default.

## 1.0 Flexible layouts

Build on R1–R4 and retain the reference run. `ZoneLayoutTree` already computes recursive splits. `Zone`, `TabManager`, saved assignments, keyboard routing and divider controls still assume A, B and C.

- [ ] **L1 — Give each zone a stable identity.** Introduce workspace-scoped leaf IDs and stable split IDs. Keep A, B and C as reserved shortcut roles for migrated layouts. Splitting keeps the original leaf and its role. Joining preserves the destination ID. If either group was B, the joined group takes the B role. Keep exactly one B. Disable actions for absent roles. Show ends in B when B has a selection. Use spatial navigation for additional zones.
- [ ] **L2 — Validate geometry and edits in SpaceTabsCore.** Convert all five templates into trees and compare their frames with the current engine. Implement split, join sibling leaves, swap positions and resize as pure operations. Bound depth and leaf count before recursive traversal. Validate unique IDs, references, finite fractions, minimum content sizes, gaps, fixed headers and display offsets. Disable impossible targets and explain the limiting size.
- [ ] **L3 — Migrate existing data.** Decode version 1 into an equivalent tree in memory before changing any files. Map names, ratios, tab IDs, selections, pending order, original frames, app assignments and profile snapshots. Adapt `TabManager`, `LayoutNavigation`, Settings messages, tab bars, divider handles and shortcut routing together. Keep the two-zone presets' existing C-to-A behavior. Exercise the [migration checks](#data-migrations) before enabling writes.
- [ ] **L4 — Apply one reversible edit.** Start with a two-way split from a zone menu. Compute affected frames and preview from the same draft. Revalidate workspace ownership, desktop and layout revisions on commit. Capture pre-edit state, place and verify, then checkpoint once. On refusal or failed save, roll back changed frames. Keep recovery states for Release if rollback fails. Reuse this path for menu, keyboard and drag actions.
- [ ] **L5 — Make direct editing discoverable.** Add center and edge targets to tab and window drags, the split and join menu, draggable dividers, reset proportions and keyboard equivalents. Allow a portrait display to split either row into columns. Keep the five presets as starting points. For a cross-monitor split, commit both workspaces together through `WorkspaceCoordinator`.
- [ ] **L6 — Undo and redo.** Keep bounded in-memory history of successful user edits, including moves between workspaces. Record one entry per drop or completed divider drag. Revalidate both sides before replay. A new edit clears redo. Closing a window, changing a desktop or restarting must invalidate unsafe entries. Never intercept an editor's own Undo.
- [ ] **L7 — Compare two tabs.** Temporarily show two windows from one group side by side or stacked. Preserve order and selection, restore on Escape or toggle, and end comparison safely on a new edit, zoom, window exit or desktop change. Leave the saved layout and undo history unchanged. If one app refuses the size, return to the previous view.

| User action | Preview and committed result |
| --- | --- |
| Drop in the center | Add one tab to the target, preserving the other groups. A drop into the same group can reorder it. |
| Drop on an edge | Create a sibling on that side and put the dragged tab there. Offer an empty split from the menu. |
| Join two sibling groups | Append the source tabs in order, keep pending slots and remap rules. Prefer the destination selection if present. Show the resulting group before commit. |
| Swap two zones | Exchange their positions. Names, roles, selections and tabs travel with their groups. |
| Cancel or leave the target | Discard the draft. No SpaceTabs window writes occur during preview. |

**Exit test.** On the DELL, create four zones from a preset, exchange two groups, merge siblings, undo, redo and undo the merge again. On the BenQ, split the top row while keeping the lower browser window untouched. Compare two tabs and exit. Restart and reopen both workspaces. Verify all four DELL zones, the BenQ split, every shortcut role, selection and pending slot. Add generated-tree tests for containment, non-overlap, rounding, stable neighbor choice and invalid inputs. Repeat with an app refusing placement mid-edit.

## 1.1 Whole-desk restore

Start after L3–L6. Follow the [workspace model](WORKSPACE_MODEL.md) for shared profiles. Keep the [desktop probe findings](DESKTOP_PROBE.md) as limits on automatic restoration.

| Saved item | Responsibility |
| --- | --- |
| Workspace | One desktop on a monitor. Owns concrete slots, bindings, order, selections, accepted layout and per-profile size overrides. |
| Profile | Reusable layout, default proportions, names, theme and app-level rules. Loading one in two workspaces never shares live windows. |
| Saved setup | A named action referencing workspaces, profile versions, per-workspace arrangements of slot IDs and the workspace to focus last. It holds no live claims or AX handles. |

- [ ] **W1 — Separate profiles from sessions.** Add an editable, protected Default profile. Preserve legacy named snapshots as recoverable snapshots until conversion. Copy concrete assignments to the intended workspace only after preview, keeping unbound snapshots available. Never turn a particular Chrome window into a rule for every Chrome window. Relax named-profile uniqueness only after isolation tests pass. Keep one workspace per desktop.
- [ ] **W2 — Reuse a profile safely.** Save divider overrides per workspace and profile. Offer separate actions to reset local sizes and promote sizes to profile defaults. Preview changes to linked workspaces before propagation. Resolve removed zones and missing profile versions explicitly. Test rename, replacement, deletion and restart with the same profile on both displays.
- [ ] **W3 — Save and resume a desk.** Add Save Setup and Resume to the existing monitor panel and shortcuts. Save Development and Meeting using the same two workspaces with different layouts and selected slot IDs. Reapplying one setup twice must be safe. Keep unlisted windows under their current ownership. Preview unresolved references, new slots that would lose a zone, or any required transfer before proceeding.
- [ ] **W4 — Restore in stages.** Resolve reachable destinations, reserve each eligible window once, validate all placements, then commit the participating layouts in one registry write. Roll back the batch on an unexpected write or placement failure. Launch only explicitly enabled apps after success, once per app. Show pending slots for missing windows. Present selections once, finishing in B of the chosen workspace. New input cancels remaining focus work.
- [ ] **W5 — Handle a changed desk.** Offer a user-saved single-screen variant when the BenQ is missing. Otherwise keep its workspace suspended. On reconnect, match the physical display, preserve pauses and ask before replacing later manual moves. Test rotation, scaling, desktop removal, restart, logout and both settings of Displays have separate Spaces using a disposable session.

**One-action boundary.** Resume immediately only when all required destinations and matches are proven. Otherwise show a single review with ready, missing and ambiguous items. Offer to apply just the ready subset explicitly. Retain the current Open flow after restart wherever live visibility is unproven. Never guess from the desktop preferences file, silently move to another desktop or launch an app on wake. Keep Show geometry-preserving and Restore Layout explicit.

**Exit test.** Switch Development → Meeting → Development. Confirm the right Chrome window on each display, independent overrides, restored selections and final focus. Repeat after a disconnect, with a stale setup, a closed app and an ambiguous browser pair. Simulate a failure on the second display and interruption between save and app launch. Check that the first layout and all original frames remain recoverable.

## 1.2 Automatic placement

Reuse W1–W4 for ownership and L4–L6 for edits. Keep the existing behavior on upgrade, including explicit app assignments and disabled shortcuts. Suggest Hybrid during new setup and enable it only after the user chooses the scope.

| Workspace mode | Eligible windows | Default action |
| --- | --- | --- |
| Manual | Explicit assignments, saved slots and user actions | Keep all other windows free. |
| Hybrid | The same plus user-selected apps or window rules | Add a tab in the chosen zone. |
| Automatic | New compatible ordinary windows in an opted-in workspace | Fill an empty zone, then add a tab to the active group unless a rule requests a split. |

- [ ] **A1 — Define deterministic rules.** Extend `ApplicationAssignment` and the existing discovery pipeline. Match a validated app identity, window type and optional user-approved criteria. Support add tab, split, leave floating and ask. Provide a reason for each decision. Keep aliases such as Work Browser on saved slots. An alias or a changing page title never proves identity.
- [ ] **A2 — Protect manual choices.** Exclude the manager, helper, dialogs, sheets, picture-in-picture and unsupported windows. Ignore closed, inactive or paused workspaces. Honor explicit Release for the lifetime of that window. Existing ownership and manual moves take priority over automation. Resolve saved slots before applying rules to unclaimed windows. When several workspaces qualify, leave the window free and offer a choice.
- [ ] **A3 — Preview before enabling.** Add a workspace mode picker, ordered rule list and a read-only preview of affected windows with the winning reason. Provide an exception for an app or window and a quick way to suspend automation. Editing a rule applies to future arrivals. Reorganizing existing windows requires an explicit preview and confirmation.
- [ ] **A4 — Handle app launches once.** Coalesce creation events, recheck context after startup, and limit retries. Avoid focus changes and title-triggered scans. Reject impossible splits with a visible fallback. Support undo of an automatic placement without immediately adopting the window again.

**Exit test.** Open Chrome windows in both workspaces, a save sheet, a video overlay and a Terminal window. Test conflicting rules, a delayed app, a released window and a paused display. Repeat the same events twice in a fake backend. Expect one result per eligible window, an explanation for every decision and no duplicate adoption.

## 1.3 Overview and keyboard

Use the validated actions from L4, W3 and A3. Navigation and shortcuts for an individual feature ship with that feature.

- [ ] **K1 — Route commands consistently.** Extend the quick switcher into a command palette with search across windows, aliases, profiles and saved setups. Use the same eligibility checks and disabled reasons as menus. Offer a toggle between the last two focused windows and commands for split, join, compare, move, swap, resize, zoom, Release, Undo and Redo. Keep existing shortcut IDs and custom bindings. Check `PreferenceLimits.shortcutActions` and migration tests when adding actions.
- [ ] **K2 — Navigate across displays.** Extend `LayoutNavigation` using global screen coordinates. Prefer adjacent zones on the same display, then reachable displays in the requested direction. Use shared edge overlap, distance and a stable tie break. Focus and move are separate commands. A move across screens reuses the explicit transfer transaction.
- [ ] **K3 — Build the overview.** Draw the actual monitor arrangement with zone outlines, app icons, tab labels, pending states and search. Allow tab reordering, cross-monitor moves, layout edits and setup activation directly from the overview. Show closed and other-desktop entries with instructions to reach them. Only offer valid drop targets. Use bounded snapshots and nonactivating panels. Escape dismisses the view without changing focus. Searching alone never launches or activates an app.
- [ ] **K4 — Teach the controls.** Provide a configurable hold-to-show keyboard guide and accessible actions for every drop target. Keep the existing modifier tap intact. Verify keyboard-only operation, VoiceOver labels, reduced motion and long English and Spanish names.

**Exit test.** Without opening Settings, find the intended browser window, move it to the BenQ and compare the two Chrome windows. Exit comparison, split a group, then undo the split and the move. Resume Development. Repeat with the keyboard alone and with the pointer alone. Change desktops while the overview is open and verify stale targets cannot act. Measure opening time with the largest supported registry.

## 1.4 First use and portability

Start usability tests with the first candidate. Build import and export after profile and rule formats stabilize.

- [ ] **P1 — Guide the first minute.** Explain Accessibility, show a local practice layout, suggest a layout by orientation and guide the first assignment, tab switch and Release. Provide a skip path and a way to retry denied permissions. Keep setup usable without the Finder extension.
- [ ] **P2 — Refine the controls.** Test tab density, legibility, contrast, truncation, auto-hide, keyboard focus rings, animated transitions and reduced motion in light and dark appearances. Offer optional previews only if a public API, explicit consent and measured cost make them practical. Keep icons and text fully functional without capture permissions.
- [ ] **P3 — Export portable settings.** Export a versioned, bounded data file with reusable layouts, themes, shortcuts and opt-in app rules by bundle ID. Omit concrete windows, titles, document paths, aliases, monitor IDs, permissions, logs and process state. Validate, preview conflicts and remap installed apps locally before saving. Imports never launch apps or enable automation silently. Keep the previous preferences recoverable.
- [ ] **P4 — Deliver updates safely.** Evaluate signed manual downloads and an opt-in automatic updater against the existing dependency, licensing and signing constraints. Require verified artifacts, cancellation, recovery from interrupted updates and compatible data backups. Keep manual updates available until automatic delivery meets the same checks.

**Exit test.** Ask five new users to assign two windows and switch tabs without coaching. Aim for at least four to finish within one minute after permission is granted. Record permission friction separately. On a clean test account, import a valid export twice, then try conflicting, invalid and oversized files. Verify idempotence, unchanged data after rejection and a successful return to the previous working build.

## Data migrations

Run this sequence separately for the layout change in L3 and the profile change in W1. Add synthetic fixtures to `PersistenceTests`, `WorkspaceStoreTests`, `UserPreferencesTests` and `SettingsMessagesTests`. Use temporary directories only.

1. Read the current validated versions. Preserve `layout.json` and keep invalid or newer documents intact. Create private, restorable backups before the first incompatible write.
2. Build the new representation in memory and validate every relationship. Test all five templates, missing defaults, custom shortcuts, closed workspaces, ambiguous tabs, duplicate IDs, missing leaves, malformed trees and the largest allowed documents. Keep current file, count and IPC limits unless separately measured and reviewed.
3. Save linked workspace edits through one authoritative registry write. For migrations involving both preferences and workspaces, stage both validated generations and select the complete generation with one atomic manifest change. Keep the prior generation until a successful reload. Never assume two separate file renames are atomic together.
4. Inject a failure before and after each write and restart from every interruption point. Recover either the complete previous state or the complete new state. Compare tab order, selections, ownership, rules, names, original frames and geometry. Repeating the migration must produce the same result.
5. Test downgrade with the saved compatible generation and the manager and helper stopped. Explain which later edits would be lost and require an explicit choice before restoring a backup. Never silently flatten a custom layout or discard a legacy snapshot.

## Implementation checks

| Area | Where to work | What must remain true |
| --- | --- | --- |
| Layout and membership | [Layout](../Sources/SpaceTabsCore/Layout), [State](../Sources/SpaceTabsCore/State), [Persistence](../Sources/SpaceTabsCore/Persistence) | Pure geometry, deterministic order and validated, bounded data. One selected tab per occupied group. |
| Ownership and focus | [WorkspaceCoordinator](../Sources/SpaceTabs/Application/WorkspaceCoordinator.swift), [AppModel](../Sources/SpaceTabs/Model) | One live claim per native window. Separate desktop and presentation revisions. Settings assignments keep Settings in front. Zoom requires the actual focused managed window. |
| Input and placement | [Input](../Sources/SpaceTabs/Input), [WindowManagement](../Sources/SpaceTabs/WindowManagement), [window operations](../Sources/SpaceTabsCore/Windows) | No AX or rendering in gesture callbacks. A deferred drop belongs only to its own capture. Keep AX handles inside their process session on `AXQueueExecutor`. Bound discovery and retries. |
| Interface and Settings | [Interface](../Sources/SpaceTabs/Interface), [Settings](../Sources/SpaceTabs/Settings), [localization](LOCALIZATION.md) | The manager executes typed commands. Snapshot the selected workspace and bounded summaries, reject stale requests, round-trip changes and test language switches without losing drafts. |
| Validation | [Core tests](../Tests/SpaceTabsCoreTests), [app tests](../Tests/SpaceTabsTests), [desktop scenarios](TESTING.md) | Cover policy with values, failures with simulated backends and physical input with the packaged app. Keep private user data out of fixtures and reports. |

For each implementation change run the [repository checks](../AGENTS.md#checks). Include the optional local-listener test for transport changes. Update current-behavior guides, troubleshooting, English and Spanish catalogs and the changelog as features land. Package separately with `Scripts/build-app.sh release` before desktop acceptance. Preserve signing identities and permissions.

## Release evidence

Keep a short record for each candidate. Link it to the relevant task IDs and the [publication checklist](ROADMAP.md#before-a-public-release). Leave unavailable checks marked untested.

| Record | Evidence |
| --- | --- |
| Candidate | Commit, build, macOS, hardware, displays, applications and data format versions. |
| Compilation and automation | Release compilation result, lint, documentation and catalog checks, test totals, failures and skipped checks. |
| Packaging | Signature verification for each component, notarization status, installation and upgrade results. |
| Desktop | Reference run counts, measured timings, idle cost, recovery outcomes and reproducible failures. |
| Decision | Supported features and configurations, known limitations, deferred items, rollback procedure and next action. |

Block promotion on data loss, wrong-window operations, missing Release state, unexpected focus theft, silent failures in the reference run or a broken upgrade. If a capability cannot be verified, keep it experimental or disabled and document the reliable fallback.
