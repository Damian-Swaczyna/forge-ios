import Foundation

/// The solid pieces of the machines, read from the file written by tools/anatomy/build_model.py. Metres, in the same directions
/// as `AnatomyModel`. A piece is only unpacked when an exercise needs it, because nobody looks at all of them at once.
public struct EquipmentModels: Sendable {
    public enum Look: String, Codable, Sendable, CaseIterable {
        case frame, steel, plastic, rubber, grip, pad, padEdge = "pad_edge", accent, plate, plateEdge = "plate_edge", hole
    }
    /// All triangles of one material in one piece, around the place where the piece turns.
    public struct Part: Sendable {
        public let look: Look
        public let positions: [Float]
        public let normals: [Float]
        public let indices: [UInt16]
    }
    /// What a weight stack is made of. Its plates are separate, because how many of them move depends on the set.
    public enum StackPiece: String, Sendable, CaseIterable { case plate, head, extra, pin }

    private struct Header: Decodable {
        struct Part: Decodable {
            var look: Look
            var vertices: Int
            var indices: Int
            /// Every part starts at a multiple of four.
            var size: Int { (vertices * 10 + indices * 2 + 3) / 4 * 4 }
        }
        var pieces: [[Part]]
        var stack: [String: Int]
    }
    private let data: Data
    private let header: Header
    /// Where each piece starts in the file.
    private let starts: [Int]
    public var count: Int { header.pieces.count }

    public init(data source: Data) throws {
        data = Data(source)
        let (head, first) = try FileHead.read(data, mark: "FORGEEQ2")
        let header = try JSONDecoder().decode(Header.self, from: head)
        var at = first, starts: [Int] = []
        for piece in header.pieces {
            starts.append(at)
            for part in piece {
                guard (1...65_536).contains(part.vertices), (0...6_000_000).contains(part.indices), part.indices % 3 == 0 else { throw AnatomyModel.FormatError() }
                at += part.size
            }
        }
        guard at <= data.count, StackPiece.allCases.allSatisfy({ name in header.stack[name.rawValue].map { header.pieces.indices.contains($0) } ?? false }) else { throw AnatomyModel.FormatError() }
        self.header = header
        self.starts = starts
    }

    public func stackPiece(_ name: StackPiece) -> Int { header.stack[name.rawValue] ?? 0 }

    /// Unpacks one piece. Empty when there is no such piece.
    public func piece(_ number: Int) -> [Part] {
        guard header.pieces.indices.contains(number) else { return [] }
        var at = starts[number]
        return data.withUnsafeBytes { bytes in
            header.pieces[number].map { item in
                defer { at += item.size }
                var positions = [Float](repeating: 0, count: item.vertices * 3), normals = positions
                for v in 0..<item.vertices {
                    for k in 0..<3 {
                        positions[3 * v + k] = Float(Int16(littleEndian: bytes.loadUnaligned(fromByteOffset: at + v * 10 + 2 * k, as: Int16.self))) / 10_000
                        normals[3 * v + k] = Float(bytes.loadUnaligned(fromByteOffset: at + v * 10 + 6 + k, as: Int8.self)) / 127
                    }
                }
                let first = at + item.vertices * 10, last = UInt16(item.vertices - 1)
                // A broken file must not make the graphics chip read outside of the list.
                let indices = (0..<item.indices).map { min(last, UInt16(littleEndian: bytes.loadUnaligned(fromByteOffset: first + 2 * $0, as: UInt16.self))) }
                return Part(look: item.look, positions: positions, normals: normals, indices: indices)
            }
        }
    }
}

/// The start of the app's own files: eight letters, the length of a description in JSON, and the description.
enum FileHead {
    static func read(_ data: Data, mark: String) throws -> (head: Data, next: Int) {
        guard data.startIndex == 0, data.count > 12, data.prefix(8).elementsEqual(mark.utf8) else { throw AnatomyModel.FormatError() }
        let size = data[8..<12].reversed().reduce(0) { $0 << 8 | Int($1) }
        guard data.count >= 12 + size else { throw AnatomyModel.FormatError() }
        return (Data(data[12..<(12 + size)]), 12 + size)
    }
}
