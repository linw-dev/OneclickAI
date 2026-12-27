import Foundation
import Testing
@testable import OneclickAI

@Test func packagedLocalization() {
    let label = String(localized: "progress.processing", bundle: .oneclick)
    #expect(["Processing", "处理中"].contains(label))
}

@Test func interfaceLanguageHonorsExplicitChoiceAndSupportedSystemPreferences() {
    #expect(InterfaceLanguage.system.resolve(preferences: ["en-NL", "zh-CN"]) == .english)
    #expect(InterfaceLanguage.system.resolve(preferences: ["fr", "zh_Hans", "en"]) == .simplifiedChinese)
    #expect(InterfaceLanguage.system.resolve(preferences: []) == .english)
    #expect(InterfaceLanguage.simplifiedChinese.resolve(preferences: ["en"]) == .simplifiedChinese)
    #expect(InterfaceLanguage.english.resolve(preferences: ["zh"]) == .english)
}

@Test func EnglishAndChineseResourcesKeepInterpolatedTextOutOfKeys() {
    let en = InterfaceLanguage.english.bundle
    let zh = InterfaceLanguage.simplifiedChinese.bundle
    #expect(String(localized: "文本工作台", bundle: en) == "Text workbench")
    #expect(String(localized: "文本工作台", bundle: zh) == "文本工作台")
    #expect(String(localized: "progress.processing", bundle: zh) == "处理中")
    #expect(String(localized: "progress.processing", bundle: en) == "Processing")
    let start = 6, end = 3
    #expect(String(localized: "\(start) 行 → \(end) 行", bundle: zh) == "6 行 → 3 行")
    #expect(String(localized: "\(start) 行 → \(end) 行", bundle: en) == "6 → 3 lines")
    let name = "100% 🌏 %lld"
    #expect(String(localized: "\(name) 已完成", bundle: en) == name + " finished")
    #expect(String(localized: "\(name) · 1 项", bundle: en) == name + " · 1 item")
    #expect(String(localized: "\(name) · 已合并 1 个重复配置", bundle: en) == name + " · Merged 1 duplicate")
    let height = 60
    #expect(String(localized: "\(height)% 屏幕高度", bundle: en) == "60% of screen height")
    let status: Int32 = -10
    let failure = String(localized: "无法访问登录钥匙串（\(status)）。请解锁钥匙串或允许访问后重试。", bundle: en)
    #expect(failure.contains("Keychain (-10)"))
}

@MainActor
@Test func characterAndLineCountsFollowTheVisibleResult() async throws {
    let english = InterfaceLanguage.current == .english
    #expect(WorkbenchView.characterCountLabel(0) == (english ? "0 characters" : "0 字符"))
    #expect(WorkbenchView.characterCountLabel(1) == (english ? "1 character" : "1 字符"))
    #expect(WorkbenchView.characterCountLabel(2) == (english ? "2 characters" : "2 字符"))
    let model = WorkbenchModel()
    defer { model.stop() }
    model.select(.uniqueLines)
    model.replaceInput(with: "👩🏽‍💻\r\n👩🏽‍💻")
    try await waitForAppState { model.hasCompletedResult }
    #expect(model.resultCount == 1 && model.changeSummary == (english ? "2 → 1 line" : "2 行 → 1 行"))
}

@MainActor
@Test func modelSearchOffersReturnOnlyForActualMatches() {
    let english = InterfaceLanguage.current == .english
    let empty = ModelPicker.matchSummary(0, total: 3)
    let match = ModelPicker.matchSummary(1, total: 3)
    #expect(empty == (english ? "0 of 3 · Esc closes the list" : "匹配 0 / 3 · 按 Esc 关闭列表"))
    #expect(match == (english ? "1 of 3 · Return selects the first match" : "匹配 1 / 3 · 回车选择第一项"))
}

@Test func localizationsRetainTokenTypesAndOrder() throws {
    let url = try #require(InterfaceLanguage.english.bundle.url(forResource: "Localizable", withExtension: "strings"))
    let object = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
    let values = try #require(object as? [String: String])
    func tokens(_ string: String) -> [String] {
        string.matches(of: /%(?:lld|@|d|%)/).map { String($0.output) }
    }
    for (key, translation) in values {
        #expect(!translation.isEmpty)
        #expect(tokens(key) == tokens(translation), "Format mismatch in \(key)")
    }
}
