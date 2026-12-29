import SwiftUI

enum WizardStep: Int, CaseIterable {
    case mac, engine, links, steam, review

    var title: String {
        switch self {
        case .mac: return "Check this Mac"
        case .engine: return "Prepare Arrack"
        case .links: return "Choose how links open"
        case .steam: return "Connect Steam"
        case .review: return "Review setup"
        }
    }

    var hint: String {
        switch self {
        case .mac: return "Arrack checks the processor, graphics and macOS version. You can finish later in Setup & Repair."
        case .engine: return "The game engine runs Windows games on your Mac. Building it may take several minutes."
        case .links: return "Optional. Open Steam shortcuts through Arrack, or keep your current choice."
        case .steam: return "Start Steam with Arrack to play Windows games. You can also do this later from the library."
        case .review: return "Select a step above to go back. You can change these choices later in Setup & Repair."
        }
    }
}

extension ArrackStore {
    var handlesLinks: Bool { defaultURLHandler == (Bundle.main.bundleIdentifier ?? "local.arrack.steam") }
    var requiredChecksPassed: Bool { engineReady && doctorPassed }
    var hardwareChecks: [SetupCheckItem] { setupChecks.filter { $0.title.hasPrefix("Hardware") } }
}

struct SetupWizardView: View {
    @ObservedObject var store: ArrackStore
    @State private var step: WizardStep = .mac
    @State private var checking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("arrack").font(.system(size: 26, design: .serif).italic())
                Spacer()
                Text("Step \(step.rawValue + 1) of \(WizardStep.allCases.count)").foregroundStyle(ArrackTheme.textSecondary)
            }
            HStack(spacing: 6) {
                ForEach(WizardStep.allCases, id: \.self) { item in
                    Button { step = item } label: {
                        Capsule().fill(item.rawValue <= step.rawValue ? ArrackTheme.amberBright : Color(white: 0.32))
                            .frame(height: 5).frame(height: 20).contentShape(Rectangle())
                    }.buttonStyle(.plain).help(item.title).accessibilityLabel(item.title)
                        .accessibilityAddTraits(item == step ? .isSelected : [])
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(step.title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                    Text(step.hint).foregroundStyle(ArrackTheme.textSecondary).fixedSize(horizontal: false, vertical: true)
                    switch step {
                    case .mac:
                        HardwareRows(store: store)
                        Button("Check again") { Task { await check() } }
                    case .engine:
                        EngineRows(store: store)
                    case .links:
                        LinkRows(store: store)
                    case .steam:
                        SteamRows(store: store)
                    case .review:
                        SummaryRows(store: store)
                        if !store.requiredChecksPassed {
                            Button(store.engineReady ? "Review Mac checks" : "Prepare Arrack") {
                                step = store.engineReady ? .mac : .engine
                            }
                        }
                    }
                    if let message = store.statusBanner { Text(message).textSelection(.enabled) }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(2)
            }.id(step)
            Divider()
            HStack {
                Button("Finish later") { store.showSetupWizard = false }.keyboardShortcut(.cancelAction)
                Spacer()
                if checking || store.isBusy {
                    ProgressView().controlSize(.small)
                    Text(checking ? "Checking…" : "Working…").foregroundStyle(ArrackTheme.textSecondary)
                }
                if step != .mac {
                    Button("Back") { step = WizardStep(rawValue: step.rawValue - 1) ?? .mac }
                }
                Button(step == .review ? "Finish setup" : "Continue") {
                    if step == .review { store.markSetupComplete() }
                    else { step = WizardStep(rawValue: step.rawValue + 1) ?? .review }
                }.keyboardShortcut(.defaultAction)
                    .disabled(step == .review && !store.requiredChecksPassed)
            }
        }
        .padding(26).frame(width: 620, height: 530)
        .background(ArrackTheme.obsidianBg)
        .disabled(checking || store.isBusy)
        .interactiveDismissDisabled(checking || store.isBusy)
        .task { if store.setupChecks.isEmpty { await check() } }
    }

    private func check() async {
        checking = true
        await store.refreshSetupStatus()
        checking = false
    }
}

struct SetupRepairView: View {
    @ObservedObject var store: ArrackStore
    @State private var uninstall = false
    @State private var checking = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(store.requiredChecksPassed ? "Arrack is ready" : "Finish setting up Arrack")
                        .font(.title.bold())
                    Spacer()
                    Button(checking ? "Checking…" : "Check again") {
                        Task {
                            checking = true
                            await store.refreshSetupStatus()
                            checking = false
                        }
                    }
                    Button("Guided setup…") { store.showSetupWizard = true }
                }
                SummaryRows(store: store)
                DisclosureGroup("Mac checks") { HardwareRows(store: store).padding(.top, 8) }
                Text("Steam").font(.title3.bold())
                SteamRows(store: store)
                LinkRows(store: store)
                Text("Maintenance").font(.title3.bold())
                EngineRows(store: store)
                HStack {
                    Text("Remove the app and restore Steam links. Your games, Windows folders and saves stay on this Mac.")
                        .foregroundStyle(ArrackTheme.textSecondary)
                    Spacer()
                    Button("Uninstall Arrack…", role: .destructive) { uninstall = true }
                }.panel()
            }.padding(24)
        }
        .disabled(store.isBusy || checking)
        .alert("Uninstall Arrack?", isPresented: $uninstall) {
            Button("Cancel", role: .cancel) {}
            Button("Uninstall", role: .destructive) { Task { await store.safeUninstallApp() } }
        } message: {
            Text("This removes the installed Arrack app and returns shortcuts to Steam. It leaves your games, Windows folders and saves in place.")
        }
    }
}

private struct CheckRow: View {
    let title: String
    let detail: String
    let ok: Bool
    var optional = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: ok ? "checkmark.circle.fill" : optional ? "info.circle" : "exclamationmark.triangle.fill")
                .foregroundStyle(ok ? CompatStatus.playable.color : optional ? ArrackTheme.chromeCool : CompatStatus.blocked.color)
                .accessibilityLabel(ok ? "Ready" : optional ? "Optional" : "Needs attention")
            Text(title).font(.headline)
            Spacer()
            Text(detail).foregroundStyle(ArrackTheme.textSecondary).multilineTextAlignment(.trailing)
        }.accessibilityElement(children: .combine)
    }
}

private struct SummaryRows: View {
    @ObservedObject var store: ArrackStore
    var body: some View {
        VStack(spacing: 14) {
            CheckRow(title: "This Mac", detail: store.doctorPassed ? "Checks passed" : "Review Mac checks", ok: store.doctorPassed)
            CheckRow(title: "Game engine", detail: store.engineReady ? "Installed" : "Setup needed", ok: store.engineReady)
            CheckRow(title: "Steam", detail: store.steamStatus, ok: store.steamHasArrack, optional: store.steamInstalled && !store.steamRunning)
            CheckRow(title: "Steam shortcuts", detail: store.handlesLinks ? "Open with Arrack" : "Default app", ok: store.handlesLinks, optional: true)
        }.panel()
    }
}

private struct HardwareRows: View {
    @ObservedObject var store: ArrackStore
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(store.hardwareChecks) { item in
                CheckRow(title: item.title.replacingOccurrences(of: "Hardware · ", with: ""), detail: item.detail, ok: item.ok)
            }
            if !store.doctorPassed {
                Text(store.coreLibrariesReady ? "Check that your Mac supports Metal 3 and runs macOS 15 or later. If the check is missing, repair Arrack in the next step."
                     : "Prepare Arrack to install the Mac checks, then check again.").foregroundStyle(ArrackTheme.textSecondary)
            }
        }.panel()
    }
}

private struct EngineRows: View {
    @ObservedObject var store: ArrackStore
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CheckRow(title: "Arrack components", detail: store.coreLibrariesReady ? "Installed" : "Missing", ok: store.coreLibrariesReady)
            Text("Repair also sets Arrack to open Steam shortcuts.").foregroundStyle(ArrackTheme.textSecondary)
            Button("Repair Arrack") { Task { await store.repairCoreBuild() } }
            Divider()
            CheckRow(title: "Windows game engine", detail: store.availableEngines.isEmpty ? "Missing" : "Installed",
                     ok: !store.availableEngines.isEmpty)
            Button(store.availableEngines.isEmpty ? "Build engine" : "Rebuild engine") { Task { await store.buildEngine() } }
            if !store.availableEngines.isEmpty {
                DisclosureGroup("Engine details") {
                    Text(store.availableEngines.joined(separator: ", ")).textSelection(.enabled)
                }
            }
            if !store.wizardLog.isEmpty {
                DisclosureGroup("Build details") {
                    Text(store.wizardLog).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                }
            }
        }.panel()
    }
}

private struct SteamRows: View {
    @ObservedObject var store: ArrackStore
    var body: some View {
        HStack {
            Text(!store.steamInstalled ? "Install and open Steam once, then check again."
                 : !store.engineReady ? "Prepare Arrack before starting Steam."
                 : store.steamRunning && !store.steamHasArrack ? "Save and close games before restarting Steam."
                 : "Start or show Steam with Arrack enabled.")
                .foregroundStyle(ArrackTheme.textSecondary)
            Spacer()
            SteamButton(store: store).fixedSize()
            if store.steamHasArrack { SteamButton(store: store, forceRestart: true).fixedSize() }
            Button("Recheck") { Task { await store.refreshSetupStatus() } }
        }.panel()
    }
}

private struct LinkRows: View {
    @ObservedObject var store: ArrackStore
    var body: some View {
        HStack {
            Text(store.handlesLinks ? "Steam shortcuts open with Arrack." : "Steam shortcuts use your default app.")
                .foregroundStyle(ArrackTheme.textSecondary)
            Spacer()
            Button("Use Arrack") { Task { await store.registerURLHandler() } }
            Button("Restore Steam") { Task { await store.restoreSteamURLHandler() } }
        }.panel()
    }
}
