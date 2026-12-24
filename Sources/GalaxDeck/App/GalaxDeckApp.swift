import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    var onWillTerminate: (() -> Void)?

    func applicationWillTerminate(_ notification: Notification) {
        onWillTerminate?()
    }
}

@main
struct GalaxDeckApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var viewModel = BridgeViewModel()

    init() {
        NSApplication.shared.setActivationPolicy(.accessory)
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverView(viewModel: viewModel)
                .onAppear {
                    appDelegate.onWillTerminate = { [viewModel] in
                        Task { @MainActor in
                            viewModel.shutdownForQuit()
                        }
                    }
                }
        } label: {
            Label("GalaxDeck", systemImage: viewModel.menuBarIconName)
        }
        .menuBarExtraStyle(.window)

        Window("Phone Files", id: "phone-files") {
            PhoneFilesWindowView(viewModel: viewModel)
        }
        .defaultSize(width: 820, height: 520)
    }
}
