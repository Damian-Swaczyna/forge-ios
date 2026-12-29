import Foundation

/// The 3D figure, read from the file written by tools/anatomy/build_model.py.
public struct AnatomyModel: Sendable {
    public enum Tissue: String, Codable, Sendable { case muscle, neutral, tendon, bone, skin }
    public struct Part: Sendable {
        public let tissue: Tissue
        public let muscle: MuscleGroup?
        /// Metres, three per vertex: x to the body's left, y to the back, z up.
        public let positions: [Float]
        public let normals: [Float]
        /// How much ambient light reaches each vertex, 0...1.
        public let light: [Float]
        /// Two per vertex, in millimetres: across and along the muscle fibres.
        public let fibres: [Float]
        public let indices: [UInt16]
        /// Four per vertex: the joints it follows and how strongly (the four add up to 1).
        public let bones: [UInt8]
        public let weights: [Float]
    }
    public struct FormatError: Error {}

    public let parts: [Part]
    /// Where each joint is when the figure stands still, in metres.
    public let joints: [SIMD3<Float>]

    private struct Header: Decodable {
        var bones: [String]
        var joints: [[Float]]
        var parts: [PartHeader]
    }
    private struct PartHeader: Decodable {
        var kind: Tissue
        var muscle: MuscleGroup?
        var mirrored: Bool
        var vertices: Int
        var indices: Int
    }

    public init(data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.count > 12, bytes[0..<8].elementsEqual("FORGE3D2".utf8) else { throw FormatError() }
        let headerSize = bytes[8..<12].enumerated().reduce(0) { $0 + Int($1.element) << (8 * $1.offset) }
        guard bytes.count >= 12 + headerSize else { throw FormatError() }
        let header = try JSONDecoder().decode(Header.self, from: Data(bytes[12..<(12 + headerSize)]))
        guard header.bones.count == header.joints.count, header.bones.count <= 255, header.joints.allSatisfy({ $0.count == 3 }) else { throw FormatError() }
        let joints = header.joints.map { SIMD3($0[0], $0[1], $0[2]) }
        // "handR" becomes "handL" on the mirrored side; the spine stays.
        let opposite = header.bones.enumerated().map { index, name in
            let other = name.hasSuffix("R") ? "L" : name.hasSuffix("L") ? "R" : ""
            return UInt8(other.isEmpty ? index : header.bones.firstIndex(of: name.dropLast() + other) ?? index)
        }
        var at = 12 + headerSize
        var parts: [Part] = []
        for header in header.parts {
            guard header.vertices >= 0, header.indices >= 0, header.vertices <= 65_536,
                  bytes.count - at >= header.vertices * 22 + header.indices * 2 else { throw FormatError() }
            var positions: [Float] = [], normals: [Float] = [], light: [Float] = [], fibres: [Float] = [], bones: [UInt8] = [], weights: [Float] = []
            positions.reserveCapacity(header.vertices * 3)
            normals.reserveCapacity(header.vertices * 3)
            light.reserveCapacity(header.vertices)
            fibres.reserveCapacity(header.vertices * 2)
            bones.reserveCapacity(header.vertices * 4)
            weights.reserveCapacity(header.vertices * 4)
            func short(_ i: Int) -> Float { Float(Int16(bitPattern: UInt16(bytes[i]) | UInt16(bytes[i + 1]) << 8)) }
            for v in 0..<header.vertices {
                let p = at + v * 22
                for k in 0..<3 { positions.append(short(p + 2 * k) / 16_000) }
                for k in 0..<3 { normals.append(Float(Int8(bitPattern: bytes[p + 6 + k])) / 127) }
                light.append(Float(bytes[p + 9]) / 255)
                for k in 0..<2 { fibres.append(short(p + 10 + 2 * k) / 32) }
                for k in 0..<4 {
                    bones.append(bytes[p + 14 + k])
                    weights.append(Float(bytes[p + 18 + k]) / 255)
                }
            }
            at += header.vertices * 22
            var indices = (0..<header.indices).map { UInt16(bytes[at + 2 * $0]) | UInt16(bytes[at + 2 * $0 + 1]) << 8 }
            at += header.indices * 2
            guard header.indices % 3 == 0, indices.allSatisfy({ Int($0) < header.vertices }), bones.allSatisfy({ Int($0) < joints.count }) else { throw FormatError() }
            parts.append(Part(tissue: header.kind, muscle: header.muscle, positions: positions, normals: normals, light: light, fibres: fibres, indices: indices, bones: bones, weights: weights))
            guard header.mirrored else { continue }
            for v in 0..<header.vertices {
                positions[3 * v].negate()
                normals[3 * v].negate()
            }
            bones = bones.map { opposite[Int($0)] }
            // A mirrored triangle has to be turned around to keep facing out.
            for t in stride(from: 0, to: indices.count, by: 3) { indices.swapAt(t + 1, t + 2) }
            parts.append(Part(tissue: header.kind, muscle: header.muscle, positions: positions, normals: normals, light: light, fibres: fibres, indices: indices, bones: bones, weights: weights))
        }
        self.parts = parts
        self.joints = joints
    }
}
