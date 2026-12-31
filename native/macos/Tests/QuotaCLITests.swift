import Foundation
import Testing
@testable import Matra

struct QuotaCLITests {
    private static let grok = Data("""
        {"status":"ok","plan":"Pro","period":"weekly","usedPercent":42.5,
         "resetsAt":"2027-01-06T20:16:53Z","payAsYouGo":{"mode":"disabled"},"partialFailure":null}
        """.utf8)

    private static let agy = Data("""
        {"status":"SUCCESS","response":"human-readable summary","usage":{"total_tokens":0},
         "command":{"name":"usage","data":{"groups":[{"name":"Gemini Models","buckets":[
          {"id":"gemini-weekly","name":"Weekly Limit Remaining","window":"weekly",
           "remaining_fraction":0.9023648,"reset_time":"2027-01-06T20:16:53Z"},
          {"id":"gemini-5h","name":"Five Hour Limit Remaining","window":"5h",
           "remaining_fraction":1,"reset_time":"2026-12-31T19:45:53Z"}]}]}}}
        """.utf8)

    @Test func testGrokBuildUsesExistingRingAndCLIAccount() async throws {
        let provider = GrokLocalProvider(authURL: URL(fileURLWithPath: "/missing"), cliUsage: { Self.grok })
        let snapshot = try await provider.fetchSnapshot()
        #expect(snapshot.id == "grok")
        #expect(snapshot.displayName == "Grok Build")
        #expect(snapshot.headlineID == "credits")
        #expect(snapshot.weeklyID == "credits")
        #expect(snapshot.headline?.usedFraction == 0.425)
        #expect(snapshot.headline?.resetsAt == GrokCredentials.date("2027-01-06T20:16:53Z"))
        #expect(snapshot.readingAccount?.plan == "Pro")
        #expect(snapshot.readingAccount?.label == nil)
    }

    @Test func sharedPremiumQuotaIsOneWeeklyReadingWithComplementaryLabels() async throws {
        let data = Data("""
            {"status":"ok","plan":"Premium","period":"weekly","usedPercent":25.1354,
             "resetsAt":"2027-01-06T08:16:09Z","payAsYouGo":{"mode":"enabled"}}
            """.utf8)
        let provider = GrokLocalProvider(cliUsage: { data })
        let snapshot = try await provider.fetchSnapshot()
        #expect(snapshot.windows.count == 1)
        #expect(snapshot.headline?.label == L10n.t("Shared weekly limit"))
        #expect(snapshot.headlineText == "25%")
        #expect(snapshot.headlineText(showingRemaining: true) == "75%")
        #expect(snapshot.weeklyWindow == nil)
        #expect(snapshot.weeklyLimitWindow?.resetsAt == GrokCredentials.date("2027-01-06T08:16:09Z"))
        let otherPlan = try GrokUsage.Plan.parse(Self.grok)
        #expect(otherPlan.window.label == L10n.t("Weekly limit"))
    }

    @Test func testGrokMonthlyIsNotWeeklyAndRealZeroIsValid() throws {
        let json = #"{"status":"ok","period":"monthly","usedPercent":0}"#
        let plan = try GrokUsage.Plan.parse(Data(json.utf8))
        #expect(!plan.isWeekly)
        #expect(plan.window.usedFraction == 0)
        #expect(plan.window.duration == nil)
    }

    @Test func testGrokRejectsUnmeteredMalformedAndUnsuccessfulResponses() {
        for json in [#"{"status":"ok"}"#, #"{"status":"error","usedPercent":0}"#,
                     #"{"status":"ok","usedPercent":false}"#, #"{"status":"ok","usedPercent":-1}"#,
                     #"{"status":"ok","usedPercent":110}"#, #"{"totalTokens":12345}"#] {
            #expect(throws: UsageProviderError.self) { try GrokUsage.Plan.parse(Data(json.utf8)) }
        }
    }

    @Test func testLegacyFallbackOnlyForUnsupportedCommand() throws {
        let old = "Error: grok usage can't show your plan's usage here yet."
        let legacy = try QuotaCLI.failure(Data(old.utf8))
        #expect(legacy == nil)
        do {
            _ = try QuotaCLI.failure(Data("Error: Not signed in.".utf8))
            Issue.record("Expected a sign-in prompt")
        } catch UsageProviderError.needsAuth {}
        #expect(throws: UsageProviderError.self) { try QuotaCLI.failure(Data("Connection closed".utf8)) }
        #expect(QuotaCLI.grok.executable == nil)
        #expect(QuotaCLI.agy.executable == nil)
    }

    @Test func testAgyReadsRemainingQuotaAndIgnoresCommandTokens() async throws {
        let provider = AntigravityProvider(cliUsage: { Self.agy })
        let snapshot = try await provider.fetchSnapshot()
        #expect(snapshot.id == "gemini")
        #expect(snapshot.fidelity == .official)
        let windows = snapshot.windows.filter { $0.id.hasPrefix("gemini-") }
        #expect(windows.map(\.id) == ["gemini-5h", "gemini-weekly"])
        let session = try #require(windows.first)
        let weekly = try #require(windows.last)
        #expect(session.usedFraction == 0)
        #expect(session.duration == TimeInterval(5 * 3600))
        let used = try #require(weekly.usedFraction)
        #expect(abs(used - 0.0976352) < 0.000001)
        #expect(weekly.duration == TimeInterval(7 * 86400))
        #expect(weekly.resetsAt == GrokCredentials.date("2027-01-06T20:16:53Z"))
        #expect(weekly.group == L10n.t("Gemini Models"))
        #expect(weekly.label == L10n.t("Weekly Limit"))
        #expect(snapshot.readingAccount?.source == "Antigravity CLI")
    }

    @Test func testAgyRejectsFailureWrongCommandAndEmptyQuota() {
        let json = String(decoding: Self.agy, as: UTF8.self)
        for invalid in [json.replacingOccurrences(of: "SUCCESS", with: "ERROR"),
                        json.replacingOccurrences(of: "usage", with: "models"),
                        json.replacingOccurrences(of: "gemini-5h", with: "gemini-weekly"),
                        #"{"status":"SUCCESS","command":{"name":"usage","data":{"groups":[]}}}"#] {
            #expect(throws: UsageProviderError.self) { try AntigravityQuotaParser.cliWindows(Data(invalid.utf8)) }
        }
    }

    @Test func testAgyFailureAfterSuccessCannotBecomeARequestCount() async throws {
        actor Answers {
            var calls = 0
            func next() throws -> Data {
                calls += 1
                if calls > 1 { throw UsageProviderError.timedOut }
                return QuotaCLITests.agy
            }
        }
        let answers = Answers()
        let provider = AntigravityProvider(cliUsage: { try await answers.next() })
        _ = try await provider.fetchSnapshot()
        do {
            _ = try await provider.fetchSnapshot()
            Issue.record("Expected the store to keep the previous percentage stale")
        } catch UsageProviderError.timedOut {}
    }

    @Test func namedAntigravityProfileNeverUsesDefaultCLI() async throws {
        let profile = AntigravityProfile(slug: "quota-test", configDirectory: URL(fileURLWithPath: "/missing"))
        let provider = AntigravityProvider(profile: profile, cliUsage: {
            Issue.record("A named profile queried the default CLI")
            return Self.agy
        })
        let snapshot = try await provider.fetchSnapshot()
        #expect(snapshot.id == "antigravity-quota-test")
        #expect(snapshot.readingAccount == nil)
        #expect(snapshot.fidelity == .derived)
    }

    @Test @MainActor func settingsFollowCLIAndDiscardSignedOutReading() async throws {
        actor Session {
            private var signedIn = true
            func read() throws -> Data {
                guard signedIn else { throw UsageProviderError.needsAuth }
                signedIn = false
                return QuotaCLITests.grok
            }
        }
        let session = Session()
        let provider = GrokLocalProvider(authURL: URL(fileURLWithPath: "/missing"),
                                         cliUsage: { try await session.read() })
        let archive = UsageArchive(defaults: MatraDefaults(inMemorySuite: UUID().uuidString))
        let store = UsageStore(providers: [provider], archive: archive)
        await store.refreshNow()?.value
        #expect(store.notchSnapshots.first?.usedFraction == 0.425)
        #expect(store.providerSummaries.first?.account?.source == "Grok Build CLI")
        #expect(archive.load()["grok"]?.snapshot.readingAccount == nil)
        let revision = store.providerAccountRevision
        await store.refreshNow()?.value
        #expect(store.snapshots.first?.status == .needsAuth)
        #expect(store.notchSnapshots.first?.usedFraction == nil)
        #expect(store.providerSummaries.first?.account == nil)
        #expect(store.providerAccountRevision > revision)
        #expect(archive.load()["grok"] == nil)
    }
}
