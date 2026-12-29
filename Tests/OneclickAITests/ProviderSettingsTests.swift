import Foundation
import Testing
@testable import OneclickAI

@Test func providerPickerSearchUsesAliasesAndKeepsPriorityOrder() {
    let us = AIServiceConfig.preset(kind: .qwenIntl, priority: 0)
    let cn = AIServiceConfig.preset(kind: .qwen, priority: 1)
    let openAI = AIServiceConfig.preset(kind: .openAI, priority: 2)
    let providers = [us, cn, openAI]
    let all = ProviderSettingsList(providers, search: "  \n")
    #expect(all.services == providers && !all.isFiltering)
    let alias = ProviderSettingsList(providers, search: "  阿里云 ")
    #expect(alias.services == [us, cn] && alias.isFiltering)
    #expect(ProviderSettingsList(providers, search: "GPT-5.4").services == [openAI])
    #expect(ProviderSettingsList(providers, search: "api.openai.com").services == [openAI])
    #expect(ProviderSettingsList(providers, search: "missing.invalid").services.isEmpty)
}

@Test func providerPickerDistinguishesDuplicatePresetsAndFallsBackToType() {
    var first = AIServiceConfig.preset(kind: .openAI, priority: 0)
    first.displayName = "  \n"
    var second = AIServiceConfig.preset(kind: .openAI, priority: 1)
    second.displayName = "  Office  "
    #expect(ProviderSettingsList.name(of: first) == "OpenAI")
    #expect(ProviderSettingsList.name(of: second) == "Office")
    let list = ProviderSettingsList([first, second], search: "OFFICE")
    #expect(list.services.map(\.id) == [second.id])
}

@Test func providerPickerArrowsClampAndKeepIdentityAcrossReordering() {
    let a = AIServiceConfig.preset(kind: .qwen, priority: 0)
    let b = AIServiceConfig.preset(kind: .ollama, priority: 1)
    let list = ProviderSettingsList([a, b], search: "")
    #expect(list.highlightedID(nil) == a.id)
    #expect(list.highlightedID(a.id, movingBy: -1) == a.id)
    #expect(list.highlightedID(a.id, movingBy: 1) == b.id)
    #expect(list.highlightedID(b.id, movingBy: 1) == b.id)
    #expect(list.highlightedID(b.id, movingBy: -1) == a.id)
    #expect(ProviderSettingsList([b, a], search: "").highlightedID(b.id) == b.id)
    #expect(ProviderSettingsList([a, b], search: "ollama").highlightedID(a.id) == b.id)
    #expect(ProviderSettingsList([a, b], search: "missing.invalid").highlightedID(a.id) == nil)
}

@Test func connectionTestRemainsValidOnlyForTheSameProbe() {
    let service = AIServiceConfig.preset(kind: .openAI, priority: 1)
    let inputs = service.connectionTestInputs
    var renamed = service
    renamed.displayName = "Work"
    renamed.isEnabled.toggle()
    renamed.priority = 3
    renamed.modelParameters = []
    #expect(renamed.connectionTestInputs == inputs)

    var edited = service
    edited.model = "other"
    #expect(edited.connectionTestInputs != inputs)
    edited = service
    edited.baseURL = "https://example.invalid"
    #expect(edited.connectionTestInputs != inputs)
    edited = service
    edited.credential = CredentialReference(id: service.id, endpoint: service.endpointURLString)
    #expect(edited.connectionTestInputs != inputs)
    edited = service
    edited.streamResponses.toggle()
    #expect(edited.connectionTestInputs != inputs)
}
