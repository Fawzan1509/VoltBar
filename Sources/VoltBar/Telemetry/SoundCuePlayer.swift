import AppKit
import Foundation

enum SoundCueOption: String, CaseIterable, Identifiable {
    case none = "None"
    case glass = "Glass"
    case tink = "Tink"
    case pop = "Pop"
    case hero = "Hero"
    case submarine = "Submarine"
    case funk = "Funk"

    var id: String { rawValue }
    var title: String { rawValue }
}

/// Plays built-in macOS system sounds (`NSSound(named:)`) with optional Focus/mirroring suppression for non-critical cues.
enum SoundCuePlayer {
    static func play(
        _ option: SoundCueOption,
        enabledGlobally: Bool,
        isCritical: Bool = false,
        suppressWhenMirroring: Bool = true
    ) {
        guard enabledGlobally, option != .none else { return }
        if !isCritical && suppressWhenMirroring && isMirroringDisplay() {
            return
        }
        playPreview(option)
    }

    static func playPreview(_ option: SoundCueOption) {
        guard option != .none else { return }
        NSSound(named: NSSound.Name(option.rawValue))?.play()
    }

    static func isMirroringDisplay() -> Bool {
        for screen in NSScreen.screens {
            if let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
                if CGDisplayIsInMirrorSet(CGDirectDisplayID(id.uint32Value)) != 0 {
                    return true
                }
            }
        }
        return false
    }
}
