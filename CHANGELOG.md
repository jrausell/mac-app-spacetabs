# Changelog

Version numbers below describe local source milestones. They do not imply published or signed public releases.

## 0.9.0 — Unreleased

- Measure tab clicks and Control + right-drag across workspaces. Copy or reset the local counts and timings in Settings → Diagnostics.
- Show the monitor, workspace and zone on a highlighted drop target. Keep delayed cleanup from cancelling a newer Control + right-drag.
- Manage workspaces by monitor and macOS desktop from the menu bar or Settings. Choose **Create → New Workspace…** to name a workspace and preview its layout before saving.
- Add full-width Two Rows and Three Rows templates with adjustable heights. The new workspace form suggests a 50/50 split on portrait monitors.
- Bring Settings forward when opened from the menu bar, including when the helper starts for the first time.
- Follow the pointer across displays during Control + right-drag. Dropping a managed window into another visible workspace transfers its tab and preserves its original release frame.

- Show tab bars with a one-handed Control + Option + Command tap, firing when all three keys are released.
- Add configurable modifier-only shortcuts; typing, pointer actions, scrolling, and extra modifiers cancel the tap. Preserve existing explicit and disabled bindings.

- Add automatic language detection, English fallback, and a language selector in General.
- Include complete English and Spanish translation catalogs for app-owned interface text, menus, errors, and diagnostics.
- Synchronize the saved choice between the manager and Settings helper.
- Package translation resources in both apps and add catalog checks and localization tests.
- Document how to add future languages.

## 0.8.2

- Organize source files by responsibility while retaining the two Swift modules.
- Split model actions, settings pages, data models, and diagnostics into focused files.
- Use English app text, scripts, comments, and maintained documentation.
- Rename the bundled Settings app to SpaceTabs Settings; keep both bundle IDs and saved data keys unchanged.
- Share app identities and preference limits across validation and UI.
- Validate layouts without constructing a store for a fake file path.
- Add formatter configuration, local check scripts, contributor/agent guides, issue and PR templates, and a CI workflow.
- Add contract checks for plist identities, shortcut schema bounds, and Unicode user data.

## 0.8.1

- Resolve zoom from the actual focused managed window instead of a cached zone selection.
- Read right-drag coordinates from Quartz and accept both drag and normal movement events.
- Preserve valid drops while AX capture finishes; reject cancelled or superseded captures.
- Show a moving outline and useful gesture diagnostics.

## 0.8.0

- Isolate AX work by process on serial GCD-backed executors and limit concurrent discovery.
- Add Control + right-drag, quick switching, temporary zoom, tab dragging, and directional navigation.
- Link profiles to physical display setups and add bounded latency diagnostics.

## 0.7.0

- Add profiles, custom shortcuts, zone names, launch at login, and the reversed three-zone template.
- Organize Settings into a sidebar with focused pages.

Earlier prototype work established external-window tabs, public AX placement/focus, safe local persistence, and a separate Settings process.
