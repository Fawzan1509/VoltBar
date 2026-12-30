import Foundation

/// Opt-in local HTTP webhook and script runner for zero-root smart-plug automation.
final class WebhookManager: ObservableObject {
    @Published var rules: [WebhookRule] = []

    private let fileURL: URL

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("VoltBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.fileURL = dir.appendingPathComponent("hooks.json")
        load()
    }

    func rule(for event: WebhookEvent) -> WebhookRule {
        if let existing = rules.first(where: { $0.event == event }) {
            return existing
        }
        return WebhookRule(event: event)
    }

    func update(_ updated: WebhookRule) {
        if let idx = rules.firstIndex(where: { $0.event == updated.event }) {
            rules[idx] = updated
        } else {
            rules.append(updated)
        }
        save()
    }

    func replaceRules(_ newRules: [WebhookRule]) {
        var merged: [WebhookRule] = []
        for event in WebhookEvent.allCases {
            if let match = newRules.first(where: { $0.event == event }) {
                merged.append(match)
            } else {
                merged.append(WebhookRule(event: event))
            }
        }
        rules = merged
        save()
    }

    func fire(event: WebhookEvent, snapshot: BatterySnapshot, enabledGlobally: Bool) {
        guard enabledGlobally else { return }
        let r = rule(for: event)
        guard r.enabled else { return }
        execute(rule: r, snapshot: snapshot) { _ in }
    }

    func testRule(_ rule: WebhookRule, snapshot: BatterySnapshot, completion: @escaping (String) -> Void) {
        execute(rule: rule, snapshot: snapshot, completion: completion)
    }

    func sendPush(preset: PushProviderPreset, endpointOrTopic: String, token: String, chatOrUserID: String, title: String, message: String, colorHex: Int = 0x22C55E, completion: @escaping (String) -> Void) {
        let ep = endpointOrTopic.trimmingCharacters(in: .whitespacesAndNewlines)
        let tok = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let uid = chatOrUserID.trimmingCharacters(in: .whitespacesAndNewlines)

        let reqOpt: URLRequest? = {
            switch preset {
            case .ntfy:
                guard !ep.isEmpty else { return nil }
                let urlStr = ep.hasPrefix("http") ? ep : "https://ntfy.sh/\(ep)"
                guard let url = URL(string: urlStr) else { return nil }
                var r = URLRequest(url: url, timeoutInterval: 5.0)
                r.httpMethod = "POST"
                r.setValue(title, forHTTPHeaderField: "Title")
                r.setValue("default", forHTTPHeaderField: "Priority")
                r.httpBody = message.data(using: .utf8)
                return r
            case .telegram:
                guard !tok.isEmpty, !uid.isEmpty,
                      let url = URL(string: "https://api.telegram.org/bot\(tok)/sendMessage") else { return nil }
                var r = URLRequest(url: url, timeoutInterval: 5.0)
                r.httpMethod = "POST"
                r.setValue("application/json", forHTTPHeaderField: "Content-Type")
                r.httpBody = try? JSONSerialization.data(withJSONObject: ["chat_id": uid, "text": "\(title)\n\(message)"])
                return r
            case .discord:
                guard let url = URL(string: ep), ep.hasPrefix("https://") else { return nil }
                var r = URLRequest(url: url, timeoutInterval: 5.0)
                r.httpMethod = "POST"
                r.setValue("application/json", forHTTPHeaderField: "Content-Type")
                let embed: [String: Any] = ["title": title, "description": message, "color": colorHex]
                r.httpBody = try? JSONSerialization.data(withJSONObject: ["embeds": [embed]])
                return r
            case .pushover:
                guard !tok.isEmpty, !uid.isEmpty,
                      let url = URL(string: "https://api.pushover.net/1/messages.json") else { return nil }
                var r = URLRequest(url: url, timeoutInterval: 5.0)
                r.httpMethod = "POST"
                r.setValue("application/json", forHTTPHeaderField: "Content-Type")
                r.httpBody = try? JSONSerialization.data(withJSONObject: ["token": tok, "user": uid, "title": title, "message": message])
                return r
            }
        }()

        guard let req = reqOpt else {
            DispatchQueue.main.async { completion("Missing/invalid credentials") }
            return
        }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 5.0
        let session = URLSession(configuration: cfg)
        session.dataTask(with: req) { _, resp, err in
            session.finishTasksAndInvalidate()
            let msg: String
            if let err {
                msg = "Error: \(err.localizedDescription)"
            } else if let http = resp as? HTTPURLResponse {
                msg = (200...299).contains(http.statusCode) ? "OK (\(http.statusCode))" : "HTTP \(http.statusCode)"
            } else {
                msg = "Done"
            }
            DispatchQueue.main.async { completion(msg) }
        }.resume()
    }

    private func execute(rule: WebhookRule, snapshot: BatterySnapshot, completion: @escaping (String) -> Void) {
        let trimmedURL = rule.url.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedScript = rule.scriptPath.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedURL.isEmpty || !trimmedScript.isEmpty else {
            DispatchQueue.main.async { completion("No URL or script set") }
            return
        }

        if !trimmedURL.isEmpty {
            executeHTTP(rule: rule, urlString: trimmedURL, snapshot: snapshot, completion: completion)
        }
        if !trimmedScript.isEmpty {
            executeScript(path: trimmedScript, event: rule.event, snapshot: snapshot, completion: trimmedURL.isEmpty ? completion : { _ in })
        }
    }

    private func executeHTTP(rule: WebhookRule, urlString: String, snapshot: BatterySnapshot, completion: @escaping (String) -> Void) {
        guard let url = URL(string: render(urlString, event: rule.event, snapshot: snapshot)),
              let scheme = url.scheme?.lowercased(), (scheme == "http" || scheme == "https") else {
            DispatchQueue.main.async { completion("Invalid URL") }
            return
        }

        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 5.0)
        let method = rule.method.uppercased() == "GET" ? "GET" : "POST"
        req.httpMethod = method

        if method == "POST" {
            let body = render(rule.bodyTemplate, event: rule.event, snapshot: snapshot)
            req.httpBody = body.data(using: .utf8)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 5.0
        cfg.timeoutIntervalForResource = 5.0
        let session = URLSession(configuration: cfg)
        session.dataTask(with: req) { _, response, error in
            session.finishTasksAndInvalidate()
            let message: String
            if let error {
                message = "Error: \(error.localizedDescription)"
            } else if let http = response as? HTTPURLResponse {
                message = (200...299).contains(http.statusCode) ? "OK (HTTP \(http.statusCode))" : "HTTP \(http.statusCode)"
            } else {
                message = "Done"
            }
            DispatchQueue.main.async { completion(message) }
        }.resume()
    }

    private func executeScript(path: String, event: WebhookEvent, snapshot: BatterySnapshot, completion: @escaping (String) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let expanded = (path as NSString).expandingTildeInPath
            guard FileManager.default.isExecutableFile(atPath: expanded) else {
                DispatchQueue.main.async { completion("Script not executable") }
                return
            }

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: expanded)
            var env = ProcessInfo.processInfo.environment
            env["VOLTBAR_EVENT"] = event.rawValue
            env["VOLTBAR_PERCENT"] = "\(snapshot.percent)"
            env["VOLTBAR_POWER_W"] = String(format: "%.2f", snapshot.batteryPowerW)
            env["VOLTBAR_TEMP_C"] = snapshot.effectiveTemperatureC.map { String(format: "%.1f", $0) } ?? ""
            proc.environment = env
            proc.standardOutput = Pipe()
            proc.standardError = Pipe()

            let killItem = DispatchWorkItem {
                if proc.isRunning {
                    proc.terminate()
                }
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 5.0, execute: killItem)

            do {
                try proc.run()
                proc.waitUntilExit()
                killItem.cancel()
                let code = proc.terminationStatus
                DispatchQueue.main.async {
                    completion(code == 0 ? "Script OK (exit 0)" : "Script exit \(code)")
                }
            } catch {
                killItem.cancel()
                DispatchQueue.main.async {
                    completion("Failed to run script")
                }
            }
        }
    }

    func render(_ template: String, event: WebhookEvent, snapshot: BatterySnapshot) -> String {
        let tempStr = snapshot.effectiveTemperatureC.map { String(format: "%.1f", $0) } ?? "0.0"
        return template
            .replacingOccurrences(of: "{{percent}}", with: "\(snapshot.percent)")
            .replacingOccurrences(of: "{{power_w}}", with: String(format: "%.2f", snapshot.batteryPowerW))
            .replacingOccurrences(of: "{{temp_c}}", with: tempStr)
            .replacingOccurrences(of: "{{event}}", with: event.rawValue)
    }

    private func load() {
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([WebhookRule].self, from: data) {
            var complete: [WebhookRule] = []
            for event in WebhookEvent.allCases {
                complete.append(decoded.first { $0.event == event } ?? WebhookRule(event: event))
            }
            rules = complete
        } else {
            rules = WebhookEvent.allCases.map { WebhookRule(event: $0) }
        }
    }

    private func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(rules) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}
