import Foundation

/// Maintains a local SOCKS5 forward to the Tokyo server through SSH.
///
/// The remote endpoint is referenced only by its SSH config alias. No host,
/// user, or key material is embedded in the app or persisted settings.
final class SSHTunnel: @unchecked Sendable {
    enum Status: Equatable {
        case stopped
        case starting
        case connected
        case reconnecting(Int)
        case failed(String)

        var label: String {
            switch self {
            case .stopped: "未连接"
            case .starting: "正在连接"
            case .connected: "已连接"
            case .reconnecting(let attempt): "重连中（\(attempt)/3）"
            case .failed(let message): "失败：\(message)"
            }
        }
    }

    let localPort: Int
    private let hostAlias: String
    private let lock = NSLock()
    private var process: Process?
    private var manualStop = true
    private var retries = 0
    private var statusValue: Status = .stopped
    private var onStatusChange: ((Status) -> Void)?

    var status: Status { lock.lock(); defer { lock.unlock() }; return statusValue }
    var isRunning: Bool { if case .connected = status { return true }; return false }

    init(localPort: Int = 20_900, hostAlias: String = "tokyo-main") {
        self.localPort = localPort
        self.hostAlias = hostAlias
    }

    func setStatusHandler(_ handler: @escaping (Status) -> Void) {
        lock.lock(); onStatusChange = handler; lock.unlock()
    }

    func start() throws {
        lock.lock()
        let already = process?.isRunning == true
        manualStop = false
        retries = 0
        lock.unlock()
        guard !already else { return }
        launch()
    }

    func stop() {
        lock.lock()
        manualStop = true
        let task = process
        process = nil
        lock.unlock()
        if let task { Self.terminate(task) }
        update(.stopped)
    }

    private func launch() {
        update(.starting)
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/ssh")
        task.arguments = [
            "-N", "-D", "127.0.0.1:\(localPort)",
            "-o", "ServerAliveInterval=30",
            "-o", "ServerAliveCountMax=3",
            "-o", "ExitOnForwardFailure=yes",
            "-o", "BatchMode=yes",
            "-o", "ConnectTimeout=12",
            hostAlias
        ]
        task.standardOutput = nil
        task.standardError = nil
        task.terminationHandler = { [weak self] finished in
            guard let self else { return }
            let shouldRetry = self.lock.withLock { !self.manualStop && self.retries < 3 }
            if shouldRetry {
                self.lock.lock(); self.retries += 1; let attempt = self.retries; self.lock.unlock()
                self.update(.reconnecting(attempt))
                let delay = UInt64(attempt * 2) * 1_000_000_000
                Task { [weak self] in
                    try? await Task.sleep(nanoseconds: delay)
                    guard let self, self.lock.withLock({ !self.manualStop }) else { return }
                    self.launch()
                }
            } else if self.lock.withLock({ !self.manualStop }) {
                self.update(.failed("SSH 隧道退出，请检查 SSH 配置或网络"))
            }
            _ = finished
        }
        do {
            try task.run()
        } catch {
            update(.failed(error.localizedDescription))
            return
        }
        lock.lock(); process = task; lock.unlock()
        // Wait until the local socks port accepts connections.
        var ready = false
        for _ in 0..<120 {
            if (try? SocketFD.connect(host: "127.0.0.1", port: localPort, timeout: 1)) != nil {
                ready = true
                break
            }
            if !task.isRunning { break }
            Thread.sleep(forTimeInterval: 0.1)
        }
        if ready {
            lock.lock(); retries = 0; lock.unlock()
            update(.connected)
        } else {
            Self.terminate(task)
            lock.lock()
            let shouldRetry = !manualStop && retries < 3
            if shouldRetry { retries += 1 }
            lock.unlock()
            if shouldRetry {
                let attempt = lock.withLock { retries }
                update(.reconnecting(attempt))
                let delay = UInt64(attempt * 2) * 1_000_000_000
                Task { [weak self] in
                    try? await Task.sleep(nanoseconds: delay)
                    guard let self, self.lock.withLock({ !self.manualStop }) else { return }
                    self.launch()
                }
            } else if lock.withLock({ !manualStop }) {
                update(.failed("无法建立 SSH 隧道，请确认 tokyo-main 可免密登录"))
            }
        }
    }

    private func update(_ status: Status) {
        lock.lock()
        statusValue = status
        let handler = onStatusChange
        lock.unlock()
        Task { @MainActor in handler?(status) }
    }

    private static func terminate(_ task: Process) {
        guard task.isRunning else { return }
        task.terminate()
        for _ in 0..<20 {
            if !task.isRunning { break }
            Thread.sleep(forTimeInterval: 0.05)
        }
        if task.isRunning { _ = Darwin.kill(task.processIdentifier, SIGKILL) }
        task.waitUntilExit()
    }
}

private extension NSLock {
    func withLock<T>(_ body: () -> T) -> T {
        lock(); defer { unlock() }
        return body()
    }
}
