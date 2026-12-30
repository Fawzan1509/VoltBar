import AppKit
import Darwin
import Foundation

/// Popover-only lightweight process energy monitor using Darwin libproc (zero root, zero shell-outs).
final class ProcessEnergyMonitor: ObservableObject {
    @Published private(set) var topConsumers: [EnergyConsumer] = []

    private let queue = DispatchQueue(label: "local.voltbar.procenergy", qos: .utility)
    private let stateLock = NSLock()
    private var timer: DispatchSourceTimer?
    private var previousSample: [pid_t: SampleEntry] = [:]
    private var active = false

    init() {}

    init(previewConsumers: [EnergyConsumer]) {
        self.topConsumers = previewConsumers
    }

    private static let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        if mach_timebase_info(&info) != KERN_SUCCESS || info.denom == 0 {
            return mach_timebase_info_data_t(numer: 1, denom: 1)
        }
        return info
    }()

    private struct SampleEntry {
        let cpuNs: UInt64
        let wallNs: UInt64
    }

    private struct DeltaSnapshot {
        let cpuPctByPID: [pid_t: Double]
        let parentMap: [pid_t: pid_t]
        let fallbackNames: [pid_t: String]
        let selfPID: pid_t
    }

    deinit {
        // Never call stop(), capture self, or mutate @Published state inside deinit
        // (retaining self during deinit crashes the Swift runtime with SIGABRT/EXC_BREAKPOINT).
        stateLock.lock()
        active = false
        let t = timer
        timer = nil
        stateLock.unlock()
        t?.cancel()
    }

    private func isActive() -> Bool {
        stateLock.lock()
        let value = active
        stateLock.unlock()
        return value
    }

    func start() {
        stateLock.lock()
        guard !active else {
            stateLock.unlock()
            return
        }
        active = true
        stateLock.unlock()

        queue.async { [weak self] in
            guard let self, self.isActive() else { return }
            self.previousSample.removeAll()
            // Take initial baseline sample immediately so first delta arrives in 2s
            _ = Self.captureDelta(previous: &self.previousSample, publish: false)

            let t = DispatchSource.makeTimerSource(queue: self.queue)
            // 2.0s interval with 500ms (25%) leeway for timer coalescing
            t.schedule(deadline: .now() + 2.0, repeating: 2.0, leeway: .milliseconds(500))
            t.setEventHandler { [weak self] in
                guard let self, self.isActive() else { return }
                guard let delta = Self.captureDelta(previous: &self.previousSample, publish: true) else {
                    return
                }
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.isActive() else { return }
                    self.topConsumers = Self.resolveConsumers(from: delta)
                }
            }

            self.stateLock.lock()
            if self.active {
                self.timer = t
                self.stateLock.unlock()
                t.resume()
            } else {
                self.stateLock.unlock()
                // DispatchSourceTimer must be resumed before cancelling or libdispatch traps.
                t.resume()
                t.cancel()
            }
        }
    }

    func stop() {
        stateLock.lock()
        active = false
        let t = timer
        timer = nil
        stateLock.unlock()

        t?.cancel()
        queue.async { [weak self] in
            self?.previousSample.removeAll()
        }
        if Thread.isMainThread {
            topConsumers = []
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.topConsumers = []
            }
        }
    }

    /// One-shot ~1s two-tick background CPU delta used by High-Temp alert to identify the top culprit process.
    /// Does not instantiate an ObservableObject, avoiding off-main-thread deinit pitfalls.
    static func captureOneShotCulprit(minCPU: Double = 15.0, completion: @escaping ((name: String, cpuPercent: Double)?) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            var baseline: [pid_t: SampleEntry] = [:]
            _ = captureDelta(previous: &baseline, publish: false)
            Thread.sleep(forTimeInterval: 1.0)
            guard let delta = captureDelta(previous: &baseline, publish: true) else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            DispatchQueue.main.async {
                let consumers = resolveConsumers(from: delta)
                let top = consumers.first.flatMap { $0.cpuPercent > minCPU ? ($0.name, $0.cpuPercent) : nil }
                completion(top)
            }
        }
    }

    private static func machToNs(_ ticks: UInt64) -> UInt64 {
        let denom = UInt64(max(1, timebase.denom))
        let numer = UInt64(timebase.numer)
        return (ticks / denom) &* numer &+ ((ticks % denom) &* numer) / denom
    }

    private static func captureDelta(previous: inout [pid_t: SampleEntry], publish: Bool) -> DeltaSnapshot? {
        let nowNs = machToNs(mach_absolute_time())
        let estimatedCount = proc_listallpids(nil, 0)
        guard estimatedCount > 0 else { return nil }

        let capacity = Int(estimatedCount) + 64
        var pids = [pid_t](repeating: 0, count: capacity)
        let bufferBytes = Int32(pids.count * MemoryLayout<pid_t>.size)
        // proc_listallpids returns the number of PIDs written (NOT bytes).
        let pidCount = Int(proc_listallpids(&pids, bufferBytes))
        guard pidCount > 0 else { return nil }
        let clampedCount = min(pidCount, pids.count)

        var current: [pid_t: SampleEntry] = [:]
        current.reserveCapacity(clampedCount)

        var parentMap: [pid_t: pid_t] = [:]
        var cpuPctByPID: [pid_t: Double] = [:]
        var fallbackNames: [pid_t: String] = [:]

        for i in 0..<clampedCount {
            let pid = pids[i]
            guard pid > 0 else { continue }

            var taskInfo = proc_taskinfo()
            let tSize = Int32(MemoryLayout<proc_taskinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &taskInfo, tSize) == tSize else { continue }

            let totalCpuNs = machToNs(taskInfo.pti_total_user &+ taskInfo.pti_total_system)
            current[pid] = SampleEntry(cpuNs: totalCpuNs, wallNs: nowNs)

            var bsdInfo = proc_bsdinfo()
            let bSize = Int32(MemoryLayout<proc_bsdinfo>.size)
            if proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsdInfo, bSize) == bSize {
                parentMap[pid] = pid_t(bsdInfo.pbi_ppid)
            }

            if publish,
               let prev = previous[pid],
               nowNs > prev.wallNs,
               totalCpuNs >= prev.cpuNs {
                let wallDelta = nowNs - prev.wallNs
                let cpuDelta = totalCpuNs - prev.cpuNs
                let pct = (Double(cpuDelta) / Double(wallDelta)) * 100.0
                if pct >= 0.05 {
                    cpuPctByPID[pid] = pct
                }
            }
        }

        previous = current
        guard publish, !cpuPctByPID.isEmpty else { return nil }

        // Pre-resolve process names on the background queue for active PIDs and their ancestors
        // so the main-thread join with NSWorkspace does zero syscalls and zero blocking.
        for pid in cpuPctByPID.keys {
            var cursor = pid
            for _ in 0..<6 {
                if fallbackNames[cursor] == nil {
                    fallbackNames[cursor] = processName(for: cursor)
                }
                guard let parent = parentMap[cursor], parent > 1, parent != cursor else { break }
                cursor = parent
            }
        }

        return DeltaSnapshot(
            cpuPctByPID: cpuPctByPID,
            parentMap: parentMap,
            fallbackNames: fallbackNames,
            selfPID: getpid()
        )
    }

    /// Runs strictly on the main thread (no DispatchSemaphore needed).
    private static func resolveConsumers(from delta: DeltaSnapshot) -> [EnergyConsumer] {
        var guiApps: [pid_t: (name: String, icon: NSImage?)] = [:]
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            let name = app.localizedName ?? app.bundleIdentifier ?? "App"
            guiApps[app.processIdentifier] = (name, app.icon)
        }

        var groupedCPU: [pid_t: Double] = [:]
        var groupedNames: [pid_t: String] = [:]
        var groupedIcons: [pid_t: NSImage?] = [:]

        for (pid, pct) in delta.cpuPctByPID {
            // Walk parent chain (up to 6 hops) to find owning GUI app
            var ownerPID = pid
            var cursor = pid
            for _ in 0..<6 {
                if guiApps[cursor] != nil {
                    ownerPID = cursor
                    break
                }
                guard let parent = delta.parentMap[cursor], parent > 1, parent != cursor else { break }
                cursor = parent
            }

            groupedCPU[ownerPID, default: 0] += pct
            if groupedNames[ownerPID] == nil {
                if let app = guiApps[ownerPID] {
                    groupedNames[ownerPID] = app.name
                    groupedIcons[ownerPID] = app.icon
                } else {
                    groupedNames[ownerPID] = delta.fallbackNames[ownerPID] ?? "PID \(ownerPID)"
                }
            }
        }

        let maxCPU = 100.0 * Double(max(1, ProcessInfo.processInfo.processorCount))
        let filtered = groupedCPU.compactMap { (pid, cpu) -> EnergyConsumer? in
            guard pid != delta.selfPID, cpu >= 2.0 else { return nil }
            let name = groupedNames[pid] ?? "PID \(pid)"
            if name.lowercased() == "kernel_task" || name.lowercased() == "voltbar" {
                return nil
            }
            return EnergyConsumer(
                pid: pid,
                name: name,
                cpuPercent: min(cpu, maxCPU),
                icon: groupedIcons[pid] ?? nil,
                isGUIApp: guiApps[pid] != nil
            )
        }

        return Array(filtered.sorted { $0.cpuPercent > $1.cpuPercent }.prefix(5))
    }

    private static func processName(for pid: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: 4096)
        let len = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        if len > 0 {
            let path = String(cString: buffer)
            let last = (path as NSString).lastPathComponent
            if !last.isEmpty { return last }
        }
        return "PID \(pid)"
    }
}
