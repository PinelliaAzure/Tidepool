import Foundation
import Testing
@testable import Tidepool

@Suite("菜单栏额度窗口偏好")
struct PreferredQuotaTests {
    private func makeSnapshot(
        fiveHour: Double? = nil,
        weekly: Double? = nil,
        monthly: Double? = nil
    ) -> ProviderSnapshot {
        var quotas: [QuotaWindow] = []
        if let fiveHour { quotas.append(QuotaWindow(kind: .fiveHour, remainingPercent: fiveHour)) }
        if let weekly { quotas.append(QuotaWindow(kind: .weekly, remainingPercent: weekly)) }
        if let monthly { quotas.append(QuotaWindow(kind: .monthly, remainingPercent: monthly)) }
        return ProviderSnapshot(fetchedAt: Date(timeIntervalSince1970: 1_760_000_000), balance: nil, quotas: quotas)
    }

    @Test func nilPreferenceFallsBackToTightest() {
        let snapshot = makeSnapshot(fiveHour: 80, weekly: 30, monthly: 55)
        let picked = snapshot.preferredQuota(nil)
        #expect(picked?.kind == .weekly)
        #expect(picked?.remainingPercent == 30)
    }

    @Test func preferencePicksRequestedWindow() {
        let snapshot = makeSnapshot(fiveHour: 80, weekly: 30, monthly: 55)
        let picked = snapshot.preferredQuota(.monthly)
        #expect(picked?.kind == .monthly)
        #expect(picked?.remainingPercent == 55)
    }

    @Test func missingWindowFallsBackToTightest() {
        let snapshot = makeSnapshot(fiveHour: 80, weekly: 30)
        // 快照里没有月窗口：偏好月度时回退到最紧张的周窗口，菜单栏不空转
        let picked = snapshot.preferredQuota(.monthly)
        #expect(picked?.kind == .weekly)
    }

    @Test func emptyQuotasReturnsNil() {
        let snapshot = makeSnapshot()
        #expect(snapshot.preferredQuota(.monthly) == nil)
        #expect(snapshot.preferredQuota(nil) == nil)
    }

    @Test func accountDecodesMissingPreferenceAsNil() throws {
        let account = ProviderAccount(provider: .volcengine, name: "方舟")
        let data = try JSONEncoder().encode(account)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let legacyJSON = try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
        let decoded = try JSONDecoder().decode(ProviderAccount.self, from: legacyJSON)
        #expect(decoded.preferredQuotaKind == nil)
    }

    @Test func accountPreferenceRoundTrip() throws {
        let account = ProviderAccount(provider: .volcengine, name: "方舟", preferredQuotaKind: .weekly)
        let data = try JSONEncoder().encode(account)
        let decoded = try JSONDecoder().decode(ProviderAccount.self, from: data)
        #expect(decoded.preferredQuotaKind == .weekly)
        #expect(decoded == account)
    }
}
