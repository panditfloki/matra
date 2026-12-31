import Darwin
import Foundation

/// Ask the signed-in tool for plan usage. Never run a shell, choose the
/// ambiguous "agent" alias, or give a CLI the project's working directory.
enum QuotaCLI: String {
    case grok, agy
    typealias Reader = @Sendable () async throws -> Data?

    static func installed(for providerID: String) -> Bool {
        switch providerID {
        case "grok": return grok.executable != nil
        case AntigravityProfile.defaultID: return agy.executable != nil
        default: return false
        }
    }

    var executable: URL? {
        guard Runtime.allowsExternalIntegrationChanges else { return nil }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var paths = ["\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin"]
        if self == .grok { paths.insert("\(home)/.grok/bin", at: 0) }
        return paths.map { URL(fileURLWithPath: "\($0)/\(rawValue)") }
            .first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    /// nil means an absent or older tool. A signed-out modern CLI must not
    /// silently read an unrelated legacy login.
    func read() async throws -> Data? {
        guard let executable else { return nil }
        try Task.checkCancellation()
        let process = Process()
        process.executableURL = executable
        process.arguments = ["usage", "--json"]
        process.currentDirectoryURL = URL(fileURLWithPath: "/", isDirectory: true)
        process.environment = [
            "HOME": FileManager.default.homeDirectoryForCurrentUser.path,
            "PATH": "\(executable.deletingLastPathComponent().path):/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin",
            "NO_COLOR": "1", "NO_OPEN_BROWSER": "1"
        ]
        process.standardInput = FileHandle.nullDevice
        let output = Pipe(), errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        let stdout = output.fileHandleForReading.fileDescriptor
        let stderr = errors.fileHandleForReading.fileDescriptor
        guard fcntl(stdout, F_SETFL, O_NONBLOCK) == 0, fcntl(stderr, F_SETFL, O_NONBLOCK) == 0
        else { throw UsageProviderError.apiError(L10n.t("Could not read CLI usage")) }

        var data = Data(), diagnostic = Data()
        let deadline = ContinuousClock.now + .seconds(12)
        try process.run()
        defer { if process.isRunning { process.terminate() } }
        // Drain both pipes while the child runs. A newly spawned background
        // service may inherit a writer, so never wait for EOF after exit.
        while true {
            try Task.checkCancellation()
            let running = process.isRunning
            try Self.drain(stdout, into: &data)
            try Self.drain(stderr, into: &diagnostic)
            if !running { break }
            guard ContinuousClock.now < deadline else { throw UsageProviderError.timedOut }
            try await Task.sleep(for: .milliseconds(40))
        }
        if process.terminationStatus == 0 { return data }
        return try Self.failure(diagnostic + data)
    }

    private static func drain(_ fd: Int32, into data: inout Data) throws {
        var bytes = [UInt8](repeating: 0, count: 8192)
        while true {
            let count = Darwin.read(fd, &bytes, bytes.count)
            if count == 0 || (count < 0 && errno == EAGAIN) { return }
            if count < 0 && errno == EINTR { continue }
            guard count > 0, data.count + count <= 512 * 1024
            else { throw UsageProviderError.apiError(L10n.t("Could not read CLI usage")) }
            data.append(contentsOf: bytes.prefix(count))
        }
    }

    static func failure(_ data: Data) throws -> Data? {
        // Diagnostics can include account information. Never log or surface them.
        let text = String(decoding: data, as: UTF8.self).lowercased()
        if text.contains("not signed in") || text.contains("not logged in") ||
            text.contains("unauthenticated") || text.contains("login required") {
            throw UsageProviderError.needsAuth
        }
        if text.contains("can't show your plan") || text.contains("cannot show your plan") ||
            text.contains("unrecognized subcommand 'usage'") || text.contains("unknown command \"usage\"") {
            return nil
        }
        if text.contains("rate limit") || text.contains("too many requests") {
            throw UsageProviderError.rateLimited(retryAfter: 60)
        }
        throw UsageProviderError.apiError(L10n.t("Could not read CLI usage"))
    }
}
