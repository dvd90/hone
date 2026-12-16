import Foundation

/// The update check. At most once a day (and from Check for Updates…) Hone asks GitHub's API for the
/// latest release tag. The request carries nothing about the user, and Settings → Updates turns it off.
/// Installing runs scripts/update.sh, bundled in the app (glue in AppState+System.swift).
enum Updates {
    static let latestAPI = URL(string: "https://api.github.com/repos/dvd90/hone/releases/latest")!
    static let releasePage = URL(string: "https://github.com/dvd90/hone/releases/latest")!
    static let interval: TimeInterval = 24 * 60 * 60

    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    /// "v1.10.0" → [1, 10, 0]. A part that isn't a number counts as 0.
    static func parts(_ version: String) -> [Int] {
        version.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")).split(separator: ".").map { Int($0) ?? 0 }
    }

    /// Numeric, part by part: 1.10.0 is newer than 1.9.9, and 1.2 equals 1.2.0.
    static func isNewer(_ latest: String, than current: String) -> Bool {
        let a = parts(latest), b = parts(current)
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }

    static func isDue(lastCheck: Date?, now: Date = Date()) -> Bool {
        guard let lastCheck else { return true }
        return now.timeIntervalSince(lastCheck) >= interval
    }

    private struct Release: Decodable { let tag_name: String }

    /// The latest release's version, without the "v" ("1.2.0").
    static func latestVersion(session: URLSession = .shared) async throws -> String {
        var request = URLRequest(url: latestAPI, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let release = try? JSONDecoder().decode(Release.self, from: data)
        else { throw ForgeError.network("GitHub didn't return the latest release. Try again later.") }
        return release.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
    }
}
