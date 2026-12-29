import SwiftUI

enum WizardStep: Int, CaseIterable, Identifiable {
    case macCheck = 0
    case coreEngine = 1
    case steamLinks = 2
    case startSteam = 3
    case ready = 4

    var id: Int { rawValue }

    var shortTitle: String {
        switch self {
        case .macCheck: return "Mac Check"
        case .coreEngine: return "Core & Engine"
        case .steamLinks: return "Steam Links"
        case .startSteam: return "Launch Steam"
        case .ready: return "Ready"
        }
    }

    var headline: String {
        switch self {
        case .macCheck: return "Welcome to Arrack"
        case .coreEngine: return "Core Libraries & Wine Engine"
        case .steamLinks: return "Connect Steam Links"
        case .startSteam: return "Start Steam with Arrack"
        case .ready: return "You're Ready to Play"
        }
    }

    var subtitle: String {
        switch self {
        case .macCheck:
            return "First, let's confirm this x86 Mac has the CPU, macOS version, and Metal 3 graphics Arrack needs."
        case .coreEngine:
            return "Arrack uses a lightweight macOS window bridge and a Wine + DXMT engine to translate Windows games."
        case .steamLinks:
            return "Arrack handles steam:// links so game shortcuts open with Steam Play enabled. Valve's Steam files are never modified."
        case .startSteam:
            return "Launch Steam through Arrack so Steam Play is switched on in memory for your Windows library."
        case .ready:
            return "Everything is checked and wired up. Open your library, pick a game, and hit Play."
        }
    }
}

struct SetupWizardView: View {
    @ObservedObject var store: ArrackStore
    @State private var step: WizardStep = .macCheck

    private var myBundleID: String {
        Bundle.main.bundleIdentifier ?? "local.arrack.steam"
    }

    private var urlHandlerOK: Bool {
        store.defaultURLHandler == myBundleID
    }

    var body: some View {
        VStack(spacing: 0) {
            // Obsidian header with italic serif wordmark + 5-step indicator
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text("arrack")
                        .font(.system(size: 30, weight: .regular, design: .serif).italic())
                        .foregroundColor(ArrackTheme.textPrimary)
                    Text("First-Run Setup")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(ArrackTheme.amberBright)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(ArrackTheme.amberCore.opacity(0.16))
                        .clipShape(Capsule())
                    Spacer()
                    Text("Step \(step.rawValue + 1) of \(WizardStep.allCases.count)")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundColor(ArrackTheme.textSecondary)
                }

                // Stepper bar
                HStack(spacing: 8) {
                    ForEach(WizardStep.allCases) { s in
                        let isCurrent = s == step
                        let isPast = s.rawValue < step.rawValue
                        Button {
                            step = s
                        } label: {
                            VStack(alignment: .leading, spacing: 5) {
                                Capsule()
                                    .fill(isCurrent ? ArrackTheme.amberBright
                                          : (isPast ? Color(red: 0.24, green: 0.80, blue: 0.50) : ArrackTheme.hairline))
                                    .frame(height: 3.5)
                                Text(s.shortTitle)
                                    .font(.system(size: 10.5, weight: isCurrent ? .semibold : .regular))
                                    .foregroundColor(isCurrent ? ArrackTheme.textPrimary : ArrackTheme.textSecondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 16)
            .background(ArrackTheme.sidebarBg)
            .overlay(Rectangle().fill(ArrackTheme.hairline).frame(height: 1), alignment: .bottom)

            // Body
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(step.headline)
                            .font(.system(size: 20, weight: .semibold, design: .serif))
                            .foregroundColor(ArrackTheme.textPrimary)
                        Text(step.subtitle)
                            .font(.system(size: 12.5))
                            .foregroundColor(ArrackTheme.textSecondary)
                    }

                    switch step {
                    case .macCheck:
                        macCheckBody
                    case .coreEngine:
                        coreEngineBody
                    case .steamLinks:
                        steamLinksBody
                    case .startSteam:
                        startSteamBody
                    case .ready:
                        readyBody
                    }

                    if !store.wizardLog.isEmpty && (step == .coreEngine || step == .startSteam) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Output")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(ArrackTheme.textSecondary)
                            ScrollView {
                                Text(store.wizardLog)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(ArrackTheme.chromeCool)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .textSelection(.enabled)
                                    .padding(10)
                            }
                            .frame(height: 110)
                            .background(ArrackTheme.obsidianBg)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(ArrackTheme.hairline, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .padding(24)
            }

            // Footer
            HStack {
                if step != .macCheck {
                    Button("Back") {
                        if let prev = WizardStep(rawValue: step.rawValue - 1) {
                            step = prev
                        }
                    }
                } else {
                    Button("Skip for Now") {
                        store.showSetupWizard = false
                    }
                    .foregroundColor(ArrackTheme.textSecondary)
                }

                Spacer()

                if store.isBusy {
                    ProgressView()
                        .controlSize(.small)
                        .padding(.trailing, 8)
                }

                if step == .ready {
                    Button {
                        store.markSetupComplete()
                    } label: {
                        Text("Finish & Open Library")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(ArrackTheme.obsidianBg)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(ArrackTheme.amberGradient)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        if let next = WizardStep(rawValue: step.rawValue + 1) {
                            step = next
                        }
                    } label: {
                        Text("Continue")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(ArrackTheme.obsidianBg)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(ArrackTheme.amberGradient)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isBusy)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(ArrackTheme.sidebarBg)
            .overlay(Rectangle().fill(ArrackTheme.hairline).frame(height: 1), alignment: .top)
        }
        .frame(width: 660, height: 520)
        .background(ArrackTheme.obsidianBg)
        .preferredColorScheme(.dark)
        .task {
            await store.refreshSetupStatus()
        }
    }

    private var macCheckBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            let hardwareChecks = store.setupChecks.filter { $0.title.hasPrefix("Hardware") }
            if hardwareChecks.isEmpty {
                WizardStatusRow(ok: false, title: "Hardware doctor not built yet", detail: "Click 'Run Check' or build core libraries on the next step.")
            } else {
                ForEach(hardwareChecks) { item in
                    WizardStatusRow(ok: item.ok, title: item.title, detail: item.detail)
                }
            }
            HStack {
                Button("Recheck Hardware") {
                    Task { await store.refreshSetupStatus() }
                }
                .disabled(store.isBusy)
                Spacer()
            }
            .padding(.top, 4)
        }
    }

    private var coreEngineBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            WizardStatusRow(
                ok: store.coreLibrariesReady,
                title: "Core Arrack Libraries",
                detail: store.coreLibrariesReady ? "arrack-addon.dylib and winbridge.dylib are ready." : "Not compiled yet. Click 'Build Core' below."
            )
            WizardStatusRow(
                ok: !store.availableEngines.isEmpty,
                title: "Wine & DXMT Engine",
                detail: store.availableEngines.isEmpty
                    ? "No engine found in engine/. Click 'Build Engine' to set up Wine and DXMT."
                    : "Installed engines: \(store.availableEngines.joined(separator: ", "))"
            )
            HStack(spacing: 10) {
                Button("Build Core (make all)") {
                    Task { await store.repairCoreBuild() }
                }
                .disabled(store.isBusy)

                Button("Build Engine (bin/build-engine)") {
                    Task { await store.buildEngine() }
                }
                .disabled(store.isBusy)

                Spacer()
            }
            .padding(.top, 4)
        }
    }

    private var steamLinksBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            WizardStatusRow(
                ok: store.steamInstalled,
                title: "Steam for Mac",
                detail: store.steamInstalled
                    ? "Found Steam at ~/Library/Application Support/Steam."
                    : "Install Steam and open it once before continuing."
            )
            WizardStatusRow(
                ok: urlHandlerOK,
                title: "steam:// and steamlink:// Links",
                detail: urlHandlerOK
                    ? "Arrack is the default handler for Steam game links."
                    : "Currently handled by \(store.defaultURLHandler). Click below to connect Arrack."
            )
            HStack(spacing: 10) {
                Button("Register steam:// Links") {
                    Task { await store.registerURLHandler() }
                }
                .disabled(store.isBusy)

                Button("Restore to Valve Steam") {
                    Task { await store.restoreSteamURLHandler() }
                }
                .disabled(store.isBusy)

                Spacer()
            }
            .padding(.top, 4)
        }
    }

    private var startSteamBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            WizardStatusRow(
                ok: store.steamHasArrack,
                title: "Live Steam + Arrack Session",
                detail: store.steamHasArrack
                    ? "Steam is already running with Arrack active."
                    : (store.steamRunning
                       ? "Steam is open without Arrack. Close any running games, then click 'Restart Steam with Arrack'."
                       : "Steam is not running yet. Click 'Start Steam with Arrack' below.")
            )
            HStack(spacing: 10) {
                Button(store.steamHasArrack ? "Bring Steam Forward" : "Start Steam with Arrack") {
                    Task { await store.launchSteamWithArrack(restart: false) }
                }
                .disabled(store.isBusy)

                if store.steamRunning && !store.steamHasArrack {
                    Button("Restart Steam with Arrack") {
                        Task { await store.launchSteamWithArrack(restart: true) }
                    }
                    .disabled(store.isBusy)
                }

                Button("Recheck") {
                    Task { await store.refreshSetupStatus() }
                }
                .disabled(store.isBusy)

                Spacer()
            }
            .padding(.top, 4)
        }
    }

    private var readyBody: some View {
        VStack(alignment: .leading, spacing: 10) {
            WizardStatusRow(ok: store.doctorPassed, title: "Mac Hardware", detail: store.doctorPassed ? "Passed Metal 3 & x86_64 checks" : "Needs attention in Setup & Repair")
            WizardStatusRow(ok: store.coreLibrariesReady && !store.availableEngines.isEmpty, title: "Arrack Core & Engine", detail: store.availableEngines.isEmpty ? "Engine still needed" : "Ready (\(store.availableEngines.joined(separator: ", ")))")
            WizardStatusRow(ok: urlHandlerOK, title: "Steam Links", detail: urlHandlerOK ? "Handled by Arrack" : "Handled by \(store.defaultURLHandler)")
            WizardStatusRow(ok: store.steamHasArrack, title: "Steam Session", detail: store.steamHasArrack ? "Steam + Arrack is live" : "Launch Steam anytime from the sidebar")

            Text("You can replay this setup wizard anytime from the Setup & Repair tab.")
                .font(.system(size: 11.5))
                .foregroundColor(ArrackTheme.textSecondary)
                .padding(.top, 4)
        }
    }
}

struct WizardStatusRow: View {
    let ok: Bool
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundColor(ok ? Color(red: 0.24, green: 0.80, blue: 0.50) : ArrackTheme.amberBright)
                .font(.system(size: 15))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(ArrackTheme.textPrimary)
                Text(detail)
                    .font(.system(size: 11.5))
                    .foregroundColor(ArrackTheme.textSecondary)
            }
            Spacer()
        }
        .padding(12)
        .background(ArrackTheme.cardBg)
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(ArrackTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 9))
    }
}
