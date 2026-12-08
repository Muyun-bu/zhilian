import Foundation
import AppKit

struct ScannedApp: Identifiable, Hashable, Sendable {
    var id: String { bundleID }
    var name: String
    var bundleID: String
    var executable: String
    var path: String
    var architecture: String
}

/// Enumerates installed applications and resolves their executable basename
/// (the value Mihomo's PROCESS-NAME rule matches) plus a human-readable arch.
enum AppScanner {
    static func scan() -> [ScannedApp] {
        let directories = [
            URL(fileURLWithPath: "/Applications"),
            URL(fileURLWithPath: "/System/Applications"),
            URL(fileURLWithPath: "/Applications/Utilities"),
            URL(fileURLWithPath: "/System/Applications/Utilities"),
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        ]
        var seen = Set<String>()
        var result: [ScannedApp] = []
        for directory in directories {
            guard let entries = try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]) else { continue }
            for bundleURL in entries where bundleURL.pathExtension == "app" {
                guard let bundle = Bundle(url: bundleURL),
                      let info = bundle.infoDictionary,
                      let bundleID = info["CFBundleIdentifier"] as? String,
                      !bundleID.isEmpty, !seen.contains(bundleID) else { continue }
                let name = (info["CFBundleDisplayName"] as? String)
                    ?? (info["CFBundleName"] as? String)
                    ?? bundleURL.deletingPathExtension().lastPathComponent
                let executable = (info["CFBundleExecutable"] as? String)
                    ?? bundleURL.deletingPathExtension().lastPathComponent
                seen.insert(bundleID)
                result.append(.init(
                    name: name, bundleID: bundleID, executable: executable,
                    path: bundleURL.path, architecture: architecture(of: bundleURL)))
            }
        }
        return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func icon(for app: ScannedApp) -> NSImage {
        NSWorkspace.shared.icon(forFile: app.path)
    }

    private static func architecture(of bundleURL: URL) -> String {
        guard let bundle = Bundle(url: bundleURL),
              let executable = bundle.executableURL,
              FileManager.default.fileExists(atPath: executable.path) else { return "未知" }
        let task = Process()
        let output = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/lipo")
        task.arguments = ["-archs", executable.path]
        task.standardOutput = output
        task.standardError = nil
        guard (try? task.run()) != nil else { return "未知" }
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { return "未知" }
        let raw = String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let archs = raw.split(separator: " ").map(String.init)
        if archs.contains("arm64") && archs.contains("x86_64") { return "Universal" }
        if archs.contains("arm64") { return "arm64" }
        if archs.contains("x86_64") { return "x86_64" }
        return raw.isEmpty ? "未知" : raw
    }
}
