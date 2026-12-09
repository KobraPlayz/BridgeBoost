import AppKit
import SwiftUI

final class BridgeBoostAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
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
