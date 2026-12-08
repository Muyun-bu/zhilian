import SwiftUI

struct AppRoutingView: View {
    @EnvironmentObject private var model: AppModel
    @State private var search = ""

    private var filteredApps: [ScannedApp] {
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return model.installedApps }
        return model.installedApps.filter {
            $0.name.localizedCaseInsensitiveContains(text)
                || $0.bundleID.localizedCaseInsensitiveContains(text)
                || $0.executable.localizedCaseInsensitiveContains(text)
        }
    }

    private var tunnelColor: Color {
        switch model.tunnelStatus {
        case .connected: .green
        case .failed: .red
        case .starting, .reconnecting: .orange
        case .stopped: .secondary
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Header(title: "应用分流", subtitle: "勾选的 App 经东京服务器出口，其余保持现有分流规则")
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    statusCards
                    toggles
                    appList
                    footnote
                }
                .padding(24)
            }
        }
    }

    private var statusCards: some View {
        HStack(spacing: 14) {
            StatCard(title: "东京隧道", value: model.tunnelStatus.label, icon: "tunnel", color: tunnelColor)
            StatCard(title: "TUN 分流", value: model.config.tunEnabled ? "已启用" : "未启用",
                     icon: "network", color: model.config.tunEnabled ? .blue : .secondary)
            StatCard(title: "出口 IP", value: model.exitIP ?? "未测试", icon: "globe", color: .purple)
        }
    }

    private var toggles: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(
                get: { model.config.tunnelEnabled },
                set: { model.setTunnelEnabled($0) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("使用东京出口").font(.headline)
                    Text("建立到东京服务器的 SSH 加密隧道").font(.caption).foregroundStyle(.secondary)
                }
            }
            Toggle(isOn: Binding(
                get: { model.config.appRoutingEnabled },
                set: { model.setAppRouting($0) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("启用按应用分流").font(.headline)
                    Text("仅勾选的 App 走东京，其余保持原规则").font(.caption).foregroundStyle(.secondary)
                }
            }
            .disabled(!model.config.tunnelEnabled)
            Toggle(isOn: Binding(
                get: { model.config.tunEnabled },
                set: { model.setTunEnabled($0) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("启用 TUN 模式").font(.headline)
                    Text("接管全部流量以识别进程；需要管理员授权").font(.caption).foregroundStyle(.secondary)
                }
            }
            .disabled(!model.config.appRoutingEnabled)

            HStack {
                Button {
                    Task { await model.testExitIP() }
                } label: {
                    if model.testingExitIP {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("测试出口 IP", systemImage: "network")
                    }
                }
                .disabled(model.tunnelStatus != .connected)
                Text("预期出口：43.165.185.89")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.top, 4)
        }
        .padding(16)
        .background(.background.opacity(0.75), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(.quaternary) }
    }

    private var appList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("已安装应用（\(filteredApps.count)）").font(.headline)
            TextField("搜索名称 / Bundle ID / 进程名", text: $search)
                .textFieldStyle(.roundedBorder)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(filteredApps) { app in
                        HStack(spacing: 12) {
                            Image(nsImage: AppScanner.icon(for: app))
                                .resizable()
                                .frame(width: 32, height: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(app.name).font(.system(size: 13, weight: .medium))
                                HStack(spacing: 6) {
                                    Text(app.bundleID).font(.caption2).foregroundStyle(.secondary)
                                    Text("·").font(.caption2).foregroundStyle(.secondary)
                                    Text(app.executable).font(.caption2).foregroundStyle(.secondary)
                                }
                                .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            Text(app.architecture)
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 7).padding(.vertical, 3)
                                .background(Color.accentColor.opacity(0.12), in: Capsule())
                                .foregroundStyle(Color.accentColor)
                            Toggle("", isOn: Binding(
                                get: { model.config.selectedAppExecutables.contains(app.executable) },
                                set: { _ in model.toggleApp(app.executable) }
                            ))
                            .labelsHidden()
                            .toggleStyle(.checkbox)
                        }
                        .padding(.vertical, 7)
                        .padding(.horizontal, 6)
                        Divider()
                    }
                }
            }
            .frame(minHeight: 240, maxHeight: 380)
            .background(.background.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var footnote: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("• 启用 TUN 时会自动关闭系统代理，断开后恢复原设置；本地网段与 *.local 始终直连。")
            Text("• 进程名匹配基于应用的可执行文件；部分含辅助进程的 App 可能需要在日志核对后补充规则。")
            Text("• 东京出口只转发流量，不修改服务器上的任何服务配置。")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}
