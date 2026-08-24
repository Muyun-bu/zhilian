import Foundation

@main
struct MultiProviderCoreTests {
    static func main() async throws {
        let manager = FileManager.default
        let fixtureRoot = manager.temporaryDirectory
            .appendingPathComponent("ZhilianMultiProviderFixture-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
        let coreSupport = manager.temporaryDirectory
            .appendingPathComponent("ZhilianCoreTest-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
        try manager.createDirectory(at: fixtureRoot, withIntermediateDirectories: true)
        defer {
            try? manager.removeItem(at: fixtureRoot)
            try? manager.removeItem(at: coreSupport)
        }

        let providerDocument = """
        proxies:
          - name: shared-node
            type: http
            server: 127.0.0.1
            port: 9
        """
        let first = fixtureRoot.appendingPathComponent("first.yaml")
        let second = fixtureRoot.appendingPathComponent("second.yaml")
        try Data(providerDocument.utf8).write(to: first, options: .atomic)
        try Data(providerDocument.utf8).write(to: second, options: .atomic)

        let executable = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("native/Resources/Core/mihomo")
        guard manager.isExecutableFile(atPath: executable.path) else {
            throw TunnelError.connect("找不到测试用 Mihomo 核心")
        }

        let core = MihomoCore(executableOverride: executable)
        defer { core.stopAndWait() }
        try core.start(providers: [
            .init(id: "first", fileURL: first, nodePrefix: "[1·订阅一] "),
            .init(id: "second", fileURL: second, nodePrefix: "[2·订阅二] ")
        ], selectedNode: nil)
        try await core.select(node: "[1·订阅一] shared-node")
        try await core.select(node: "[2·订阅二] shared-node")
        print("PASS: 两个订阅已同时加载，同名节点可按订阅前缀分别选择")
    }
}
