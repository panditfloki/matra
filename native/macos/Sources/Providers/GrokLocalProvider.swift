import Foundation

/// Unified Grok Build uses its own session. Only pre-unification clients
/// need the legacy weekly billing endpoint.
actor GrokLocalProvider: UsageProvider {
    nonisolated let id = "grok"
    nonisolated let displayName = "Grok Build"
    nonisolated let glyph = ProviderGlyph.grok

    private let creditsURL = URL(string: "https://cli-chat-proxy.grok.com/v1/billing?format=credits")!
    private let session: URLSession
    private let authURL: URL
    private let cliUsage: QuotaCLI.Reader

    init(session: URLSession = .shared, authURL: URL = GrokCredentials.authURL,
         cliUsage: @escaping QuotaCLI.Reader = { try await QuotaCLI.grok.read() }) {
        self.cliUsage = cliUsage
        self.session = session
        self.authURL = authURL
    }

    nonisolated var signInRoute: SignInRoute {
        .command("grok login", name: displayName, install: URL(string: "https://docs.grok.com/build"))
    }

    nonisolated func account() -> ProviderAccount? {
        // A leftover v1 login says nothing about the unified CLI's account.
        QuotaCLI.grok.executable == nil ? GrokCredentials.account(from: authURL) : nil
    }

    func fetchSnapshot() async throws -> ProviderSnapshot {
        if let data = try await cliUsage() {
            let plan = try GrokUsage.Plan.parse(data)
            let account = ProviderAccount(label: nil, plan: plan.plan, source: "Grok Build CLI",
                                          manageURL: URL(string: "https://grok.com/dashboard"))
            return ProviderSnapshot(id: id, displayName: displayName, glyph: glyph,
                                    fidelity: .official, status: .ok, windows: [plan.window],
                                    headlineID: "credits", weeklyID: plan.isWeekly ? "credits" : nil,
                                    readingAccount: account, plan: plan.plan)
        }
        let credentials = try GrokCredentials.load(from: authURL)
        if credentials.isExpired { throw UsageProviderError.credentialExpired }

        let credits = try await body(from: creditsURL, token: credentials.accessToken)

        return ProviderSnapshot(
            id: id,
            displayName: displayName,
            glyph: glyph,
            fidelity: .official,
            status: .ok,
            windows: try GrokUsage.windows(creditsJSON: credits),
            headlineID: "credits",
            weeklyID: "credits",
            readingAccount: GrokCredentials.account(from: authURL)
        )
    }

    private func body(from url: URL, token: String) async throws -> String {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("xai-grok-cli", forHTTPHeaderField: "X-XAI-Token-Auth")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 15

        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 || status == 403 { throw UsageProviderError.needsAuth }
        if status == 429 {
            throw UsageProviderError.rateLimited(retryAfter: 60)
        }
        guard (200..<300).contains(status),
              let text = String(data: data, encoding: .utf8)
        else { throw UsageProviderError.badResponse(status: status) }
        return text
    }
}
