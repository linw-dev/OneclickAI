import SwiftUI

/// The preset identifies the icon. Custom endpoint names never become resource paths.
struct ProviderIcon: View {
    let kind: AIProviderKind
    let size: CGFloat

    // SwiftPM copies standalone SVGs without compiling an asset catalog.
    // Decode each bundled mark once, even when the search query changes.
    private static var images: [String: NSImage] = [:]

    private static func image(for mark: String) -> NSImage? {
        if let image = images[mark] { return image }
        let image = Bundle.oneclick.image(forResource: "provider-\(mark).svg")
        images[mark] = image
        return image
    }

    var body: some View {
        Group {
            if let mark = kind.providerMark, let image = Self.image(for: mark) {
                Image(nsImage: image)
                    .renderingMode(mark.hasSuffix("-color") ? .original : .template)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.primary)
            } else {
                Image(systemName: "server.rack")
                    .font(.system(size: size * 0.8, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private extension AIProviderKind {
    // Lobe Icons uses the -color suffix for full-color artwork.
    var providerMark: String? {
        switch self {
        case .openAI: "openai"
        case .azureOpenAI: "azure-color"
        case .deepSeek: "deepseek-color"
        case .gemini: "gemini-color"
        case .claude: "claude-color"
        case .grok: "grok"
        case .groq: "groq"
        case .openRouter: "openrouter"
        case .together: "together-color"
        case .fireworks: "fireworks-color"
        case .perplexity: "perplexity-color"
        case .mistral: "mistral-color"
        case .cohere: "cohere-color"
        case .cerebras: "cerebras"
        case .nvidia: "nvidia-color"
        case .huggingFace: "huggingface-color"
        case .moonshot: "moonshot"
        case .moonshotIntl: "kimi"
        case .siliconFlow, .siliconFlowIntl: "siliconcloud-color"
        case .zhipu: "zhipu-color"
        case .zai: "zai"
        case .volcengine: "volcengine-color"
        case .minimax, .minimaxIntl: "minimax-color"
        case .baichuan: "baichuan-color"
        case .qwen, .qwenIntl: "qwen-color"
        case .qianfan: "baiducloud-color"
        case .hunyuan: "hunyuan-color"
        case .ollama: "ollama"
        case .lmStudio: "lmstudio"
        case .vllm: "vllm-color"
        case .custom: nil
        }
    }
}
