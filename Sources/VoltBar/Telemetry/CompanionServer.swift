import AppKit
import CoreImage
import Foundation
import Network

/// Opt-in (strictly OFF by default) read-only local LAN HTTP Companion Dashboard for iPhone Safari.
/// Built purely on `Network.framework` (`NWListener`), zero third-party web server libraries.
final class CompanionServer: ObservableObject {
    @Published private(set) var isRunning: Bool = false
    @Published private(set) var isAutoPaused: Bool = false
    @Published private(set) var localIPAddress: String? = nil
    @Published private(set) var lastError: String? = nil

    private var listener: NWListener?
    private var lastClientRequestAt: Date = Date()
    private let snapshotProvider: () -> BatterySnapshot
    private let keepAwakeProvider: () -> (mode: String, remaining: String?)
    private let settings: AppSettings
    private let maxRequestBytes = 4096

    init(
        settings: AppSettings,
        snapshotProvider: @escaping () -> BatterySnapshot,
        keepAwakeProvider: @escaping () -> (mode: String, remaining: String?)
    ) {
        self.settings = settings
        self.snapshotProvider = snapshotProvider
        self.keepAwakeProvider = keepAwakeProvider
        self.localIPAddress = Self.discoverLANIPv4()
    }

    deinit {
        stop()
    }

    var hostnameURLString: String {
        let host = settings.demoModeEnabled ? "macbook.local" : ((Host.current().localizedName ?? "mac").lowercased().replacingOccurrences(of: " ", with: "-") + ".local")
        return "http://\(host):\(settings.companionServerPort)"
    }

    var ipURLString: String {
        if settings.demoModeEnabled {
            return "http://192.168.1.42:\(settings.companionServerPort)"
        }
        let ip = localIPAddress ?? "127.0.0.1"
        return "http://\(ip):\(settings.companionServerPort)"
    }

    func qrCodeImage() -> NSImage? {
        guard let data = ipURLString.data(using: .utf8),
              let filter = CIFilter(name: "CIQRCodeGenerator") else {
            return nil
        }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 6, y: 6))
        let rep = NSCIImageRep(ciImage: scaled)
        let img = NSImage(size: rep.size)
        img.addRepresentation(rep)
        return img
    }

    func setEnabled(_ enabled: Bool) {
        if enabled {
            start()
        } else {
            stop()
        }
    }

    func restartIfRunning() {
        guard isRunning else { return }
        stop()
        start()
    }

    func evaluateAutoPause(isPluggedIn: Bool) {
        guard settings.companionServerEnabled else {
            isAutoPaused = false
            return
        }
        if isPluggedIn {
            if isAutoPaused && !isRunning {
                isAutoPaused = false
                start()
            }
            return
        }
        if settings.companionAutoPauseOnBattery && isRunning && Date().timeIntervalSince(lastClientRequestAt) >= 15 * 60 {
            isAutoPaused = true
            stop()
        }
    }

    func start() {
        stop()
        localIPAddress = Self.discoverLANIPv4()
        let portNum = UInt16(clamping: max(1024, min(65535, settings.companionServerPort)))
        guard let port = NWEndpoint.Port(rawValue: portNum) else {
            lastError = "Invalid port"
            return
        }

        do {
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            let l = try NWListener(using: params, on: port)
            l.stateUpdateHandler = { [weak self] st in
                DispatchQueue.main.async {
                    guard let self else { return }
                    switch st {
                    case .ready:
                        self.isRunning = true
                        self.lastError = nil
                    case .failed(let err):
                        self.isRunning = false
                        self.lastError = err.localizedDescription
                    case .cancelled:
                        self.isRunning = false
                    default:
                        break
                    }
                }
            }
            l.newConnectionHandler = { [weak self] conn in
                self?.handle(connection: conn)
            }
            l.start(queue: DispatchQueue.global(qos: .utility))
            listener = l
        } catch {
            lastError = error.localizedDescription
            isRunning = false
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        if Thread.isMainThread {
            isRunning = false
        } else {
            DispatchQueue.main.async { self.isRunning = false }
        }
    }

    private func handle(connection: NWConnection) {
        lastClientRequestAt = Date()
        connection.start(queue: DispatchQueue.global(qos: .utility))
        let timeoutItem = DispatchWorkItem { connection.cancel() }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 4.0, execute: timeoutItem)

        connection.receive(minimumIncompleteLength: 1, maximumLength: maxRequestBytes) { [weak self] data, _, _, err in
            timeoutItem.cancel()
            guard let self, err == nil, let data, let raw = String(data: data, encoding: .utf8) else {
                connection.cancel()
                return
            }
            let firstLine = raw.split(separator: "\r\n", maxSplits: 1).first.map(String.init) ?? ""
            let parts = firstLine.split(separator: " ")
            guard parts.count >= 2, parts[0] == "GET" else {
                self.sendResponse(connection, status: "405 Method Not Allowed", contentType: "text/plain", body: "GET only")
                return
            }

            let target = String(parts[1])
            let comps = URLComponents(string: "http://local\(target)")
            let path = comps?.path ?? "/"
            let pinParam = comps?.queryItems?.first(where: { $0.name == "pin" })?.value ?? ""

            if path == "/api/status" {
                if self.settings.companionServerPinEnabled && pinParam != self.settings.companionServerPin {
                    self.sendResponse(connection, status: "401 Unauthorized", contentType: "application/json", body: "{\"error\":\"pin_required\"}")
                    return
                }
                let json = self.statusJSON()
                self.sendResponse(connection, status: "200 OK", contentType: "application/json", body: json)
            } else if path == "/" || path == "/index.html" {
                let html = self.dashboardHTML(pinRequired: self.settings.companionServerPinEnabled)
                self.sendResponse(connection, status: "200 OK", contentType: "text/html; charset=utf-8", body: html)
            } else {
                self.sendResponse(connection, status: "404 Not Found", contentType: "text/plain", body: "Not found")
            }
        }
    }

    private func sendResponse(_ conn: NWConnection, status: String, contentType: String, body: String) {
        let bodyData = Data(body.utf8)
        let header = "HTTP/1.1 \(status)\r\nContent-Type: \(contentType)\r\nContent-Length: \(bodyData.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
        var full = Data(header.utf8)
        full.append(bodyData)
        conn.send(content: full, completion: .contentProcessed { _ in
            conn.cancel()
        })
    }

    private func statusJSON() -> String {
        let snap = snapshotProvider()
        let awake = keepAwakeProvider()
        let payload: [String: Any] = [
            "percent": snap.percent,
            "status": snap.statusLabel,
            "isPluggedIn": snap.isPluggedIn,
            "isCharging": snap.isCharging,
            "isOnHold": snap.isOnHold,
            "batteryWatts": (snap.batteryPowerW * 10).rounded() / 10,
            "systemWatts": ((snap.smcSystemPowerW ?? 0) * 10).rounded() / 10,
            "tempC": ((snap.effectiveTemperatureC ?? 0) * 10).rounded() / 10,
            "timeText": snap.effectiveTimeEstimateText(mode: settings.timeEstimateMode) ?? "",
            "keepAwake": awake.mode == "Off" ? "Off" : "\(awake.mode) (\(awake.remaining ?? "∞"))",
            "adapterWatts": snap.isPluggedIn ? (snap.adapter?.watts ?? 0) : 0
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload),
           let str = String(data: data, encoding: .utf8) {
            return str
        }
        return "{}"
    }

    private func dashboardHTML(pinRequired: Bool) -> String {
        """
        <!doctype html><html lang="en"><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
        <title>VoltBar Live</title>
        <style>
        *{box-sizing:border-box;font-family:-apple-system,BlinkMacSystemFont,sans-serif}
        body{margin:0;min-height:100vh;background:linear-gradient(155deg,#0b1120,#050810);color:#f5f7ff;padding:24px 18px;display:flex;flex-direction:column;align-items:center}
        .card{width:100%;max-width:400px;background:rgba(255,255,255,.07);border:1px solid rgba(255,255,255,.14);border-radius:24px;padding:20px;backdrop-filter:blur(24px);-webkit-backdrop-filter:blur(24px);margin-bottom:14px}
        .top{display:flex;justify-content:space-between;align-items:center;margin-bottom:8px}
        .pct{font-size:62px;font-weight:700;font-variant-numeric:tabular-nums;line-height:1}
        .sub{color:rgba(255,255,255,.65);font-size:14px;margin-top:4px}
        .grid{display:grid;grid-template-columns:1fr 1fr;gap:10px}
        .tile{background:rgba(255,255,255,.06);border-radius:16px;padding:12px}
        .k{font-size:11px;text-transform:uppercase;color:rgba(255,255,255,.5);letter-spacing:.4px}
        .v{font-size:20px;font-weight:600;margin-top:4px;font-variant-numeric:tabular-nums}
        #pinBox{display:\(pinRequired ? "block" : "none")}
        input{width:100%;padding:12px;border-radius:12px;border:1px solid rgba(255,255,255,.2);background:rgba(0,0,0,.35);color:#fff;font-size:18px;text-align:center;letter-spacing:6px}
        button{width:100%;margin-top:10px;padding:12px;border:0;border-radius:12px;background:#22c55e;color:#041109;font-weight:700;font-size:15px}
        </style></head><body>
        <div class="card" id="pinBox"><div class="k">PIN Required</div><p class="sub">Enter the 4-digit PIN from VoltBar Settings.</p>
        <input id="pinIn" inputmode="numeric" maxlength="4" placeholder="••••"><button onclick="savePin()">Unlock</button></div>
        <div id="dash" style="width:100%;max-width:400px;display:\(pinRequired ? "none" : "block")">
        <div class="card"><div class="top"><strong>⚡ VoltBar</strong><span id="status" class="sub">—</span></div>
        <div class="pct" id="pct">--%</div><div class="sub" id="time">—</div></div>
        <div class="card"><div class="grid">
        <div class="tile"><div class="k">Battery</div><div class="v" id="bw">—</div></div>
        <div class="tile"><div class="k">System</div><div class="v" id="sw">—</div></div>
        <div class="tile"><div class="k">Temp</div><div class="v" id="tmp">—</div></div>
        <div class="tile"><div class="k">Keep Awake</div><div class="v" id="ka" style="font-size:15px">—</div></div>
        </div></div></div>
        <script>
        let pin=localStorage.getItem('vb_pin')||'';
        function savePin(){pin=document.getElementById('pinIn').value.trim();localStorage.setItem('vb_pin',pin);poll();}
        async function poll(){try{const r=await fetch('/api/status?pin='+encodeURIComponent(pin));
        if(r.status===401){document.getElementById('pinBox').style.display='block';document.getElementById('dash').style.display='none';return;}
        const d=await r.json();document.getElementById('pinBox').style.display='none';document.getElementById('dash').style.display='block';
        document.getElementById('pct').textContent=d.percent+'%';document.getElementById('status').textContent=d.status;
        document.getElementById('time').textContent=d.timeText||(d.adapterWatts?d.adapterWatts+'W Adapter':'—');
        document.getElementById('bw').textContent=(d.batteryWatts>0?'+':'')+d.batteryWatts.toFixed(1)+'W';
        document.getElementById('sw').textContent=d.systemWatts.toFixed(1)+'W';
        document.getElementById('tmp').textContent=d.tempC.toFixed(1)+'°C';
        document.getElementById('ka').textContent=d.keepAwake;}catch(e){}}
        poll();setInterval(poll,3000);
        </script></body></html>
        """
    }

    static func discoverLANIPv4() -> String? {
        var addrList: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrList) == 0, let first = addrList else { return nil }
        defer { freeifaddrs(addrList) }

        var candidate: String?
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            defer { ptr = current.pointee.ifa_next }
            let iface = current.pointee
            guard let sa = iface.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: iface.ifa_name)
            guard name.hasPrefix("en") else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                let ip = String(cString: host)
                if !ip.hasPrefix("127.") && !ip.hasPrefix("169.254.") {
                    if name == "en0" { return ip }
                    candidate = ip
                }
            }
        }
        return candidate
    }
}
