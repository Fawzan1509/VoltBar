import AppKit

let args = CommandLine.arguments
if let idx = args.firstIndex(of: "--render-screenshots"), idx + 1 < args.count {
    let outDir = args[idx + 1]
    let exitCode = MainActor.assumeIsolated {
        ScreenshotRenderer.run(outputDirectory: outDir)
    }
    exit(exitCode)
}

let app = NSApplication.shared
let delegate = VoltBarApp()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
