import SwiftUI

enum WorkspaceTab: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case configuration = "Configuration"
    case diagnostics = "Diagnostics"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .configuration: return "slider.horizontal.3"
        case .diagnostics: return "waveform.path.ecg"
        }
    }
}

private enum BluePalette {
    static let primary = Color(red: 0.16, green: 0.44, blue: 0.96)
    static let cyan = Color(red: 0.06, green: 0.65, blue: 0.91)
    static let midnightTop = Color(red: 0.06, green: 0.09, blue: 0.16)
    static let midnightMid = Color(red: 0.07, green: 0.16, blue: 0.34)
    static let cobaltEnd = Color(red: 0.11, green: 0.31, blue: 0.72)
}

struct ContentView: View {
    @ObservedObject var vm: AppViewModel
    @State private var selectedTab: WorkspaceTab = .overview
    @State private var hoveredProfileID: String?

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 204, ideal: 218, max: 250)
        } detail: {
            detailContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 760, idealWidth: 820, minHeight: 520, idealHeight: 580)
        .sheet(isPresented: $vm.showAddGameSheet) {
            AddGameSheet(existingAppIDs: Set(vm.profiles.map(\.appID))) { title, appID, exes, installFolderName in
                vm.addCustomProfile(title: title, appID: appID, executablesText: exes, installFolderName: installFolderName)
            }
        }
        .alert("Clear D3DMetal Shader Cache?", isPresented: $vm.confirmClearCache) {
            Button("Cancel", role: .cancel) {}
            Button("Clear Cache", role: .destructive) {
                vm.clearShaderCache()
            }
        } message: {
            Text("Deletes cached Metal shaders (\(vm.snapshot.formattedShaderCacheSize)) for \(vm.selectedProfile.title). Shaders rebuild automatically on next launch.")
        }
        .alert("Uninstall Patched Runtime?", isPresented: $vm.confirmUninstall) {
            Button("Cancel", role: .cancel) {}
            Button("Uninstall", role: .destructive) {
                vm.uninstallPatch()
            }
        } message: {
            Text("Removes the isolated patched runtime and \"\(vm.selectedProfile.toolDisplayName)\" Steam tool. Stock Bridgeplay, Steam game files, and saves stay untouched.")
        }
        .alert(
            "Remove \(vm.pendingDeleteProfile?.title ?? "Game")?",
            isPresented: Binding(
                get: { vm.pendingDeleteProfile != nil },
                set: { if !$0 { vm.pendingDeleteProfile = nil } }
            ),
            presenting: vm.pendingDeleteProfile
        ) { profile in
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                vm.removeProfile(profile)
            }
        } message: { profile in
            if profile.isBuiltIn {
                Text("Removes \"\(profile.title)\" from the sidebar and uninstalls its patched Steam tool if installed. You can restore it anytime via Add Game...")
            } else {
                Text("Removes \"\(profile.title)\" from BridgeBoost and uninstalls its custom Steam tool if installed. Your Steam game files and saves stay untouched.")
            }
        }
        .alert("Update BridgeBoost?", isPresented: $vm.confirmInstallAppUpdate) {
            Button("Cancel", role: .cancel) {}
            Button("Update & Restart") {
                vm.installAppUpdate()
            }
        } message: {
            if let rel = vm.availableAppUpdate {
                let fmt = ByteCountFormatter()
                let sizeStr = fmt.string(fromByteCount: rel.assetSizeBytes)
                Text("Downloads \(rel.tagName) (\(rel.isPrerelease ? "Beta" : "Release"), \(sizeStr)), verifies its bundle signature, replaces BridgeBoost.app, and restarts.")
            } else {
                Text("No update selected.")
            }
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                SidebarBrandBadge()
                VStack(alignment: .leading, spacing: 1) {
                    Text("BridgeBoost")
                        .font(.system(size: 14, weight: .bold))
                    Text("v\(AppUpdater.currentVersionString) • WineCX 11.17")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 12)
            .padding(.bottom, 8)

            List {
                Section("Games") {
                    ForEach(vm.profiles) { profile in
                        let isSelected = profile.id == vm.selectedProfileID
                        let isHovered = hoveredProfileID == profile.id
                        let canRemove = vm.canRemoveProfile(profile)
                        let showRemoveButton = canRemove && (isHovered || isSelected)

                        HStack(spacing: 6) {
                            Button {
                                vm.selectProfile(profile.id)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: profile.isVerified ? "checkmark.seal.fill" : "flask.fill")
                                        .font(.caption)
                                        .foregroundStyle(isSelected ? .white : (profile.isVerified ? BluePalette.primary : .orange))
                                    Text(profile.title)
                                        .font(.callout.weight(isSelected ? .semibold : .regular))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Spacer(minLength: 2)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if showRemoveButton {
                                Button {
                                    vm.requestRemoveProfile(profile)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 13))
                                        .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
                                }
                                .buttonStyle(.plain)
                                .disabled(vm.isBusy || (isSelected && vm.snapshot.gameRunning))
                                .help("Remove \(profile.title) from sidebar")
                            } else {
                                Text(profile.sidebarBadge)
                                    .font(.system(size: 9, weight: .semibold))
                                    .fixedSize(horizontal: true, vertical: false)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(
                                        (isSelected ? Color.white.opacity(0.22) : (profile.isVerified ? BluePalette.primary.opacity(0.14) : Color.orange.opacity(0.16))),
                                        in: Capsule()
                                    )
                                    .foregroundStyle(isSelected ? .white : (profile.isVerified ? BluePalette.primary : .orange))
                            }
                        }
                        .padding(.vertical, 3)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            isSelected ? BluePalette.primary : Color.clear,
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                        )
                        .foregroundStyle(isSelected ? .white : .primary)
                        .contentShape(Rectangle())
                        .onHover { hovering in
                            if hovering {
                                hoveredProfileID = profile.id
                            } else if hoveredProfileID == profile.id {
                                hoveredProfileID = nil
                            }
                        }
                        .contextMenu {
                            if canRemove {
                                Button("Remove from Sidebar...", role: .destructive) {
                                    vm.requestRemoveProfile(profile)
                                }
                                .disabled(vm.isBusy || (isSelected && vm.snapshot.gameRunning))
                            }
                        }
                    }

                    Button {
                        vm.showAddGameSheet = true
                    } label: {
                        Label("Add Game...", systemImage: "plus.circle")
                            .font(.callout)
                            .foregroundStyle(BluePalette.primary)
                            .padding(.vertical, 3)
                            .padding(.horizontal, 6)
                    }
                    .buttonStyle(.plain)
                }

                Section("Workspace") {
                    ForEach(WorkspaceTab.allCases) { tab in
                        Button {
                            selectedTab = tab
                        } label: {
                            HStack(spacing: 8) {
                                Label(tab.rawValue, systemImage: tab.icon)
                                    .font(.callout.weight(selectedTab == tab ? .semibold : .regular))
                                Spacer()
                                if tab == .diagnostics && vm.options.diagnosticCaptureMode {
                                    Text("REC")
                                        .font(.system(size: 9, weight: .bold))
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.orange.opacity(0.24), in: Capsule())
                                        .foregroundStyle(.orange)
                                } else if tab == .diagnostics && warningOrIssueCount > 0 {
                                    Text("\(warningOrIssueCount)")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(BluePalette.primary.opacity(0.18), in: Capsule())
                                        .foregroundStyle(BluePalette.primary)
                                }
                            }
                            .padding(.vertical, 3)
                            .padding(.horizontal, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                selectedTab == tab ? Color(nsColor: .selectedContentBackgroundColor).opacity(0.18) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)

            if let rel = vm.availableAppUpdate {
                Button {
                    vm.confirmInstallAppUpdate = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.caption.weight(.semibold))
                        Text("Update: \(rel.tagName)")
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                        Spacer()
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(BluePalette.primary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(vm.isBusy)
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }

            Divider().opacity(0.5)

            HStack(spacing: 8) {
                if vm.isBusy {
                    ProgressView()
                        .controlSize(.small)
                    Text("Working...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Circle()
                        .fill(statusDotColor)
                        .frame(width: 7, height: 7)
                    Text(statusShortLabel)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    vm.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .disabled(vm.isBusy)
                .help("Refresh system status")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
    }

    private var warningOrIssueCount: Int {
        vm.snapshot.findings.filter { $0.severity == .warning || $0.severity == .issue }.count
    }

    private var statusDotColor: Color {
        if vm.snapshot.gameRunning { return BluePalette.cyan }
        switch vm.snapshot.installState {
        case .upToDate: return .green
        case .updateAvailable: return .orange
        case .notInstalled: return .secondary
        case .incomplete: return .red
        }
    }

    private var statusShortLabel: String {
        if vm.snapshot.gameRunning { return "Running" }
        switch vm.snapshot.installState {
        case .upToDate: return "Ready"
        case .updateAvailable: return "Update Ready"
        case .notInstalled: return "Not Installed"
        case .incomplete: return "Repair Needed"
        }
    }

    // MARK: - Detail Switcher

    @ViewBuilder
    private var detailContent: some View {
        switch selectedTab {
        case .overview:
            overviewView
        case .configuration:
            configurationView
        case .diagnostics:
            diagnosticsView
        }
    }

    // MARK: - Overview Tab

    private var overviewView: some View {
        ScrollView {
            VStack(spacing: 14) {
                heroBanner

                if let banner = vm.banner {
                    toastBanner(banner)
                }

                if vm.isBusy {
                    liveProgressStrip
                }

                statStrip

                runtimeSummaryCard
            }
            .padding(18)
        }
    }

    private var heroBanner: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [BluePalette.midnightTop, BluePalette.midnightMid, BluePalette.cobaltEnd],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            Canvas { context, size in
                var slash1 = Path()
                slash1.move(to: CGPoint(x: size.width * 0.68, y: 0))
                slash1.addLine(to: CGPoint(x: size.width * 0.80, y: 0))
                slash1.addLine(to: CGPoint(x: size.width * 0.62, y: size.height))
                slash1.addLine(to: CGPoint(x: size.width * 0.50, y: size.height))
                slash1.closeSubpath()
                context.fill(slash1, with: .color(BluePalette.cyan.opacity(0.20)))

                var slash2 = Path()
                slash2.move(to: CGPoint(x: size.width * 0.84, y: 0))
                slash2.addLine(to: CGPoint(x: size.width * 0.90, y: 0))
                slash2.addLine(to: CGPoint(x: size.width * 0.72, y: size.height))
                slash2.addLine(to: CGPoint(x: size.width * 0.66, y: size.height))
                slash2.closeSubpath()
                context.fill(slash2, with: .color(BluePalette.cyan.opacity(0.11)))
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(vm.selectedProfile.title)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(.white)
                        Text(vm.snapshot.installState.badgeText)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.white.opacity(0.16), in: Capsule())
                            .foregroundStyle(.white.opacity(0.95))
                    }

                    Text("\(vm.selectedProfile.subtitle)  •  D3DMetal & MetalFX")
                        .font(.callout)
                        .foregroundStyle(.white.opacity(0.76))
                }

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        vm.verifyPreflight()
                    } label: {
                        Text("Verify")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.white.opacity(0.94))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(.white.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.isBusy || vm.snapshot.installState == .notInstalled)

                    Button {
                        vm.installOrUpdate()
                    } label: {
                        HStack(spacing: 6) {
                            if vm.isBusy {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(BluePalette.midnightTop)
                            } else {
                                Image(systemName: primaryActionIcon)
                                    .font(.callout.weight(.semibold))
                            }
                            Text(primaryActionTitle)
                                .font(.callout.weight(.semibold))
                        }
                        .foregroundStyle(BluePalette.midnightTop)
                        .padding(.horizontal, 15)
                        .padding(.vertical, 7)
                        .background(.white, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(vm.isBusy || !vm.snapshot.canInstall)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 22)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white.opacity(0.16), lineWidth: 1)
        )
        .fixedSize(horizontal: false, vertical: true)
    }

    private var primaryActionTitle: String {
        if vm.isBusy { return "Working" }
        switch vm.snapshot.installState {
        case .notInstalled: return "Install Patch"
        case .updateAvailable: return "Update Patch"
        case .upToDate: return "Reinstall"
        case .incomplete: return "Repair Patch"
        }
    }

    private var primaryActionIcon: String {
        switch vm.snapshot.installState {
        case .notInstalled: return "arrow.down.circle.fill"
        case .updateAvailable: return "arrow.triangle.2.circlepath"
        case .upToDate: return "checkmark.seal.fill"
        case .incomplete: return "wrench.and.screwdriver.fill"
        }
    }

    private var statStrip: some View {
        HStack(spacing: 0) {
            StatColumn(
                title: "GPU",
                value: vm.snapshot.gpuName,
                detail: vm.snapshot.supportsRaytracing ? "HW RT Supported" : "No HW RT • DXR Off",
                tint: BluePalette.primary
            )

            verticalDivider

            StatColumn(
                title: "Bridgeplay",
                value: vm.snapshot.stockBridgeplayInstalled ? "WineCX 11.17" : "Missing",
                detail: vm.snapshot.rosettaInstalled ? "Rosetta 2 Ready" : "Rosetta Missing",
                tint: (vm.snapshot.stockBridgeplayInstalled && vm.snapshot.rosettaInstalled) ? .green : .red
            )

            verticalDivider

            StatColumn(
                title: "Dev Mode",
                value: vm.snapshot.devToolsEnabled ? "Enabled" : "Disabled",
                detail: vm.snapshot.devToolsEnabled ? "Mach Control OK" : "Needed for CPU fix",
                tint: vm.snapshot.devToolsEnabled ? .green : .orange,
                pillTitle: vm.snapshot.devToolsEnabled ? nil : "Enable",
                pillDisabled: vm.isBusy,
                pillAction: { vm.enableDevToolsSecurity() }
            )

            verticalDivider

            StatColumn(
                title: "Shader Cache",
                value: vm.snapshot.formattedShaderCacheSize,
                detail: vm.snapshot.shaderCacheDirPaths.isEmpty ? "Builds on launch" : "D3DMetal Cache",
                tint: vm.snapshot.shaderCacheBytes > 900 * 1024 * 1024 ? .orange : BluePalette.cyan,
                pillTitle: vm.snapshot.shaderCacheBytes > 0 ? "Clear" : nil,
                pillDisabled: vm.isBusy || vm.snapshot.gameRunning,
                pillAction: { vm.confirmClearCache = true }
            )
        }
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)
                )
        )
    }

    private var verticalDivider: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor).opacity(0.55))
            .frame(width: 1, height: 34)
    }

    private var liveProgressStrip: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
            VStack(alignment: .leading, spacing: 2) {
                Text(vm.activeTaskTitle)
                    .font(.callout.weight(.semibold))
                if let last = vm.logs.last {
                    Text(last)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer()
            Button("View Console") {
                selectedTab = .diagnostics
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(BluePalette.primary.opacity(0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(BluePalette.primary.opacity(0.28), lineWidth: 1)
                )
        )
    }

    private var runtimeSummaryCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("COMPATIBILITY STACK")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 8)

            Divider().opacity(0.45)

            SummaryRow(
                icon: "puzzlepiece.extension",
                title: "Steam Compatibility Tool",
                value: vm.selectedProfile.toolDisplayName,
                badge: vm.snapshot.installState == .upToDate ? "Registered" : vm.snapshot.installState.badgeText,
                badgeColor: vm.snapshot.installState == .upToDate ? .green : .secondary
            )

            Divider().padding(.leading, 40).opacity(0.45)

            SummaryRow(
                icon: "cpu.fill",
                title: "Opt-In Executables (BRIDGE_OPTIN_EXES)",
                value: vm.selectedProfile.executableNames.joined(separator: ", "),
                badge: vm.options.enableSyscallDispatch ? "Syscalls + Guard" : "Custom",
                badgeColor: BluePalette.primary
            )

            Divider().padding(.leading, 40).opacity(0.45)

            SummaryRow(
                icon: "shield.lefthalf.filled",
                title: "Memory, VM Search & TLS Patches",
                value: "NtProtectVirtualMemory pointer guard, ARC_VM_SEARCH, ntdll-arc.dll",
                badge: vm.snapshot.devToolsEnabled ? "Ready" : "Needs Dev Mode",
                badgeColor: vm.snapshot.devToolsEnabled ? .green : .orange
            )

            Divider().padding(.leading, 40).opacity(0.45)

            SummaryRow(
                icon: "gamecontroller",
                title: "Steam AppID \(vm.selectedProfile.appID)",
                value: vm.snapshot.gameInstallPath ?? "Not detected in default Steam library",
                badge: vm.snapshot.gameInstalled ? "Found" : "Not Found",
                badgeColor: vm.snapshot.gameInstalled ? .green : .secondary
            )
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)
                )
        )
    }

    private func toastBanner(_ banner: BannerMessage) -> some View {
        let color: Color = switch banner.kind {
        case .success: .green
        case .info: BluePalette.primary
        case .error: .red
        }
        let icon: String = switch banner.kind {
        case .success: "checkmark.circle.fill"
        case .info: "info.circle.fill"
        case .error: "exclamationmark.triangle.fill"
        }
        return HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(color)
            Text(banner.text)
                .font(.callout)
                .textSelection(.enabled)
            Spacer()
            Button {
                vm.banner = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(color.opacity(0.25), lineWidth: 1)
        )
    }

    // MARK: - Configuration Tab

    private var configurationView: some View {
        Form {
            Section("Compatibility Layers") {
                Toggle(isOn: Binding(
                    get: { vm.options.enableSyscallDispatch },
                    set: { val in
                        vm.options.enableSyscallDispatch = val
                        vm.applyOptionsChangeIfInstalled()
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Rosetta Syscall Patch (macOS 27.2+)")
                        Text("Optional Rosetta 27.2 ABI patch for faster syscalls & anti-cheat CPU flags. Turning Off still runs Wine on normal Rosetta 2.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(vm.isBusy)

                Toggle(isOn: Binding(
                    get: { vm.options.enableCodeRegions },
                    set: { val in
                        vm.options.enableCodeRegions = val
                        vm.applyOptionsChangeIfInstalled()
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("VM Search, Code Regions & NtProtect Guard")
                        Text("Installs ARC_VM_SEARCH, Rosetta JIT registration, and Windows pointer probing")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(vm.isBusy)

                if vm.selectedProfile.enableSkinCurveByDefault || vm.options.enableSkinCurve {
                    Toggle(isOn: Binding(
                        get: { vm.options.enableSkinCurve },
                        set: { val in
                            vm.options.enableSkinCurve = val
                            vm.applyOptionsChangeIfInstalled()
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Embark S12 Skin-Curve Shader Fix")
                            Text("Structural Metal IR fix for Embark UE5 skin shaders (THE FINALS)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(vm.isBusy)
                }
            }

            Section("Graphics & Launch") {
                Toggle(isOn: Binding(
                    get: { vm.options.enableDXR },
                    set: { val in
                        vm.options.enableDXR = val
                        vm.applyOptionsChangeIfInstalled()
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("DXR Ray Tracing (D3DM_SUPPORT_DXR)")
                        Text(vm.snapshot.supportsRaytracing
                             ? "Hardware RT supported on \(vm.snapshot.gpuName)"
                             : "Keep Off on M1/M2 GPUs to prevent PSO compile crashes")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(vm.isBusy)

                Toggle(isOn: Binding(
                    get: { vm.options.forceFullLaunch },
                    set: { val in
                        vm.options.forceFullLaunch = val
                        vm.applyOptionsChangeIfInstalled()
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Force Full Launch")
                        Text("Prevents reusing a warm-start helper wineserver session")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(vm.isBusy)

                Toggle(isOn: Binding(
                    get: { vm.options.skipOverlayShim },
                    set: { val in
                        vm.options.skipOverlayShim = val
                        vm.applyOptionsChangeIfInstalled()
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Skip Overlay Shim When Steam Overlay Is Off")
                        Text("Avoids Metal 3/4 compositor conflicts when Steam Overlay is disabled")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(vm.isBusy)
            }

            if vm.selectedProfile.usesDiscoveryINI {
                Section("Game Settings") {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("GameUserSettings.ini Guardrails")
                            Text("Turns off NVIDIA Reflex, AntiLag2, background throttling, and Dynamic RTXGI on M1/M2")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Apply Safe Defaults") {
                            vm.applySafeGameSettings()
                        }
                        .disabled(vm.isBusy || vm.snapshot.gameRunning)
                    }
                }
            }

            Section("App Updates") {
                Picker(selection: Binding(
                    get: { vm.updateChannel },
                    set: { vm.setUpdateChannel($0) }
                )) {
                    ForEach(UpdateChannel.allCases) { ch in
                        Text(ch.displayName).tag(ch)
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Update Channel")
                        Text("Release stays on stable versions only. Beta includes early pre-releases.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(vm.isBusy)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("BridgeBoost v\(AppUpdater.currentVersionString)")
                        Text(updateStatusSummary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Check Now") {
                        Task {
                            await vm.checkForAppUpdates(silent: false)
                        }
                    }
                    .disabled(vm.isBusy || vm.updateState == .checking)

                    if let rel = vm.availableAppUpdate {
                        Button("Update to \(rel.tagName)") {
                            vm.confirmInstallAppUpdate = true
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(BluePalette.primary)
                        .disabled(vm.isBusy)
                    }
                }
            }

            Section("Maintenance") {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("D3DMetal Shader Cache")
                        Text("Currently \(vm.snapshot.formattedShaderCacheSize)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Clear Cache") {
                        vm.confirmClearCache = true
                    }
                    .disabled(vm.isBusy || vm.snapshot.gameRunning || vm.snapshot.shaderCacheBytes == 0)
                }

                if vm.snapshot.installState != .notInstalled {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Uninstall Patched Runtime")
                            Text("Leaves stock Bridgeplay and saved prefix intact")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Uninstall...", role: .destructive) {
                            vm.confirmUninstall = true
                        }
                        .disabled(vm.isBusy || vm.snapshot.gameRunning)
                    }
                }

                if vm.canRemoveProfile(vm.selectedProfile) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Remove Game from Sidebar")
                            Text("Removes this profile from BridgeBoost")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Remove Profile...", role: .destructive) {
                            vm.requestRemoveProfile(vm.selectedProfile)
                        }
                        .disabled(vm.isBusy || vm.snapshot.gameRunning)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private var updateStatusSummary: String {
        switch vm.updateState {
        case .idle:
            return "Channel: \(vm.updateChannel.displayName)"
        case .checking:
            return "Checking GitHub Releases..."
        case .upToDate(_, let ch):
            return "Up to date on \(ch.displayName)"
        case .updateAvailable(let rel):
            return "Update available: \(rel.tagName) (\(rel.isPrerelease ? "Beta" : "Release"))"
        case .noReleasesForChannel(let ch):
            return ch == .release ? "No stable release published yet" : "No pre-releases found"
        case .failed(let msg):
            return "Check failed: \(msg)"
        }
    }

    // MARK: - Diagnostics Tab

    private var diagnosticsView: some View {
        VStack(spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Diagnostics & Crash Capture")
                        .font(.title3.weight(.bold))
                    Text("Capture SEH/Unix faults + dyld address maps and export one-click zip bundles")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Open Logs") {
                    vm.openLogsFolder()
                }
                .buttonStyle(.bordered)

                Button {
                    vm.verifyPreflight()
                } label: {
                    Label("Preflight", systemImage: "checkmark.shield")
                }
                .buttonStyle(.bordered)
                .disabled(vm.isBusy || vm.snapshot.installState == .notInstalled)

                Button {
                    vm.exportDebugBundle()
                } label: {
                    Label("Export Debug Bundle", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.borderedProminent)
                .tint(BluePalette.primary)
                .disabled(vm.isBusy)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)

            // Diagnostic Capture Mode Card
            HStack(spacing: 12) {
                Image(systemName: vm.options.diagnosticCaptureMode ? "record.circle.fill" : "record.circle")
                    .font(.title2)
                    .foregroundStyle(vm.options.diagnosticCaptureMode ? .orange : BluePalette.primary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Diagnostic Capture Mode")
                        .font(.callout.weight(.semibold))
                    Text("Enables WINEDEBUG=err+all,warn+seh,fixme-all + DYLD_PRINT_SEGMENTS=1 on next launch so any native Unix/Wine fault resolves to the exact library and offset.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { vm.options.diagnosticCaptureMode },
                    set: { val in
                        vm.options.diagnosticCaptureMode = val
                        vm.applyOptionsChangeIfInstalled()
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .disabled(vm.isBusy)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(vm.options.diagnosticCaptureMode ? Color.orange.opacity(0.10) : BluePalette.primary.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder((vm.options.diagnosticCaptureMode ? Color.orange : BluePalette.primary).opacity(0.26), lineWidth: 1)
                    )
            )
            .padding(.horizontal, 18)

            if !vm.snapshot.findings.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(vm.snapshot.findings) { finding in
                        HStack(alignment: .top, spacing: 9) {
                            Image(systemName: icon(for: finding.severity))
                                .foregroundStyle(color(for: finding.severity))
                                .frame(width: 15)
                                .padding(.top, 2)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(finding.title)
                                    .font(.callout.weight(.semibold))
                                Text(finding.detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 1)
                        )
                )
                .padding(.horizontal, 18)
            }

            VStack(spacing: 0) {
                HStack {
                    Text("CONSOLE OUTPUT")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    if vm.isBusy && !vm.activeTaskTitle.isEmpty {
                        Text("• \(vm.activeTaskTitle)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Copy Report") { vm.copyDiagnosticReport() }
                        .buttonStyle(.borderless)
                        .font(.caption)
                    Button("Copy Log") { vm.copyConsoleLogs() }
                        .buttonStyle(.borderless)
                        .font(.caption)
                        .disabled(vm.logs.isEmpty)
                    Button("Clear") { vm.logs.removeAll() }
                        .buttonStyle(.borderless)
                        .font(.caption)
                        .disabled(vm.logs.isEmpty)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color(nsColor: .controlBackgroundColor))

                Divider().opacity(0.5)

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            if vm.logs.isEmpty {
                                Text("Run Install, Preflight, or Export Debug Bundle to stream task output here.")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .padding(10)
                            } else {
                                ForEach(Array(vm.logs.enumerated()), id: \.offset) { idx, line in
                                    Text(line)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(consoleColor(for: line))
                                        .textSelection(.enabled)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .id(idx)
                                }
                            }
                        }
                        .padding(10)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(red: 0.05, green: 0.08, blue: 0.14))
                    .onChange(of: vm.logs.count) { _, newCount in
                        if newCount > 0 {
                            proxy.scrollTo(newCount - 1, anchor: .bottom)
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.55), lineWidth: 1)
            )
            .padding(.horizontal, 18)
            .padding(.bottom, 16)
        }
    }

    // MARK: - Helpers

    private func consoleColor(for line: String) -> Color {
        if line.hasPrefix("ERROR:") { return Color(red: 1.0, green: 0.45, blue: 0.45) }
        if line.hasPrefix("PASS:") || line.contains("passed!") || line.hasPrefix("Install complete") {
            return Color(red: 0.42, green: 0.90, blue: 0.62)
        }
        if line.hasPrefix("==>") { return Color(red: 0.52, green: 0.80, blue: 1.0) }
        return Color.white.opacity(0.86)
    }

    private func icon(for severity: DiagnosticFinding.Severity) -> String {
        switch severity {
        case .ok: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .issue: return "xmark.octagon.fill"
        }
    }

    private func color(for severity: DiagnosticFinding.Severity) -> Color {
        switch severity {
        case .ok: return .green
        case .info: return BluePalette.primary
        case .warning: return .orange
        case .issue: return .red
        }
    }
}

private struct AddGameSheet: View {
    private enum EntryMode: String, CaseIterable, Identifiable {
        case scan = "Installed Steam Games"
        case manual = "Manual Entry"
        var id: String { rawValue }
    }

    @Environment(\.dismiss) private var dismiss
    let existingAppIDs: Set<String>
    let onAdd: (String, String, String, String?) -> Void

    @State private var mode: EntryMode = .scan
    @State private var isScanning = true
    @State private var discoveredGames: [DiscoveredSteamGame] = []
    @State private var searchText = ""
    @State private var showNonWindowsGames = false
    @State private var selectedAppID: String?
    @State private var scannedExecutablesText = ""

    @State private var manualTitle = ""
    @State private var manualAppID = ""
    @State private var manualExecutables = ""

    private var filteredGames: [DiscoveredSteamGame] {
        let base = discoveredGames.filter { showNonWindowsGames || $0.isWindowsGame }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = query.isEmpty ? base : base.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.appID.contains(query)
        }
        return sortGamesForDisplay(matched)
    }

    private func sortGamesForDisplay(_ games: [DiscoveredSteamGame]) -> [DiscoveredSteamGame] {
        games.sorted { a, b in
            let aVerified = GameProfile.verifiedPreset(forAppID: a.appID) != nil
            let bVerified = GameProfile.verifiedPreset(forAppID: b.appID) != nil
            if aVerified != bVerified { return aVerified }

            let aAdded = existingAppIDs.contains(a.appID)
            let bAdded = existingAppIDs.contains(b.appID)
            if aVerified && aAdded != bAdded { return !aAdded }

            if a.isWindowsGame != b.isWindowsGame { return a.isWindowsGame }
            return a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending
        }
    }

    private func preferredExecutables(for game: DiscoveredSteamGame) -> [String] {
        if let preset = GameProfile.verifiedPreset(forAppID: game.appID),
           !preset.executableNames.isEmpty {
            return preset.executableNames
        }
        return game.detectedExecutables
    }

    private var selectedGame: DiscoveredSteamGame? {
        guard let selectedAppID else { return nil }
        return discoveredGames.first { $0.appID == selectedAppID }
    }

    private static let validExeRegex = try? NSRegularExpression(
        pattern: "^[A-Za-z0-9 ._()+-]+\\.exe$",
        options: [.caseInsensitive]
    )

    private func isValidExeList(_ text: String) -> Bool {
        let exes = text
            .components(separatedBy: CharacterSet(charactersIn: ",:\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !exes.isEmpty, let regex = Self.validExeRegex else { return false }
        return exes.allSatisfy { exe in
            let range = NSRange(exe.startIndex..<exe.endIndex, in: exe)
            return regex.firstMatch(in: exe, range: range) != nil
        }
    }

    private var canSubmit: Bool {
        switch mode {
        case .scan:
            guard let game = selectedGame, !existingAppIDs.contains(game.appID) else {
                return false
            }
            return isValidExeList(scannedExecutablesText)
        case .manual:
            let cleanID = manualAppID.trimmingCharacters(in: .whitespacesAndNewlines)
            return !manualTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                !cleanID.isEmpty &&
                cleanID.allSatisfy { $0.isASCII && $0.isNumber } &&
                isValidExeList(manualExecutables)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add Game Profile")
                        .font(.title3.weight(.bold))
                    Text("Auto-detect installed Windows Steam games or enter an AppID manually.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if mode == .scan {
                    Button {
                        runScan()
                    } label: {
                        Label("Rescan", systemImage: "arrow.clockwise")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .disabled(isScanning)
                }
            }

            Picker("Mode", selection: $mode) {
                ForEach(EntryMode.allCases) { entryMode in
                    Text(entryMode.rawValue).tag(entryMode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if mode == .scan {
                scanView
            } else {
                manualView
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add Profile") {
                    submit()
                }
                .buttonStyle(.borderedProminent)
                .tint(BluePalette.primary)
                .disabled(!canSubmit)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 540, height: 470)
        .onAppear {
            runScan()
        }
    }

    @ViewBuilder
    private var scanView: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                TextField("Search Steam library or AppID...", text: $searchText)
                    .textFieldStyle(.plain)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 1)
            )

            Toggle("Show Mac-only", isOn: $showNonWindowsGames)
                .font(.caption)
                .toggleStyle(.checkbox)
        }

        Group {
            if isScanning {
                VStack(spacing: 8) {
                    ProgressView()
                    Text("Scanning Steam libraries for Windows executables...")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredGames.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text(discoveredGames.filter(\.isWindowsGame).isEmpty
                         ? "No installed Windows (.exe) Steam games detected."
                         : "No matching Steam games found.")
                        .font(.callout.weight(.medium))
                    Text("Make sure the game is installed via Steam (or Windows depot) or switch to Manual Entry.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Switch to Manual Entry") {
                        mode = .manual
                    }
                    .buttonStyle(.bordered)
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(filteredGames) { game in
                            let alreadyAdded = existingAppIDs.contains(game.appID)
                            let isSelected = selectedAppID == game.appID
                            let isVerified = GameProfile.verifiedPreset(forAppID: game.appID) != nil
                            Button {
                                guard !alreadyAdded else { return }
                                selectedAppID = game.appID
                                scannedExecutablesText = preferredExecutables(for: game).joined(separator: ", ")
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(game.title)
                                                .font(.callout.weight(.semibold))
                                                .lineLimit(1)
                                            Text("AppID \(game.appID)")
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(isSelected ? .white.opacity(0.85) : .secondary)
                                        }
                                        Text(game.isWindowsGame
                                             ? "Exes: \(preferredExecutables(for: game).joined(separator: ", "))"
                                             : "No .exe files detected (likely native macOS)")
                                            .font(.caption)
                                            .foregroundStyle(isSelected ? .white.opacity(0.88) : .secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    if isVerified {
                                        Label("Verified", systemImage: "checkmark.seal.fill")
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(
                                                (isSelected ? Color.white.opacity(0.22) : BluePalette.primary.opacity(0.16)),
                                                in: Capsule()
                                            )
                                            .foregroundStyle(isSelected ? .white : BluePalette.primary)
                                    } else if game.isWindowsGame {
                                        Text("Experimental")
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(
                                                (isSelected ? Color.white.opacity(0.22) : Color.orange.opacity(0.16)),
                                                in: Capsule()
                                            )
                                            .foregroundStyle(isSelected ? .white : .orange)
                                    } else {
                                        Text("macOS")
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(.secondary.opacity(0.16), in: Capsule())
                                            .foregroundStyle(isSelected ? .white.opacity(0.88) : .secondary)
                                    }
                                    if alreadyAdded {
                                        Text("Added")
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(.secondary.opacity(0.18), in: Capsule())
                                            .foregroundStyle(.secondary)
                                    } else if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(.white)
                                    }
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    isSelected ? BluePalette.primary : Color(nsColor: .controlBackgroundColor),
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(
                                            isSelected ? BluePalette.primary : Color(nsColor: .separatorColor).opacity(0.5),
                                            lineWidth: 1
                                        )
                                )
                                .foregroundStyle(isSelected ? .white : (alreadyAdded ? .secondary : .primary))
                            }
                            .buttonStyle(.plain)
                            .disabled(alreadyAdded)
                        }
                    }
                    .padding(4)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .textBackgroundColor).opacity(0.4), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

        if let game = selectedGame, !existingAppIDs.contains(game.appID) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Target Executables for \(game.title) (editable)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                TextField("e.g. Game.exe, Game-Win64-Shipping.exe", text: $scannedExecutablesText)
                    .textFieldStyle(.roundedBorder)
            }
        }
    }

    private var manualView: some View {
        Form {
            TextField("Game Name (e.g. ARC Raiders)", text: $manualTitle)
            TextField("Steam AppID (e.g. 1808500)", text: $manualAppID)
            TextField("Target Executables (comma-separated, e.g. PioneerGame.exe)", text: $manualExecutables)
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func runScan() {
        isScanning = true
        Task.detached(priority: .userInitiated) {
            let found = SteamLibraryScanner.scanInstalledGames()
            await MainActor.run {
                self.discoveredGames = found
                self.isScanning = false
                if let current = self.selectedAppID,
                   !found.contains(where: { $0.appID == current }) {
                    self.selectedAppID = nil
                    self.scannedExecutablesText = ""
                }
                if self.selectedAppID == nil,
                   let firstAvailable = self.sortGamesForDisplay(found).first(where: { $0.isWindowsGame && !existingAppIDs.contains($0.appID) }) {
                    self.selectedAppID = firstAvailable.appID
                    self.scannedExecutablesText = self.preferredExecutables(for: firstAvailable).joined(separator: ", ")
                }
            }
        }
    }

    private func submit() {
        switch mode {
        case .scan:
            guard let game = selectedGame else { return }
            onAdd(game.title, game.appID, scannedExecutablesText, game.installDirName)
        case .manual:
            onAdd(manualTitle, manualAppID, manualExecutables, nil)
        }
        dismiss()
    }
}

private struct SidebarBrandBadge: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [BluePalette.cyan, BluePalette.primary],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 28, height: 28)

            // Upward boost chevron
            Path { path in
                path.move(to: CGPoint(x: 8.5, y: 12.0))
                path.addLine(to: CGPoint(x: 14.0, y: 6.5))
                path.addLine(to: CGPoint(x: 19.5, y: 12.0))
            }
            .stroke(Color.white, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))

            // Bridge deck + arch underneath
            Path { path in
                path.move(to: CGPoint(x: 6.5, y: 16.5))
                path.addLine(to: CGPoint(x: 21.5, y: 16.5))
                path.addLine(to: CGPoint(x: 21.5, y: 21.2))
                path.addLine(to: CGPoint(x: 19.0, y: 21.2))
                path.addQuadCurve(to: CGPoint(x: 9.0, y: 21.2), control: CGPoint(x: 14.0, y: 16.5))
                path.addLine(to: CGPoint(x: 6.5, y: 21.2))
                path.closeSubpath()
            }
            .fill(Color.white.opacity(0.95))
        }
        .frame(width: 28, height: 28)
    }
}

private struct StatColumn: View {
    let title: String
    let value: String
    let detail: String
    let tint: Color
    var pillTitle: String? = nil
    var pillDisabled: Bool = false
    var pillAction: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Circle()
                    .fill(tint)
                    .frame(width: 6, height: 6)
                Text(title.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if let pillTitle, let pillAction {
                    Button(pillTitle, action: pillAction)
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .disabled(pillDisabled)
                }
            }
            Text(value)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .truncationMode(.tail)
            Text(detail)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SummaryRow: View {
    let icon: String
    let title: String
    let value: String
    let badge: String
    let badgeColor: Color

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.callout.weight(.medium))
                Text(value)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            Text(badge)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(badgeColor.opacity(0.14), in: Capsule())
                .foregroundStyle(badgeColor)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}
