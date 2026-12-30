import AppKit
import ServiceManagement
import SwiftUI

final class OnboardingViewModel: ObservableObject {
    @Published var step: Int = 0
}

struct OnboardingView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var viewModel: OnboardingViewModel
    var notchHUD: NotchHUDController
    var onComplete: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                HStack(spacing: 7) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 26, height: 26)
                        .background(Color.green.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    Text("Welcome to VoltBar")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                }
                Spacer()
                Text("Step \(viewModel.step + 1) of 3")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Divider().opacity(0.35)

            Group {
                switch viewModel.step {
                case 0:
                    stepMenuBarStyle
                case 1:
                    stepDynamicIsland
                default:
                    stepProtectionStartup
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            Divider().opacity(0.35)

            HStack {
                if viewModel.step > 0 {
                    Button {
                        withAnimation(.snappy(duration: 0.22)) { viewModel.step -= 1 }
                    } label: {
                        Text("Back")
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Color.primary.opacity(0.08), in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Button {
                    if viewModel.step < 2 {
                        withAnimation(.snappy(duration: 0.22)) { viewModel.step += 1 }
                    } else {
                        settings.hasCompletedOnboarding = true
                        settings.hasCompletedWelcome = true
                        onComplete()
                    }
                } label: {
                    Text(viewModel.step < 2 ? "Continue" : "Start Using VoltBar")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 7)
                        .background(Color.accentColor, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(22)
        .frame(width: 460, height: 400)
        .background(onboardingBackground)
    }

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    @ViewBuilder
    private var onboardingBackground: some View {
        let shape = RoundedRectangle(cornerRadius: VoltBarRadius.panel, style: .continuous)
        if reduceTransparency {
            shape
                .fill(Color(nsColor: .windowBackgroundColor))
                .overlay(shape.strokeBorder(Color.primary.opacity(contrast == .increased ? 0.5 : 0.16), lineWidth: 1))
        } else if #available(macOS 26.0, *) {
            shape
                .fill(Color.clear)
                .glassEffect(.regular, in: shape)
        } else {
            shape.fill(.ultraThinMaterial)
        }
    }

    private var stepMenuBarStyle: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose Your Menu Bar Style")
                .font(.system(size: 14, weight: .semibold))
            Text("Click any style below — your live menu bar updates instantly.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                styleCard("Prism Bolt", subtitle: "Faceted charge & watts", icon: "bolt.fill", active: settings.menuBarIconStyle == .prismBolt && !settings.menuBarStackedLayout && !settings.zenMenuBarEnabled) {
                    settings.zenMenuBarEnabled = false
                    settings.menuBarStackedLayout = false
                    settings.menuBarIconStyle = .prismBolt
                    settings.menuBarMode = .iconAndPercent
                }
                styleCard("Stacked Two-Line", subtitle: "Compact for notch", icon: "rectangle.grid.1x2.fill", active: settings.menuBarStackedLayout) {
                    settings.zenMenuBarEnabled = false
                    settings.menuBarStackedLayout = true
                }
                styleCard("Volt Ring", subtitle: "Classic gauge ring", icon: "circle.dashed", active: settings.menuBarIconStyle == .voltRing && !settings.menuBarStackedLayout && !settings.zenMenuBarEnabled) {
                    settings.zenMenuBarEnabled = false
                    settings.menuBarStackedLayout = false
                    settings.menuBarIconStyle = .voltRing
                    settings.menuBarMode = .iconAndPercent
                }
                styleCard("Zen Mode", subtitle: "Icon-only when healthy", icon: "leaf.fill", active: settings.zenMenuBarEnabled) {
                    settings.menuBarStackedLayout = false
                    settings.zenMenuBarEnabled = true
                }
            }

            Button {
                if let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") {
                    if !NSWorkspace.shared.open(url) {
                        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/System Settings.app"))
                    }
                }
            } label: {
                Text("Hide macOS stock battery icon →")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Control Center → Battery → turn off Show in Menu Bar")
        }
    }

    private var stepDynamicIsland: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Dynamic Island HUD")
                .font(.system(size: 14, weight: .semibold))
            Text("Choose how transient charging, AirPods, and heat alerts appear.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                styleCard("Notch Island", subtitle: "Merges with MacBook notch", icon: "macbook.gen2", active: settings.hudStyle == .notch) {
                    settings.hudStyle = .notch
                }
                styleCard("Glass Pill", subtitle: "Translucent floating pill", icon: "sparkles", active: settings.hudStyle == .glassPill) {
                    settings.hudStyle = .glassPill
                }
            }

            Toggle("Show on External Monitors", isOn: $settings.hudExternalMonitorsEnabled)
                .toggleStyle(.switch)
                .font(.system(size: 12))

            Button {
                Haptics.alignment()
                _ = notchHUD.previewCycle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "play.circle.fill")
                    Text("Preview Live")
                }
                .font(.system(size: 11.5, weight: .semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.09), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    private var stepProtectionStartup: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Smart Protection & Startup")
                .font(.system(size: 14, weight: .semibold))
            Text("Recommended zero-root guardrails you can change anytime.")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

            Toggle("Unplug Reminder at 80%", isOn: $settings.unplugReminderEnabled)
                .toggleStyle(.switch)
                .font(.system(size: 12.5))
            Toggle("Clamshell Heat Guard", isOn: $settings.clamshellHeatGuardEnabled)
                .toggleStyle(.switch)
                .font(.system(size: 12.5))
            Toggle("Launch at Login", isOn: Binding(
                get: { settings.launchAtLogin },
                set: { enabled in
                    do {
                        if enabled { try SMAppService.mainApp.register() }
                        else { try SMAppService.mainApp.unregister() }
                        settings.launchAtLogin = enabled
                    } catch {
                        settings.loginStatusNote = "Move VoltBar.app to /Applications to enable."
                    }
                }
            ))
            .toggleStyle(.switch)
            .font(.system(size: 12.5))

            Divider().opacity(0.35)
            HStack {
                Text("Workspace Mode")
                    .font(.system(size: 12))
                Spacer()
                Picker("", selection: Binding(
                    get: { settings.interfaceMode },
                    set: { settings.applyWorkspacePreset($0) }
                )) {
                    ForEach(InterfaceMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 140)
            }
        }
    }

    private func styleCard(_ title: String, subtitle: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: {
            Haptics.alignment()
            action()
        }) {
            VStack(alignment: .leading, spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(active ? Color.accentColor : .primary)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(active ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: VoltBarRadius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: VoltBarRadius.card, style: .continuous).strokeBorder(active ? Color.accentColor.opacity(0.6) : Color.primary.opacity(0.12), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: VoltBarRadius.card, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

final class OnboardingWindowController {
    private var window: NSWindow?
    private let viewModel = OnboardingViewModel()

    func show(settings: AppSettings, notchHUD: NotchHUDController) {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        viewModel.step = 0
        let root = OnboardingView(settings: settings, viewModel: viewModel, notchHUD: notchHUD) { [weak self] in
            self?.close()
        }
        let hosting = NSHostingView(rootView: root)
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 400),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.isOpaque = false
        w.backgroundColor = .clear
        w.isMovableByWindowBackground = true
        w.contentView = hosting
        w.center()
        w.level = .floating
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        window = w
    }

    func close() {
        window?.orderOut(nil)
        window = nil
    }
}
