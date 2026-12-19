import AppKit
import Foundation
import OSLog

enum UpdateChecker {
    nonisolated private static let repository = "archive-sh/Helium-Profile-Helper"
    private static let lastCheckKey = "lastUpdateCheck"
    private static let interval: TimeInterval = 24 * 60 * 60

    static func run() async {
        guard let installed = Bundle.main.infoDictionary?["SourceRevision"] as? String,
              validRevision(installed) else {
            log.notice("No source revision. Install from a Git checkout with install.sh to enable updates.")
            return
        }
        let defaults = UserDefaults.standard
        while !Task.isCancelled {
            if let last = defaults.object(forKey: lastCheckKey) as? Date {
                let remaining = last.addingTimeInterval(interval).timeIntervalSinceNow
                if remaining > 0 && remaining <= interval {
                    do { try await Task.sleep(for: .seconds(remaining)) }
                    catch { return }
                }
            }
            defaults.set(Date(), forKey: lastCheckKey)
            do {
                if let revision = try await availableUpdate(installed: installed) {
                    if confirm(revision) { await install(revision) }
                } else {
                    log.notice("No newer main revision available.")
                }
            } catch {
                log.error("GitHub update check failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    nonisolated static func validRevision(_ sha: String) -> Bool {
        sha.utf8.count == 40 && sha.allSatisfy { $0.isASCII && $0.isHexDigit }
    }

    private static func github<T: Decodable>(_ path: String) async throws -> T {
        guard let url = URL(string: "https://api.github.com/repos/\(repository)/\(path)") else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue("Helium-Profile-Helper", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(T.self, from: data)
    }

    static func availableUpdate(installed: String) async throws -> String? {
        struct Commit: Decodable { let sha: String }
        struct Ref: Decodable { let object: Commit }
        struct Comparison: Decodable { let status: String }
        let ref: Ref = try await github("git/ref/heads/main")
        let head = ref.object.sha
        guard validRevision(head) else { throw URLError(.cannotParseResponse) }
        guard head != installed else { return nil }
        let comparison: Comparison = try await github("compare/\(installed)...\(head)?per_page=1")
        return comparison.status == "ahead" ? head : nil
    }

    private static func confirm(_ revision: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Update Helium Profile Helper?"
        alert.informativeText = "Download commit \(revision.prefix(10)) from \(repository) on GitHub, build it with Xcode, and restart the helper? Helium will stay open."
        alert.addButton(withTitle: "Update and Restart")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }

    private static func install(_ revision: String) async {
        do {
            let app = Bundle.main.bundleURL
            try await Task.detached(priority: .utility) {
                try buildAndReplace(revision, app: app)
            }.value
            // The KeepAlive LaunchAgent starts the newly installed executable.
            NSApp.terminate(nil)
        } catch {
            log.error("Update failed: \(error.localizedDescription, privacy: .public)")
            let alert = NSAlert(error: error)
            alert.messageText = "Helium Profile Helper couldn’t update"
            alert.informativeText = "\(error.localizedDescription)\nCheck your connection and Xcode installation, or run install.sh from an updated checkout."
            NSApp.activate()
            alert.runModal()
        }
    }

    nonisolated static func buildAndReplace(_ revision: String, app: URL) throws {
        guard validRevision(revision) else { throw URLError(.cannotParseResponse) }
        let files = FileManager.default
        let staging = try files.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                    appropriateFor: app, create: true)
        defer {
            do { try files.removeItem(at: staging) }
            catch { log.error("Update cleanup failed: \(error.localizedDescription, privacy: .public)") }
        }
        func run(_ tool: String, _ arguments: [String]) throws {
            let process = Process()
            process.currentDirectoryURL = staging
            process.executableURL = URL(filePath: "/usr/bin/\(tool)")
            process.arguments = arguments
            process.environment = ProcessInfo.processInfo.environment.merging(["GIT_TERMINAL_PROMPT": "0"]) { _, new in new }
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw NSError(domain: "Update", code: Int(process.terminationStatus),
                              userInfo: [NSLocalizedDescriptionKey: "\(tool) failed with exit status \(process.terminationStatus)."])
            }
        }
        try run("git", ["clone", "--single-branch", "--branch", "main", "--no-checkout",
                        "https://github.com/\(repository).git", "source"])
        try run("git", ["-C", "source", "checkout", "--detach", revision])
        let name = "Helium Profile Helper"
        try run("xcodebuild", ["-quiet", "-project", "source/\(name).xcodeproj", "-scheme", name,
                              "-configuration", "Release", "-destination", "platform=macOS",
                              "-derivedDataPath", "build", "SOURCE_REVISION=\(revision)", "build"])
        let built = staging.appending(path: "build/Build/Products/Release/\(name).app")
        try run("codesign", ["--verify", "--strict", built.path])
        guard let bundle = Bundle(url: built), bundle.bundleIdentifier == "com.dev.Helium-Profile-Helper",
              bundle.infoDictionary?["SourceRevision"] as? String == revision else {
            throw CocoaError(.fileReadCorruptFile)
        }
        _ = try files.replaceItemAt(app, withItemAt: built, options: .usingNewMetadataOnly)
    }
}
