import AppKit
import Darwin
import Foundation

/// Popover-only lightweight process energy monitor using Darwin libproc (zero root, zero shell-outs).
final class ProcessEnergyMonitor: ObservableObject {
    @Published private(set) var topConsumers: [EnergyConsumer] = []

    private let queue = DispatchQueue(label: "local.voltbar.procenergy", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var previousSample: [pid_t: (cpuNs: UInt64, wallNs: UInt64)] = [:]
    private var active = false
    private let timebase: mach_timebase_info_data_t = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return info
    }()

    deinit {
        stop()
    }

    func start() {
        guard !active else { return }
        active = true
        queue.async { [weak self] in
            guard let self, self.active else { return }
            self.previousSample.removeAll()
            // Take initial baseline sample immediately so first delta arrives in 2s
            _ = self.captureTick(publish: false)

            let t = DispatchSource.makeTimerSource(queue: self.queue)
            // 2.0s interval with 0.4s (20%) leeway for timer coalescing
            t.schedule(deadline: .now() + 2.0, repeating: 2.0, leeway: .milliseconds(400))
            t.setEventHandler { [weak self] in
                guard let self, self.active else { return }
                let consumers = self.captureTick(publish: true)
                DispatchQueue.main.async {
                    guard self.active else { return }
                    self.topConsumers = consumers
                }
            }
            self.timer = t
            t.resume()
        }
    }

    func stop() {
        active = false
        timer?.cancel()
        timer = nil
        queue.async { [weak self] in
            self?.previousSample.removeAll()
        }
        if Thread.isMainThread {
            topConsumers = []
        } else {
            DispatchQueue.main.async {
                self.topConsumers = []
            }
        }
    }

    /// One-shot ~1s two-tick background CPU delta used by High-Temp alert to identify the top culprit process.
    static func captureOneShotCulprit(minCPU: Double = 15.0, completion: @escaping ((name: String, cpuPercent: Double)?) -> Void) {
        let helper = ProcessEnergyMonitor()
        helper.queue.async {
            _ = helper.captureTick(publish: false)
            Thread.sleep(forTimeInterval: 1.0)
            let consumers = helper.captureTick(publish: true)
            let top = consumers.first.flatMap { $0.cpuPercent > minCPU ? ($0.name, $0.cpuPercent) : nil }
            DispatchQueue.main.async {
                completion(top)
            }
        }
    }

    private func machToNs(_ ticks: UInt64) -> UInt64 {
        let denom = UInt64(max(1, timebase.denom))
        return (ticks / denom) * UInt64(timebase.numer) + ((ticks % denom) * UInt64(timebase.numer)) / denom
    }

    private func captureTick(publish: Bool) -> [EnergyConsumer] {
        let nowNs = machToNs(mach_absolute_time())
        let estimatedCount = proc_listallpids(nil, 0)
        guard estimatedCount > 0 else { return [] }

        let capacity = Int(estimatedCount) + 64
        var pids = [pid_t](repeating: 0, count: capacity)
        let bytes = Int32(pids.count * MemoryLayout<pid_t>.size)
        let countBytes = proc_listallpids(&pids, bytes)
        guard countBytes > 0 else { return [] }
        let count = Int(countBytes) / MemoryLayout<pid_t>.size

        var current: [pid_t: (cpuNs: UInt64, wallNs: UInt64)] = [:]
        current.reserveCapacity(count)

        var parentMap: [pid_t: pid_t] = [:]
        var deltaCPU: [pid_t: UInt64] = [:]
        var deltaWall: [pid_t: UInt64] = [:]

        for i in 0..<count {
            let pid = pids[i]
            guard pid > 0 else { continue }

            var taskInfo = proc_taskinfo()
            let tSize = Int32(MemoryLayout<proc_taskinfo>.size)
            let ret = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &taskInfo, tSize)
            guard ret == tSize else { continue }

            let totalCpuNs = machToNs(taskInfo.pti_total_user + taskInfo.pti_total_system)
            current[pid] = (totalCpuNs, nowNs)

            var bsdInfo = proc_bsdinfo()
            let bSize = Int32(MemoryLayout<proc_bsdinfo>.size)
            if proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsdInfo, bSize) == bSize {
                parentMap[pid] = pid_t(bsdInfo.pbi_ppid)
            }

            if publish, let prev = previousSample[pid], nowNs > prev.wallNs, totalCpuNs >= prev.cpuNs {
                deltaCPU[pid] = totalCpuNs - prev.cpuNs
                deltaWall[pid] = nowNs - prev.wallNs
            }
        }

        previousSample = current
        guard publish, !deltaCPU.isEmpty else { return [] }

        // Build GUI app lookup on main thread safely via snapshot
        var guiApps: [pid_t: (name: String, icon: NSImage?)] = [:]
        let semaphore = DispatchSemaphore(value: 0)
        DispatchQueue.main.async {
            for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
                let name = app.localizedName ?? app.bundleIdentifier ?? "App"
                guiApps[app.processIdentifier] = (name, app.icon)
            }
            semaphore.signal()
        }
        semaphore.wait()

        // Group child/helper/renderer processes under their owning GUI app ancestor
        var groupedCPU: [pid_t: Double] = [:]
        var groupedNames: [pid_t: String] = [:]
        var groupedIcons: [pid_t: NSImage?] = [:]

        for (pid, cpuDelta) in deltaCPU {
            guard let wallDelta = deltaWall[pid], wallDelta > 0 else { continue }
            let pct = (Double(cpuDelta) / Double(wallDelta)) * 100.0
            guard pct >= 0.05 else { continue }

            // Walk parent chain (up to 6 hops) to find owning GUI app
            var ownerPID = pid
            var cursor = pid
            for _ in 0..<6 {
                if guiApps[cursor] != nil {
                    ownerPID = cursor
                    break
                }
                guard let parent = parentMap[cursor], parent > 1, parent != cursor else { break }
                cursor = parent
            }

            groupedCPU[ownerPID, default: 0] += pct
            if groupedNames[ownerPID] == nil {
                if let app = guiApps[ownerPID] {
                    groupedNames[ownerPID] = app.name
                    groupedIcons[ownerPID] = app.icon
                } else {
                    groupedNames[ownerPID] = Self.processName(for: ownerPID)
                }
            }
        }

        let selfPID = getpid()
        let filtered = groupedCPU.compactMap { (pid, cpu) -> EnergyConsumer? in
            guard pid != selfPID, cpu >= 2.0 else { return nil }
            let name = groupedNames[pid] ?? "Process \(pid)"
            if name.lowercased() == "kernel_task" || name.lowercased() == "voltbar" {
                return nil
            }
            return EnergyConsumer(
                pid: pid,
                name: name,
                cpuPercent: min(cpu, 100.0 * Double(max(1, ProcessInfo.processInfo.processorCount))),
                icon: groupedIcons[pid] ?? nil
            )
        }

        return Array(filtered.sorted { $0.cpuPercent > $1.cpuPercent }.prefix(4))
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
