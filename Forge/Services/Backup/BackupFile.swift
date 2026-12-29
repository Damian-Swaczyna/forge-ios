import CommonCrypto
import CryptoKit
import Foundation

/// An encrypted backup file: a header anyone can read, then numbered parts that only the password opens.
///
///     "FORGEBAK" | header length (4 bytes) | header (JSON) | key check | part 0 | part 1 | ...
///
/// The key check and each part are stored as: length (8 bytes) | nonce (12) | encrypted data | tag (16).
/// Every part is sealed together with the header and its own number, so parts can't be changed, swapped or left out unnoticed.
enum BackupFile {
    static let magic = Data("FORGEBAK".utf8)
    static let formatVersion = 2
    static let iterations = 600_000

    struct Header: Codable, Equatable {
        var version = BackupFile.formatVersion
        var kdf = "PBKDF2-HMAC-SHA256"
        var iterations = BackupFile.iterations
        var salt: Data
        var cipher = "AES-256-GCM"
        var parts: Int
    }

    fileprivate static let check = Data("FORGE".utf8)
    fileprivate static let checkNumber = UInt32.max

    /// Slow on purpose: every guess of a password costs this much.
    static func key(password: String, salt: Data, iterations: Int) throws -> SymmetricKey {
        // "ó" can be typed as one sign or as two. Both have to give the same key.
        let secret = Array(password.precomposedStringWithCanonicalMapping.utf8)
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = secret.withUnsafeBytes { secret in
            salt.withUnsafeBytes { salt in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), secret.baseAddress?.assumingMemoryBound(to: CChar.self), secret.count,
                                     salt.baseAddress?.assumingMemoryBound(to: UInt8.self), salt.count,
                                     CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(iterations), &bytes, bytes.count)
            }
        }
        guard status == kCCSuccess else { throw BackupError.encryption }
        defer { for i in bytes.indices { bytes[i] = 0 } }
        return SymmetricKey(data: bytes)
    }

    static func randomSalt() throws -> Data {
        var bytes = [UInt8](repeating: 0, count: 16)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { throw BackupError.encryption }
        return Data(bytes)
    }

    static func isEncrypted(_ data: Data) -> Bool { data.prefix(magic.count) == magic }

    fileprivate static func label(_ start: Data, _ number: UInt32) -> Data { Data(SHA256.hash(data: start)) + number.bytes }
}

private extension FixedWidthInteger {
    var bytes: Data { withUnsafeBytes(of: bigEndian) { Data($0) } }
}

/// Writes part after part, so that hundreds of photos never have to be in memory together.
struct BackupWriter {
    private let handle: FileHandle
    private let key: SymmetricKey
    private let start: Data
    private let expected: Int
    private var written = 0

    init(url: URL, password: String, parts: Int) throws {
        let header = BackupFile.Header(salt: try BackupFile.randomSalt(), parts: parts)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let json = try encoder.encode(header)
        start = BackupFile.magic + UInt32(json.count).bytes + json
        key = try BackupFile.key(password: password, salt: header.salt, iterations: header.iterations)
        expected = parts
        try start.write(to: url, options: .completeFileProtection)
        handle = try FileHandle(forWritingTo: url)
        _ = try handle.seekToEnd()
        try seal(BackupFile.check, BackupFile.checkNumber)
    }

    /// Returns the part's number.
    @discardableResult
    mutating func add(_ data: Data) throws -> Int {
        try seal(data, UInt32(written))
        written += 1
        return written - 1
    }

    func finish() throws {
        guard written == expected else { throw BackupError.encryption }
        try handle.synchronize()
        try handle.close()
    }

    private func seal(_ data: Data, _ number: UInt32) throws {
        // CryptoKit picks a new random nonce for each call.
        guard let sealed = try AES.GCM.seal(data, using: key, authenticating: BackupFile.label(start, number)).combined else { throw BackupError.encryption }
        try handle.write(contentsOf: UInt64(sealed.count).bytes)
        try handle.write(contentsOf: sealed)
    }
}

struct BackupReader: Sendable {
    let header: BackupFile.Header
    private let data: Data
    private let start: Data
    private let key: SymmetricKey
    private let ranges: [Range<Int>]

    /// Checks the password and the layout of the file. `verify` checks the content.
    init(data: Data, password: String) throws {
        var position = data.startIndex
        func take(_ count: Int) throws -> Range<Int> {
            guard count >= 0, count <= data.endIndex - position else { throw BackupError.damaged }
            defer { position += count }
            return position..<(position + count)
        }
        func number(_ count: Int) throws -> Int {
            let value = data[try take(count)].reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
            guard value <= UInt64(Int32.max) else { throw BackupError.damaged }
            return Int(value)
        }
        guard BackupFile.isEncrypted(data) else { throw BackupError.unreadable }
        _ = try take(BackupFile.magic.count)
        let json = data[try take(try number(4))]
        // The version comes first: a newer header may look different.
        struct Version: Decodable { var version: Int }
        guard let version = try? JSONDecoder().decode(Version.self, from: json) else { throw BackupError.damaged }
        guard version.version <= BackupFile.formatVersion else { throw BackupError.newerVersion }
        guard let header = try? JSONDecoder().decode(BackupFile.Header.self, from: json), header.kdf == "PBKDF2-HMAC-SHA256", header.cipher == "AES-256-GCM",
              (100_000...10_000_000).contains(header.iterations), header.salt.count >= 16, header.parts >= 1 else { throw BackupError.damaged }
        start = Data(data[data.startIndex..<position])
        let check = try take(try number(8))
        var ranges: [Range<Int>] = []
        while position < data.endIndex { ranges.append(try take(try number(8))) }
        guard ranges.count == header.parts else { throw BackupError.damaged }

        key = try BackupFile.key(password: password, salt: header.salt, iterations: header.iterations)
        guard let box = try? AES.GCM.SealedBox(combined: data[check]),
              (try? AES.GCM.open(box, using: key, authenticating: BackupFile.label(start, BackupFile.checkNumber))) == BackupFile.check else { throw BackupError.wrongPassword }
        self.header = header
        self.data = data
        self.ranges = ranges
    }

    func part(_ number: Int) throws -> Data {
        guard ranges.indices.contains(number), let box = try? AES.GCM.SealedBox(combined: data[ranges[number]]),
              let open = try? AES.GCM.open(box, using: key, authenticating: BackupFile.label(start, UInt32(number))) else { throw BackupError.damaged }
        return open
    }

    /// Opens every part once, so that damage is found before anything is restored.
    func verify() throws {
        for number in ranges.indices { try autoreleasepool { _ = try part(number) } }
    }
}

enum BackupError: LocalizedError, Equatable {
    case unreadable, newerVersion, wrongPassword, damaged, encryption, invalid(String)
    var errorDescription: String? {
        switch self {
        case .unreadable: "To nie jest kopia danych FORGE."
        case .newerVersion: "Ta kopia pochodzi z nowszej wersji FORGE. Zaktualizuj aplikację."
        case .wrongPassword: "Hasło jest nieprawidłowe. Sprawdź wielkość liter i układ klawiatury."
        case .damaged: "Plik kopii jest uszkodzony albo niepełny. Twoje dane w FORGE się nie zmieniły."
        case .encryption: "Nie udało się zaszyfrować kopii. Spróbuj jeszcze raz."
        case .invalid(let what): "Kopia zawiera błędne dane (\(what)), więc nic nie zostało przywrócone."
        }
    }
}
