# Roadmap and public-release preparation

**Goal** — Arrange real Mac windows into independent groups of tabs, change the layout while working, and bring back a whole desk in one action when the destinations are known. Leave other windows alone.

The [implementation plan](IMPLEMENTATION_PLAN.md) breaks each milestone into ordered tasks, migration steps and acceptance tests. The numbers below are planning labels. No release date or public build is implied.

## Starting point

The [unreleased 0.9.0 source](../CHANGELOG.md) has five templates, independent tabs, adjustable dividers, shortcuts, zoom, a window carousel across monitors, search and saved assignments. Experimental workspaces support multiple monitors, portrait rows and explicit transfers between visible workspaces. Workspaces reopen at startup when their desktop is proven; other desktops still need **Open**. See the [monitor guide](MONITORS.md) for what works today.

The first reference setup pairs a landscape display with a portrait display. Use Notes and Terminal beside a group of editor and browser windows on the first. Keep Spotify above a separate browser window on the second. Moving one browser window must never move its sibling, even if they show the same page. A single laptop display must work just as well.

## Milestones

| Milestone | What the user can do | Evidence needed to move on |
| --- | --- | --- |
| [0.9 · Reliability](IMPLEMENTATION_PLAN.md#09-reliability) | See where a gesture will land, understand a failure and recover after wake. | Repeat the same two-monitor run with zero wrong-window actions, silent rejections or lost release frames. Record latency and idle cost. |
| [1.0 · Flexible layouts](IMPLEMENTATION_PLAN.md#10-flexible-layouts) | Split, join, swap and resize zones, compare two tabs temporarily, undo and redo edits. | Existing layouts migrate intact. A four-zone layout survives restart. A failed edit leaves a recoverable desk. |
| [1.1 · Whole-desk restore](IMPLEMENTATION_PLAN.md#11-whole-desk-restore) | Reuse a profile, save a setup across monitors and resume it with one shortcut. | Switching tasks twice keeps window ownership and selections. Ambiguous desktops or missing displays have a safe fallback. |
| [1.2 · Automatic placement](IMPLEMENTATION_PLAN.md#12-automatic-placement) | Choose manual, hybrid or automatic placement per workspace and inspect why a rule applied. | New windows go to the right group once. Released windows, dialogs and paused workspaces stay untouched. |
| [1.3 · Overview and keyboard](IMPLEMENTATION_PLAN.md#13-overview-and-keyboard) | Find a window across workspaces, move it visually or by keyboard, and discover commands. | Complete the reference workflow with either input method. Cancelling leaves focus and geometry intact. |
| [1.4 · First use and portability](IMPLEMENTATION_PLAN.md#14-first-use-and-portability) | Set up a desk quickly, customize the controls and move reusable preferences to another Mac. | New users complete setup without help. Import previews conflicts and leaves private window data behind. |

**Start with [the reference run](IMPLEMENTATION_PLAN.md#reference-run).** Establish the baseline before changing gesture handling. Build keyboard access, English and Spanish support, and failure recovery into each feature as it lands. Begin distribution work alongside 0.9. A public release can ship a smaller proven feature set once the checks below pass.

## Product boundaries

- Keep manual organization available and preserve existing choices on upgrade. Automation needs a visible scope and a way to opt out.
- Use public macOS APIs. Keep native Spaces, full screen and application activation under macOS control. Never move inactive windows off screen, minimize siblings or continuously enforce focus.
- Keep the manager local and usable offline without an account. No executable configuration, required screen recording, remote diagnostics or automatic uploads.
- Prefer a clear partial result over guessing which desktop, display or browser window the user meant. Preserve the last accepted layout and the original frame for Release.

## Before a public release

These decisions apply to the first public binary, regardless of its version. The source is licensed under [GNU GPLv3](../LICENSE).

- [ ] Confirm icon and asset rights, add attribution and include the license and corresponding source for the distributed build.
- [ ] Confirm the public repository URL, support route and private security reporting channel.
- [ ] Run the hosted CI workflow on the candidate commit. Record the toolchain, supported macOS versions, hardware and known app limitations.
- [ ] Test a clean install, upgrade from existing data, denied permissions, first assignment, Release and recovery on the packaged app. Run the [desktop checks](TESTING.md) for every advertised feature.
- [ ] Verify [stable signing](../SIGNING.md), helper and extension identities, notarization and installation on a second Mac. Check Accessibility across two successive builds with the same identity.
- [ ] Choose distribution and update channels. Test a verified manual update and recovery path before offering automatic updates. Keep the previous working build and compatible data recoverable.
- [ ] Publish accurate setup instructions, a changelog, known limitations and screenshots or a short recording from the tested build. Keep the [Finder menu limitation](DESKTOP_MENU.md#confirmed-icloud-limitation) visible while it applies.
- [ ] Review the [release evidence](IMPLEMENTATION_PLAN.md#release-evidence) before promoting a candidate. Record deferred features explicitly.
