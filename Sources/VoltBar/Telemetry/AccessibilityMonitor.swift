import AppKit
import Foundation

/// Live macOS Accessibility Display preferences observer (`Reduce Transparency`, `Increase Contrast`, `Reduce Motion`).
final class AccessibilityMonitor: ObservableObject {
    @Published private(set) var reduceTransparency: Bool
    @Published private(set) var increaseContrast: Bool
    @Published private(set) var reduceMotion: Bool

    private var observer: NSObjectProtocol?

    init() {
        self.reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        self.increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        self.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.reduceTransparency = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
            self.increaseContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
            self.reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }
    }

    deinit {
        if let o = observer {
            NSWorkspace.shared.notificationCenter.removeObserver(o)
        }
    }
}
