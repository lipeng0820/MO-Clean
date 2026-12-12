import Foundation
import Network
import AppKit

/// Strictly loopback-only (`127.0.0.1`) HTTP test harness server & self-contained Liquid Glass Web UI
/// for live visual QA of MO-Clean's states (Two-Tier Auto-Update UI, Antigravity ACP states,
/// navigation tabs, sidebar collapse, and 8-language layout verification).
///
/// Inactive by default in normal app launches; only starts when explicitly activated via
/// `--test-mode` / `MO_TEST_MODE=1` or the developer menu toggle (`⌥⌘T`).
@MainActor
public final class MOTestHarnessServer {
    public let port: UInt16
    private weak var appState: MOAppState?
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "com.mo.testharness.http", qos: .userInitiated)

    public init(port: UInt16 = 19820, appState: MOAppState) {
        self.port = port
        self.appState = appState
    }

    public func start() throws {
        stop()
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.requiredLocalEndpoint = .hostPort(
            host: .ipv4(.loopback),
            port: NWEndpoint.Port(rawValue: port) ?? 19820
        )

        let l = try NWListener(using: params)
        l.newConnectionHandler = { [weak self] conn in
            self?.handleConnection(conn)
        }
        l.start(queue: queue)
        self.listener = l
    }

    public func stop() {
        listener?.cancel()
        listener = nil
    }

    // MARK: - Minimal HTTP/1.1 Loopback Parser

    private nonisolated func handleConnection(_ conn: NWConnection) {
        conn.start(queue: queue)
        receiveRequest(on: conn, accumulated: Data())
    }

    private nonisolated func receiveRequest(on conn: NWConnection, accumulated: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else {
                conn.cancel()
                return
            }
            if error != nil {
                conn.cancel()
                return
            }
            var buf = accumulated
            if let data { buf.append(data) }

            // Check if HTTP headers are complete
            let sep = Data([0x0D, 0x0A, 0x0D, 0x0A])
            guard let headerEndRange = buf.range(of: sep) else {
                if isComplete || buf.count > 128 * 1024 {
                    conn.cancel()
                } else {
                    self.receiveRequest(on: conn, accumulated: buf)
                }
                return
            }

            let headerData = buf[..<headerEndRange.lowerBound]
            let bodyStart = headerEndRange.upperBound
            let headerText = String(decoding: headerData, as: UTF8.self)
            let lines = headerText.components(separatedBy: "\r\n")
            guard let requestLine = lines.first else {
                conn.cancel()
                return
            }

            var contentLength = 0
            for line in lines.dropFirst() {
                if line.lowercased().hasPrefix("content-length:") {
                    let val = line.dropFirst("content-length:".count).trimmingCharacters(in: .whitespaces)
                    contentLength = Int(val) ?? 0
                }
            }

            let currentBodyLen = buf.count - bodyStart
            if currentBodyLen < contentLength && !isComplete {
                self.receiveRequest(on: conn, accumulated: buf)
                return
            }

            let bodyData = currentBodyLen > 0 ? Data(buf[bodyStart..<min(buf.count, bodyStart + max(contentLength, currentBodyLen))]) : Data()
            let parts = requestLine.split(separator: " ")
            let method = parts.count > 0 ? String(parts[0]) : "GET"
            let rawPath = parts.count > 1 ? String(parts[1]) : "/"
            let path = rawPath.split(separator: "?").first.map(String.init) ?? "/"

            Task { @MainActor in
                let (status, contentType, respBody) = await self.routeRequest(method: method, path: path, body: bodyData)
                self.sendHTTPResponse(on: conn, status: status, contentType: contentType, body: respBody)
            }
        }
    }

    private nonisolated func sendHTTPResponse(on conn: NWConnection, status: String, contentType: String, body: Data) {
        let headers = """
        HTTP/1.1 \(status)\r
        Content-Type: \(contentType)\r
        Content-Length: \(body.count)\r
        Cache-Control: no-store\r
        Connection: close\r
        \r\n
        """
        var packet = Data(headers.utf8)
        packet.append(body)
        conn.send(content: packet, completion: .contentProcessed { _ in
            conn.cancel()
        })
    }

    // MARK: - Route Dispatch (MainActor)

    private func routeRequest(method: String, path: String, body: Data) async -> (String, String, Data) {
        if method == "GET" && (path == "/" || path == "/index.html") {
            let html = Self.renderWebPanelHTML(port: port)
            return ("200 OK", "text/html; charset=utf-8", Data(html.utf8))
        }

        if method == "GET" && path == "/api/state" {
            let json = currentStateJSON()
            return ("200 OK", "application/json; charset=utf-8", json)
        }

        if method == "POST" && path == "/api/reset" {
            appState?.resetAllTestMocks()
            return ("200 OK", "application/json; charset=utf-8", currentStateJSON())
        }

        if method == "POST" && path == "/api/mock" {
            if let obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
               let action = obj["action"] as? String {
                await applyMockAction(action, payload: obj)
                return ("200 OK", "application/json; charset=utf-8", currentStateJSON())
            }
            return ("400 Bad Request", "application/json; charset=utf-8", Data("{\"error\":\"invalid payload\"}".utf8))
        }

        return ("404 Not Found", "text/plain; charset=utf-8", Data("Not Found".utf8))
    }

    private func applyMockAction(_ action: String, payload: [String: Any]) async {
        guard let state = appState else { return }
        // Bring MO window gently to visible state if user hasn't finished intro
        if !state.hasCompletedIntroVideo {
            state.hasCompletedIntroVideo = true
        }

        switch action {
        // --- Two-Tier Auto-Update Scenarios ---
        case "update_none":
            state.updater.applyMockUpdateState(versionsBehind: 0)
        case "update_tier1":
            state.updater.applyMockUpdateState(versionsBehind: 1, latestVersion: "1.2.1", resetDismissed: true)
        case "update_tier2_2":
            state.updater.applyMockUpdateState(versionsBehind: 2, latestVersion: "1.2.2", resetDismissed: true)
        case "update_tier2_3":
            state.updater.applyMockUpdateState(versionsBehind: 3, latestVersion: "1.3.0", resetDismissed: true)
        case "update_dismiss_bubble":
            state.updater.dismissTier2Bubble()
        case "update_reset_dismissed":
            state.updater.resetDismissedBubbleMemory()
        case "update_sheet_downloading":
            state.updater.applyMockUpdateState(versionsBehind: 2, latestVersion: "1.2.1", phaseKind: "downloading")
        case "update_sheet_verifying":
            state.updater.applyMockUpdateState(versionsBehind: 2, latestVersion: "1.2.1", phaseKind: "verifying")
        case "update_sheet_failed":
            state.updater.applyMockUpdateState(versionsBehind: 2, latestVersion: "1.2.1", phaseKind: "failed")
        case "update_sheet_close":
            state.updater.showUpdateSheet = false

        // --- Antigravity ACP Scenarios ---
        case "agy_live":
            state.isAntigravityMocked = false
            await state.refreshAntigravityStatus(force: true)
        case "agy_ready_inactive":
            state.selectedSection = .aiForensics
            state.isAntigravityMocked = true
            state.selectAIModeAPI()
            state.antigravityStatus = .ready(
                AntigravityReadyInfo(
                    binaryPath: "/Users/demo/.local/bin/agy",
                    serverVersion: "1.5.30",
                    tierName: "Google AI Pro",
                    availableModels: ["gemini-4-neon", "gemini-4-carbon", "gemini-4-hydrogen", "claude-opus-5-5"],
                    gemini5hRemainingPercent: 96,
                    geminiWeeklyRemainingPercent: 99
                )
            )
        case "agy_ready_active":
            state.selectedSection = .aiForensics
            state.isAntigravityMocked = true
            let info = AntigravityReadyInfo(
                binaryPath: "/Users/demo/.local/bin/agy",
                serverVersion: "1.5.30",
                tierName: "Google AI Pro",
                availableModels: ["gemini-4-neon", "gemini-4-carbon", "gemini-4-hydrogen", "claude-opus-5-5"],
                gemini5hRemainingPercent: 96,
                geminiWeeklyRemainingPercent: 99
            )
            state.antigravityStatus = .ready(info)
            state.switchLLMProvider(to: .antigravityACP)
            state.llmConfig.model = "gemini-4-neon"
            state.llmConfig.reasoningEffort = .extraHigh
            state.fetchedModels = info.availableModels
            state.verifiedConnectionSignature = state.connectionSignature(apiKey: "")
            state.aiConnectionStatus = "✓ 已通过官方 ACP 接入 Antigravity（Google AI Pro · gemini-4-neon · Extra High ★）"
        case "agy_ready_low_quota":
            state.selectedSection = .aiForensics
            state.isAntigravityMocked = true
            let info = AntigravityReadyInfo(
                binaryPath: "/Users/demo/.local/bin/agy",
                serverVersion: "1.5.30",
                tierName: "Antigravity Free",
                availableModels: ["gemini-4-neon", "gemini-4-carbon", "gemini-4-hydrogen"],
                gemini5hRemainingPercent: 18,
                geminiWeeklyRemainingPercent: 24
            )
            state.antigravityStatus = .ready(info)
            state.switchLLMProvider(to: .antigravityACP)
            state.llmConfig.model = "gemini-4-neon"
            state.fetchedModels = info.availableModels
        case "agy_not_authenticated":
            state.selectedSection = .aiForensics
            state.isAntigravityMocked = true
            state.switchLLMProvider(to: .antigravityACP)
            state.antigravityStatus = .notAuthenticated(binaryPath: "/Users/demo/.local/bin/agy", serverVersion: "1.5.30")
            state.aiConnectionStatus = nil
        case "agy_not_installed":
            state.selectedSection = .aiForensics
            state.isAntigravityMocked = true
            state.switchLLMProvider(to: .antigravityACP)
            state.antigravityStatus = .notInstalled
            state.aiConnectionStatus = nil
        case "agy_connecting":
            state.selectedSection = .aiForensics
            state.isAntigravityMocked = true
            state.switchLLMProvider(to: .antigravityACP)
            state.antigravityStatus = .connecting(binaryPath: "/Users/demo/.local/bin/agy")
        case "agy_error":
            state.selectedSection = .aiForensics
            state.isAntigravityMocked = true
            state.switchLLMProvider(to: .antigravityACP)
            state.antigravityStatus = .error(
                binaryPath: "/Users/demo/.local/bin/agy",
                message: "ACP 握手超时（模拟错误态：本地 agy 语言服务器未响应）"
            )

        // --- Navigation, Sidebar & Language ---
        case "nav":
            if let secRaw = payload["section"] as? String,
               let sec = MOSection(rawValue: secRaw) {
                state.selectedSection = sec
            }
        case "toggle_sidebar":
            state.isSidebarVisible.toggle()
        case "language":
            if let langRaw = payload["code"] as? String,
               let lang = AppLanguage(rawValue: langRaw) {
                LocalizationManager.shared.language = lang
            }
        case "focus_app":
            NSApp.activate(ignoringOtherApps: true)
        default:
            break
        }
    }

    private func currentStateJSON() -> Data {
        guard let state = appState else {
            return Data("{}".utf8)
        }
        let payload: [String: Any] = [
            "appVersion": state.updater.currentVersion,
            "isTestModeActive": state.isTestModeActive,
            "selectedSection": state.selectedSection.rawValue,
            "isSidebarVisible": state.isSidebarVisible,
            "language": LocalizationManager.shared.language.rawValue,
            "updater": [
                "reminderTier": state.updater.reminderTier.rawValue,
                "versionsBehindCount": state.updater.versionsBehindCount,
                "latestVersion": state.updater.availableRelease?.version ?? NSNull(),
                "dismissedBubbleVersion": state.updater.dismissedBubbleVersion,
                "showUpdateSheet": state.updater.showUpdateSheet,
                "isMockOverrideActive": state.updater.isMockOverrideActive
            ],
            "ai": [
                "provider": state.llmConfig.provider.rawValue,
                "model": state.llmConfig.model,
                "reasoningEffort": state.llmConfig.reasoningEffort.rawValue,
                "antigravityStatus": state.antigravityStatus.statusKey,
                "isAntigravityMocked": state.isAntigravityMocked,
                "isAIConfiguredForIPhone": state.isAIConfiguredForIPhone
            ]
        ]
        return (try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])) ?? Data("{}".utf8)
    }

    // MARK: - Self-Contained Liquid Glass Web Test Panel HTML

    private static func renderWebPanelHTML(port: UInt16) -> String {
        """
        <!DOCTYPE html>
        <html lang="zh-Hans">
        <head>
          <meta charset="utf-8" />
          <meta name="viewport" content="width=device-width, initial-scale=1.0" />
          <title>MO-Clean 本地测试控制台 · Test Mode (:\(port))</title>
          <style>
            :root {
              --bg: #0a101b;
              --card: rgba(22, 31, 48, 0.78);
              --border: rgba(255, 255, 255, 0.11);
              --text: #eef4ff;
              --sub: #9ab0cc;
              --emerald: #1fc48e;
              --sky: #2ba5f4;
              --gold: #f5b324;
              --coral: #e9535c;
            }
            @media (prefers-color-scheme: light) {
              :root {
                --bg: #eef4fb;
                --card: rgba(255, 255, 255, 0.86);
                --border: rgba(15, 36, 78, 0.10);
                --text: #0f1d34;
                --sub: #536682;
              }
            }
            * { box-sizing: border-box; }
            body {
              margin: 0;
              font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", sans-serif;
              background:
                radial-gradient(800px 420px at 12% 0%, rgba(31, 196, 142, 0.16), transparent 65%),
                radial-gradient(760px 440px at 88% 6%, rgba(43, 165, 244, 0.16), transparent 65%),
                var(--bg);
              color: var(--text);
              min-height: 100vh;
              padding: 26px 20px 56px;
            }
            .wrap { max-width: 1060px; margin: 0 auto; }
            .hero {
              display: flex; align-items: center; justify-content: space-between; flex-wrap: wrap; gap: 14px;
              padding: 18px 22px; border-radius: 18px; background: var(--card); border: 1px solid var(--border);
              backdrop-filter: blur(18px); margin-bottom: 18px;
            }
            .hero h1 { margin: 0; font-size: 20px; display: flex; align-items: center; gap: 10px; }
            .pill {
              font-size: 11px; font-weight: 700; padding: 3px 10px; border-radius: 999px;
              background: rgba(31, 196, 142, 0.18); color: var(--emerald); font-family: "SF Mono", monospace;
            }
            .hero p { margin: 4px 0 0; font-size: 12.5px; color: var(--sub); }
            .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(460px, 1fr)); gap: 16px; }
            .card {
              padding: 18px 20px; border-radius: 18px; background: var(--card); border: 1px solid var(--border);
              backdrop-filter: blur(16px);
            }
            .card h2 { margin: 0 0 4px; font-size: 15px; display: flex; align-items: center; gap: 8px; }
            .card .desc { margin: 0 0 14px; font-size: 12px; color: var(--sub); }
            .btn-grid { display: flex; flex-wrap: wrap; gap: 8px; }
            button {
              appearance: none; border: 1px solid var(--border); background: rgba(128, 148, 180, 0.10);
              color: var(--text); font-size: 12px; font-weight: 600; padding: 8px 12px; border-radius: 10px;
              cursor: pointer; transition: all 0.15s ease;
            }
            button:hover { transform: translateY(-1px); border-color: var(--sky); background: rgba(43, 165, 244, 0.16); }
            button.emerald { border-color: rgba(31, 196, 142, 0.45); background: rgba(31, 196, 142, 0.14); color: var(--emerald); }
            button.gold { border-color: rgba(245, 179, 36, 0.48); background: rgba(245, 179, 36, 0.15); color: var(--gold); }
            button.coral { border-color: rgba(233, 83, 92, 0.45); background: rgba(233, 83, 92, 0.14); color: var(--coral); }
            button.primary { background: linear-gradient(135deg, #10b99e, #2e6bff); border: none; color: #fff; }
            .section-label { font-size: 11px; font-weight: 700; color: var(--sub); text-transform: uppercase; letter-spacing: 0.05em; margin: 12px 0 6px; }
            .status-bar { display: flex; flex-wrap: wrap; gap: 8px; margin-bottom: 16px; }
            .kv {
              padding: 7px 11px; border-radius: 10px; background: var(--card); border: 1px solid var(--border);
              font-size: 11.5px; font-family: "SF Mono", monospace;
            }
            .kv span { color: var(--sub); margin-right: 6px; }
            pre {
              margin: 8px 0 0; padding: 12px; border-radius: 12px; background: rgba(0,0,0,0.22);
              border: 1px solid var(--border); font-size: 11.5px; line-height: 1.5;
              font-family: "SF Mono", Menlo, monospace; overflow-x: auto; max-height: 240px;
            }
            #toast {
              position: fixed; right: 20px; bottom: 20px; padding: 9px 14px; border-radius: 12px;
              background: linear-gradient(135deg, #10b99e, #2e6bff); color: #fff; font-size: 12px; font-weight: 600;
              opacity: 0; transform: translateY(8px); transition: all 0.2s ease; pointer-events: none;
              box-shadow: 0 10px 28px rgba(0,0,0,0.32);
            }
            #toast.show { opacity: 1; transform: translateY(0); }
          </style>
        </head>
        <body>
          <div class="wrap">
            <div class="hero">
              <div>
                <h1>🧪 MO-Clean 本地测试面板 <span class="pill">127.0.0.1:\(port)</span></h1>
                <p>实时向运行中的 MO.app 注入 Mock 状态，零风险验收两级自动更新 UI、Antigravity ACP 接入态与 8 国语言排版。</p>
              </div>
              <div class="btn-grid">
                <button class="primary" onclick="send('focus_app')">置顶 MO 窗口</button>
                <button class="coral" onclick="resetAll()">↺ 还原全部真实状态</button>
              </div>
            </div>

            <div class="status-bar" id="live-badges"></div>

            <div class="grid">
              <div class="card">
                <h2>✨ 1. 两级启动自动更新 UI 模拟</h2>
                <p class="desc">观察 MO 窗口左下角高亮胶囊（第一级）与向上锚定液态玻璃气泡（第二级，绝不遮挡主工作区）。</p>
                <div class="section-label">提示级别切换</div>
                <div class="btn-grid">
                  <button onclick="send('update_none')">已是最新 (0 落后)</button>
                  <button class="emerald" onclick="send('update_tier1')">第一级 · 落后 1 版 (v1.2.1 高亮胶囊)</button>
                  <button class="gold" onclick="send('update_tier2_2')">第二级 · 落后 2 版 (v1.2.2 气泡)</button>
                  <button class="gold" onclick="send('update_tier2_3')">第二级 · 落后 3 版 (v1.3.0 气泡)</button>
                </div>
                <div class="section-label">克制记忆与退让测试</div>
                <div class="btn-grid">
                  <button onclick="send('update_dismiss_bubble')">模拟点「稍后提醒」关闭气泡</button>
                  <button onclick="send('update_reset_dismissed')">清除忽略记忆（重现二级气泡）</button>
                  <button onclick="send('toggle_sidebar')">收起/展开侧边栏（验气泡跟随）</button>
                </div>
                <div class="section-label">更新弹窗 Sheet 态预览</div>
                <div class="btn-grid">
                  <button onclick="send('update_sheet_downloading')">下载中 (42%)</button>
                  <button onclick="send('update_sheet_verifying')">校验签名中</button>
                  <button class="coral" onclick="send('update_sheet_failed')">网络限流失败 (403)</button>
                  <button onclick="send('update_sheet_close')">关闭弹窗</button>
                </div>
              </div>

              <div class="card">
                <h2>⚡ 2. Antigravity 官方 ACP 接入态模拟</h2>
                <p class="desc">自动跳转至「AI 辅助诊断」页，实时预览本机已登录、未登录、未安装、低额度与错误恢复交互。</p>
                <div class="section-label">Mock 状态切换</div>
                <div class="btn-grid">
                  <button class="emerald" onclick="send('agy_ready_inactive')">已登录 · 待一键接入 (Pro)</button>
                  <button class="primary" onclick="send('agy_ready_active')">已一键接入 · Gemini 4 Neon (XHigh)</button>
                  <button class="gold" onclick="send('agy_ready_low_quota')">已接入 · 低配额提示 (5h 18%)</button>
                  <button class="gold" onclick="send('agy_not_authenticated')">已安装但未登录 (agy login 引导)</button>
                  <button onclick="send('agy_not_installed')">本机未安装 agy CLI</button>
                  <button onclick="send('agy_connecting')">ACP 握手中 (Loading)</button>
                  <button class="coral" onclick="send('agy_error')">ACP 握手失败 (Error)</button>
                </div>
                <div class="section-label">真实环境恢复</div>
                <div class="btn-grid">
                  <button class="emerald" onclick="send('agy_live')">🔌 恢复真实本机 agy acp 探测</button>
                </div>
              </div>

              <div class="card">
                <h2>🧭 3. 页面导航与 8 国语言排版快切</h2>
                <p class="desc">一键切换业务页面与 8 国语言，检查底部胶囊与「Powered by EZmodel」留白和文本溢出。</p>
                <div class="section-label">跳转页面</div>
                <div class="btn-grid">
                  <button onclick="send('nav', {section:'aiForensics'})">AI 辅助诊断</button>
                  <button onclick="send('nav', {section:'iphoneCare'})">iPhone 体检</button>
                  <button onclick="send('nav', {section:'onboarding'})">首次引导与授权</button>
                  <button onclick="send('nav', {section:'overview'})">体检总览</button>
                  <button onclick="send('nav', {section:'fileCleaner'})">文件清理</button>
                  <button onclick="send('nav', {section:'workbench'})">安全干预工作台</button>
                </div>
                <div class="section-label">语言热切换</div>
                <div class="btn-grid">
                  <button onclick="send('language', {code:'zh-Hans'})">简体中文</button>
                  <button onclick="send('language', {code:'en'})">English</button>
                  <button onclick="send('language', {code:'ja'})">日本語</button>
                  <button onclick="send('language', {code:'fr'})">Français</button>
                  <button onclick="send('language', {code:'de'})">Deutsch</button>
                  <button onclick="send('language', {code:'es'})">Español</button>
                  <button onclick="send('language', {code:'ko'})">한국어</button>
                  <button onclick="send('language', {code:'ru'})">Русский</button>
                </div>
              </div>

              <div class="card">
                <h2>📡 4. 实时状态遥测（Live MOAppState）</h2>
                <p class="desc">每秒自动同步运行中 MO.app 的真实状态快照。</p>
                <pre id="state-json">Loading...</pre>
              </div>
            </div>
          </div>
          <div id="toast"></div>
          <script>
            function toast(msg) {
              const el = document.getElementById('toast');
              el.textContent = msg;
              el.classList.add('show');
              clearTimeout(window._t);
              window._t = setTimeout(() => el.classList.remove('show'), 1800);
            }
            function renderState(st) {
              document.getElementById('state-json').textContent = JSON.stringify(st, null, 2);
              const u = st.updater || {};
              const a = st.ai || {};
              document.getElementById('live-badges').innerHTML = `
                <div class="kv"><span>当前版本</span>v${st.appVersion || '-'}</div>
                <div class="kv"><span>更新提醒级别</span>${u.reminderTier || 'none'} (落后 ${u.versionsBehindCount || 0} 版)</div>
                <div class="kv"><span>AI Provider</span>${a.provider || '-'} · ${a.model || '-'}</div>
                <div class="kv"><span>Antigravity ACP</span>${a.antigravityStatus || 'unknown'}</div>
                <div class="kv"><span>页面 / 语言</span>${st.selectedSection || '-'} / ${st.language || '-'}</div>
              `;
            }
            async function refresh() {
              try {
                const r = await fetch('/api/state');
                renderState(await r.json());
              } catch (e) {}
            }
            async function send(action, extra = {}) {
              const r = await fetch('/api/mock', {
                method: 'POST',
                headers: {'Content-Type': 'application/json'},
                body: JSON.stringify({action, ...extra})
              });
              renderState(await r.json());
              toast('✓ 已应用状态：' + action);
            }
            async function resetAll() {
              const r = await fetch('/api/reset', {method: 'POST'});
              renderState(await r.json());
              toast('↺ 已还原全部真实状态');
            }
            refresh();
            setInterval(refresh, 1500);
          </script>
        </body>
        </html>
        """
    }
}
