import AppKit
import Foundation
import Sparkle

/// Wraps Sparkle 2 (`SPUStandardUpdaterController`) for VoltBar's menu bar agent.
/// Keeps automatic checks off by default and defers to Homebrew if installed via Cask.
final class SparkleUpdater: NSObject, ObservableObject, SPUUpdaterDelegate {
    @Published var automaticallyChecksForUpdates: Bool = false {
        didSet {
            guard !isSyncing else { return }
            controller?.updater.automaticallyChecksForUpdates = automaticallyChecksForUpdates
        }
    }
    @Published private(set) var isHomebrewInstall: Bool = false
    @Published private(set) var homebrewNotice: String? = nil

    private var controller: SPUStandardUpdaterController?
    private var isSyncing = false

    override init() {
        super.init()
        self.isHomebrewInstall = Self.detectHomebrewInstall()

        // Only start Sparkle updater when running inside a proper `.app` bundle with Info.plist feed keys
        // and NOT managed by Homebrew Cask.
        if !isHomebrewInstall,
           Bundle.main.bundleURL.pathExtension == "app",
           Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil {
            let updaterController = SPUStandardUpdaterController(
                startingUpdater: true,
                updaterDelegate: self,
                userDriverDelegate: nil
            )
            self.controller = updaterController
            isSyncing = true
            self.automaticallyChecksForUpdates = updaterController.updater.automaticallyChecksForUpdates
            isSyncing = false
        }
    }

    func checkForUpdates() {
        if isHomebrewInstall {
            homebrewNotice = "Installed via Homebrew. Run: brew upgrade --cask voltbar"
            return
        }
        guard let controller else {
            homebrewNotice = "Updates available in the VoltBar.app bundle."
            return
        }
        homebrewNotice = nil
        // Activate our LSUIElement menu bar agent so the Sparkle sheet floats cleanly above other windows.
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    // MARK: - SPUUpdaterDelegate

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// Detects whether this running VoltBar.app is managed by a Homebrew Cask installation.
    static func detectHomebrewInstall() -> Bool {
        let bundleURL = Bundle.main.bundleURL
        let resolved = bundleURL.resolvingSymlinksInPath().path.lowercased()
        if resolved.contains("/caskroom/voltbar") {
            return true
        }
        let caskPaths = [
            "/opt/homebrew/Caskroom/voltbar",
            "/usr/local/Caskroom/voltbar"
        ]
        if bundleURL.path == "/Applications/VoltBar.app" {
            let fm = FileManager.default
            for p in caskPaths where fm.fileExists(atPath: p) {
                return true
            }
        }
        return false
    }
}
