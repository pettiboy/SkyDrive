import Foundation

@main
struct SkyDrivePairTest {
    static func main() throws {
        let text = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
        let now: Int64 = 1777777657
        guard let pair = SkyDrivePair(scan: text, now: now),
              let stored = pair.savedRecord("Ab123z"), let saved = SkyDrivePair(record: stored) else {
            fatalError("Missing valid scan or saved record")
        }
        precondition(pair.name == "Alex’s Mac" && pair.id == "123456789" && pair.login == "invite:ABCDEF23")
        precondition(saved.key == pair.key && saved.secret.isEmpty && saved.login == "Ab123z")
        precondition(saved.expiry == .max && saved.matches(remote: pair.id, macKey: pair.key))
        precondition(!pair.matches(remote: pair.id, macKey: pair.key))
        precondition(!saved.matches(remote: "987654321", macKey: pair.key))
        precondition(!saved.matches(remote: pair.id, macKey: "different"))
        precondition(pair.savedRecord("bad") == nil && SkyDrivePair(record: text) == nil)
        precondition(SkyDrivePair(scan: text, now: now + 120) == nil)
        precondition(SkyDrivePair(scan: text, now: now - 61) == nil)
        for invalid in ["https://example.org", text + "|extra", text + "\n",
                        text.replacingOccurrences(of: "SKY1", with: "SKY2"),
                        text.replacingOccurrences(of: "123456789", with: "example.org"),
                        text.replacingOccurrences(of: "ABCDEF23", with: "@abcdefg")] {
            precondition(SkyDrivePair(scan: invalid, now: now) == nil)
        }
        print("PASS: iOS paired Mac, expiry, offline QR payload and malformed input")
    }
}
