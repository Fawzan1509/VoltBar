import Foundation

/// Zero-telemetry manual update checker. Makes zero background or launch requests.
enum UpdateChecker {
    private static let latestReleaseURL = URL(string: "https://api.github.com/repos/Fawzan1509/VoltBar/releases/latest")!

    private struct GitHubAsset: Decodable {
        let name: String
        let browserDownloadURL: URL

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    private struct GitHubRelease: Decodable {
        let tagName: String
        let htmlURL: URL
        let assets: [GitHubAsset]

        enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
            case assets
        }
    }

    static func currentVersion() -> String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.4.0"
    }

    static func checkNow(completion: @escaping (UpdateCheckState) -> Void) {
        let local = currentVersion()
        var req = URLRequest(url: latestReleaseURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10.0)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("VoltBar/\(local)", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: req) { data, response, error in
            let finish: (UpdateCheckState) -> Void = { state in
                DispatchQueue.main.async { completion(state) }
            }

            if error != nil {
                finish(.error("Offline or unreachable"))
                return
            }
            guard let http = response as? HTTPURLResponse else {
                finish(.error("Unexpected response"))
                return
            }
            if http.statusCode == 403 || http.statusCode == 429 {
                finish(.error("GitHub rate limit reached"))
                return
            }
            if http.statusCode == 404 {
                finish(.error("No releases published yet"))
                return
            }
            guard (200...299).contains(http.statusCode), let data else {
                finish(.error("HTTP \(http.statusCode)"))
                return
            }
            guard let release = try? JSONDecoder().decode(GitHubRelease.self, from: data) else {
                finish(.error("Could not parse release info"))
                return
            }

            let remote = release.tagName.trimmingCharacters(in: .whitespacesAndNewlines)
            if isVersion(remote, newerThan: local) {
                let dmgURL = release.assets.first { $0.name.lowercased().hasSuffix(".dmg") }?.browserDownloadURL
                finish(.available(version: remote, url: dmgURL ?? release.htmlURL))
            } else {
                finish(.upToDate(local))
            }
        }.resume()
    }

    static func isVersion(_ remote: String, newerThan local: String) -> Bool {
        func parts(_ s: String) -> [Int] {
            s.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
                .split(separator: ".")
                .prefix(3)
                .map { Int($0.prefix(while: \.isNumber)) ?? 0 }
        }
        let r = parts(remote)
        let l = parts(local)
        for i in 0..<max(r.count, l.count) {
            let rv = i < r.count ? r[i] : 0
            let lv = i < l.count ? l[i] : 0
            if rv != lv { return rv > lv }
        }
        return false
    }
}
