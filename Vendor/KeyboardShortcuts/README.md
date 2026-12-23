# KeyboardShortcuts

The MIT-licensed sources and [license](license) come from
[sindresorhus/KeyboardShortcuts 2.4.0](https://github.com/sindresorhus/KeyboardShortcuts/tree/1aef85578fdd4f9eaeeb8d53b7b4fc31bf08fe27).
This is the same revision previously pinned in Package.resolved.

OneclickAI keeps a local copy so a clean build works offline with just the
Swift Command Line Tools. The root manifest builds these sources as a separate
Swift 5 target so tagged releases can be consumed as a SwiftPM dependency.
The standalone package manifest uses Swift tools 6.0, matches
the app's macOS 13 deployment target and omits upstream tests. Matching targets
avoids linking the legacy macOS 10.15 compatibility library for Intel.
The recorder compiles its previews only where the
Xcode preview module is available. ViewModifiers.swift uses a type alias for the SwiftUI State property wrapper to avoid a missing macro plugin on macOS 27. Localization searches the packaged app's
Resources directory first and supports both the app and standalone bundle names.
Keep these changes and the third-party notice in sync when updating.
