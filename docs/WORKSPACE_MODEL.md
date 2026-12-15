# Workspace model

Status: Partially implemented. The monitor cards, desktop links, custom workspace form and portrait rows are available. An editable protected Default profile, sharing one named profile across workspaces, independent size overrides for each workspace/profile pair and per-profile themes remain design goals. See the [monitor guide](MONITORS.md) for current behavior.

Defined with the maintainer on 2026-11-24. It replaces the workspace and profile terms in [Persistent profiles across monitors and desktops](WORKSPACE_PROFILES_PLAN.md) once implemented. [Architecture](ARCHITECTURE.md) still describes current behavior.

## Terms

| Term | Meaning | Source of truth |
| --- | --- | --- |
| Monitor | A physical display, identified by its display UUID. Two monitors of the same model remain distinct. | macOS (`NSScreen`, `CGDisplayCreateUUIDFromDisplayID`) |
| Desktop | A macOS desktop (Space) on one monitor. | macOS desktop list (see below) |
| Workspace | The link between SpaceTabs and **one desktop**. It covers the whole desktop and holds live state: real windows per zone, tab order, and selections. A desktop has at most one workspace. | SpaceTabs workspace file |
| Profile | A reusable template: zone layout and default sizes, zone names, app-to-zone rules, and its own tab-bar theme. It holds no concrete windows. One profile can be loaded in several workspaces at once. | SpaceTabs preferences |

Example: "The workspace on DELL · Desktop 2 has the Code profile loaded."

## Rules

- **Default profile.** A profile named Default always exists and cannot be deleted. The user can change its layout template and theme. A new workspace starts with Default unless another profile is chosen.
- **Theme per profile.** Tab-bar colors and contrast belong to the profile, not to the app.
- **Sizes.** A profile has default sizes. Divider changes made inside a workspace are stored for that workspace and profile pair, so the same profile can have different sizes on each monitor or desktop. The workspace offers two explicit actions: save its sizes as the profile defaults, and reset to the profile defaults. Users with very different monitors can still create a separate profile per monitor.
- **Windows belong to the workspace.** Concrete window identities, tab order, and selections are workspace state. Profiles keep only app-level rules.
- **One management path.** Workspaces are created, changed, and deleted only from the monitors panel. The same panel appears in Settings (Monitors and Desktops) and the status menu. Every create, profile change, move, or deletion updates the workspace file immediately.
- **Nothing is left loose.** A workspace is always {monitor, desktop} + workspace + profile. Creation needs an empty desktop and a profile (Default when none is chosen). Linking never takes a desktop from another workspace. Deleting removes the record. A workspace whose desktop was removed in Mission Control appears under Without a Desktop until it is moved or deleted.

## Monitors panel

The panel draws connected monitors in their real arrangement, similar to System Settings → Displays: name, orientation, and main-display marker. Selecting a monitor lists its desktops in macOS order ("Desktop 1, 2, …"), each marked with its workspace and loaded profile, or as empty. Actions per desktop: create a workspace (choose a profile), change profile, remove workspace.

SpaceTabs can place controls and windows only on the desktop that is currently shown. When creating a workspace, the user confirms which desktop of that monitor they are on; SpaceTabs records that choice. A wrong choice stays wrong until the user corrects it. SpaceTabs does not switch desktops for the user.

## Desktop list source

Public APIs do not list desktops. SpaceTabs reads `~/Library/Preferences/com.apple.spaces.plist` read-only, as an explicit maintainer decision. It is undocumented and may change in any macOS release. It does not use private APIs, inject code, or write the file.

Observed on macOS 15 (2026-11-24):

- `SpacesDisplayConfiguration → Management Data → Monitors` lists each monitor's desktops with a `ManagedSpaceID` and `uuid`. It was rewritten when a desktop was created.
- The main display appears as `Display Identifier = Main` instead of its UUID. Other monitors use their display UUID. Entries for disconnected monitors remain with no desktops and are ignored.
- `Current Space` and the per-desktop window lists in `Space Properties` were **stale**: switching desktops or moving a window did not rewrite the file. SpaceTabs uses neither.

If the file is missing or unreadable, or its format is not recognized, the panel reports that the desktop list is unavailable for that monitor.

## Persistence

The workspace file stores, per workspace: workspace UUID, monitor UUID, desktop UUID, loaded profile UUID, size overrides, and live window bindings. It uses the existing validated, bounded, atomic storage helpers. A desktop removed in macOS removes its workspace link.

## Open questions

- Whether desktop UUIDs survive logout, restart, and monitor reconnection. If they do, workspaces can reattach without "Open here". Verify on a real restart before relying on it.
- Whether the file is rewritten promptly when a desktop is removed or reordered.
- Behavior when "Displays have separate Spaces" is off, which gives one desktop list for all monitors.
- Migration of existing profiles that store window identities, and of existing `workspaces.json` records.
