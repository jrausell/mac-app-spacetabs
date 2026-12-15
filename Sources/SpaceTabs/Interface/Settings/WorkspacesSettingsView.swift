import SpaceTabsCore
import SwiftUI

/// The same monitors and desktops as the status panel, with room for every monitor side by side.
struct WorkspacesSettingsView: View {
    private let localization = AppLocalization.shared
    @Bindable var model: AppModel

    var body: some View {
        let _ = localization.language
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                hierarchy
                if let draft = model.workspaceDraft {
                    WorkspaceCreationView(draft: draft) { action in
                        _ = model.sendToManager(.desktop(action, draft.display, draft.desktop))
                    }.id(draft.id)
                } else {
                    MonitorsSection(
                        overview: model.desktopOverview,
                        profiles: model.preferences.profiles.map { ProfileChoice(id: $0.id, name: $0.name) },
                        wide: true, editing: model.workspaceID,
                        select: { _ = model.sendToManager(.selectWorkspace($0)) }
                    ) { action, display, desktop in
                        _ = model.sendToManager(.desktop(action, display, desktop))
                    }
                    Text(
                        L10n.tr(
                            "Click a workspace to edit its apps, design and profile on the other pages. Add or remove desktops in Mission Control."
                        )
                    )
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(24).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
        .onAppear { _ = model.sendToManager(.refreshDesktops) }
    }

    /// Monitor › Desktop › Workspace › Profile: each level belongs to exactly one of the previous.
    private var hierarchy: some View {
        HStack(spacing: 6) {
            step("display", L10n.tr("Monitor"))
            chevron
            step("square.on.square", L10n.tr("Desktop"))
            chevron
            step("rectangle.split.2x1", L10n.tr("Workspace"))
            chevron
            step("rectangle.stack", L10n.tr("Profile"))
            Spacer(minLength: 0)
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(.tertiary)
    }

    private func step(_ symbol: String, _ title: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(Color.primary.opacity(0.05), in: Capsule())
    }
}

private struct WorkspaceCreationView: View {
    private let localization = AppLocalization.shared
    let draft: WorkspaceDraft
    let perform: (DesktopAction) -> Void
    @State private var name: String
    @State private var template: LayoutTemplate
    @FocusState private var focused: Bool

    init(draft: WorkspaceDraft, perform: @escaping (DesktopAction) -> Void) {
        self.draft = draft
        self.perform = perform
        _name = State(initialValue: draft.monitorName)
        _template = State(initialValue: draft.initialTemplate)
    }

    var body: some View {
        let _ = localization.language
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 18) {
            Text(L10n.tr("New workspace")).font(.title2.bold())
            Label(
                L10n.tr("\(draft.monitorName) · Desktop \(draft.number)"),
                systemImage: draft.portrait ? "rectangle.portrait" : "display")
            HStack(spacing: 28) {
                LayoutTemplatePreview(template: template, ratio: template.defaultRatio)
                    .aspectRatio(draft.portrait ? 9.0 / 16 : 16.0 / 9, contentMode: .fit)
                    .frame(width: 180, height: 224)
                VStack(alignment: .leading, spacing: 14) {
                    TextField(L10n.tr("Name"), text: $name).textFieldStyle(.roundedBorder).focused($focused)
                    Picker(L10n.tr("Design"), selection: $template) {
                        ForEach(LayoutTemplate.allCases) { Text($0.title).tag($0) }
                    }
                    if template == .twoRows { Text(L10n.tr("Two equal rows · 50% / 50%")) }
                    if template == .threeRows { Text(L10n.tr("Three equal rows")) }
                    Text(
                        L10n.tr("Adjust the sizes in Design. You can save this workspace as a new profile in Profiles.")
                    )
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if trimmed.count > PreferenceLimits.profileNameCharacters {
                        Text(L10n.tr("Use a name between 1 and \(PreferenceLimits.profileNameCharacters) characters."))
                            .foregroundStyle(.red)
                    }
                }
            }
            Divider()
            HStack {
                Spacer()
                Button(L10n.tr("Cancel")) { perform(.cancelDraft(draft.id)) }.keyboardShortcut(.cancelAction)
                Button(L10n.tr("Create")) { perform(.createCustom(draft.id, trimmed, template)) }
                    .keyboardShortcut(.defaultAction).disabled(
                        trimmed.isEmpty || trimmed.count > PreferenceLimits.profileNameCharacters)
            }
        }.padding(20).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
            .onAppear { focused = true }
    }
}
