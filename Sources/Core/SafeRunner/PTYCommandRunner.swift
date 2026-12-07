import Foundation
import Darwin

public struct CommandResult: Sendable {
    public let stdout: String
    public let stderr: String
    public let exitCode: Int32
    public let timedOut: Bool
}

public enum LiveExecStatus: Sendable {
    case succeeded(exitCode: Int32)
    case failed(exitCode: Int32)
    case interrupted
    case authFailed
    case launchFailed(String)
}

private final class LockedPipeBuffers: @unchecked Sendable {
    private let lock = NSLock()
    private var outData = Data()
    private var errData = Data()
    private let maxOut: Int
    private let maxErr: Int

    init(maxOut: Int) {
        self.maxOut = maxOut
        self.maxErr = max(1024, maxOut / 4)
    }

    func appendOut(_ chunk: Data) {
        lock.lock()
        if outData.count < maxOut {
            outData.append(chunk.prefix(maxOut - outData.count))
        }
        lock.unlock()
    }

    func appendErr(_ chunk: Data) {
        lock.lock()
        if errData.count < maxErr {
            errData.append(chunk.prefix(maxErr - errData.count))
        }
        lock.unlock()
    }

    func snapshot() -> (String, String) {
        lock.lock()
        let o = String(decoding: outData, as: UTF8.self)
        let e = String(decoding: errData, as: UTF8.self)
        lock.unlock()
        return (o, e)
    }
}

private final class LockedProcessRef: @unchecked Sendable {
    private let lock = NSLock()
    private var proc: Process?
    private var cancelled: Bool = false

    func attach(_ p: Process) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if cancelled { return false }
        proc = p
        return true
    }

    func detach() {
        lock.lock()
        proc = nil
        lock.unlock()
    }

    func cancelAndKill() {
        lock.lock()
        cancelled = true
        let p = proc
        lock.unlock()
        if let p, p.isRunning {
            p.terminate()
            let pid = p.processIdentifier
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.35) {
                if p.isRunning { kill(pid, SIGKILL) }
            }
        }
    }
}

/// Safe, bounded, non-blocking process runner for strictly read-only audit probes
/// with immediate task-cancellation propagation (`withTaskCancellationHandler`).
public enum SafeShellRunner {
    public static func run(
        _ executable: String,
        args: [String] = [],
        timeout: TimeInterval = 5.0,
        maxOutputBytes: Int = 2_000_000,
        environment: [String: String]? = nil
    ) async -> CommandResult {
        let procRef = LockedProcessRef()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    let proc = Process()
                    proc.executableURL = URL(fileURLWithPath: executable)
                    proc.arguments = args
                    var env = ProcessInfo.processInfo.environment
                    env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
                    if let extra = environment {
                        for (k, v) in extra { env[k] = v }
                    }
                    proc.environment = env

                    let outPipe = Pipe()
                    let errPipe = Pipe()
                    proc.standardOutput = outPipe
                    proc.standardError = errPipe

                    let buffers = LockedPipeBuffers(maxOut: maxOutputBytes)
                    var timedOut = false

                    outPipe.fileHandleForReading.readabilityHandler = { handle in
                        let chunk = handle.availableData
                        if chunk.isEmpty {
                            handle.readabilityHandler = nil
                            return
                        }
                        buffers.appendOut(chunk)
                    }

                    errPipe.fileHandleForReading.readabilityHandler = { handle in
                        let chunk = handle.availableData
                        if chunk.isEmpty {
                            handle.readabilityHandler = nil
                            return
                        }
                        buffers.appendErr(chunk)
                    }

                    let doneSem = DispatchSemaphore(value: 0)
                    proc.terminationHandler = { _ in
                        doneSem.signal()
                    }

                    guard procRef.attach(proc) else {
                        outPipe.fileHandleForReading.readabilityHandler = nil
                        errPipe.fileHandleForReading.readabilityHandler = nil
                        continuation.resume(returning: CommandResult(stdout: "", stderr: "Cancelled", exitCode: -1, timedOut: false))
                        return
                    }

                    do {
                        try proc.run()
                    } catch {
                        procRef.detach()
                        outPipe.fileHandleForReading.readabilityHandler = nil
                        errPipe.fileHandleForReading.readabilityHandler = nil
                        continuation.resume(returning: CommandResult(
                            stdout: "",
                            stderr: error.localizedDescription,
                            exitCode: -1,
                            timedOut: false
                        ))
                        return
                    }

                    let waitResult = doneSem.wait(timeout: .now() + timeout)
                    if waitResult == .timedOut {
                        timedOut = true
                        proc.terminate()
                        let pid = proc.processIdentifier
                        if doneSem.wait(timeout: .now() + 0.6) == .timedOut {
                            kill(pid, SIGKILL)
                            _ = doneSem.wait(timeout: .now() + 0.4)
                        }
                    }

                    procRef.detach()
                    outPipe.fileHandleForReading.readabilityHandler = nil
                    errPipe.fileHandleForReading.readabilityHandler = nil

                    let tailOut = outPipe.fileHandleForReading.readDataToEndOfFile()
                    let tailErr = errPipe.fileHandleForReading.readDataToEndOfFile()
                    if !tailOut.isEmpty { buffers.appendOut(tailOut) }
                    if !tailErr.isEmpty { buffers.appendErr(tailErr) }

                    let (finalOut, finalErr) = buffers.snapshot()
                    continuation.resume(returning: CommandResult(
                        stdout: finalOut,
                        stderr: finalErr,
                        exitCode: proc.terminationStatus,
                        timedOut: timedOut
                    ))
                }
            }
        } onCancel: {
            procRef.cancelAndKill()
        }
    }

    public static func runShell(_ script: String, timeout: TimeInterval = 5.0) async -> CommandResult {
        await run("/bin/zsh", args: ["-c", script], timeout: timeout)
    }

    public static func which(_ binary: String) -> String? {
        let candidates = [
            "/opt/homebrew/bin/\(binary)",
            "/usr/local/bin/\(binary)",
            "/usr/bin/\(binary)",
            "/bin/\(binary)",
            "/usr/sbin/\(binary)",
            "/sbin/\(binary)",
            "\(NSHomeDirectory())/.local/bin/\(binary)"
        ]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }
}

/// Real PTY-backed live streaming command executor with per-action macOS password authentication
/// and immediate Ctrl-C / SIGTERM interruptibility (works even on root sudo children).
public final class LivePTYExecutor: @unchecked Sendable {
    private let lock = NSLock()
    private var activeProcess: Process?
    private var activeMasterFD: Int32 = -1
    private var interruptedFlag: Bool = false

    public init() {}

    /// Strictly validates local macOS admin password with `-k` (no cached sudo timestamp).
    public static func verifyLocalPassword(_ password: String) async -> Bool {
        guard !password.isEmpty else { return false }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
                proc.arguments = ["-k", "-S", "-p", "", "/usr/bin/true"]

                let inPipe = Pipe()
                let outPipe = Pipe()
                let errPipe = Pipe()
                proc.standardInput = inPipe
                proc.standardOutput = outPipe
                proc.standardError = errPipe

                do {
                    try proc.run()
                    if let pwData = (password + "\n").data(using: .utf8) {
                        inPipe.fileHandleForWriting.write(pwData)
                    }
                    try? inPipe.fileHandleForWriting.close()
                    proc.waitUntilExit()
                    let ok = proc.terminationStatus == 0
                    // Always invalidate sudo timestamp immediately
                    Self.invalidateSudoTimestampSync()
                    continuation.resume(returning: ok)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
    }

    private static func invalidateSudoTimestampSync() {
        let reset = Process()
        reset.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        reset.arguments = ["-k"]
        reset.standardOutput = FileHandle.nullDevice
        reset.standardError = FileHandle.nullDevice
        try? reset.run()
        reset.waitUntilExit()
    }

    /// Immediately sends Ctrl-C (ETX 0x03) through the PTY master FD (terminates sudo foreground pgroup)
    /// and signals the child process. Safe to call from MainActor at any time.
    public func interrupt() {
        lock.lock()
        interruptedFlag = true
        let fd = activeMasterFD
        let proc = activeProcess
        lock.unlock()

        if fd >= 0 {
            var ctrlC: UInt8 = 0x03
            _ = Darwin.write(fd, &ctrlC, 1)
        }
        if let proc, proc.isRunning {
            proc.interrupt()
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.8) {
                if proc.isRunning {
                    proc.terminate()
                }
            }
        }
    }

    /// Runs a command with fresh password verification and live unbuffered PTY streaming output.
    public func executeStreaming(
        command: String,
        requiresRoot: Bool,
        password: String,
        onLine: @escaping @Sendable (String) -> Void
    ) async -> LiveExecStatus {
        // 1. Freshly validate password before EVERY action
        let valid = await Self.verifyLocalPassword(password)
        guard valid else {
            return .authFailed
        }

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                self.lock.lock()
                self.interruptedFlag = false
                self.lock.unlock()

                var masterFD: Int32 = -1
                var slaveFD: Int32 = -1
                guard openpty(&masterFD, &slaveFD, nil, nil, nil) == 0 else {
                    continuation.resume(returning: .launchFailed("Failed to allocate PTY"))
                    return
                }

                // Disable ECHO on slave PTY so password is NEVER echoed back into UI output
                var term = termios()
                if tcgetattr(slaveFD, &term) == 0 {
                    term.c_lflag &= ~UInt(ECHO)
                    _ = tcsetattr(slaveFD, TCSANOW, &term)
                }

                let slaveHandle = FileHandle(fileDescriptor: slaveFD, closeOnDealloc: false)
                let proc = Process()

                var env = ProcessInfo.processInfo.environment
                env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:\(NSHomeDirectory())/.local/bin"
                env["TERM"] = "dumb"
                env["NO_COLOR"] = "1"
                proc.environment = env

                if requiresRoot {
                    proc.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
                    proc.arguments = ["-k", "-S", "-p", "", "/bin/zsh", "-c", command]
                } else {
                    proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
                    proc.arguments = ["-c", command]
                }

                proc.standardInput = slaveHandle
                proc.standardOutput = slaveHandle
                proc.standardError = slaveHandle

                self.lock.lock()
                self.activeProcess = proc
                self.activeMasterFD = masterFD
                self.lock.unlock()

                do {
                    try proc.run()
                } catch {
                    Darwin.close(slaveFD)
                    Darwin.close(masterFD)
                    self.clearActive()
                    continuation.resume(returning: .launchFailed(error.localizedDescription))
                    return
                }

                // Parent closes slave FD immediately so EOF arrives cleanly when child exits
                Darwin.close(slaveFD)

                if requiresRoot {
                    // Feed password into sudo -S over non-echo PTY
                    var pwBytes = Array((password + "\n").utf8)
                    _ = pwBytes.withUnsafeBytes { ptr in
                        Darwin.write(masterFD, ptr.baseAddress, ptr.count)
                    }
                    // Zero out password bytes immediately
                    for idx in pwBytes.indices { pwBytes[idx] = 0 }
                }

                // Stream masterFD live until EOF
                var lineBuffer = ""
                var readBuf = [UInt8](repeating: 0, count: 4096)

                while true {
                    let count = Darwin.read(masterFD, &readBuf, readBuf.count)
                    if count > 0 {
                        let chunk = String(decoding: readBuf[0..<count], as: UTF8.self)
                        lineBuffer.append(chunk)
                        let parts = lineBuffer.components(separatedBy: CharacterSet.newlines)
                        if parts.count > 1 {
                            for line in parts.dropLast() {
                                let clean = Self.stripANSI(line).trimmingCharacters(in: .whitespacesAndNewlines)
                                if !clean.isEmpty {
                                    onLine(clean)
                                }
                            }
                            lineBuffer = parts.last ?? ""
                        }
                    } else {
                        break
                    }
                }

                let remaining = Self.stripANSI(lineBuffer).trimmingCharacters(in: .whitespacesAndNewlines)
                if !remaining.isEmpty {
                    onLine(remaining)
                }

                proc.waitUntilExit()
                Darwin.close(masterFD)

                self.lock.lock()
                let wasInterrupted = self.interruptedFlag
                self.activeProcess = nil
                self.activeMasterFD = -1
                self.lock.unlock()

                // Always invalidate sudo credentials after every single action
                Self.invalidateSudoTimestampSync()

                if wasInterrupted {
                    continuation.resume(returning: .interrupted)
                } else if proc.terminationStatus == 0 {
                    continuation.resume(returning: .succeeded(exitCode: 0))
                } else {
                    continuation.resume(returning: .failed(exitCode: proc.terminationStatus))
                }
            }
        }
    }

    private func clearActive() {
        lock.lock()
        activeProcess = nil
        activeMasterFD = -1
        lock.unlock()
    }

    private static func stripANSI(_ input: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "\\u{001B}\\[[0-9;]*[a-zA-Z]") else {
            return input
        }
        let range = NSRange(input.startIndex..., in: input)
        return regex.stringByReplacingMatches(in: input, options: [], range: range, withTemplate: "")
    }
}
