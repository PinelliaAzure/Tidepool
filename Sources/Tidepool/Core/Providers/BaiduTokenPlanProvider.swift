import Foundation

// MARK: - 百度千帆 Token Plan 个人版

/// 百度千帆 Token Plan 个人版的控制台登录态。
/// Cookie 只存钥匙串，也只发给 console.bce.baidu.com 的只读额度接口。
struct BaiduTokenPlanSession: Codable, Equatable {
    var cookie: String
    var source: String
    var savedAt: Date
    var userAgent: String?

    private static let prefix = "bd-tokenplan:"

    static func decode(_ raw: String?) -> BaiduTokenPlanSession? {
        guard let raw, raw.hasPrefix(prefix) else { return nil }
        let encoded = String(raw.dropFirst(prefix.count))
        guard let data = Data(base64Encoded: encoded) else { return nil }
        return try? JSONDecoder().decode(BaiduTokenPlanSession.self, from: data)
    }

    func encoded() -> String? {
        guard let data = try? JSONEncoder().encode(self) else { return nil }
        return Self.prefix + data.base64EncodedString()
    }
}

/// 读取千帆控制台「我的订阅」里的 Token Plan 余量。
/// 控制台接口没有公开文档，返回结构可能变化；解析保持宽松，失败时给出可操作的提示。
struct BaiduTokenPlanProvider: BalanceProviding {
    func fetch(apiKey: String, baseURL: URL?) async throws -> ProviderSnapshot {
        guard let session = BaiduTokenPlanSession.decode(apiKey) else {
            throw ProviderError.notSupported(
                T(
                    "还没有连接百度千帆控制台。请在设置里点击「登录百度控制台」读取 Token Plan 额度。",
                    "No Baidu Qianfan console session yet. In Settings, use “Sign in to Baidu Console” to read your Token Plan quota."
                )
            )
        }
        return try await BaiduTokenPlanClient().fetch(session: session)
    }
}

struct BaiduTokenPlanClient {
    static let endpoint = URL(
        string: "https://console.bce.baidu.com/api/qianfan/charge/tokenPlanPersonal/resource"
    )!

    private static let defaultUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    /// 手动设置 Cookie 头，避免 URLSession 自己的 Cookie 存储混入其他会话。
    private let urlSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration)
    }()

    func fetch(session: BaiduTokenPlanSession) async throws -> ProviderSnapshot {
        do {
            let (data, response) = try await urlSession.data(for: baseRequest(session: session))
            try validate(response)
            return try Self.parse(data)
        } catch let error as BaiduConsoleError {
            switch error {
            case .signedOut:
                throw Self.signedOutError
            case .noPlan:
                throw ProviderError.notSupported(
                    T(
                        "控制台里没有找到有效的 Token Plan 订阅。请确认已购买 Token Plan 个人版，且当前百度账号与控制台一致。",
                        "No active Token Plan subscription was found. Make sure the personal Token Plan is purchased and the browser is signed in to the same Baidu account."
                    )
                )
            case .malformed(let message):
                throw ProviderError.notSupported(
                    T(
                        "百度千帆控制台返回了无法识别的数据（\(message)）。可能是控制台接口有变化。",
                        "The Baidu Qianfan console returned unrecognized data (\(message)). The console API may have changed."
                    )
                )
            case .api(let message):
                throw ProviderError.notSupported(message)
            case .http(let code):
                throw ProviderError.http(code)
            }
        } catch let error as ProviderError {
            throw error
        } catch {
            throw ProviderError.network(error.localizedDescription)
        }
    }

    // MARK: - 请求

    private func baseRequest(session: BaiduTokenPlanSession) -> URLRequest {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 20)
        request.httpMethod = "GET"
        request.setValue(session.cookie, forHTTPHeaderField: "Cookie")
        request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        request.setValue(
            "https://console.bce.baidu.com/qianfan/resource/token-plan",
            forHTTPHeaderField: "Referer"
        )
        request.setValue("https://console.bce.baidu.com", forHTTPHeaderField: "Origin")
        request.setValue(session.userAgent ?? Self.defaultUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("zh-CN,zh;q=0.9,en;q=0.8", forHTTPHeaderField: "Accept-Language")
        request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        return request
    }

    private func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            throw BaiduConsoleError.malformed(T("无效响应", "Invalid response"))
        }
        if http.statusCode == 401 || http.statusCode == 403 || (300..<400).contains(http.statusCode) {
            throw BaiduConsoleError.signedOut
        }
        guard (200..<300).contains(http.statusCode) else {
            throw BaiduConsoleError.http(http.statusCode)
        }
        // 未登录时控制台会把请求 302 到 passport / login，URLSession 跟随后看最终域名即可。
        if let host = http.url?.host?.lowercased(),
           host.contains("passport") || host.contains("login") || host.contains("wappass") {
            throw BaiduConsoleError.signedOut
        }
        if let mime = http.mimeType?.lowercased(), mime.contains("html") {
            throw BaiduConsoleError.signedOut
        }
    }

    // MARK: - 解析

    /// 控制台返回：`{"success": true, "result": {"items": [...]}}`。
    /// 每条订阅按 billingMode 给不同字段：credit → usedCredits/totalCredits，token → usedTokens/totalTokens。
    static func parse(_ data: Data) throws -> ProviderSnapshot {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw BaiduConsoleError.malformed(T("响应不是 JSON", "Response is not JSON"))
        }

        if let success = root["success"], !isTruthy(success) {
            let message = (root["msg"] as? String)
                ?? (root["message"] as? String)
                ?? ""
            throw BaiduConsoleError.api(
                message.isEmpty
                    ? T("控制台拒绝了请求（success=false）", "The console rejected the request (success=false)")
                    : message
            )
        }

        var total = 0.0
        var used = 0.0
        var expiry: Date?
        var activePlans = 0

        for item in extractItems(root) {
            let status = ((item["resourceStatus"] as? String) ?? "").lowercased()
            if ["released", "expired", "invalid", "deleted", "stopped", "refunded"].contains(status) {
                continue
            }
            guard let numbers = quotaNumbers(for: item) else { continue }
            activePlans += 1
            total += numbers.total
            used += numbers.used
            if let date = parseDate(item["expiresAt"]) {
                expiry = expiry.map { min($0, date) } ?? date
            }
        }

        guard activePlans > 0, total > 0 else {
            throw BaiduConsoleError.noPlan
        }

        let remainingPercent = max(0, min(100, (total - used) / total * 100))
        return ProviderSnapshot(
            fetchedAt: Date(),
            balance: nil,
            quotas: [
                QuotaWindow(kind: .monthly, remainingPercent: remainingPercent, resetDate: expiry)
            ],
            planName: "Token Plan"
        )
    }

    private static func extractItems(_ root: [String: Any]) -> [[String: Any]] {
        let result = root["result"]
        if let dict = result as? [String: Any] {
            for key in ["items", "data", "list", "resources"] {
                if let array = dict[key] as? [[String: Any]] { return array }
            }
            // 只有一条订阅时，result 本身可能就是那条记录
            if dict["billingMode"] != nil || dict["totalCredits"] != nil || dict["totalTokens"] != nil {
                return [dict]
            }
        }
        if let array = result as? [[String: Any]] { return array }
        for key in ["items", "data", "list"] {
            if let array = root[key] as? [[String: Any]] { return array }
        }
        return []
    }

    private static func quotaNumbers(for item: [String: Any]) -> (total: Double, used: Double)? {
        let mode = ((item["billingMode"] as? String) ?? "").lowercased()
        var total: Double?
        var used: Double?
        switch mode {
        case "credit":
            total = number(item["totalCredits"])
            used = number(item["usedCredits"])
        case "token":
            total = number(item["totalTokens"])
            used = number(item["usedTokens"])
        default:
            break
        }
        // 字段名不保证与 billingMode 对齐，缺了就按常见命名再找一遍。
        if total == nil {
            total = number(item["totalCredits"]) ?? number(item["totalTokens"])
                ?? number(item["total"]) ?? number(item["totalAmount"]) ?? number(item["quota"])
        }
        if used == nil {
            used = number(item["usedCredits"]) ?? number(item["usedTokens"])
                ?? number(item["used"]) ?? number(item["usedAmount"]) ?? number(item["consumed"])
        }
        if let total, total > 0 {
            return (total, max(0, min(used ?? 0, total)))
        }
        // 少数控制台接口只给百分比；退化成 100 分制，聚合时按总量加权仍成立。
        if let percent = number(item["remainingPercent"])
            ?? number(item["remainPercent"])
            ?? number(item["leftPercent"]) {
            let remaining = max(0, min(100, percent))
            return (100, 100 - remaining)
        }
        return nil
    }

    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let text = value as? String { return Double(text) }
        return nil
    }

    private static func isTruthy(_ value: Any) -> Bool {
        if let bool = value as? Bool { return bool }
        if let number = value as? NSNumber { return number.boolValue }
        if let text = value as? String { return text.lowercased() != "false" && text != "0" }
        return true
    }

    /// expiresAt 可能是 ISO8601（含或不含毫秒）、`yyyy-MM-dd HH:mm:ss`，或毫秒时间戳。
    private static func parseDate(_ value: Any?) -> Date? {
        if let number = value as? NSNumber, number.doubleValue > 0 {
            return Date(timeIntervalSince1970: number.doubleValue / 1000)
        }
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else { return nil }

        if let seconds = Double(text), seconds > 10_000_000 {
            return Date(timeIntervalSince1970: seconds > 100_000_000_000 ? seconds / 1000 : seconds)
        }

        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: text) { return date }
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: text) { return date }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Shanghai")
        for format in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy/MM/dd HH:mm:ss", "yyyy-MM-dd"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    static var signedOutError: ProviderError {
        .notSupported(
            T(
                "百度千帆控制台登录态已过期，请到设置里重新登录。",
                "Your Baidu Qianfan console session has expired. Sign in again in Settings."
            )
        )
    }
}

enum BaiduConsoleError: Error, Equatable {
    case signedOut
    case noPlan
    case malformed(String)
    case api(String)
    case http(Int)
}
