// Verify the published feed without opening login Keychain or mounting an image.
// Sparkle 2.11 signs the byte prefix before the final signatures comment.
import CryptoKit
import Foundation

func require(_ valid: Bool, _ message: String) {
    if !valid {
        FileHandle.standardError.write(Data(("Update verification failed: " + message + "\n").utf8))
        exit(1)
    }
}

func contents(_ path: String) throws -> String {
    try String(contentsOfFile: path, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
}

require(CommandLine.arguments.count == 3, "swift Scripts/verify_update.swift appcast.xml release.dmg")
let file = URL(fileURLWithPath: CommandLine.arguments[2])
let version = try contents("VERSION")
let build = try contents("BUILD_NUMBER")
let name = "OneclickAI-\(version)-macOS-universal-adhoc.dmg"
require(file.lastPathComponent == name, "unexpected disk image name")
let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let keyText = try contents("Scripts/Updates.pub")
let key = try Curve25519.Signing.PublicKey(rawRepresentation: Data(base64Encoded: keyText) ?? Data())
guard let marker = data.range(of: Data("<!-- sparkle-signatures:".utf8), options: .backwards) else {
    require(false, "missing feed signature")
    exit(1)
}
let signatureBlock = String(decoding: data[marker.lowerBound...], as: UTF8.self)
guard let match = signatureBlock.wholeMatch(of: /<!-- sparkle-signatures:\s+edSignature: ([A-Za-z0-9+\/=]+)\s+length: ([0-9]+)\s+-->\s*/),
      Int(match.2) == marker.lowerBound, let signature = Data(base64Encoded: String(match.1)) else {
    require(false, "invalid feed signature block")
    exit(1)
}
let xml = data[..<marker.lowerBound]
require(key.isValidSignature(signature, for: xml), "feed signature does not match the app's public key")
let document = try XMLDocument(data: xml, options: [.nodeLoadExternalEntitiesNever])
func element(_ parent: XMLElement?, _ name: String) -> XMLElement {
    let matching = parent?.elements(forName: name) ?? []
    require(matching.count == 1, "missing or repeated \(name)")
    return matching[0]
}

let channel = element(document.rootElement(), "channel")
require(element(channel, "sparkle:bundleIdentifier").stringValue == "com.oneclickai.menubar", "wrong application")
let item = element(channel, "item")
require(element(item, "sparkle:version").stringValue == build, "build number")
require(element(item, "sparkle:shortVersionString").stringValue == version, "display version")
require(element(item, "sparkle:minimumSystemVersion").stringValue == "13.0", "macOS requirement")
let enclosure = element(item, "enclosure")
let url = "https://github.com/linw-dev/OneclickAI/releases/download/v\(version)/\(name)"
require(enclosure.attribute(forName: "url")?.stringValue == url, "unexpected download URL")
let image = try Data(contentsOf: file, options: .mappedIfSafe)
require(enclosure.attribute(forName: "length")?.stringValue == String(image.count), "disk image length")
let encoded = enclosure.attribute(forName: "sparkle:edSignature")?.stringValue ?? ""
require(key.isValidSignature(Data(base64Encoded: encoded) ?? Data(), for: image), "disk image signature")
print("Verified signed feed and DMG for OneclickAI \(version) (\(build)).")
