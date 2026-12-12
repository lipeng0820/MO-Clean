import Foundation

public enum LLMError: LocalizedError, Sendable {
    case missingAPIKey
    case invalidURL
    case httpError(Int, String)
    case emptyResponse

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "API Key is required for this provider. Enter your key or switch to Local Ollama."
        case .invalidURL:
            return "Invalid API Base URL."
        case .httpError(let code, let msg):
            return "HTTP \(code): \(String(msg.prefix(240)))"
        case .emptyResponse:
            return "The model returned an empty response."
        }
    }
}

/// Multi-provider LLM client with live model-list discovery and Reasoning Effort compatibility
/// (including Gemini 4 Neon + Extra High reasoning, with graceful parameter fallback).
public enum LLMClient {

    // MARK: - Live Model List Discovery

    public static func detectLocalOllamaModels(baseURL: String = "http://127.0.0.1:11434") async -> [String] {
        guard let url = URL(string: "\(trimSlash(baseURL))/api/tags") else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 2.5
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let models = obj["models"] as? [[String: Any]] else {
                return []
            }
            return models.compactMap { $0["name"] as? String }.sorted()
        } catch {
            return []
        }
    }

    public static func fetchModels(config: LLMConfiguration, apiKey: String) async throws -> [String] {
        let base = trimSlash(config.baseURL)
        if config.provider.requiresAPIKey && apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw LLMError.missingAPIKey
        }

        switch config.provider.apiProtocol {
        case .antigravityACP:
            let models = try await AntigravityACPClient.shared.fetchModels()
            return prioritizeRecommended(models)

        case .ollamaNative:
            let local = await detectLocalOllamaModels(baseURL: base)
            if local.isEmpty {
                throw LLMError.httpError(0, "No local Ollama service or models found at \(base)")
            }
            return local

        case .geminiNative:
            guard let url = URL(string: "\(base)/models?key=\(apiKey)&pageSize=100") else {
                throw LLMError.invalidURL
            }
            var req = URLRequest(url: url)
            req.timeoutInterval = 15
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(code) else {
                throw LLMError.httpError(code, extractErrorMessage(from: data))
            }
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let models = json["models"] as? [[String: Any]] else {
                throw LLMError.emptyResponse
            }
            let names = models.compactMap { m -> String? in
                guard let raw = m["name"] as? String else { return nil }
                let methods = (m["supportedGenerationMethods"] as? [String]) ?? []
                if !methods.isEmpty && !methods.contains("generateContent") { return nil }
                return raw.replacingOccurrences(of: "models/", with: "")
            }
            return prioritizeRecommended(names)

        case .anthropicNative:
            guard let url = URL(string: "\(base)/models") else { throw LLMError.invalidURL }
            var req = URLRequest(url: url)
            req.timeoutInterval = 15
            req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(code) else {
                throw LLMError.httpError(code, extractErrorMessage(from: data))
            }
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let list = json["data"] as? [[String: Any]] else {
                throw LLMError.emptyResponse
            }
            return prioritizeRecommended(list.compactMap { $0["id"] as? String })

        case .openAICompatible:
            let normalized = normalizeOpenAIBaseURL(base)
            guard let url = URL(string: "\(normalized)/models") else { throw LLMError.invalidURL }
            var req = URLRequest(url: url)
            req.timeoutInterval = 15
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            let (data, resp) = try await URLSession.shared.data(for: req)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(code) else {
                throw LLMError.httpError(code, extractErrorMessage(from: data))
            }
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let list = json["data"] as? [[String: Any]] else {
                throw LLMError.emptyResponse
            }
            return prioritizeRecommended(list.compactMap { $0["id"] as? String })
        }
    }

    private static func prioritizeRecommended(_ raw: [String]) -> [String] {
        let unique = Array(Set(raw))
        return unique.sorted { a, b in
            let aScore = modelPriorityScore(a)
            let bScore = modelPriorityScore(b)
            if aScore != bScore { return aScore > bScore }
            return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
        }
    }

    private static func modelPriorityScore(_ id: String) -> Int {
        let l = id.lowercased()
        if l.contains("gemini-4-neon") || l.contains("gemini-4") { return 100 }
        if l.contains("gemini-3") || l.contains("gemini-2.5-pro") { return 80 }
        if l.contains("claude-opus") || l.contains("claude-sonnet-4") { return 70 }
        if l.contains("o3") || l.contains("gpt-5") || l.contains("gpt-4.1") { return 60 }
        return 10
    }

    // MARK: - Inference with Reasoning Effort Compatibility & Fallback

    public static func analyze(
        config: LLMConfiguration,
        apiKey: String,
        systemPrompt: String,
        userPrompt: String
    ) async throws -> String {
        if config.provider.requiresAPIKey && apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw LLMError.missingAPIKey
        }
        let timeout = TimeInterval(max(20, config.requestTimeoutSeconds))

        switch config.provider.apiProtocol {
        case .antigravityACP:
            return try await AntigravityACPClient.shared.analyze(
                model: config.model,
                effort: config.reasoningEffort,
                timeout: timeout,
                systemPrompt: systemPrompt,
                userPrompt: userPrompt
            )
        case .openAICompatible:
            return try await callOpenAICompatible(
                baseURL: config.baseURL,
                apiKey: apiKey,
                model: config.model,
                effort: config.reasoningEffort,
                timeout: timeout,
                system: systemPrompt,
                user: userPrompt
            )
        case .anthropicNative:
            return try await callAnthropic(
                baseURL: config.baseURL,
                apiKey: apiKey,
                model: config.model,
                effort: config.reasoningEffort,
                timeout: timeout,
                system: systemPrompt,
                user: userPrompt
            )
        case .geminiNative:
            return try await callGemini(
                baseURL: config.baseURL,
                apiKey: apiKey,
                model: config.model,
                effort: config.reasoningEffort,
                timeout: timeout,
                system: systemPrompt,
                user: userPrompt
            )
        case .ollamaNative:
            return try await callOllama(
                baseURL: config.baseURL,
                model: config.model,
                effort: config.reasoningEffort,
                timeout: timeout,
                system: systemPrompt,
                user: userPrompt
            )
        }
    }

    /// Normalizes any pasted OpenAI-compatible gateway URL (strips trailing `/chat/completions` or `/models`,
    /// and appends `/v1` when only a bare host is given) so third-party aggregators like uToken.me work reliably.
    public static func normalizeOpenAIBaseURL(_ raw: String) -> String {
        var s = trimSlash(raw)
        for suffix in ["/chat/completions", "/completions", "/models"] {
            if s.lowercased().hasSuffix(suffix) {
                s = String(s.dropLast(suffix.count))
                s = trimSlash(s)
            }
        }
        if let parsed = URL(string: s), parsed.path.isEmpty || parsed.path == "/" {
            s += "/v1"
        }
        return s
    }

    private static func extractErrorMessage(from data: Data) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let err = json["error"] as? [String: Any],
           let msg = err["message"] as? String, !msg.isEmpty {
            return msg
        }
        return String(decoding: data, as: UTF8.self)
    }

    private static func callOpenAICompatible(
        baseURL: String,
        apiKey: String,
        model: String,
        effort: ReasoningEffort,
        timeout: TimeInterval,
        system: String,
        user: String
    ) async throws -> String {
        let normalized = normalizeOpenAIBaseURL(baseURL)
        guard let url = URL(string: "\(normalized)/chat/completions") else { throw LLMError.invalidURL }

        func attempt(includeReasoningEffort: Bool, effortValue: String) async throws -> (Int, Data) {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = timeout
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

            var body: [String: Any] = [
                "model": model,
                "messages": [
                    ["role": "system", "content": system],
                    ["role": "user", "content": user]
                ]
            ]
            if includeReasoningEffort {
                body["reasoning_effort"] = effortValue
            }
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, resp) = try await URLSession.shared.data(for: req)
            return ((resp as? HTTPURLResponse)?.statusCode ?? 0, data)
        }

        // 1st attempt: exact requested reasoning_effort (e.g., "xhigh" / "high" / "medium" / "low")
        var (code, data) = try await attempt(includeReasoningEffort: true, effortValue: effort.rawValue)

        // Graceful fallback 1: if gateway doesn't recognize "xhigh", retry with "high"
        if (code == 400 || code == 422) && effort == .extraHigh {
            (code, data) = try await attempt(includeReasoningEffort: true, effortValue: "high")
        }
        // Graceful fallback 2: if model doesn't accept reasoning_effort param at all, retry cleanly without it
        if code == 400 || code == 422 {
            (code, data) = try await attempt(includeReasoningEffort: false, effortValue: "")
        }

        guard (200..<300).contains(code) else {
            throw LLMError.httpError(code, extractErrorMessage(from: data))
        }
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let choices = json["choices"] as? [[String: Any]],
           let msg = choices.first?["message"] as? [String: Any] {
            if let content = msg["content"] as? String, !content.isEmpty {
                return content
            }
            if let parts = msg["content"] as? [[String: Any]] {
                let joined = parts.compactMap { $0["text"] as? String }.joined()
                if !joined.isEmpty { return joined }
            }
            if let reasoning = msg["reasoning_content"] as? String, !reasoning.isEmpty {
                return reasoning
            }
        }
        throw LLMError.emptyResponse
    }

    private static func callAnthropic(
        baseURL: String,
        apiKey: String,
        model: String,
        effort: ReasoningEffort,
        timeout: TimeInterval,
        system: String,
        user: String
    ) async throws -> String {
        guard let url = URL(string: "\(trimSlash(baseURL))/messages") else { throw LLMError.invalidURL }

        func attempt(withThinking: Bool) async throws -> (Int, Data) {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = timeout
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.setValue(apiKey, forHTTPHeaderField: "x-api-key")
            req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

            var body: [String: Any] = [
                "model": model,
                "max_tokens": withThinking ? (effort.anthropicThinkingBudget + 2400) : 2400,
                "system": system,
                "messages": [["role": "user", "content": user]]
            ]
            if withThinking {
                body["thinking"] = [
                    "type": "enabled",
                    "budget_tokens": effort.anthropicThinkingBudget
                ]
            }
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, resp) = try await URLSession.shared.data(for: req)
            return ((resp as? HTTPURLResponse)?.statusCode ?? 0, data)
        }

        var (code, data) = try await attempt(withThinking: effort == .high || effort == .extraHigh)
        if code == 400 {
            (code, data) = try await attempt(withThinking: false)
        }
        guard (200..<300).contains(code) else {
            throw LLMError.httpError(code, String(decoding: data, as: UTF8.self))
        }
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let blocks = json["content"] as? [[String: Any]] {
            let texts = blocks.compactMap { block -> String? in
                guard (block["type"] as? String) == "text" else { return nil }
                return block["text"] as? String
            }
            let joined = texts.joined(separator: "\n")
            if !joined.isEmpty { return joined }
        }
        throw LLMError.emptyResponse
    }

    private static func callGemini(
        baseURL: String,
        apiKey: String,
        model: String,
        effort: ReasoningEffort,
        timeout: TimeInterval,
        system: String,
        user: String
    ) async throws -> String {
        let cleanModel = model.replacingOccurrences(of: "models/", with: "")
        guard let url = URL(string: "\(trimSlash(baseURL))/models/\(cleanModel):generateContent?key=\(apiKey)") else {
            throw LLMError.invalidURL
        }

        func attempt(includeThinkingConfig: Bool) async throws -> (Int, Data) {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.timeoutInterval = timeout
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")

            var body: [String: Any] = [
                "system_instruction": ["parts": [["text": system]]],
                "contents": [["role": "user", "parts": [["text": user]]]]
            ]
            if includeThinkingConfig {
                body["generationConfig"] = [
                    "thinkingConfig": [
                        "thinkingBudget": effort.geminiThinkingBudget
                    ]
                ]
            }
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            let (data, resp) = try await URLSession.shared.data(for: req)
            return ((resp as? HTTPURLResponse)?.statusCode ?? 0, data)
        }

        var (code, data) = try await attempt(includeThinkingConfig: true)
        if code == 400 {
            (code, data) = try await attempt(includeThinkingConfig: false)
        }
        guard (200..<300).contains(code) else {
            throw LLMError.httpError(code, String(decoding: data, as: UTF8.self))
        }
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let candidates = json["candidates"] as? [[String: Any]],
           let content = candidates.first?["content"] as? [String: Any],
           let parts = content["parts"] as? [[String: Any]] {
            let texts = parts.compactMap { part -> String? in
                if (part["thought"] as? Bool) == true { return nil }
                return part["text"] as? String
            }
            let joined = texts.joined(separator: "\n")
            if !joined.isEmpty { return joined }
        }
        throw LLMError.emptyResponse
    }

    private static func callOllama(
        baseURL: String,
        model: String,
        effort: ReasoningEffort,
        timeout: TimeInterval,
        system: String,
        user: String
    ) async throws -> String {
        guard let url = URL(string: "\(trimSlash(baseURL))/api/chat") else { throw LLMError.invalidURL }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = timeout
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "model": model,
            "stream": false,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ]
        ]
        if effort == .high || effort == .extraHigh {
            body["think"] = true
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else {
            throw LLMError.httpError(code, String(decoding: data, as: UTF8.self))
        }
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let msg = json["message"] as? [String: Any],
           let content = msg["content"] as? String, !content.isEmpty {
            return content
        }
        throw LLMError.emptyResponse
    }

    private static func trimSlash(_ s: String) -> String {
        s.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
    }
}
