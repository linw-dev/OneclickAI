import SwiftUI

// Use SwiftUI's State property wrapper explicitly. The macOS 27 SDK also exports
// an @State macro whose compiler plugin is missing from the Command Line Tools.
typealias ViewState<Value> = SwiftUI.State<Value>
