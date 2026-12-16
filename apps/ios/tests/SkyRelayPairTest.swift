import Foundation

@main
struct SkyRelayPairTest {
    static func main() throws {
        let text = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
        let now: Int64 = 1777777657
        guard let pair = SkyRelayPair(scan: text, now: now),
              let stored = pair.savedRecord("Ab123z"), let saved = SkyRelayPair(record: stored) else {
            fatalError("Missing valid scan or saved record")
        }
        precondition(pair.name == "Alex’s Mac" && pair.id == "123456789" && pair.login == "invite:ABCDEF23")
        precondition(saved.key == pair.key && saved.secret.isEmpty && saved.login == "Ab123z")
        precondition(pair.savedRecord("bad") == nil && SkyRelayPair(record: text) == nil)
        precondition(SkyRelayPair(scan: text, now: now + 120) == nil)
        precondition(SkyRelayPair(scan: text, now: now - 61) == nil)
        for invalid in ["https://example.org", text + "|extra", text + "\n",
                        text.replacingOccurrences(of: "SKY1", with: "SKY2"),
                        text.replacingOccurrences(of: "123456789", with: "example.org"),
                        text.replacingOccurrences(of: "ABCDEF23", with: "@abcdefg")] {
            precondition(SkyRelayPair(scan: invalid, now: now) == nil)
        }
        print("PASS: iOS paired Mac, expiry, offline QR payload and malformed input")
    }
}
