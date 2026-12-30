import AppKit
import Darwin
import Foundation
import IOKit.pwr_mgt

struct PowerAssertionItem: Identifiable, Equatable {
    var id: String { "\(pid)-\(assertionType)-\(reason)" }
    var pid: pid_t
    var processName: String
    var icon: NSImage?
    var assertionType: String
    var reason: String
    var isVoltBar: Bool
    var durationSeconds: TimeInterval?

    static func == (lhs: PowerAssertionItem, rhs: PowerAssertionItem) -> Bool {
        lhs.id == rhs.id && lhs.processName == rhs.processName && lhs.isVoltBar == rhs.isVoltBar
    }

    var formattedDuration: String? {
        guard let d = durationSeconds, d >= 60 else { return nil }
        let mins = Int((d / 60.0).rounded())
        let h = mins / 60
        let m = mins % 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }
}

/// Pure public-API sleep blocker reader using `IOPMCopyAssertionsByProcess` (zero subprocesses, zero root).
/// Strictly on-demand — refreshed only while the Power tab is actively visible or on manual Refresh.
final class SleepBlockerInspector: ObservableObject {
    @Published private(set) var blockers: [PowerAssertionItem] = []
    @Published private(set) var isLoading: Bool = false

    private static let relevantTypes: [String: String] = [
        "PreventUserIdleSystemSleep": "System Sleep",
        "PreventUserIdleDisplaySleep": "Display Sleep",
        "NoIdleSleepAssertion": "No Idle Sleep",
        "PreventSystemSleep": "Prevent Sleep",
        "NoDisplaySleepAssertion": "No Display Sleep",
        "PreventUserIdleSystemSleepNamed": "System Sleep"
    ]

    func refresh() {
        guard !isLoading else { return }
        isLoading = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let items = Self.readAssertions()
            DispatchQueue.main.async {
                guard let self else { return }
                self.blockers = items
                self.isLoading = false
            }
        }
    }

    static func readAssertions() -> [PowerAssertionItem] {
        var unmanagedDict: Unmanaged<CFDictionary>?
        let kr = IOPMCopyAssertionsByProcess(&unmanagedDict)
        guard kr == kIOReturnSuccess,
              let rawDict = unmanagedDict?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else {
            return []
        }

        let myPID = ProcessInfo.processInfo.processIdentifier
        let now = Date()
        var results: [PowerAssertionItem] = []
        var seen = Set<String>()

        for (pidNum, assertions) in rawDict {
            let pid = pid_t(pidNum.int32Value)
            for info in assertions {
                let rawType = (info[kIOPMAssertionTypeKey as String] as? String) ?? ""
                guard let shortType = relevantTypes[rawType] else { continue }
                let level = (info[kIOPMAssertionLevelKey as String] as? NSNumber)?.intValue ?? kIOPMAssertionLevelOn
                guard level > 0 else { continue }

                let reason = (info[kIOPMAssertionNameKey as String] as? String)
                    ?? (info["AssertName"] as? String)
                    ?? rawType
                let created = (info["AssertStartWhen"] as? Date)
                    ?? (info["IOPMAssertionCreateDateKey"] as? Date)
                let duration = created.map { max(0, now.timeIntervalSince($0)) }

                let isVoltBar = (pid == myPID) || reason.lowercased().contains("voltbar")
                let app = NSRunningApplication(processIdentifier: pid)
                let resolvedName: String = {
                    if let n = app?.localizedName, !n.isEmpty { return n }
                    if let proc = info["Process Name"] as? String, !proc.isEmpty { return proc }
                    var buf = [CChar](repeating: 0, count: 256)
                    let len = proc_name(pid, &buf, UInt32(buf.count))
                    if len > 0 { return String(cString: buf) }
                    return "PID \(pid)"
                }()

                let dedup = "\(pid)|\(shortType)|\(reason)"
                guard !seen.contains(dedup) else { continue }
                seen.insert(dedup)

                results.append(PowerAssertionItem(
                    pid: pid,
                    processName: resolvedName,
                    icon: app?.icon,
                    assertionType: shortType,
                    reason: reason,
                    isVoltBar: isVoltBar,
                    durationSeconds: duration
                ))
            }
        }

        return results.sorted {
            if $0.isVoltBar != $1.isVoltBar { return $0.isVoltBar }
            return $0.processName.localizedCaseInsensitiveCompare($1.processName) == .orderedAscending
        }
    }
}
