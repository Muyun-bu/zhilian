import Foundation

/// Launches mihomo with administrator privileges for TUN mode.
///
/// TUN requires root. Under ad-hoc signing we cannot install a LaunchDaemon,
/// so a single macOS password prompt is used to start and stop the core. When
/// the app is later signed with a Developer ID this can be replaced with
/// SMJobBless without touching callers.
enum PrivilegedCoreLauncher {
    struct CoreHandle {
        var pid: Int32
    }

    static func launch(executable: URL, config: URL, supportDirectory: URL,
                       log: URL) throws -> CoreHandle {
        try FileManager.default.createDirectory(at: supportDirectory, withIntermediateDirectories: true)
        try Data().write(to: log, options: .atomic)
        let shell = "nohup '\(escaped(executable.path))' -d '\(escaped(supportDirectory.path))' -f '\(escaped(config.path))' > '\(escaped(log.path))' 2>&1 & echo $!"
        let script = "do shell script \"\(applescriptEscaped(shell))\" with administrator privileges"
        let output = runAppleScript(script)
        guard output.success, let pid = Int32(output.text.trimmingCharacters(in: .whitespacesAndNewlines)), pid > 1 else {
            throw TunnelError.connect("需要管理员权限才能启用 TUN：\(output.text)")
        }
        return .init(pid: pid)
    }

    static func terminate(pid: Int32) {
        guard pid > 1 else { return }
        _ = runAppleScript("do shell script \"kill \(pid) 2>/dev/null || true\" with administrator privileges")
    }

    static func isRunning(pid: Int32) -> Bool {
        guard pid > 1 else { return false }
        return Darwin.kill(pid, 0) == 0
    }

    private static func runAppleScript(_ source: String) -> (success: Bool, text: String) {
        let task = Process()
        let output = Pipe()
        let error = Pipe()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        task.arguments = ["-e", source]
        task.standardOutput = output
        task.standardError = error
        do { try task.run() } catch { return (false, error.localizedDescription) }
        task.waitUntilExit()
        let data = output.fileHandleForReading.readDataToEndOfFile() + error.fileHandleForReading.readDataToEndOfFile()
        return (task.terminationStatus == 0, String(data: data, encoding: .utf8) ?? "")
    }

    private static func escaped(_ value: String) -> String {
        value.replacingOccurrences(of: "'", with: "'\\''")
    }

    private static func applescriptEscaped(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
