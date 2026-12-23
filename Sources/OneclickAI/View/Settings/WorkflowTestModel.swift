import Foundation
import SwiftUI

/// Offline by default, including when a different workflow is selected. A
/// change to either editor invalidates any in-flight result immediately.
@MainActor
final class WorkflowTestModel: ObservableObject {
    enum Mode: Hashable { case offline, live }

    @Published var mode = Mode.offline { didSet { reset() } }
    @Published var input = "" { didSet { reset() } }
    @Published var sample = "" {
        didSet {
            sampleRevision += 1
            reset()
        }
    }
    private(set) var sampleRevision = 0
    let offlineOnly: Bool
    @Published private(set) var isRunning = false
    @Published private(set) var completedRuns = 0
    @Published private(set) var requestBody: String?
    @Published private(set) var response: CustomWorkflowPreviewResult?
    @Published private var unmapped: String?
    @Published private(set) var status: String?
    var rawResponse: String? { response?.rawResponseText ?? unmapped }
    @Published private(set) var failed = false

    private var task: Task<Void, Never>?

    init(offlineOnly: Bool = false) {
        self.offlineOnly = offlineOnly
    }

    func reset() {
        task?.cancel()
        task = nil
        isRunning = false
        requestBody = nil
        unmapped = nil
        response = nil
        status = nil
        failed = false
    }

    func useResponseLocally() {
        guard let raw = rawResponse else { return }
        mode = .offline
        sample = raw
    }

    func start(_ service: CustomWorkflowService) {
        guard !isRunning else { return }
        reset()
        let selection = Self.selection(input)
        let mode: Mode = offlineOnly ? .offline : mode
        let sample = sample
        isRunning = true
        task = Task { [weak self] in
            defer {
                if !Task.isCancelled {
                    self?.isRunning = false
                    self?.task = nil
                    self?.completedRuns += 1
                }
            }
            do {
                try Task.checkCancellation()
                let result: CustomWorkflowPreviewResult
                switch mode {
                case .offline:
                    if sample.isEmpty {
                        let text = try await service.localRequestBody(selection: selection)
                        try Task.checkCancellation()
                        self?.requestBody = text
                        self?.status = tr("已在本机生成请求体，没有发送。")
                        return
                    }
                    result = try await service.simulate(selection: selection, response: sample)
                case .live:
                    result = try await service.preview(selection: selection) { [weak self] request, response in
                        guard !Task.isCancelled else { return }
                        self?.requestBody = request
                        self?.unmapped = response
                    }
                }
                try Task.checkCancellation()
                self?.requestBody = result.requestBodyText
                self?.response = result
                try result.validateForExecution()
                self?.status = mode == .offline ? tr("本地映射通过，没有发送。") : tr("测试成功")
            } catch {
                guard !Task.isCancelled else { return }
                self?.failed = true
                self?.status = error.localizedDescription
            }
        }
    }

    /// Never consult the active application, selection or clipboard for a test.
    private static func selection(_ raw: String) -> SelectionSnapshot {
        SelectionSnapshot(
            application: .init(displayName: "Example Editor", bundleIdentifier: "test.example.editor", processIdentifier: 0),
            rawText: raw, fullText: raw, processed: SelectionPreprocessor().prepare(raw),
            focusedElement: nil, selectedRange: nil, selectionBounds: nil, insertionBounds: nil,
            capturedAt: Date(), autoSelectedMode: nil
        )
    }
}
