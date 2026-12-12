import Foundation
import AppKit

// MARK: - Compliant Google Antigravity ACP Models

public struct AntigravityReadyInfo: Equatable, Sendable {
    public let binaryPath: String
    public let serverVersion: String
    public let tierName: String
    public let availableModels: [String]
    public let gemini5hRemainingPercent: Int?
    public let geminiWeeklyRemainingPercent: Int?
    public let checkedAt: Date

    public init(
        binaryPath: String,
        serverVersion: String,
        tierName: String,
        availableModels: [String],
        gemini5hRemainingPercent: Int?,
        geminiWeeklyRemainingPercent: Int?,
        checkedAt: Date = Date()
    ) {
        self.binaryPath = binaryPath
        self.serverVersion = serverVersion
        self.tierName = tierName
        self.availableModels = availableModels
        self.gemini5hRemainingPercent = gemini5hRemainingPercent
        self.geminiWeeklyRemainingPercent = geminiWeeklyRemainingPercent
        self.checkedAt = checkedAt
    }
}

public enum AntigravityConnectionStatus: Equatable, Sendable {
    case unknown
    case notInstalled
    case connecting(binaryPath: String)
    case notAuthenticated(binaryPath: String, serverVersion: String?)
    case ready(AntigravityReadyInfo)
    case error(binaryPath: String?, message: String)

    public var isReady: Bool {
        if case .ready = self { return true }
        return false
    }

    public var binaryPath: String? {
        switch self {
        case .unknown, .notInstalled: return nil
        case .connecting(let p): return p
        case .notAuthenticated(let p, _): return p
        case .ready(let info): return info.binaryPath
        case .error(let p, _): return p
        }
    }

    public var statusKey: String {
        switch self {
        case .unknown: return "unknown"
        case .notInstalled: return "not_installed"
        case .connecting: return "connecting"
        case .notAuthenticated: return "not_authenticated"
        case .ready: return "ready"
        case .error: return "error"
        }
    }
}

public enum AntigravityACPError: LocalizedError, Sendable {
    case cliNotFound
    case processStartFailed(String)
    case authenticationRequired
    case rpcError(Int, String)
    case timedOut(Int)
    case processTerminated
    case emptyResponse

    public var errorDescription: String? {
        switch self {
        case .cliNotFound:
            return "未检测到本机 Antigravity CLI（agy）。请先从 antigravity.google 安装并完成登录。"
        case .processStartFailed(let msg):
            return "无法启动本机 Antigravity ACP 服务：\(msg)"
        case .authenticationRequired:
            return "本机 Antigravity 尚未登录，请先点击「打开终端登录 (agy login)」完成官方登录。"
        case .rpcError(let code, let msg):
            return "Antigravity ACP 返回错误 (\(code))：\(msg)"
        case .timedOut(let sec):
            return "Antigravity ACP 响应超时（超过 \(sec) 秒），请重试或适当放宽超时上限。"
        case .processTerminated:
            return "本机 Antigravity ACP 进程意外退出，请重试连接。"
        case .emptyResponse:
            return "Antigravity 未返回有效回复内容。"
        }
    }
}

// MARK: - Compliant Official ACP Client (Zero OAuth Touch · Unmodified `agy acp --sandbox` · Plan Mode)

/// Communicates strictly with the user's locally installed, unmodified Google Antigravity CLI (`agy`)
/// over the official Agent Client Protocol (ACP) stdio JSON-RPC 2.0 interface.
///
/// Compliance & Safety Guarantees:
/// - Never reads, extracts, or transmits Antigravity OAuth tokens or credential files.
/// - Never patches `agy` or exposes it as an external proxy/gateway.
/// - Runs `agy acp --sandbox` inside an empty scratch directory with `mode = "plan"` (read-only),
///   and cancels any unexpected `session/request_permission` requests to guarantee read-only diagnostics.
public actor AntigravityACPClient {
    public static let shared = AntigravityACPClient()

    private var process: Process?
    private var stdinHandle: FileHandle?
    private var lineBuffer = LineStreamBuffer()
    private var nextRequestID: Int = 1
    private var isInitialized: Bool = false
    private var isAuthenticated: Bool = false
    private var activeBinaryPath: String?
    private var cachedServerVersion: String = ""
    private var cachedTierName: String = ""
    private var cachedModels: [String] = []
    private var idleShutdownTask: Task<Void, Never>?

    private init() {
        Task { @MainActor in
            _ = NotificationCenter.default.addObserver(
                forName: NSApplication.willTerminateNotification,
                object: nil,
                queue: .main
            ) { _ in
                Task { await AntigravityACPClient.shared.shutdown() }
            }
        }
    }

    // MARK: - Binary Discovery & Official Login Helper

    public nonisolated static func findAGYBinaryPath() -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var candidates: [String] = [
            "\(home)/.local/bin/agy",
            "\(home)/.antigravity/antigravity/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy",
            "/Applications/Antigravity.app/Contents/Resources/app/bin/agy"
        ]
        if let pathEnv = ProcessInfo.processInfo.environment["PATH"] {
            for dir in pathEnv.split(separator: ":") {
                let candidate = "\(dir)/agy"
                if !candidates.contains(candidate) {
                    candidates.append(candidate)
                }
            }
        }
        let fm = FileManager.default
        for path in candidates {
            if fm.isExecutableFile(atPath: path) {
                return path
            }
        }
        return nil
    }

    /// Launches macOS Terminal with the official `agy login` command so the user signs in directly
    /// with Google Antigravity; MO-Clean never sees or touches any credentials.
    @MainActor
    public static func launchOfficialTerminalLogin(binaryPath: String?) {
        let bin = binaryPath ?? findAGYBinaryPath() ?? "agy"
        let escapedBin = bin.replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "Terminal"
            activate
            do script "\\"\(escapedBin)\\" login"
        end tell
        """
        if let appleScript = NSAppleScript(source: script) {
            var err: NSDictionary?
            appleScript.executeAndReturnError(&err)
            if err == nil { return }
        }
        // Graceful fallback: open a temporary executable .command file
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mo_agy_login.command")
        let content = "#!/bin/zsh\n\"\(bin)\" login\n"
        if let _ = try? content.write(to: tmp, atomically: true, encoding: .utf8) {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tmp.path)
            NSWorkspace.shared.open(tmp)
        }
    }

    // MARK: - Probe & Authenticate (Read-Only, Zero Prompt Tokens Consumed)

    public func probeAndAuthenticate(timeout: TimeInterval = 20) async -> AntigravityConnectionStatus {
        guard let bin = Self.findAGYBinaryPath() else {
            await shutdown()
            return .notInstalled
        }

        do {
            try await ensureConnectedAndAuthenticated(binaryPath: bin, timeout: timeout)
            // Fetch live models via a clean read-only session/new (consumes 0 tokens)
            let sessionInfo = try await openCleanSession(
                systemPromptAppend: nil,
                timeout: timeout
            )
            if !sessionInfo.models.isEmpty {
                cachedModels = sessionInfo.models
            }
            if !sessionInfo.tierName.isEmpty {
                cachedTierName = sessionInfo.tierName
            }
            // Best-effort close probe session
            await closeSessionQuietly(sessionID: sessionInfo.sessionID)

            // Best-effort read-only quota check via official `agy usage --json`
            let quota = await Self.fetchGeminiQuota(binaryPath: bin)
            scheduleIdleShutdown()

            let models = cachedModels.isEmpty ? ["gemini-4-neon", "gemini-4-carbon", "gemini-4-hydrogen"] : cachedModels
            return .ready(
                AntigravityReadyInfo(
                    binaryPath: bin,
                    serverVersion: cachedServerVersion.isEmpty ? "ACP" : cachedServerVersion,
                    tierName: cachedTierName.isEmpty ? "Antigravity" : cachedTierName,
                    availableModels: models,
                    gemini5hRemainingPercent: quota.fiveHourPercent,
                    geminiWeeklyRemainingPercent: quota.weeklyPercent,
                    checkedAt: Date()
                )
            )
        } catch AntigravityACPError.authenticationRequired {
            return .notAuthenticated(binaryPath: bin, serverVersion: cachedServerVersion.isEmpty ? nil : cachedServerVersion)
        } catch let err as AntigravityACPError {
            if case .rpcError(let code, let msg) = err {
                let lower = msg.lowercased()
                if code == -32000 || code == -32800 || lower.contains("auth") || lower.contains("sign-in") || lower.contains("login") {
                    return .notAuthenticated(binaryPath: bin, serverVersion: cachedServerVersion.isEmpty ? nil : cachedServerVersion)
                }
            }
            return .error(binaryPath: bin, message: err.localizedDescription)
        } catch {
            return .error(binaryPath: bin, message: error.localizedDescription)
        }
    }

    public func fetchModels() async throws -> [String] {
        let status = await probeAndAuthenticate(timeout: 20)
        switch status {
        case .ready(let info):
            return info.availableModels
        case .notInstalled:
            throw AntigravityACPError.cliNotFound
        case .notAuthenticated:
            throw AntigravityACPError.authenticationRequired
        case .error(_, let msg):
            throw AntigravityACPError.processStartFailed(msg)
        default:
            throw AntigravityACPError.processTerminated
        }
    }

    // MARK: - Read-Only Diagnostic Analysis via Official ACP `session/prompt`

    public func analyze(
        model: String,
        effort: ReasoningEffort,
        timeout: TimeInterval,
        systemPrompt: String,
        userPrompt: String
    ) async throws -> String {
        guard let bin = Self.findAGYBinaryPath() else {
            throw AntigravityACPError.cliNotFound
        }

        try await ensureConnectedAndAuthenticated(binaryPath: bin, timeout: min(25, timeout))

        // Enforce strictly read-only analytical delegation via official systemPrompt.append
        let safeAppend = """
        \(systemPrompt)

        [MO-Clean Read-Only Safety Constraint]
        You are being consulted through the official ACP interface as a read-only macOS / iPhone diagnostic advisor.
        All relevant redacted telemetry is already provided in the user prompt below.
        Do NOT call file-write, shell, browser, or workspace tools; answer directly in clean Markdown based solely on the provided telemetry.
        """

        let session = try await openCleanSession(systemPromptAppend: safeAppend, timeout: min(25, timeout))
        defer {
            Task { await self.closeSessionQuietly(sessionID: session.sessionID) }
        }

        // 1. Force read-only "plan" mode
        _ = try? await sendRequest(
            method: "session/set_config_option",
            params: ["sessionId": session.sessionID, "configId": "mode", "value": "plan"],
            timeout: 10
        )

        // 2. Select requested base model (normalize variant suffixes like gemini-4-neon-xhigh -> gemini-4-neon)
        let baseModel = Self.normalizeBaseModelID(model)
        _ = try? await sendRequest(
            method: "session/set_config_option",
            params: ["sessionId": session.sessionID, "configId": "model", "value": baseModel],
            timeout: 10
        )

        // 3. Select exact thinking / reasoning effort ("low" | "medium" | "high" | "xhigh")
        _ = try? await sendRequest(
            method: "session/set_config_option",
            params: ["sessionId": session.sessionID, "configId": "thought_level", "value": effort.rawValue],
            timeout: 10
        )

        // 4. Send prompt & collect streamed `agent_message_chunk` text until end_turn
        let promptOutcome = try await sendRequest(
            method: "session/prompt",
            params: [
                "sessionId": session.sessionID,
                "prompt": [
                    ["type": "text", "text": userPrompt]
                ]
            ],
            timeout: timeout,
            collectAgentText: true
        )
        scheduleIdleShutdown()

        let trimmed = promptOutcome.collectedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw AntigravityACPError.emptyResponse
        }
        return trimmed
    }

    public func shutdown() async {
        idleShutdownTask?.cancel()
        idleShutdownTask = nil
        if let proc = process {
            if proc.isRunning {
                proc.terminate()
            }
        }
        try? stdinHandle?.close()
        process = nil
        stdinHandle = nil
        lineBuffer.reset()
        isInitialized = false
        isAuthenticated = false
        activeBinaryPath = nil
    }

    // MARK: - Internal ACP Transport & Lifecycle

    private func scheduleIdleShutdown() {
        idleShutdownTask?.cancel()
        idleShutdownTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000_000) // 5 minutes idle
            guard !Task.isCancelled else { return }
            await self?.shutdown()
        }
    }

    private func ensureConnectedAndAuthenticated(binaryPath: String, timeout: TimeInterval) async throws {
        if let proc = process, proc.isRunning, activeBinaryPath == binaryPath, isInitialized, isAuthenticated {
            return
        }

        if process?.isRunning != true || activeBinaryPath != binaryPath {
            await shutdown()
            try startProcess(binaryPath: binaryPath)
        }

        if !isInitialized {
            let version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.2.0"
            let initRes = try await sendRequest(
                method: "initialize",
                params: [
                    "protocolVersion": 1,
                    "clientCapabilities": [String: Any](),
                    "clientInfo": ["name": "MO-Clean", "version": version]
                ],
                timeout: timeout
            )
            if let agentInfo = initRes.result["agentInfo"] as? [String: Any],
               let ver = agentInfo["version"] as? String {
                cachedServerVersion = ver
            }
            isInitialized = true
        }

        if !isAuthenticated {
            do {
                let authRes = try await sendRequest(
                    method: "authenticate",
                    params: ["methodId": "oauth-personal"],
                    timeout: timeout
                )
                if let meta = authRes.result["_meta"] as? [String: Any],
                   let agyMeta = meta["antigravity"] as? [String: Any],
                   let tier = agyMeta["tier"] as? [String: Any],
                   let name = tier["name"] as? String {
                    cachedTierName = name
                }
                isAuthenticated = true
            } catch AntigravityACPError.rpcError(let code, let msg) {
                let lower = msg.lowercased()
                if code == -32000 || code == -32800 || lower.contains("auth") || lower.contains("sign-in") || lower.contains("login") {
                    throw AntigravityACPError.authenticationRequired
                }
                throw AntigravityACPError.rpcError(code, msg)
            }
        }
    }

    private func startProcess(binaryPath: String) throws {
        let workspaceDir = Self.isolatedWorkspaceDirectory()
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: binaryPath)
        proc.arguments = ["acp", "--sandbox"]
        proc.currentDirectoryURL = workspaceDir

        // Ensure standard user PATH so `agy` can locate its own helpers cleanly
        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extraPaths = ["\(home)/.local/bin", "\(home)/.antigravity/antigravity/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
        let currentPath = env["PATH"] ?? ""
        env["PATH"] = (extraPaths + [currentPath]).filter { !$0.isEmpty }.joined(separator: ":")
        proc.environment = env

        let inPipe = Pipe()
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardInput = inPipe
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        lineBuffer.reset()
        let bufferRef = lineBuffer

        outPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                bufferRef.markEOF()
                handle.readabilityHandler = nil
            } else {
                bufferRef.append(data)
            }
        }
        // Drain stderr quietly so pipe buffer never blocks the child process
        errPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
            }
        }

        do {
            try proc.run()
        } catch {
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            throw AntigravityACPError.processStartFailed(error.localizedDescription)
        }

        self.process = proc
        self.stdinHandle = inPipe.fileHandleForWriting
        self.activeBinaryPath = binaryPath
        self.isInitialized = false
        self.isAuthenticated = false
    }

    private struct SessionNewInfo {
        let sessionID: String
        let models: [String]
        let tierName: String
    }

    private func openCleanSession(systemPromptAppend: String?, timeout: TimeInterval) async throws -> SessionNewInfo {
        var params: [String: Any] = [
            "cwd": Self.isolatedWorkspaceDirectory().path,
            "mcpServers": [Any]()
        ]
        if let append = systemPromptAppend, !append.isEmpty {
            params["_meta"] = [
                "antigravity": [
                    "systemPrompt": ["append": append]
                ]
            ]
        }

        let res = try await sendRequest(method: "session/new", params: params, timeout: timeout)
        guard let sid = res.result["sessionId"] as? String, !sid.isEmpty else {
            throw AntigravityACPError.rpcError(-1, "session/new returned no sessionId")
        }

        var models: [String] = []
        if let configOpts = res.result["configOptions"] as? [[String: Any]],
           let modelOpt = configOpts.first(where: { ($0["id"] as? String) == "model" }),
           let options = modelOpt["options"] as? [[String: Any]] {
            models = options.compactMap { $0["value"] as? String }
        } else if let modelsObj = res.result["models"] as? [String: Any],
                  let avail = modelsObj["availableModels"] as? [[String: Any]] {
            var seen = Set<String>()
            for m in avail {
                if let raw = m["modelId"] as? String {
                    let base = Self.normalizeBaseModelID(raw)
                    if seen.insert(base).inserted {
                        models.append(base)
                    }
                }
            }
        }

        var tier = ""
        if let meta = res.result["_meta"] as? [String: Any],
           let agyMeta = meta["antigravity"] as? [String: Any],
           let tierObj = agyMeta["tier"] as? [String: Any],
           let name = tierObj["name"] as? String {
            tier = name
        }

        return SessionNewInfo(sessionID: sid, models: models, tierName: tier)
    }

    private func closeSessionQuietly(sessionID: String) async {
        _ = try? await sendRequest(
            method: "session/close",
            params: ["sessionId": sessionID],
            timeout: 4
        )
    }

    private struct RPCOutcome {
        let result: [String: Any]
        let collectedText: String
    }

    private func sendRequest(
        method: String,
        params: [String: Any],
        timeout: TimeInterval,
        collectAgentText: Bool = false
    ) async throws -> RPCOutcome {
        guard let proc = process, proc.isRunning, let writer = stdinHandle else {
            throw AntigravityACPError.processTerminated
        }

        let reqID = nextRequestID
        nextRequestID += 1

        let payload: [String: Any] = [
            "jsonrpc": "2.0",
            "id": reqID,
            "method": method,
            "params": params
        ]
        try writeJSONLine(payload, to: writer)

        let deadline = Date().addingTimeInterval(timeout)
        var collectedChunks: [String] = []

        while true {
            try Task.checkCancellation()
            let remaining = deadline.timeIntervalSinceNow
            if remaining <= 0 {
                // If a turn timed out, cleanly tear down the process so stale output never corrupts next turn
                await shutdown()
                throw AntigravityACPError.timedOut(Int(timeout.rounded()))
            }

            guard let line = await lineBuffer.nextLine(timeout: min(remaining, 1.0)) else {
                if lineBuffer.isEOF || process?.isRunning != true {
                    await shutdown()
                    throw AntigravityACPError.processTerminated
                }
                continue
            }

            guard let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                continue
            }

            // Handle any unexpected server-to-client request (e.g. `session/request_permission`)
            // by strictly cancelling/denying write or tool execution to maintain 100% read-only diagnostics.
            if let incomingMethod = obj["method"] as? String, let incomingID = obj["id"] {
                if incomingMethod == "session/request_permission" {
                    let deny: [String: Any] = [
                        "jsonrpc": "2.0",
                        "id": incomingID,
                        "result": ["outcome": ["outcome": "cancelled"]]
                    ]
                    try? writeJSONLine(deny, to: writer)
                } else {
                    let unsupported: [String: Any] = [
                        "jsonrpc": "2.0",
                        "id": incomingID,
                        "error": ["code": -32601, "message": "Method not supported in read-only diagnostic mode"]
                    ]
                    try? writeJSONLine(unsupported, to: writer)
                }
                continue
            }

            // Collect streamed text chunks during `session/prompt`
            if collectAgentText, (obj["method"] as? String) == "session/update",
               let p = obj["params"] as? [String: Any],
               let update = p["update"] as? [String: Any],
               (update["sessionUpdate"] as? String) == "agent_message_chunk",
               let content = update["content"] as? [String: Any],
               (content["type"] as? String) == "text",
               let text = content["text"] as? String {
                collectedChunks.append(text)
                continue
            }

            // Match response for our request ID
            if let respID = obj["id"] as? Int, respID == reqID {
                if let err = obj["error"] as? [String: Any] {
                    let code = (err["code"] as? Int) ?? -1
                    let msg = (err["message"] as? String) ?? "Unknown ACP error"
                    if code == -32000 || code == -32800 {
                        isAuthenticated = false
                    }
                    throw AntigravityACPError.rpcError(code, msg)
                }
                let resultDict = (obj["result"] as? [String: Any]) ?? [:]
                return RPCOutcome(result: resultDict, collectedText: collectedChunks.joined())
            }
        }
    }

    private func writeJSONLine(_ obj: [String: Any], to handle: FileHandle) throws {
        var data = try JSONSerialization.data(withJSONObject: obj)
        data.append(0x0A) // newline delimiter
        try handle.write(contentsOf: data)
    }

    private static func isolatedWorkspaceDirectory() -> URL {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/MO/acp-workspace", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public nonisolated static func normalizeBaseModelID(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "gemini-4-neon" }
        for suffix in ["-xhigh", "-high", "-medium", "-low"] {
            if trimmed.hasSuffix(suffix) {
                return String(trimmed.dropLast(suffix.count))
            }
        }
        return trimmed
    }

    // MARK: - Read-Only Quota Probe (`agy usage --json`)

    private struct GeminiQuota: Sendable {
        let fiveHourPercent: Int?
        let weeklyPercent: Int?
    }

    private nonisolated static func fetchGeminiQuota(binaryPath: String) async -> GeminiQuota {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .utility).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: binaryPath)
                proc.arguments = ["usage", "--json"]
                proc.currentDirectoryURL = isolatedWorkspaceDirectory()
                var env = ProcessInfo.processInfo.environment
                let home = FileManager.default.homeDirectoryForCurrentUser.path
                let extra = ["\(home)/.local/bin", "\(home)/.antigravity/antigravity/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
                env["PATH"] = (extra + [env["PATH"] ?? ""]).filter { !$0.isEmpty }.joined(separator: ":")
                proc.environment = env

                let outPipe = Pipe()
                proc.standardInput = FileHandle.nullDevice
                proc.standardOutput = outPipe
                proc.standardError = FileHandle.nullDevice

                let box = LockedDataBox()
                outPipe.fileHandleForReading.readabilityHandler = { fh in
                    let chunk = fh.availableData
                    if chunk.isEmpty {
                        fh.readabilityHandler = nil
                    } else {
                        box.append(chunk)
                    }
                }

                do {
                    try proc.run()
                } catch {
                    outPipe.fileHandleForReading.readabilityHandler = nil
                    cont.resume(returning: GeminiQuota(fiveHourPercent: nil, weeklyPercent: nil))
                    return
                }

                let deadline = Date().addingTimeInterval(12.0)
                while proc.isRunning && Date() < deadline {
                    Thread.sleep(forTimeInterval: 0.05)
                }
                if proc.isRunning {
                    proc.terminate()
                    outPipe.fileHandleForReading.readabilityHandler = nil
                    cont.resume(returning: GeminiQuota(fiveHourPercent: nil, weeklyPercent: nil))
                    return
                }
                outPipe.fileHandleForReading.readabilityHandler = nil
                box.append(outPipe.fileHandleForReading.readDataToEndOfFile())
                let data = box.snapshot()

                guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let cmd = obj["command"] as? [String: Any],
                      let cmdData = cmd["data"] as? [String: Any],
                      let groups = cmdData["groups"] as? [[String: Any]] else {
                    cont.resume(returning: GeminiQuota(fiveHourPercent: nil, weeklyPercent: nil))
                    return
                }

                var pct5h: Int? = nil
                var pctWeekly: Int? = nil
                for grp in groups {
                    let gname = (grp["name"] as? String) ?? ""
                    guard gname.localizedCaseInsensitiveContains("gemini") else { continue }
                    if let buckets = grp["buckets"] as? [[String: Any]] {
                        for b in buckets {
                            let window = (b["window"] as? String) ?? ""
                            if let frac = (b["remaining_fraction"] as? NSNumber)?.doubleValue {
                                let pct = Int((frac * 100.0).rounded())
                                if window == "5h" { pct5h = pct }
                                else if window == "weekly" { pctWeekly = pct }
                            }
                        }
                    }
                }
                cont.resume(returning: GeminiQuota(fiveHourPercent: pct5h, weeklyPercent: pctWeekly))
            }
        }
    }
}

// MARK: - Thread-Safe Helpers

private final class LockedDataBox: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()
    func append(_ chunk: Data) {
        guard !chunk.isEmpty else { return }
        lock.lock()
        data.append(chunk)
        lock.unlock()
    }
    func snapshot() -> Data {
        lock.lock()
        defer { lock.unlock() }
        return data
    }
}

// MARK: - Thread-Safe Async NDJSON Line Buffer

private final class LineStreamBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var rawBuffer = Data()
    private var queuedLines: [String] = []
    private var eofReached: Bool = false
    private var waiter: CheckedContinuation<String?, Never>?

    var isEOF: Bool {
        lock.lock()
        defer { lock.unlock() }
        return eofReached && queuedLines.isEmpty
    }

    func reset() {
        lock.lock()
        rawBuffer.removeAll(keepingCapacity: false)
        queuedLines.removeAll(keepingCapacity: false)
        eofReached = false
        let w = waiter
        waiter = nil
        lock.unlock()
        w?.resume(returning: nil)
    }

    func append(_ data: Data) {
        lock.lock()
        rawBuffer.append(data)
        while let nlIndex = rawBuffer.firstIndex(of: 0x0A) {
            let slice = rawBuffer[..<nlIndex]
            rawBuffer.removeSubrange(...nlIndex)
            if let str = String(data: slice, encoding: .utf8) {
                let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    queuedLines.append(trimmed)
                }
            }
        }
        var toDeliver: String? = nil
        var w: CheckedContinuation<String?, Never>? = nil
        if let existingWaiter = waiter, !queuedLines.isEmpty {
            toDeliver = queuedLines.removeFirst()
            w = existingWaiter
            waiter = nil
        }
        lock.unlock()

        if let w {
            w.resume(returning: toDeliver)
        }
    }

    func markEOF() {
        lock.lock()
        eofReached = true
        let w = waiter
        waiter = nil
        lock.unlock()
        w?.resume(returning: nil)
    }

    private func tryPopImmediate() -> (line: String?, eof: Bool) {
        lock.lock()
        defer { lock.unlock() }
        if !queuedLines.isEmpty {
            return (queuedLines.removeFirst(), false)
        }
        return (nil, eofReached)
    }

    private func registerWaiterOrPop(_ cont: CheckedContinuation<String?, Never>) -> (resolved: Bool, line: String?) {
        lock.lock()
        defer { lock.unlock() }
        if !queuedLines.isEmpty {
            return (true, queuedLines.removeFirst())
        }
        if eofReached {
            return (true, nil)
        }
        self.waiter = cont
        return (false, nil)
    }

    private func cancelWaiterOnTimeout() -> CheckedContinuation<String?, Never>? {
        lock.lock()
        defer { lock.unlock() }
        let w = self.waiter
        self.waiter = nil
        return w
    }

    func nextLine(timeout: TimeInterval) async -> String? {
        let immediate = tryPopImmediate()
        if let line = immediate.line { return line }
        if immediate.eof { return nil }

        return await withCheckedContinuation { cont in
            let reg = registerWaiterOrPop(cont)
            if reg.resolved {
                cont.resume(returning: reg.line)
                return
            }

            let delayNs = UInt64(max(0.05, timeout) * 1_000_000_000)
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + .nanoseconds(Int(min(delayNs, UInt64(Int.max))))) { [weak self] in
                if let w = self?.cancelWaiterOnTimeout() {
                    w.resume(returning: nil)
                }
            }
        }
    }
}
