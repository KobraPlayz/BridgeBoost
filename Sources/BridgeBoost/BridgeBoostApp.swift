import AppKit
import SwiftUI

@MainActor
final class BridgeBoostAppDelegate: NSObject, NSApplicationDelegate {
    weak var viewModel: AppViewModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        guard let viewModel else { return true }
        return !(viewModel.isBusy && !viewModel.allowTerminateForSelfUpdate)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let viewModel, viewModel.isBusy && !viewModel.allowTerminateForSelfUpdate else {
            return .terminateNow
        }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Operation in Progress"
        alert.informativeText = "BridgeBoost is currently installing or updating a compatibility patch. Please wait for it to finish before quitting."
        alert.addButton(withTitle: "Wait")
        alert.runModal()
        return .terminateCancel
    }
}

@main
struct BridgeBoostApp: App {
    @NSApplicationDelegateAdaptor(BridgeBoostAppDelegate.self) private var appDelegate
    @StateObject private var viewModel = AppViewModel()

    var body: some Scene {
        WindowGroup("BridgeBoost") {
            ContentView(vm: viewModel)
                .tint(Color(red: 0.16, green: 0.44, blue: 0.96))
                .onAppear {
                    appDelegate.viewModel = viewModel
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 820, height: 580)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(after: .appInfo) {
                Button("Check for Updates...") {
                    Task {
                        await viewModel.checkForAppUpdates(silent: false)
                    }
                }
            }
        }
    }
}
