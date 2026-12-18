import Foundation

/// Parses a closed wire format. The QR cannot change the server or open a URL.
struct SkyDrivePair {
    let id: String
    let key: String
    let name: String
    let login: String
    let secret: String
    let expiry: Int64

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) == text.startIndex..<text.endIndex
    }

    init?(scan: String, now: Int64 = Int64(Date().timeIntervalSince1970)) {
        guard scan.utf8.count <= 320 else { return nil }
        let fields = scan.components(separatedBy: "|")
        guard fields.count == 7, fields[0] == "SKY1",
              Self.matches(fields[1], "[0-9]{9}"),
              Self.matches(fields[2], "[2-9A-HJ-NP-Z]{8}"),
              Self.matches(fields[3], "[0-9]{10}"),
              let expiry = Int64(fields[3]), expiry > now, expiry - now <= 180,
              Self.matches(fields[4], "[a-f0-9]{64}"),
              Self.matches(fields[5], "[a-f0-9]{64}"),
              Self.matches(fields[6], "(?:[a-f0-9]{2}){1,64}") else { return nil }
        var bytes = [UInt8]()
        var hex = fields[6][...]
        while !hex.isEmpty {
            guard let byte = UInt8(hex.prefix(2), radix: 16) else { return nil }
            bytes.append(byte)
            hex = hex.dropFirst(2)
        }
        guard let decoded = String(bytes: bytes, encoding: .utf8) else { return nil }
        let clean = decoded.replacingOccurrences(of: #"[\p{C}|]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        name = clean.isEmpty ? "Mac" : clean
        id = fields[1]
        key = fields[4]
        secret = fields[5]
        login = "invite:" + fields[2]
        self.expiry = expiry
    }

    func matches(remote: String, macKey: String) -> Bool {
        secret.isEmpty && id == remote && key == macKey
    }

    func savedRecord(_ credential: String) -> String? {
        guard Self.matches(credential, "[A-Za-z0-9]{6}") else { return nil }
        return [id,key,credential,name].joined(separator: "|")
    }

    init?(record: String) {
        let fields = record.components(separatedBy: "|")
        guard fields.count == 4, Self.matches(fields[0], "[0-9]{9}"),
              Self.matches(fields[1], "[a-f0-9]{64}"),
              Self.matches(fields[2], "[A-Za-z0-9]{6}"),
              (1...64).contains(fields[3].utf8.count) else { return nil }
        id = fields[0]
        key = fields[1]
        login = fields[2]
        name = fields[3]
        secret = ""
        expiry = .max
    }
}
