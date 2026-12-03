import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// 设置窗口：服务与账号 + 菜单栏 + 提醒 + 本地用量 + 通用 + 关于。
struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @State private var draggingID: UUID?

    var body: some View {
        Form {
            Section(T("服务与账号", "Services & accounts")) {
                ForEach(store.accounts) { account in
                    ProviderRowView(account: account, draggingID: $draggingID)
                        .onDrop(
                            of: [UTType.text],
                            delegate: ProviderDropDelegate(
                                target: account,
                                store: store,
                                draggingID: $draggingID
                            )
                        )
                }
                addProviderMenu
            }

            Section(T("菜单栏", "Menu bar")) {
                Picker(T("展示方式", "Display mode"), selection: styleBinding) {
                    ForEach(MenuBarStyle.allCases) { style in
                        Text(style.title).tag(style)
                    }
                }
                if store.menuBarStyle == .single {
                    Picker(T("显示的 Provider", "Menu bar provider"), selection: selectedBinding) {
                        Text(T("自动（第一个）", "Automatic (first)")).tag(UUID?.none)
                        ForEach(store.visibleAccounts) { account in
                            Text(account.name).tag(UUID?.some(account.id))
                        }
                    }
                }
                Toggle(T("使用彩色品牌图标", "Color brand icon"), isOn: colorBinding)
                Toggle(T("显示计价时段", "Show pricing window"), isOn: pricingBinding)
            }

            Section(T("提醒", "Alerts")) {
                Toggle(T("低余额 / 低额度通知", "Low balance / quota alerts"), isOn: notificationBinding)
                Text(T(
                    "余额低于 ¥10 或任一额度低于 10% 时提醒；每个额度周期只提醒一次。",
                    "Alerts when the balance drops below ¥10 or any quota drops below 10%; once per cycle."
                ))
                .font(.caption)
                .foregroundStyle(.secondary)

                Toggle(T("额度重置前提醒", "Quota reset reminders"), isOn: resetAlertBinding)
                Text(T(
                    "额度将在 1 小时内重置时提醒一次，避免浪费剩余额度。",
                    "Alerts once when a quota resets within an hour, so leftover quota doesn't go to waste."
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Section(T("本地用量", "Local usage")) {
                Toggle(T("扫描本地会话统计 Tokens", "Scan local sessions for tokens"), isOn: usageBinding)
                HStack {
                    Button(T("打开用量明细…", "Open usage details…")) {
                        UsageWindowController.shared.show()
                    }
                    .controlSize(.small)
                    Spacer()
                }
                Text(T(
                    "读取 OpenCode / Claude Code / Codex 的本地会话，只统计 token 与费用，不上传。",
                    "Reads local OpenCode / Claude Code / Codex sessions. Token and cost stats stay on this Mac."
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Section(T("通用", "General")) {
                Picker(T("语言", "Language"), selection: languageBinding) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language.title).tag(language)
                    }
                }
                HStack {
                    Text(T("切换语言后需要重启 Tidepool 生效。", "Restart Tidepool to apply the language change."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(T("立即重启", "Restart now")) {
                        relaunch()
                    }
                    .controlSize(.small)
                }
                Toggle(T("隐私模式（隐藏金额）", "Privacy mode (hide amounts)"), isOn: privacyBinding)
                Toggle(T("登录时启动", "Launch at login"), isOn: launchBinding)
            }

            Section(T("关于", "About")) {
                LabeledContent(
                    T("版本", "Version"),
                    value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
                )
                HStack {
                    Button(T("重新运行首次引导…", "Run onboarding again…")) {
                        Prefs.onboardingDone = false
                        OnboardingWindowController.shared.show(force: true)
                    }
                    .controlSize(.small)
                    Button(T("检查更新…", "Check for updates…")) {
                        UpdateService.shared.checkForUpdates()
                    }
                    .controlSize(.small)
                    Spacer()
                }
                Text(T(
                    "所有数据仅保存在本机，API Key 存储在 macOS 钥匙串中；应用不包含任何遥测。",
                    "All data stays on this Mac. API keys live in the macOS Keychain. No telemetry."
                ))
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 660, height: 660)
    }

    private var addProviderMenu: some View {
        VStack(alignment: .leading, spacing: 4) {
            Menu {
                ForEach(ProviderID.allCases) { provider in
                    Button(T("添加 \(provider.displayName)", "Add \(provider.displayName)")) {
                        store.addAccount(provider: provider, name: provider.displayName)
                    }
                }
            } label: {
                Label(T("添加 Provider", "Add provider"), systemImage: "plus")
            }
        }
    }

    private var selectedBinding: Binding<UUID?> {
        Binding(
            get: { store.selectedAccount?.id },
            set: { store.selectAccount(id: $0) }
        )
    }

    private var styleBinding: Binding<MenuBarStyle> {
        Binding(
            get: { store.menuBarStyle },
            set: { store.setMenuBarStyle($0) }
        )
    }

    private var colorBinding: Binding<Bool> {
        Binding(
            get: { store.colorLogo },
            set: { store.setColorLogo($0) }
        )
    }

    private var notificationBinding: Binding<Bool> {
        Binding(
            get: { store.notificationsEnabled },
            set: { store.setNotificationsEnabled($0) }
        )
    }

    private var resetAlertBinding: Binding<Bool> {
        Binding(
            get: { store.resetAlertsEnabled },
            set: { store.setResetAlertsEnabled($0) }
        )
    }

    private var usageBinding: Binding<Bool> {
        Binding(
            get: { UsageStore.shared.enabled },
            set: { UsageStore.shared.setEnabled($0) }
        )
    }

    private var privacyBinding: Binding<Bool> {
        Binding(
            get: { store.privacyMode },
            set: { store.setPrivacyMode($0) }
        )
    }

    private var pricingBinding: Binding<Bool> {
        Binding(
            get: { store.showPricing },
            set: { store.setShowPricing($0) }
        )
    }

    private var launchBinding: Binding<Bool> {
        Binding(
            get: { store.launchAtLogin },
            set: { store.setLaunchAtLogin($0) }
        )
    }

    private var languageBinding: Binding<AppLanguage> {
        Binding(
            get: { Prefs.language },
            set: { Prefs.language = $0 }
        )
    }

    private func relaunch() {
        let url = Bundle.main.bundleURL
        guard url.pathExtension == "app" else { return }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        task.arguments = [url.path]
        try? task.run()
        NSApp.terminate(nil)
    }
}

/// 拖拽排序：把 Provider 拖到另一行上时即时重排。
struct ProviderDropDelegate: DropDelegate {
    let target: ProviderAccount
    let store: AppStore
    @Binding var draggingID: UUID?

    func validateDrop(info: DropInfo) -> Bool {
        guard let draggingID else { return false }
        return draggingID != target.id
    }

    func dropEntered(info: DropInfo) {
        guard let draggingID, draggingID != target.id else { return }
        store.moveAccount(id: draggingID, before: target.id)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingID = nil
        return true
    }
}

/// 单个 Provider 的编辑行：名称、密钥、站点、间隔、状态、排序与删除。
struct ProviderRowView: View {
    let account: ProviderAccount
    @Binding var draggingID: UUID?
    @Environment(AppStore.self) private var store
    @State private var keyInput: String
    @State private var hasStoredKey: Bool
    @State private var customExpanded = false
    @State private var secretIdInput: String
    @State private var secretKeyInput: String
    @State private var siliconFlowSession: SiliconFlowSession?
    @State private var baiduTokenPlanSession: BaiduTokenPlanSession?
    @State private var isReadingSafari = false

    init(account: ProviderAccount, draggingID: Binding<UUID?>) {
        self.account = account
        _draggingID = draggingID
        let stored = AppStore.shared.apiKey(for: account.id)?.isEmpty == false
        _hasStoredKey = State(initialValue: stored)
        _keyInput = State(initialValue: "")
        _customExpanded = State(initialValue: account.provider == .custom)
        let credentials = CloudCredentials.decode(AppStore.shared.apiKey(for: account.id))
        _secretIdInput = State(initialValue: credentials?.secretId ?? "")
        _secretKeyInput = State(initialValue: credentials?.secretKey ?? "")
        _siliconFlowSession = State(
            initialValue: SiliconFlowSession.decode(AppStore.shared.apiKey(for: account.id))
        )
        _baiduTokenPlanSession = State(
            initialValue: BaiduTokenPlanSession.decode(AppStore.shared.apiKey(for: account.id))
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .onDrag {
                        draggingID = account.id
                        return NSItemProvider(object: account.id.uuidString as NSString)
                    }
                    .help(T("拖动排序", "Drag to reorder"))

                ProviderGlyph(provider: account.provider, size: 14)
                TextField(T("名称", "Name"), text: nameBinding)
                    .textFieldStyle(.plain)
                    .font(.body.weight(.medium))
                    .labelsHidden()
                    .frame(maxWidth: 180)
                Text(account.provider.kindDescription)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Toggle(T("启用", "Enabled"), isOn: enabledBinding)
                    .toggleStyle(.switch)
                    .controlSize(.mini)
                    .labelsHidden()
                rowMenu
            }

            if account.provider.usesCLI {
                HStack(spacing: 8) {
                    Image(systemName: "terminal")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text(cliHint)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(T("浏览器登录", "Browser sign-in")) {
                        CLILoginLauncher.open(for: account.provider)
                    }
                    .controlSize(.small)
                    Button(T("检测", "Check")) {
                        Task { await store.refresh(account.id, force: true) }
                    }
                    .controlSize(.small)
                }
                if account.provider == .alibaba {
                    cloudKeyRow
                }
            } else if account.provider.requiresCloudKeys {
                if account.provider == .qianfan, baiduTokenPlanSession != nil {
                    baiduTokenPlanRow
                } else {
                    cloudKeyRow
                    if account.provider == .qianfan {
                        baiduTokenPlanConnectRow
                    }
                }
            } else {
                HStack(spacing: 8) {
                    SecureField("", text: $keyInput)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                        .labelsHidden()
                        .overlay(alignment: .leading) {
                            if keyInput.isEmpty {
                                Text(keyPlaceholder)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .padding(.horizontal, 6)
                                    .allowsHitTesting(false)
                            }
                        }
                    Button(hasStoredKey ? T("替换", "Replace") : T("保存并测试", "Save & test")) {
                        if !keyInput.isEmpty {
                            store.setAPIKey(id: account.id, key: keyInput)
                            hasStoredKey = true
                            keyInput = ""
                            if account.provider == .siliconFlow {
                                siliconFlowSession = nil
                            }
                        }
                        Task { await store.refresh(account.id, force: true) }
                    }
                    .disabled(keyInput.isEmpty && !allowsEmptyKey)
                    .controlSize(.small)
                }
            }

            if account.provider == .siliconFlow {
                siliconFlowSessionRow
            }

            if supportsRegionPicker {
                HStack(spacing: 8) {
                    Picker(T("站点", "Region"), selection: regionBinding) {
                        ForEach(regionOptions, id: \.self) { option in
                            Text(option.label).tag(option.url)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
                    Text(regionHint)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            } else if !account.provider.usesCLI && !account.provider.requiresCloudKeys && !regionHint.isEmpty {
                Text(regionHint)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if account.provider == .custom {
                customConfigSection
            }

            if showsMenuQuotaPicker {
                HStack(spacing: 8) {
                    Image(systemName: "menubar.rectangle")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Text(T("菜单栏显示", "Menu bar shows"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Picker("", selection: menuQuotaBinding) {
                        Text(T("自动（最紧张）", "Auto (tightest)"))
                            .tag(QuotaKind?.none)
                        ForEach(availableQuotaKinds, id: \.self) { kind in
                            Text(kind.displayName)
                                .tag(Optional(kind))
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .controlSize(.small)
                    .fixedSize()
                    Spacer()
                }
            }

            HStack(spacing: 8) {
                Picker(T("刷新", "Refresh"), selection: intervalBinding) {
                    Text(T("1 分钟", "1 min")).tag(60)
                    Text(T("5 分钟", "5 min")).tag(300)
                    Text(T("10 分钟", "10 min")).tag(600)
                    Text(T("30 分钟", "30 min")).tag(1800)
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .controlSize(.small)
                .fixedSize()

                statusLabel
                Spacer()
            }
        }
        .padding(.vertical, 2)
        .opacity(draggingID == account.id ? 0.5 : 1)
    }

    // MARK: - 组件

    private var rowMenu: some View {
        Menu {
            Button(T("上移", "Move up")) { store.moveAccount(id: account.id, by: -1) }
            Button(T("下移", "Move down")) { store.moveAccount(id: account.id, by: 1) }
            Divider()
            Button(T("删除", "Delete"), role: .destructive) {
                store.removeAccount(id: account.id)
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .foregroundStyle(.secondary)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    @ViewBuilder
    private var statusLabel: some View {
        let state = store.states[account.id]
        if state?.isRefreshing == true {
            ProgressView().controlSize(.mini)
        } else if let error = state?.lastError {
            Text(error)
                .font(.caption2)
                .foregroundStyle(.red)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        } else if let updated = state?.lastSuccess {
            Text("✓ \(TideFormatter.relative(updated) ?? "")")
                .font(.caption2)
                .foregroundStyle(.green)
        } else {
            Text(T("未验证", "Not verified"))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - 文案

    private var keyPlaceholder: String {
        if account.provider == .siliconFlow, siliconFlowSession != nil {
            return T(
                "已连接控制台 · 输入国际站 API Key 可切换",
                "Console connected · enter a global API key to switch"
            )
        }
        if hasStoredKey {
            return T("已保存在钥匙串 · 输入新 Key 可替换", "Saved in Keychain · enter a new key to replace")
        }
        switch account.provider {
        case .glm: return T("粘贴 GLM Coding Plan API Key", "Paste GLM Coding Plan API key")
        case .kimiCode: return T("粘贴 Kimi For Coding API Key（sk-…）", "Paste Kimi For Coding API key (sk-…)")
        case .custom: return T("粘贴 API Key（无鉴权可留空）", "Paste API key (leave blank if no auth)")
        default: return T("粘贴 API Key", "Paste API key")
        }
    }

    private var supportsRegionPicker: Bool {
        account.provider == .moonshot
            || account.provider == .glm
            || account.provider == .siliconFlow
    }

    private struct RegionOption: Hashable {
        let label: String
        let url: URL
    }

    private var regionOptions: [RegionOption] {
        switch account.provider {
        case .moonshot:
            return [
                RegionOption(
                    label: T("国内 · moonshot.cn", "China · moonshot.cn"),
                    url: URL(string: "https://api.moonshot.cn")!
                ),
                RegionOption(
                    label: T("国际 · moonshot.ai", "Global · moonshot.ai"),
                    url: URL(string: "https://api.moonshot.ai")!
                )
            ]
        case .glm:
            return [
                RegionOption(
                    label: T("智谱 · bigmodel.cn", "Zhipu · bigmodel.cn"),
                    url: URL(string: "https://open.bigmodel.cn")!
                ),
                RegionOption(
                    label: T("国际 · z.ai", "Global · z.ai"),
                    url: URL(string: "https://api.z.ai")!
                )
            ]
        case .siliconFlow:
            return [
                RegionOption(
                    label: T("国际 · siliconflow.com", "Global · siliconflow.com"),
                    url: URL(string: "https://api.siliconflow.com")!
                ),
                RegionOption(
                    label: T("国内 · siliconflow.cn（已下线）", "China · siliconflow.cn (retired)"),
                    url: URL(string: "https://api.siliconflow.cn")!
                )
            ]
        default:
            return []
        }
    }

    private var regionHint: String {
        switch account.provider {
        case .moonshot:
            return T(
                "API Key 与站点必须匹配，混用会返回 401。",
                "The API key must match the region; mixing them returns 401."
            )
        case .glm:
            return T(
                "Coding Plan Key 与站点必须匹配；额度接口为只读。",
                "The Coding Plan key must match the region; quota APIs are read-only."
            )
        case .siliconFlow:
            return T(
                "国内站余额接口已于 2026-08-14 下线；国际站请选 siliconflow.com（USD）。Key 与站点必须匹配。",
                "The China balance API was retired on 2026-08-14; for a global account choose siliconflow.com (USD). The key must match the region."
            )
        case .kimiCode:
            return T(
                "在 platform.kimi.com 的 Kimi For Coding 页面获取 Key。",
                "Get the key from Kimi For Coding on platform.kimi.com."
            )
        default:
            return ""
        }
    }

    // MARK: - 硅基流动控制台登录态

    private var siliconFlowSessionRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "person.badge.key")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                if let session = siliconFlowSession {
                    Text(T("已连接控制台（\(session.source)）", "Console connected (\(session.source))"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(T("重新连接", "Reconnect")) {
                        presentSiliconFlowLogin()
                    }
                    .controlSize(.small)
                    Button(T("断开", "Disconnect")) {
                        disconnectSiliconFlow()
                    }
                    .controlSize(.small)
                } else {
                    Text(T("国内站余额需要控制台登录态", "China balance needs a console session"))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(T("在 Tidepool 中登录", "Sign in with Tidepool")) {
                        presentSiliconFlowLogin()
                    }
                    .controlSize(.small)
                    Button(T("从 Safari 读取", "Read from Safari")) {
                        readSafariSession()
                    }
                    .controlSize(.small)
                    .disabled(isReadingSafari)
                }
            }

            Text(T(
                "登录态只保存在钥匙串，仅发送给 cloud.siliconflow.cn。Safari 读取需要「完全磁盘访问权限」。",
                "The session is stored only in the Keychain and sent only to cloud.siliconflow.cn. Reading Safari requires Full Disk Access."
            ))
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }

    private func presentSiliconFlowLogin() {
        SiliconFlowLoginWindowController.shared.show { session in
            saveSiliconFlowSession(session)
        }
    }

    private func saveSiliconFlowSession(_ session: SiliconFlowSession) {
        guard let encoded = session.encoded() else { return }
        store.setAPIKey(id: account.id, key: encoded)
        siliconFlowSession = session
        hasStoredKey = true
        Task { await store.refresh(account.id, force: true) }
    }

    private func disconnectSiliconFlow() {
        store.setAPIKey(id: account.id, key: "")
        siliconFlowSession = nil
        hasStoredKey = false
        SiliconFlowLoginWindowController.clearWebSession()
        Task { await store.refresh(account.id, force: true) }
    }

    private func readSafariSession() {
        isReadingSafari = true
        Task {
            do {
                let header = try SafariCookieReader.cookieHeader(for: "cloud.siliconflow.cn")
                let session = SiliconFlowSession(
                    cookie: header,
                    subjectID: nil,
                    source: "Safari",
                    savedAt: Date(),
                    userAgent: nil
                )
                _ = try await SiliconFlowConsoleClient().fetch(session: session)
                isReadingSafari = false
                saveSiliconFlowSession(session)
            } catch {
                isReadingSafari = false
                presentSafariError(error)
            }
        }
    }

    private func presentSafariError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = T("无法读取 Safari 登录态", "Cannot read Safari session")
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: T("在 Tidepool 中登录", "Sign in with Tidepool"))
        alert.addButton(withTitle: T("打开系统设置", "Open System Settings"))
        alert.addButton(withTitle: T("取消", "Cancel"))
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            presentSiliconFlowLogin()
        case .alertSecondButtonReturn:
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                NSWorkspace.shared.open(url)
            }
        default:
            break
        }
    }

    // MARK: - 百度千帆 Token Plan 登录态

    private var baiduTokenPlanRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "ticket")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text(T(
                    "已连接百度控制台（\(baiduTokenPlanSession?.source ?? "")）",
                    "Baidu console connected (\(baiduTokenPlanSession?.source ?? ""))"
                ))
                .font(.caption2)
                .foregroundStyle(.secondary)
                Spacer()
                Button(T("重新连接", "Reconnect")) {
                    presentBaiduTokenPlanLogin()
                }
                .controlSize(.small)
                Button(T("断开", "Disconnect")) {
                    disconnectBaiduTokenPlan()
                }
                .controlSize(.small)
            }
            Text(T(
                "正在读取 Token Plan 个人版的月度余量；登录态只保存在钥匙串，只发给 console.bce.baidu.com 的只读额度接口。断开后可改用 AK/SK 查账户现金余额。",
                "Reading the monthly quota of your personal Token Plan. The session is stored only in the Keychain and sent only to the read-only quota endpoint on console.bce.baidu.com. Disconnect to use AK/SK for the cash balance instead."
            ))
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }

    private var baiduTokenPlanConnectRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "ticket")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Text(T(
                    "Token Plan 个人版的余量只在控制台「我的订阅」里，没有公开的 AK/SK 接口。",
                    "Personal Token Plan quota lives only in the console (My Subscriptions); there is no public AK/SK API."
                ))
                .font(.caption2)
                .foregroundStyle(.secondary)
                Spacer()
                Button(T("登录百度控制台", "Sign in to Baidu Console")) {
                    presentBaiduTokenPlanLogin()
                }
                .controlSize(.small)
            }
        }
    }

    private func presentBaiduTokenPlanLogin() {
        BaiduTokenPlanLoginWindowController.shared.show { session in
            saveBaiduTokenPlanSession(session)
        }
    }

    private func saveBaiduTokenPlanSession(_ session: BaiduTokenPlanSession) {
        guard let encoded = session.encoded() else { return }
        store.setAPIKey(id: account.id, key: encoded)
        baiduTokenPlanSession = session
        hasStoredKey = true
        secretIdInput = ""
        secretKeyInput = ""
        Task { await store.refresh(account.id, force: true) }
    }

    private func disconnectBaiduTokenPlan() {
        store.setAPIKey(id: account.id, key: "")
        baiduTokenPlanSession = nil
        hasStoredKey = false
        BaiduTokenPlanLoginWindowController.clearWebSession()
        Task { await store.refresh(account.id, force: true) }
    }

    // MARK: - 云厂商 AK/SK

    private var cloudKeyRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                secureField(cloudKeyIdPlaceholder, text: $secretIdInput)
                secureField(cloudKeySecretPlaceholder, text: $secretKeyInput)
                Button(hasStoredKey ? T("更新", "Update") : T("保存并测试", "Save & test")) {
                    saveCloudCredentials()
                }
                .disabled(secretIdInput.isEmpty || secretKeyInput.isEmpty)
                .controlSize(.small)
                if account.provider == .alibaba && hasStoredKey {
                    Button(T("改用 CLI", "Use CLI")) {
                        clearCloudCredentials()
                    }
                    .controlSize(.small)
                }
            }
            Text(cloudKeyHint)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    /// 各云厂商对密钥的叫法不同。
    private var cloudKeyIdPlaceholder: String {
        switch account.provider {
        case .qianfan: return T("Access Key ID", "Access Key ID")
        case .alibaba: return T("AccessKey ID", "AccessKey ID")
        default: return T("SecretId", "SecretId")
        }
    }

    private var cloudKeySecretPlaceholder: String {
        switch account.provider {
        case .qianfan: return T("Secret Access Key", "Secret Access Key")
        case .alibaba: return T("AccessKey Secret", "AccessKey Secret")
        default: return T("SecretKey", "SecretKey")
        }
    }

    private func secureField(_ placeholder: String, text: Binding<String>) -> some View {
        SecureField("", text: text)
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 11, design: .monospaced))
            .labelsHidden()
            .overlay(alignment: .leading) {
                if text.wrappedValue.isEmpty {
                    Text(placeholder)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 6)
                        .allowsHitTesting(false)
                }
            }
    }

    private func clearCloudCredentials() {
        store.setAPIKey(id: account.id, key: "")
        secretIdInput = ""
        secretKeyInput = ""
        hasStoredKey = false
        Task { await store.refresh(account.id, force: true) }
    }

    private func saveCloudCredentials() {
        let credentials = CloudCredentials(
            secretId: secretIdInput.trimmingCharacters(in: .whitespacesAndNewlines),
            secretKey: secretKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        guard let encoded = credentials.encoded() else { return }
        store.setAPIKey(id: account.id, key: encoded)
        hasStoredKey = true
        if account.provider == .qianfan {
            baiduTokenPlanSession = nil
        }
        Task { await store.refresh(account.id, force: true) }
    }

    private var cloudKeyHint: String {
        switch account.provider {
        case .tencent:
            return T(
                "腾讯云控制台 → 访问管理 → API 密钥管理；需要账单只读权限。",
                "Tencent Cloud Console → CAM → API Keys; billing read-only permission is enough."
            )
        case .huawei:
            return T(
                "华为云控制台 → 我的凭证 → 访问密钥；需要 BSS 只读权限。",
                "Huawei Cloud Console → My Credentials → Access Keys; BSS read-only permission is enough."
            )
        case .qianfan:
            return T(
                "查余额用的是百度智能云账号级 Access Key / Secret Key（控制台右上角 → 安全认证）；千帆模型服务的 API Key（bce-v3/…）查不了余额。",
                "Balance uses the account-level Access Key / Secret Key (Console → Security Authentication). The Qianfan model API Key (bce-v3/…) cannot query balance."
            )
        case .alibaba:
            return T(
                "可选：填阿里云 AccessKey ID / Secret 读取账户余额（BSS）；留空则用 bl 读 Coding Plan / Token Plan。",
                "Optional: enter an Alibaba Cloud AccessKey ID/Secret to read account balance (BSS). Leave blank to use bl for Coding Plan / Token Plan."
            )
        default:
            return ""
        }
    }

    // MARK: - 自定义接口

    private var allowsEmptyKey: Bool {
        account.provider.usesCLI
            || (account.provider == .custom && (account.custom?.authStyle ?? .bearer) == .none)
    }

    private var cliHint: String {
        switch account.provider {
        case .volcengine: return T("需要安装并登录 arkcli", "Install and sign in to arkcli")
        case .alibaba: return T("需要安装并登录 bl", "Install and sign in to bl")
        case .tencent: return T("填写 SecretId / SecretKey（存钥匙串）", "Enter SecretId / SecretKey (stored in the Keychain)")
        case .huawei: return T("填写 Access Key / Secret Key（存钥匙串）", "Enter Access Key / Secret Key (stored in the Keychain)")
        case .qianfan: return T("填写 Access Key / Secret Key（存钥匙串）", "Enter Access Key / Secret Key (stored in the Keychain)")
        default: return ""
        }
    }

    private var customConfig: CustomEndpointConfig {
        account.custom ?? CustomEndpointConfig()
    }

    private func customBinding<T>(_ keyPath: WritableKeyPath<CustomEndpointConfig, T>) -> Binding<T> {
        Binding(
            get: { customConfig[keyPath: keyPath] },
            set: { newValue in
                store.updateAccount(id: account.id) { account in
                    var config = account.custom ?? CustomEndpointConfig()
                    config[keyPath: keyPath] = newValue
                    account.custom = config
                }
            }
        )
    }

    private func field(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .font(.system(size: 11, design: .monospaced))
        }
    }

    private var customConfigSection: some View {
        DisclosureGroup(isExpanded: $customExpanded) {
            VStack(alignment: .leading, spacing: 8) {
                field(
                    T("Endpoint", "Endpoint"),
                    text: customBinding(\.endpoint),
                    placeholder: "https://api.example.com/v1/balance"
                )

                HStack(alignment: .bottom, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(T("鉴权方式", "Auth"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Picker("", selection: customBinding(\.authStyle)) {
                            ForEach(CustomAuthStyle.allCases) { style in
                                Text(style.title).tag(style)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .controlSize(.small)
                        .fixedSize()
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(T("币种", "Currency"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        TextField("CNY", text: customBinding(\.currency))
                            .textFieldStyle(.roundedBorder)
                            .labelsHidden()
                            .font(.system(size: 11, design: .monospaced))
                            .frame(width: 70)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(T("标签（可选）", "Label (optional)"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        TextField(T("自定义", "Custom"), text: customBinding(\.title))
                            .textFieldStyle(.roundedBorder)
                            .labelsHidden()
                            .font(.system(size: 11))
                            .frame(width: 130)
                    }
                    Spacer()
                }

                field(
                    T("余额路径", "Balance path"),
                    text: customBinding(\.balancePath),
                    placeholder: "data.balance"
                )

                field(
                    T("百分比路径（0–100）", "Percent path (0–100)"),
                    text: customBinding(\.percentPath),
                    placeholder: "data.limits.0.remaining_percent"
                )
                Toggle(T("这个百分比是「已用」", "This percent is \"used\""), isOn: customBinding(\.percentIsUsed))
                    .controlSize(.small)

                field(
                    T("剩余量路径（可选）", "Remaining path (optional)"),
                    text: customBinding(\.remainingPath),
                    placeholder: "data.remaining"
                )
                field(
                    T("总量路径（可选）", "Total path (optional)"),
                    text: customBinding(\.totalPath),
                    placeholder: "data.total"
                )
                field(
                    T("重置时间路径（可选）", "Reset path (optional)"),
                    text: customBinding(\.resetPath),
                    placeholder: "data.reset_at"
                )

                Text(T(
                    "点路径用 . 访问 JSON，数组用数字下标。余额路径优先；没有余额时尝试百分比 / 剩余量+总量。",
                    "Use dots for JSON keys and numeric indexes for arrays. Balance wins; otherwise percent or remaining+total is used."
                ))
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 6)
        } label: {
            Label(T("接口映射", "API mapping"), systemImage: "slider.horizontal.3")
                .font(.caption.weight(.medium))
        }
    }

    // MARK: - 菜单栏额度窗口选择

    /// 当前快照里出现过的额度窗口（去重排序）；偏好窗口若不在快照里也补进来，保证选择不丢失。
    private var availableQuotaKinds: [QuotaKind] {
        var seen = Set<QuotaKind>()
        var present = (store.snapshots[account.id]?.quotas.map(\.kind) ?? [])
            .filter { seen.insert($0).inserted }
        if let preferred = account.preferredQuotaKind, !present.contains(preferred) {
            present.append(preferred)
        }
        return present.sorted { $0.sortOrder < $1.sortOrder }
    }

    private var showsMenuQuotaPicker: Bool {
        !availableQuotaKinds.isEmpty || account.preferredQuotaKind != nil
    }

    private var menuQuotaBinding: Binding<QuotaKind?> {
        Binding(
            get: { account.preferredQuotaKind },
            set: { newValue in
                store.updateAccount(id: account.id) { $0.preferredQuotaKind = newValue }
            }
        )
    }

    // MARK: - 绑定

    private var nameBinding: Binding<String> {
        Binding(
            get: { account.name },
            set: { newValue in
                store.updateAccount(id: account.id) { $0.name = newValue }
            }
        )
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { account.enabled },
            set: { newValue in
                store.updateAccount(id: account.id) { $0.enabled = newValue }
            }
        )
    }

    private var intervalBinding: Binding<Int> {
        Binding(
            get: { account.intervalSeconds },
            set: { newValue in
                store.updateAccount(id: account.id) { $0.intervalSeconds = newValue }
            }
        )
    }

    private var regionBinding: Binding<URL> {
        Binding(
            get: { account.baseURL ?? account.provider.defaultBaseURL },
            set: { newValue in
                store.updateAccount(id: account.id) { $0.baseURL = newValue }
            }
        )
    }
}
