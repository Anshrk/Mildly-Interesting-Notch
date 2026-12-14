//
//  UpdateChecker.swift
//  boringNotch
//
//  An optional, opt-in check for a newer release. It is off by default. When it is on (or when you press
//  "Check now"), the app asks GitHub's public releases API for the latest version number and compares it with
//  its own. It sends nothing about you or your Mac, and it never downloads or installs anything: updating is
//  done with Homebrew or by downloading the zip yourself.
//

import AppKit
import Defaults

@MainActor
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case available(version: String, url: URL)
        case failed(String)
    }

    struct Release: Equatable {
        let version: String
        let url: URL
    }

    @Published private(set) var status: Status = .idle

    static let endpoint = URL(string: "https://api.github.com/repos/Anshrk/Mildly-Interesting-Notch/releases/latest")!
    /// Automatic checks happen at most this often.
    static let interval: TimeInterval = 24 * 60 * 60

    private var currentVersion: String { Bundle.main.releaseVersionNumber ?? "0" }

    private init() {
        // Show a newer version found earlier, until the app is updated past it.
        let cached = Defaults[.updateAvailableVersion]
        if !cached.isEmpty, Self.isNewer(cached, than: currentVersion), let url = URL(string: Defaults[.updateAvailableURL]),
           Self.isTrustedReleaseURL(url) {
            status = .available(version: cached, url: url)
        } else {
            Defaults[.updateAvailableVersion] = ""
            Defaults[.updateAvailableURL] = ""
        }
    }

    // MARK: - Checking

    /// Called at launch. Does nothing unless the check is switched on and it has been a day since the last one.
    func start() {
        guard Defaults[.updateCheckEnabled] else { return }
        let last = Date(timeIntervalSince1970: Defaults[.updateLastChecked])
        guard Date().timeIntervalSince(last) > Self.interval else { return }
        Task { await check() }
    }

    /// Called when the Settings switch changes.
    func enabledChanged(to enabled: Bool) {
        if enabled {
            Task { await check() }
        } else {
            status = .idle
            Defaults[.updateAvailableVersion] = ""
            Defaults[.updateAvailableURL] = ""
        }
    }

    func check() async {
        guard status != .checking else { return }
        status = .checking

        var request = URLRequest(url: Self.endpoint, timeoutInterval: 10)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("MildlyInterestingNotch-UpdateCheck", forHTTPHeaderField: "User-Agent")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil

        do {
            let (data, response) = try await URLSession(configuration: configuration).data(for: request)
            guard let http = response as? HTTPURLResponse else {
                status = .failed("Unexpected answer from GitHub")
                return
            }
            guard http.statusCode == 200 else {
                status = .failed(http.statusCode == 403 ? "GitHub is limiting requests. Try again later." : "GitHub answered \(http.statusCode)")
                return
            }
            guard let release = Self.parseRelease(data) else {
                status = .failed("Could not read GitHub's answer")
                return
            }
            Defaults[.updateLastChecked] = Date().timeIntervalSince1970
            apply(release)
        } catch {
            status = .failed("Could not reach GitHub")
        }
    }

    private func apply(_ release: Release) {
        if Self.isNewer(release.version, than: currentVersion) {
            Defaults[.updateAvailableVersion] = release.version
            Defaults[.updateAvailableURL] = release.url.absoluteString
            status = .available(version: release.version, url: release.url)
        } else {
            Defaults[.updateAvailableVersion] = ""
            Defaults[.updateAvailableURL] = ""
            status = .upToDate
        }
    }

    // MARK: - Pure rules (tested)

    /// True if `remote` is a higher version than `local`. Both may start with "v". A version that is not
    /// plain numbers separated by dots is never treated as newer.
    static func isNewer(_ remote: String, than local: String) -> Bool {
        guard let r = numbers(in: remote), let l = numbers(in: local) else { return false }
        for i in 0..<max(r.count, l.count) {
            let a = i < r.count ? r[i] : 0, b = i < l.count ? l[i] : 0
            if a != b { return a > b }
        }
        return false
    }

    private static func numbers(in version: String) -> [Int]? {
        var text = version.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("v") || text.hasPrefix("V") { text.removeFirst() }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard !parts.isEmpty, parts.count <= 4 else { return nil }
        var result: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.count <= 6, part.allSatisfy(\.isASCII), part.allSatisfy(\.isNumber), let n = Int(part) else { return nil }
            result.append(n)
        }
        return result
    }

    /// Reads GitHub's "latest release" answer. Only a plain version and a link into this project's own
    /// repository are accepted, so nothing else from the network is ever shown or opened.
    static func parseRelease(_ data: Data) -> Release? {
        struct Payload: Decodable { let tag_name: String; let html_url: String }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data),
              let parts = numbers(in: payload.tag_name),
              let url = URL(string: payload.html_url), isTrustedReleaseURL(url)
        else { return nil }
        return Release(version: parts.map(String.init).joined(separator: "."), url: url)
    }

    static func isTrustedReleaseURL(_ url: URL) -> Bool {
        url.scheme == "https" && url.host == "github.com" && url.path.hasPrefix("/Anshrk/Mildly-Interesting-Notch/")
    }

    static let brewCommand = "brew update && brew upgrade --cask mildly-interesting-notch"
}
