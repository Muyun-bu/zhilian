# 智连

智连是一款面向 Apple Silicon Mac 的原生 macOS 智能代理客户端。当前正式实现位于 [`native/`](native/)，使用 SwiftUI、Foundation 和内嵌 Mihomo 核心，提供本地 HTTP 代理、订阅管理、节点选择/测速、连接面板与国内/境外自动分流。

> 版本：0.6.4 · 最低系统：macOS 13 · 架构：Apple Silicon（arm64）

## 功能

- **订阅解析**：可添加任意数量的订阅并同时加载；支持 Clash YAML、JSON 与 Base64 URI 列表，请求时使用 ClashMeta User-Agent 获取完整节点列表。
- **协议支持**：AnyTLS、Shadowsocks、HTTP、SOCKS5、VMess、VLESS、Trojan、Hysteria2、TUIC、WireGuard（实际隧道由 Mihomo 支持）。
- **节点管理**：按地区和协议分组显示卡片，点击卡片切换节点；一键测速以 8 路并发快速探测，单独测速使用 3 次中位数复测。
- **智能分流**：先按域名类别识别，再按目标服务器 IP 判断中国大陆/境外；国内默认直连，境外默认经代理。
- **网络面板**：读取 Mihomo 的真实连接快照，显示目标、类别、路线、流量和连接状态。
- **统一连接**：一个主按钮同时启动核心和系统代理；断开前恢复原有 HTTP、HTTPS 与 SOCKS 设置。
- **彻底卸载**：设置页可先恢复系统网络，再永久删除订阅、配置、缓存和日志，将应用移入废纸篓并清除启动台记录。
- **本机安全**：本地 HTTP 代理、SOCKS 核心和控制接口均绑定 `127.0.0.1`。

## 构建

在 Apple Silicon Mac 上执行：

```bash
cd native
./scripts/build_native.sh
```

构建会在临时目录中组装应用，完成后自动清理 `.app` 暂存副本，并将以下文件写入仓库上级目录的 `outputs/`，避免开发构建被 macOS 启动台误认为另一份已安装应用：

- `智连-0.6.4.dmg`
- `智连-0.6.4-macOS.zip`

脚本会临时进行 ad-hoc 签名，适合本机测试。公开发布前请使用 Apple Developer ID 签名并完成 Apple 公证。

## 测试

基础静态检查：

```bash
xcrun swiftc -typecheck -target arm64-apple-macosx13.0 \
  -sdk "$(xcrun --sdk macosx --show-sdk-path)" native/Sources/*.swift
```

仓库提供核心模拟测试、本地 HTTP 代理烟雾测试，以及可在本机传入缓存订阅文件执行的端到端测试，位于 [`native/Tests/`](native/Tests/)。测试订阅地址、令牌、缓存文件和运行日志均不应提交。

## 仓库结构

```text
native/
  Sources/       当前原生 macOS 应用源码
  Resources/     图标、中国 IP 段、Mihomo 核心与许可证
  Tests/         单元、烟雾与端到端测试
  scripts/       图标、IP 数据与 DMG 构建脚本
app/             早期 WebView/Ruby 原型，保留作历史参考
packaging/       早期原型的打包脚本
```

## 重要说明

- 本项目默认接管 macOS HTTP、HTTPS 与 SOCKS 系统代理，不是 TUN/Network Extension 实现；完全不遵循系统代理的应用、UDP/QUIC 流量不在当前版本的接管范围内。
- 请勿提交订阅链接、令牌、`~/Library/Application Support/ZhilianNative/` 中的运行数据或任何真实配置文件。
- 内嵌 Mihomo 二进制的许可文本位于 [`native/Resources/Core/LICENSE-MIHOMO.txt`](native/Resources/Core/LICENSE-MIHOMO.txt)。

## 已知兼容性

### 订阅必须允许任意明文加载（ATS）

订阅地址由用户填写，可能是任意公网 `http://` 主机（自建节点、3x-ui 面板等场景很常见）。`Info.plist` 必须包含：

```xml
<key>NSAppTransportSecurity</key>
<dict><key>NSAllowsArbitraryLoads</key><true/></dict>
```

**不要同时添加 `NSAllowsLocalNetworking`**。macOS 10.12+ / iOS 10+ 上，只要该键存在，`NSAllowsArbitraryLoads` 就会被系统忽略，公网 http 订阅仍然返回 `NSURLErrorCode = -1022`，而且报错发生在请求发出之前，服务端日志里看不到任何记录。

### Reality 与服务端 Xray 版本

内嵌 Mihomo（实测 v1.19.29 与 v1.19.34）与 **Xray 26.x** 的 Reality 服务端握手不兼容，现象是内核日志持续输出：

```
REALITY authentication failed
```

同一套密钥、同一份配置下，更换 `client-fingerprint`（chrome / firefox / safari / ios / random）与是否启用 `xtls-rprx-vision` 均无效；链路、防火墙、带宽都正常。对照测试结果：

| 服务端 Xray | Mihomo 结果 |
| --- | --- |
| 26.11.9 | ❌ REALITY authentication failed |
| 25.12.8 | ✅ 正常 |

因此 Reality 服务端建议锁定 **Xray v25.12.8**。升级到 26.x 前请先做一次真实链路回归测试；其它协议（Shadowsocks-2022、AnyTLS 等）不受此问题影响。
