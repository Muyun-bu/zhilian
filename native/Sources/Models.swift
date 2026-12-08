import Foundation

enum ProxyMode: String, Codable, CaseIterable, Identifiable {
    case rule, global, direct
    var id: String { rawValue }
    var title: String {
        switch self { case .rule: "规则"; case .global: "全局"; case .direct: "直连" }
    }
}

enum ConnectionTransition: Equatable {
    case connecting
    case disconnecting
}

enum ConnectionState: Equatable {
    case disconnected
    case connecting
    case connected
    case disconnecting
    case needsRepair
}

enum LatencyTestTarget: String, Codable, CaseIterable, Identifiable {
    case google204, cloudflareTrace
    var id: String { rawValue }
    var title: String { self == .google204 ? "Google 204" : "Cloudflare Trace" }
    var url: String {
        switch self {
        case .google204: "https://www.gstatic.com/generate_204"
        case .cloudflareTrace: "https://www.cloudflare.com/cdn-cgi/trace"
        }
    }
}

enum RouteAction: String, Codable, CaseIterable, Identifiable {
    case direct = "DIRECT"
    case proxy = "PROXY"
    case reject = "REJECT"
    var id: String { rawValue }
}

enum RuleKind: String, Codable, CaseIterable, Identifiable {
    case privateNetwork = "private"
    case domain
    case suffix
    case keyword
    case port
    case category
    case geoIP = "geoip"
    case match
    var id: String { rawValue }
    var title: String {
        switch self {
        case .privateNetwork: "私有网络"
        case .domain: "完整域名"
        case .suffix: "域名后缀"
        case .keyword: "关键字"
        case .port: "目标端口"
        case .category: "流量类别"
        case .geoIP: "服务器地区"
        case .match: "全部匹配"
        }
    }
}

struct ProxyNode: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var type: String
    var host: String
    var port: Int
    var method: String?
    var password: String?
    var username: String?
    var sourceID: String
    var supported: Bool
    var lastLatency: Int?
    var lastError: String?
}

extension ProxyNode {
    var isAccountMetadata: Bool {
        ["剩余流量", "套餐到期", "到期时间", "长期有效"].contains { name.contains($0) }
    }

    var isSelectableProxy: Bool { supported && !isAccountMetadata }

    var regionLabel: String {
        if isAccountMetadata { return "账户信息" }
        let value = name.lowercased()
        let mappings: [(String, [String])] = [
            ("香港", ["香港", "hong kong", "🇭🇰", " hk"]),
            ("台湾", ["台湾", "taiwan", "🇹🇼", " tw"]),
            ("新加坡", ["新加坡", "singapore", "🇸🇬", " sg"]),
            ("日本", ["日本", "japan", "🇯🇵", " jp"]),
            ("美国", ["美国", "united states", "usa", "🇺🇸", " us"]),
            ("韩国", ["韩国", "korea", "🇰🇷", " kr"]),
            ("英国", ["英国", "united kingdom", "🇬🇧", " uk"]),
            ("德国", ["德国", "germany", "🇩🇪", " de"]),
            ("菲律宾", ["菲律宾", "philippines", "🇵🇭", " ph"]),
            ("加拿大", ["加拿大", "canada", "🇨🇦", " ca"]),
            ("澳大利亚", ["澳大利亚", "澳洲", "australia", "🇦🇺", " au"]),
            ("法国", ["法国", "france", "🇫🇷", " fr"]),
            ("印度", ["印度", "india", "🇮🇳", " in"]),
            ("荷兰", ["荷兰", "netherlands", "🇳🇱", " nl"])
        ]
        return mappings.first { mapping in
            mapping.1.contains { value.contains($0) }
        }?.0 ?? "其他"
    }
}

struct SubscriptionProfile: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var url: String
    var updatedAt: Date?
    var nodeIDs: [String]
    var lastError: String?
}

/// The previous values changed through `networksetup`, so disabling Zhilian can
/// restore a user's own proxy configuration instead of simply turning it off.
struct SystemProxyEndpoint: Codable, Hashable {
    var enabled: Bool
    var server: String
    var port: Int
}

struct SystemProxyBackup: Codable, Hashable {
    var service: String
    var web: SystemProxyEndpoint
    var secureWeb: SystemProxyEndpoint
    /// Optional for backward compatibility with settings written before
    /// Zhilian started managing the macOS SOCKS proxy as well.
    var socks: SystemProxyEndpoint?
}

struct RoutingRule: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var kind: RuleKind
    var value: String
    var action: RouteAction
    var enabled: Bool
    var builtIn: Bool
}

struct ConnectionRecord: Identifiable, Hashable, Sendable {
    var id = UUID()
    var host: String
    var port: Int
    var category: String
    var action: RouteAction
    var rule: String
    var node: String?
    var startedAt = Date()
    var endedAt: Date?
    var uploaded: Int64 = 0
    var downloaded: Int64 = 0
    var status = "活动"
}

/// A point-in-time view returned by Mihomo's authenticated controller API.
/// Keeping it independent of SwiftUI makes the parsing straightforward to test.
struct CoreConnectionSnapshot: Sendable {
    var uploadTotal: Int64
    var downloadTotal: Int64
    var memory: Int64
    var connections: [ConnectionRecord]
}

struct TrafficSample: Identifiable, Hashable, Sendable {
    var id = UUID()
    var date = Date()
    var upload: Int64
    var download: Int64
}

struct PersistedConfig: Codable {
    var mode: ProxyMode = .rule
    var proxyEnabled = true
    var selectedNodeID: String?
    var proxyPort = 7897
    var nodes: [ProxyNode] = []
    var subscriptions: [SubscriptionProfile] = []
    var customRules: [RoutingRule] = []
    var latencyTestTarget: LatencyTestTarget = .google204
    var latencyTimeoutMilliseconds = 2_000
    var systemProxyEnabled = false
    var systemProxyBackups: [SystemProxyBackup] = []
    var autoConnectOnLaunch = false

    // Per-app routing through the Tokyo SSH tunnel. Defaults keep existing
    // installs unchanged; decodeIfPresent below preserves older config files.
    var tunnelEnabled = false
    var tunnelSSHHost = "tokyo-main"
    var tunnelLocalPort = 20_900
    var tunEnabled = false
    var appRoutingEnabled = false
    var selectedAppExecutables: [String] = []

    // Config files written by older versions have no system-proxy keys. Using
    // decodeIfPresent preserves those subscriptions and nodes during upgrades.
    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        mode = try values.decodeIfPresent(ProxyMode.self, forKey: .mode) ?? .rule
        proxyEnabled = try values.decodeIfPresent(Bool.self, forKey: .proxyEnabled) ?? true
        selectedNodeID = try values.decodeIfPresent(String.self, forKey: .selectedNodeID)
        proxyPort = try values.decodeIfPresent(Int.self, forKey: .proxyPort) ?? 7897
        nodes = try values.decodeIfPresent([ProxyNode].self, forKey: .nodes) ?? []
        subscriptions = try values.decodeIfPresent([SubscriptionProfile].self, forKey: .subscriptions) ?? []
        customRules = try values.decodeIfPresent([RoutingRule].self, forKey: .customRules) ?? []
        latencyTestTarget = try values.decodeIfPresent(LatencyTestTarget.self, forKey: .latencyTestTarget) ?? .google204
        let savedLatencyTimeout = try values.decodeIfPresent(Int.self, forKey: .latencyTimeoutMilliseconds) ?? 2_000
        latencyTimeoutMilliseconds = min(5_000, max(2_000, savedLatencyTimeout))
        systemProxyEnabled = try values.decodeIfPresent(Bool.self, forKey: .systemProxyEnabled) ?? false
        systemProxyBackups = try values.decodeIfPresent([SystemProxyBackup].self, forKey: .systemProxyBackups) ?? []
        autoConnectOnLaunch = try values.decodeIfPresent(Bool.self, forKey: .autoConnectOnLaunch)
            ?? (proxyEnabled && systemProxyEnabled)
        tunnelEnabled = try values.decodeIfPresent(Bool.self, forKey: .tunnelEnabled) ?? false
        tunnelSSHHost = try values.decodeIfPresent(String.self, forKey: .tunnelSSHHost) ?? "tokyo-main"
        tunnelLocalPort = try values.decodeIfPresent(Int.self, forKey: .tunnelLocalPort) ?? 20_900
        tunEnabled = try values.decodeIfPresent(Bool.self, forKey: .tunEnabled) ?? false
        appRoutingEnabled = try values.decodeIfPresent(Bool.self, forKey: .appRoutingEnabled) ?? false
        selectedAppExecutables = try values.decodeIfPresent([String].self, forKey: .selectedAppExecutables) ?? []
    }
}

extension RoutingRule {
    static let builtIns: [RoutingRule] = [
        .init(id: "builtin-private", name: "局域网与本机", kind: .privateNetwork, value: "", action: .direct, enabled: true, builtIn: true),
        .init(id: "builtin-cn-domain", name: "中国域名", kind: .suffix, value: ".cn", action: .direct, enabled: true, builtIn: true),
        .init(id: "builtin-domestic", name: "国内常用服务", kind: .category, value: "domestic", action: .direct, enabled: true, builtIn: true),
        .init(id: "builtin-ai", name: "AI 服务", kind: .category, value: "ai", action: .proxy, enabled: true, builtIn: true),
        .init(id: "builtin-streaming", name: "国际流媒体", kind: .category, value: "streaming", action: .proxy, enabled: true, builtIn: true),
        .init(id: "builtin-social", name: "国际社交", kind: .category, value: "social", action: .proxy, enabled: true, builtIn: true),
        .init(id: "builtin-cn-ip", name: "中国服务器 IP", kind: .geoIP, value: "CN", action: .direct, enabled: true, builtIn: true),
        .init(id: "builtin-overseas-ip", name: "境外服务器 IP", kind: .geoIP, value: "OVERSEAS", action: .proxy, enabled: true, builtIn: true),
        .init(id: "builtin-final", name: "其他国际流量", kind: .match, value: "*", action: .proxy, enabled: true, builtIn: true)
    ]
}
