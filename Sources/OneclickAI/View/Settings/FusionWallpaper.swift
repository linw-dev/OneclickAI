import SwiftUI

/// A single bundled background shared by settings previews and output choices.
struct FusionWallpaper: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private static let sky = Bundle.oneclick.image(forResource: "PreviewSky.png")

    var body: some View {
        Color.settingsSelection
            .overlay {
                if !reduceTransparency, let image = Self.sky {
                    Image(nsImage: image).resizable().scaledToFill()
                        .overlay(Color.black.opacity(scheme == .dark ? 0.52 : 0))
                }
            }
            .clipped()
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}
