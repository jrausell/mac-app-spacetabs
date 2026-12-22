import AppKit
import Darwin
import FinderSync
import Foundation
import Observation
import SpaceTabsCore

@MainActor final class SettingsHost {
    static let helperID = SpaceTabsIdentity.settingsBundleID
    private var model: AppModel
    private var observationGeneration = 0
    private var server: SettingsSocketServer?
    private var connection: SettingsChannel?
    private var helper: NSRunningApplication?
    private var launching = false
    private var observing = false
    private var lastState: SettingsState?
    private var launchTask: Task<Void, Never>?
    private var stopped = false
    private var helperURL: URL { Bundle.main.bundleURL.appendingPathComponent(SpaceTabsIdentity.settingsBundlePath) }
    init(model: AppModel) { self.model = model }
    func useModel(_ model: AppModel) {
        guard self.model !== model else { return }
        self.model = model
        observationGeneration += 1
        lastState = nil
        if observing { observeState() }
    }
    /// Only the connected helper can decide whether its window is still open.
    /// This request never launches a helper or reopens a closed window.
    func presentIfOpen() {
        guard !stopped, !model.terminating, let connection else { return }
        if let helper, !helper.isTerminated { NSApp.yieldActivation(to: helper) }
        connection.send(SettingsPacket(kind: .presentIfOpen))
    }

    func show() {
        guard !stopped, !model.terminating else { return }
        if let helper, !helper.isTerminated {
            NSApp.yieldActivation(to: helper)
            connection?.send(SettingsPacket(kind: .show))
            // Yielding does nothing while the manager is inactive, which is normal after a status-menu
            // click. Opening the running helper through Launch Services brings it to the front.
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            NSWorkspace.shared.openApplication(at: helperURL, configuration: configuration) { _, _ in }
            return
        }
        guard !launching else { return }
        guard FileManager.default.fileExists(atPath: helperURL.path) else {
            model.message = L10n.tr(
                "SpaceTabs Settings was not found. Build the full app with Scripts/build-app.sh release.")
            return
        }
        launching = true
        launchTask = Task {
            do {
                if server == nil {
                    let application = helperURL
                    let prepared = try await SettingsTransportSetup.perform { [weak self] in
                        let verifier = SettingsPeerVerifier(application: application)
                        guard verifier.requirement != nil else { throw SettingsTransportError.untrustedPeer }
                        return try SettingsSocketServer(verifier: verifier) { [weak self] fd in
                            Task { @MainActor in
                                guard let self else {
                                    Darwin.close(fd)
                                    return
                                }
                                self.accept(fd)
                            }
                        }
                    }
                    guard !Task.isCancelled, !stopped else {
                        prepared.stop()
                        return
                    }
                    server = prepared
                }
                guard !Task.isCancelled, !stopped, let server else { return }
                let configuration = NSWorkspace.OpenConfiguration()
                configuration.arguments = [
                    "--settings-socket", server.path, "--language", model.preferences.language.rawValue,
                ]
                configuration.activates = true
                NSWorkspace.shared.openApplication(at: helperURL, configuration: configuration) {
                    [weak self] application, error in
                    Task { @MainActor in
                        guard let self, !self.stopped else {
                            application?.terminate()
                            return
                        }
                        self.launching = false
                        self.helper = application
                        if let error {
                            DiagnosticLog.shared.failure(error, operation: "settings.launch")
                            self.model.message = L10n.tr("Could not open Settings: \(error.localizedDescription)")
                        }
                    }
                }
            } catch is CancellationError {
                launching = false
            } catch {
                DiagnosticLog.shared.failure(error, operation: "settings.open")
                launching = false
                if !stopped { model.message = error.localizedDescription }
            }
        }
    }
    private func accept(_ fd: Int32) {
        guard !stopped else {
            Darwin.close(fd)
            return
        }
        connection?.close()
        lastState = nil
        connection = SettingsChannel(
            descriptor: fd,
            packet: { [weak self] packet in
                DispatchQueue.main.async { self?.receivePacket(packet) }
            },
            disconnected: { [weak self] id in
                Task { @MainActor in
                    guard let self, self.connection?.id == id else { return }
                    self.connection = nil
                    self.lastState = nil
                }
            })
    }
    private func receivePacket(_ packet: SettingsPacket) {
        switch packet.kind {
        case .subscribe:
            if !observing {
                observing = true
                observeState()
            } else {
                pushState()
            }
        case .command: receive(packet.data)
        default: break
        }
    }
    private func observeState() {
        guard connection != nil else {
            observing = false
            return
        }
        let generation = observationGeneration
        let state = withObservationTracking {
            SettingsState(model)
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, generation == self.observationGeneration else { return }
                self.observeState()
            }
        }
        push(state)
    }
    private func pushState() { push(SettingsState(model)) }
    private func push(_ state: SettingsState) {
        guard state != lastState, let data = try? JSONEncoder().encode(state),
            data.count <= SettingsProtocol.messageLimit
        else {
            return
        }
        lastState = state
        connection?.send(SettingsPacket(kind: .state, data: data))
    }
    func receive(_ data: Data) {
        guard data.count <= SettingsProtocol.messageLimit else { return }
        let command: SettingsCommand
        if let workspaceID = model.workspaceID {
            guard let envelope = try? JSONDecoder().decode(SettingsCommandEnvelope.self, from: data),
                envelope.workspaceID == workspaceID
            else { return }
            command = envelope.command
        } else {
            guard let decoded = try? JSONDecoder().decode(SettingsCommand.self, from: data) else { return }
            command = decoded
        }
        DiagnosticLog.shared.record(
            "settings.command", details: ["command": String(String(describing: command).prefix { $0 != "(" })])
        // Resetting measurements must not cancel an in-flight focus or drop.
        if case .resetInteractionMeasurements = command {
            model.interactionDiagnostics.reset()
        } else {
            model.noteUserInteraction()
        }
        switch command {
        case .openHowTo:
            model.howToRequest += 1
            model.openSettings()
        case .renameWorkspace(let id, _):
            guard id == model.workspaceID else { return }
            model.workspaceCommand?(command)
        case .selectWorkspace, .desktop, .refreshDesktops, .closeWorkspace, .restoreWorkspace, .showWorkspace:
            model.workspaceCommand?(command)
        case .bindProfile(let id, let enabled): model.bindProfile(id, enabled: enabled)
        case .zoom: model.toggleZoom()
        case .openSwitcher: model.showQuickSwitcher()
        case .reorderTab(let id, let zone, let before): model.reorderTab(id, to: zone, before: before)
        case .language(let language): model.setLanguage(language)
        case .rightDrag(let enabled): model.setRightDrag(enabled)
        case .openWorkspacesAtLaunch(let enabled): model.setOpenWorkspacesAtLaunch(enabled)
        case .resetPreferences: model.resetUserPreferences()
        case .binding(let id, let binding): model.setShortcut(id, binding: binding)
        case .resetBindings: model.resetShortcutBindings()
        case .zoneName(let zone, let name): model.setZoneName(zone, name: name)
        case .saveProfile(let name, let id): model.saveProfile(name: name, replacing: id)
        case .renameProfile(let id, let name): model.renameProfile(id, name: name)
        case .applyProfile(let id): model.applyProfile(id)
        case .profileOpenApps(let id, let enabled): model.setProfileOpenAssignedApps(id, enabled: enabled)
        case .deleteProfile(let id): model.deleteProfile(id)
        case .login(let enabled): model.setLoginEnabled(enabled)
        case .finderExtensionSettings: FIFinderSyncController.showExtensionManagementInterface()
        case .loginSettings: model.openLoginSettings()
        case .windowPreviews: model.requestWindowPreviews()
        case .loginStatus: model.refreshLoginStatus()
        case .showTabs: model.showTabBars()
        case .refreshApps: model.refreshApplications()
        case .refreshWindows: model.refresh()
        case .permission: model.requestPermission()
        case .recheck: model.recheckPermission()
        case .assign(let id, let zone): model.assign(id, to: zone, requestFocus: false)
        case .release(let id): model.release(id)
        case .releaseAll: model.releaseAll()
        case .pause: model.togglePause()
        case .template(let template): model.changeTemplate(template)
        case .layout(let preferences):
            guard preferences.isValid,
                model.workspaceID == nil || preferences.screenID == model.selectedScreenID,
                preferences.screenID.isEmpty
                    || NSScreen.screens.contains(where: { AppModel.screenID($0) == preferences.screenID })
            else { return }
            model.ratio = preferences.ratio
            model.rowRatio = preferences.rowRatio
            if preferences.screenID != model.selectedScreenID || model.displayUnavailable {
                model.displaySelection = DisplaySelectionTracker()
            }
            model.selectedScreenID = preferences.screenID
            model.updateDisplayAvailability()
            model.autoHideTabBars = preferences.autoHide
            model.revealTabsAtTopEdge = preferences.revealAtTop
            model.layoutPreferenceChanged()
        case .appearance(let appearance):
            guard appearance.isValid else { return }
            model.tabAppearance = appearance
            model.appearancePreferenceChanged()
        case .launch(let id):
            if let app = model.installedApplications.first(where: { $0.id == id }) { model.launchApplication(app) }
        case .assignApp(let id, let zone):
            if let app = model.installedApplications.first(where: { $0.id == id }) {
                model.assignApplication(app, to: zone)
            }
        case .removeApp(let id):
            if let rule = model.applicationAssignments.first(where: { $0.id == id }) {
                model.removeApplicationAssignment(rule)
            }
        case .restore: model.restoreSavedSession()
        case .forget: model.forgetPending()
        case .reopenPendingTab(let id): model.reopenPendingTab(id)
        case .synchronizePendingWindow(let saved, let window): model.synchronizePendingWindow(saved, with: window)
        case .dismissPendingWindowChoice(let id): model.dismissPendingWindowChoice(id)
        case .forgetPendingTab(let id): model.forgetPendingTab(id)
        case .forgetPendingApp(let bundleID, let zone): model.forgetPendingApp(bundleID, in: zone)
        case .demo: model.demo ? model.stopDemo() : model.startDemo()
        case .reset: model.resetConfiguration()
        case .reapply: model.reapplyLayout()
        case .diagnostics: model.copyDiagnostics()
        case .resetInteractionMeasurements: break
        case .restartShortcuts: model.restartShortcuts()
        case .shortcut(let id):
            if let action = ShortcutManager.Action(rawValue: id) {
                model.handleShortcut(action, source: L10n.tr("Test in Settings"))
            }
        case .addApps(let urls):
            guard urls.count <= 32, urls.allSatisfy({ $0.isFileURL }) else { return }
            Task {
                do {
                    _ = try await model.applicationCatalog.add(urls)
                    model.refreshApplications()
                } catch { model.catalogMessage = error.localizedDescription }
            }
        case .filter(let zone): model.assignmentZone = zone
        case .clearMessage: model.message = nil
        case .revealApplication: PermissionService.revealCurrentApplication()
        }
        pushState()
    }
    func stop() {
        stopped = true
        launchTask?.cancel()
        launchTask = nil
        launching = false
        connection?.send(SettingsPacket(kind: .close))
        connection?.close()
        connection = nil
        helper?.terminate()
        server?.stop()
        server = nil
    }
}
