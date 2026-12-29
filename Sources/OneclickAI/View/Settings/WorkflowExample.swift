import SwiftUI

/// The empty state is a working example, kept out of preferences and the menu
/// until the user explicitly creates a workflow. The sample has no endpoint.
enum WorkflowExample {
    static var template: CustomWorkflow {
        CustomWorkflow(name: tr("评审草稿"), requestBodyTemplate: #"{"note":{{selection.rawText}}}"#,
                       responseDisplayPath: "summary", responseApplyPath: "text", responseErrorPath: "error")
    }

    static var input: String { tr("本周五进行设计评审。") }

    static var json: String {
        InterfaceLanguage.current == .english
            ? #"{"summary":"Design review","text":"Friday at 3 pm","error":null}"#
            : #"{"summary":"设计评审","text":"周五下午三点","error":null}"#
    }

    static var html: String {
        InterfaceLanguage.current == .english
            ? #"<section><p class="answer">Friday at 3 pm</p></section>"#
            : #"<section><p class="answer">周五下午三点</p></section>"#
    }
}

struct WorkflowExampleView: View {
    let create: (CustomWorkflow) -> Void
    @ViewState private var draft = WorkflowExample.template
    @StateObject private var tester = WorkflowTestModel(offlineOnly: true)
    @ViewState private var started = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    Label {
                        Text(tr("试用离线示例")).font(.system(size: 15, weight: .semibold))
                    } icon: {
                        Image(systemName: "doc.text.magnifyingglass").foregroundStyle(Color.settingsAccent)
                    }
                    Spacer(minLength: 0)
                    Button(tr("从模板创建")) { create(draft) }
                        .buttonStyle(SettingsActionStyle(prominent: true))
                        .help(tr("仅保存模板和字段路径。测试文本和响应不会保存。"))
                }
                Text(tr("示例仅供本地试用。创建时只保留模板和字段路径，地址留空。"))
                    .font(.system(size: 12))
                    .foregroundStyle(Color.settingsMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            WorkflowTestView(workflow: $draft, model: tester)
        }
        .onAppear {
            guard !started else { return }
            started = true
            tester.input = WorkflowExample.input
            tester.sample = WorkflowExample.json
            tester.start(CustomWorkflowService(workflow: draft))
        }
    }
}
