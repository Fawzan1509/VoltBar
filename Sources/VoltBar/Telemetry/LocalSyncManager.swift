import Foundation
import Network

/// Opt-in local Wi-Fi Mac-to-Mac battery sync using Bonjour (`_voltbar._tcp`) and `Network.framework`.
/// Zero cloud, zero periodic chatter, and `NWBrowser` runs strictly while the Devices tab is open.
final class LocalSyncManager: ObservableObject {
    @Published private(set) var nearbyMacs: [NearbyMac] = []
    var onNearbyMacsChanged: (([NearbyMac]) -> Void)?

    private let serviceType = "_voltbar._tcp"
    private let localID: String
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var syncEnabled = false
    private var lastBroadcastKey = ""

    init() {
        let key = "vb.localSyncInstanceID"
        if let saved = UserDefaults.standard.string(forKey: key), !saved.isEmpty {
            self.localID = saved
        } else {
            let fresh = UUID().uuidString.prefix(8).lowercased()
            UserDefaults.standard.set(fresh, forKey: key)
            self.localID = fresh
        }
    }

    init(previewMacs: [NearbyMac]) {
        self.localID = "preview-local"
        self.nearbyMacs = previewMacs
    }

    deinit {
        stopBrowsing()
        stopAdvertising()
    }

    func setEnabled(_ enabled: Bool, snapshot: BatterySnapshot) {
        syncEnabled = enabled
        if enabled {
            startAdvertising(snapshot: snapshot)
        } else {
            stopBrowsing()
            stopAdvertising()
            DispatchQueue.main.async {
                self.nearbyMacs = []
            }
        }
    }

    func updateBroadcast(snapshot: BatterySnapshot) {
        guard syncEnabled else { return }
        let key = "\(snapshot.percent)|\(snapshot.isPluggedIn)|\(snapshot.isCharging)|\(snapshot.isOnHold)"
        guard key != lastBroadcastKey else { return }
        lastBroadcastKey = key

        if listener == nil {
            startAdvertising(snapshot: snapshot)
        } else {
            let txt = makeTXTRecord(from: snapshot)
            let name = "\(Host.current().localizedName ?? "Mac")-\(localID)"
            listener?.service = NWListener.Service(name: name, type: serviceType, txtRecord: txt)
        }
    }

    func startBrowsing() {
        guard syncEnabled, browser == nil else { return }
        let params = NWParameters()
        params.includePeerToPeer = false
        let desc = NWBrowser.Descriptor.bonjourWithTXTRecord(type: serviceType, domain: "local.")
        let b = NWBrowser(for: desc, using: params)
        b.browseResultsChangedHandler = { [weak self] results, _ in
            self?.handleResults(results)
        }
        b.start(queue: .main)
        browser = b
    }

    func stopBrowsing() {
        browser?.cancel()
        browser = nil
    }

    private func startAdvertising(snapshot: BatterySnapshot) {
        stopAdvertising()
        do {
            let params = NWParameters.tcp
            params.includePeerToPeer = false
            let l = try NWListener(using: params)
            let name = "\(Host.current().localizedName ?? "Mac")-\(localID)"
            l.service = NWListener.Service(name: name, type: serviceType, txtRecord: makeTXTRecord(from: snapshot))
            l.newConnectionHandler = { conn in
                // TXT record already carries read-only telemetry; close incoming sockets promptly.
                conn.cancel()
            }
            l.start(queue: .main)
            listener = l
            lastBroadcastKey = "\(snapshot.percent)|\(snapshot.isPluggedIn)|\(snapshot.isCharging)|\(snapshot.isOnHold)"
        } catch {
            listener = nil
        }
    }

    private func stopAdvertising() {
        listener?.cancel()
        listener = nil
        lastBroadcastKey = ""
    }

    private func makeTXTRecord(from snap: BatterySnapshot) -> NWTXTRecord {
        var txt = NWTXTRecord()
        txt["id"] = localID
        txt["name"] = String((Host.current().localizedName ?? "Mac").prefix(36))
        txt["kind"] = snap.hasBattery ? "MacBook" : "Desktop"
        txt["pct"] = "\(snap.percent)"
        txt["ac"] = snap.isPluggedIn ? "1" : "0"
        txt["chg"] = (snap.isCharging && snap.batteryPowerW > 0.15) ? "1" : "0"
        txt["hold"] = snap.isOnHold ? "1" : "0"
        txt["w"] = String(format: "%.1f", snap.batteryPowerW)
        txt["ts"] = "\(Int(snap.timestamp.timeIntervalSince1970))"
        return txt
    }

    private func handleResults(_ results: Set<NWBrowser.Result>) {
        var found: [NearbyMac] = []
        for res in results {
            guard case .bonjour(let txt) = res.metadata else { continue }
            guard let id = txt["id"], id != localID else { continue }
            let name = txt["name"] ?? "Mac"
            let kind = txt["kind"] ?? "MacBook"
            let pct = Int(txt["pct"] ?? "") ?? 0
            let ac = txt["ac"] == "1"
            let chg = txt["chg"] == "1"
            let hold = txt["hold"] == "1"
            let watts = Double(txt["w"] ?? "") ?? 0
            let ts = Double(txt["ts"] ?? "").map { Date(timeIntervalSince1970: $0) } ?? Date()

            found.append(NearbyMac(
                id: id,
                name: name,
                modelClass: kind,
                percent: pct,
                isPluggedIn: ac,
                isCharging: chg,
                isOnHold: hold,
                watts: watts,
                lastUpdated: ts
            ))
        }
        nearbyMacs = found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        onNearbyMacsChanged?(nearbyMacs)
    }
}
