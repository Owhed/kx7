import Foundation

/// kx7 updates: when the app is opened, kx7 asks GitHub for the newest release of Owhed/kx7. When it is newer than the
/// installed version and already has kx7.ipa, the app asks whether to update; "Update" opens that release on GitHub.
/// Only api.github.com is asked, at most once in `minimumInterval`, without any account data.
public enum KxUpdateCheck {
    public static let repo = "Owhed/kx7"
    public static let creator = "owhed"
    public static let creatorLink = "https://t.me/owhed"
    /// The author of the idea of kx7, shown under the creator in Settings.
    public static let ideaAuthor = "y0kx7"
    public static let ideaAuthorLink = "https://t.me/y0kx7"

    private static let latestRelease = URL(string: "https://api.github.com/repos/Owhed/kx7/releases/latest")!
    private static let releasesPage = "https://github.com/Owhed/kx7/releases/latest"
    private static let platformFile = "kx7.ipa"
    /// Opening the app again soon (or coming back from the browser after "Update") does not ask again.
    private static let minimumInterval: TimeInterval = 6 * 60 * 60

    private static var lastCheck: Date?
    private static var inProgress = false

    public static var installedVersion: String {
        return (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0"
    }

    /// Call on the main thread when the app is opened. `found` is called on the main thread with the new version and
    /// the link to its release page, only when there is a newer version for iPhone.
    public static func check(found: @escaping (_ latest: String, _ installed: String, _ link: String) -> Void) {
        if inProgress {
            return
        }
        if let lastCheck = lastCheck, Date().timeIntervalSince(lastCheck) < minimumInterval {
            return
        }
        inProgress = true
        let installed = installedVersion

        var request = URLRequest(url: latestRelease, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20.0)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("kx7-iOS", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: request, completionHandler: { data, response, _ in
            var result: (String, String)?
            if let data = data, let status = (response as? HTTPURLResponse)?.statusCode, status / 100 == 2,
               let release = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                result = newerRelease(release, installed: installed)
            }
            DispatchQueue.main.async {
                inProgress = false
                if data != nil {
                    lastCheck = Date()
                }
                if let (latest, link) = result {
                    found(latest, installed, link)
                }
            }
        }).resume()
    }

    private static func newerRelease(_ release: [String: Any], installed: String) -> (String, String)? {
        if (release["draft"] as? Bool) == true || (release["prerelease"] as? Bool) == true {
            return nil
        }
        guard var latest = release["tag_name"] as? String else {
            return nil
        }
        latest = latest.trimmingCharacters(in: .whitespacesAndNewlines)
        if latest.hasPrefix("v") || latest.hasPrefix("V") {
            latest.removeFirst()
        }
        if latest.isEmpty || compareVersions(latest, installed) <= 0 {
            return nil
        }
        let assets = release["assets"] as? [[String: Any]] ?? []
        if !assets.contains(where: { ($0["name"] as? String)?.lowercased() == platformFile }) {
            return nil
        }
        var link = release["html_url"] as? String ?? ""
        if !link.hasPrefix("https://github.com/") {
            link = releasesPage
        }
        return (latest, link)
    }

    /// Compares versions like 1.3.2 and 1.10 part by part; a missing part counts as 0.
    public static func compareVersions(_ a: String, _ b: String) -> Int {
        let pa = a.split(separator: ".", omittingEmptySubsequences: false).map(number)
        let pb = b.split(separator: ".", omittingEmptySubsequences: false).map(number)
        for i in 0 ..< max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y {
                return x < y ? -1 : 1
            }
        }
        return 0
    }

    private static func number(_ part: Substring) -> Int {
        var value = 0
        for c in part {
            guard let digit = c.wholeNumberValue, c.isASCII else {
                break
            }
            value = min(value * 10 + digit, 1_000_000)
        }
        return value
    }
}
