import Foundation
import Testing
@testable import Tidepool

@Suite("百度千帆 Token Plan")
struct BaiduTokenPlanTests {
    @Test func sessionRoundTrip() throws {
        let session = BaiduTokenPlanSession(
            cookie: "BDUSS=abc; bce-auth=xyz",
            source: "Safari",
            savedAt: Date(timeIntervalSince1970: 1_700_000_000),
            userAgent: "Test UA"
        )
        let encoded = try #require(session.encoded())
        #expect(encoded.hasPrefix("bd-tokenplan:"))
        let decoded = try #require(BaiduTokenPlanSession.decode(encoded))
        #expect(decoded.cookie == session.cookie)
        #expect(decoded.source == session.source)
        #expect(decoded.userAgent == session.userAgent)
        #expect(abs(decoded.savedAt.timeIntervalSince1970 - 1_700_000_000) < 0.001)
    }

    @Test func decodeRejectsOtherCredentials() {
        #expect(BaiduTokenPlanSession.decode(nil) == nil)
        #expect(BaiduTokenPlanSession.decode("") == nil)
        #expect(BaiduTokenPlanSession.decode(#"{"secretId":"ak","secretKey":"sk"}"#) == nil)
    }

    @Test func parseCreditPlan() throws {
        let json = """
        {
          "success": true,
          "result": {
            "items": [
              {
                "instanceName": "Token Plan Lite",
                "billingMode": "credit",
                "totalCredits": 2000,
                "usedCredits": 500,
                "expiresAt": "2026-12-01T00:00:00Z",
                "resourceStatus": "Running"
              }
            ]
          }
        }
        """
        let snapshot = try BaiduTokenPlanClient.parse(Data(json.utf8))
        #expect(snapshot.balance == nil)
        #expect(snapshot.planName == "Token Plan")
        let quota = try #require(snapshot.quotas.first)
        #expect(quota.kind == .monthly)
        #expect(abs(quota.remainingPercent - 75) < 0.001)
        let reset = try #require(quota.resetDate)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        #expect(calendar.component(.year, from: reset) == 2026)
        #expect(calendar.component(.month, from: reset) == 12)
        #expect(calendar.component(.day, from: reset) == 1)
    }

    @Test func parseTokenPlanWithStringNumbers() throws {
        let json = """
        {
          "success": true,
          "result": {
            "items": [
              {
                "billingMode": "token",
                "totalTokens": "50000000",
                "usedTokens": "12500000",
                "expiresAt": 1798761600000,
                "resourceStatus": "Active"
              }
            ]
          }
        }
        """
        let snapshot = try BaiduTokenPlanClient.parse(Data(json.utf8))
        let quota = try #require(snapshot.quotas.first)
        #expect(abs(quota.remainingPercent - 75) < 0.001)
        #expect(quota.resetDate != nil)
    }

    @Test func aggregatesActivePlansAndSkipsReleased() throws {
        let json = """
        {
          "success": true,
          "result": {
            "items": [
              {
                "billingMode": "credit",
                "totalCredits": 1000,
                "usedCredits": 1000,
                "expiresAt": "2026-10-01T00:00:00Z",
                "resourceStatus": "Released"
              },
              {
                "billingMode": "token",
                "totalTokens": 1000,
                "usedTokens": 250,
                "expiresAt": "2026-12-01T00:00:00Z"
              },
              {
                "billingMode": "token",
                "totalTokens": 1000,
                "usedTokens": 250,
                "expiresAt": "2026-11-01T00:00:00Z"
              }
            ]
          }
        }
        """
        let snapshot = try BaiduTokenPlanClient.parse(Data(json.utf8))
        let quota = try #require(snapshot.quotas.first)
        #expect(abs(quota.remainingPercent - 75) < 0.001)
        // 到期时间取最近的一条
        let reset = try #require(quota.resetDate)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        #expect(calendar.component(.month, from: reset) == 11)
    }

    @Test func exhaustedPlanShowsZero() throws {
        let json = """
        {
          "success": true,
          "result": {
            "items": [
              { "billingMode": "token", "totalTokens": 1000, "usedTokens": 1500 }
            ]
          }
        }
        """
        let snapshot = try BaiduTokenPlanClient.parse(Data(json.utf8))
        let quota = try #require(snapshot.quotas.first)
        #expect(quota.remainingPercent == 0)
        #expect(quota.resetDate == nil)
    }

    @Test func noPlanThrows() {
        let json = #"{"success": true, "result": {"items": []}}"#
        #expect(throws: BaiduConsoleError.self) {
            try BaiduTokenPlanClient.parse(Data(json.utf8))
        }
    }

    @Test func failureResponseSurfacesMessage() {
        let json = #"{"success": false, "msg": "请先登录"}"#
        do {
            _ = try BaiduTokenPlanClient.parse(Data(json.utf8))
            Issue.record("expected error")
        } catch let error as BaiduConsoleError {
            #expect(error == .api("请先登录"))
        } catch {
            Issue.record("unexpected error: \(error)")
        }
    }

    @Test func singlePlanInsideResult() throws {
        // 有些控制台接口把唯一一条订阅直接放在 result 里
        let json = """
        {
          "success": true,
          "result": {
            "billingMode": "credit",
            "totalCredits": 400,
            "usedCredits": 100
          }
        }
        """
        let snapshot = try BaiduTokenPlanClient.parse(Data(json.utf8))
        let quota = try #require(snapshot.quotas.first)
        #expect(abs(quota.remainingPercent - 75) < 0.001)
    }
}
