import Foundation

/// The machines, read from the file written by tools/anatomy/build_model.py. Metres, in the same directions as `AnatomyModel`.
/// The pieces of a weight stack are the model "stack".
public struct EquipmentModels: Sendable {
    public enum Look: String, Codable, Sendable, CaseIterable {
        case frame, steel, plastic, rubber, grip, pad, padEdge = "pad_edge", accent, plate, plateEdge = "plate_edge", hole
    }
    /// All triangles of one material in one rigid group.
    public struct Part: Sendable {
        public let look: Look
        public let positions: [Float]
        public let normals: [Float]
        public let indices: [UInt16]
    }
    /// Parts that move together, around one axle.
    public struct Group: Sendable {
        public let name: String
        public let pivot: SIMD3<Float>
        public let parts: [Part]
    }
    /// Where the weight stack stands. The plates are not in the file, because how many of them move depends on the set.
    public struct Stack: Sendable {
        /// The middle of its lower side.
        public let base: SIMD3<Float>
        public let plates: Int
        public let pitch: Float
    }
    public struct Machine: Sendable {
        public let groups: [Group]
        public let stack: Stack?
    }

    public let machines: [String: Machine]
    public subscript(name: String) -> Machine? { machines[name] }

    private struct Header: Decodable {
        struct Part: Decodable {
            var look: Look
            var vertices: Int
            var indices: Int
        }
        struct Group: Decodable {
            var name: String
            var pivot: [Float]
            var parts: [Part]
        }
        struct Stack: Decodable {
            var at: [Float]
            var plates: Int
            var pitch: Float
        }
        struct Machine: Decodable {
            var groups: [Group]
            var stack: Stack?
        }
        /// In the order of the file.
        struct Entry: Decodable {
            var name: String
            var machine: Machine
        }
        var models: [Entry]
    }

    public init(data: Data) throws {
        let bytes = [UInt8](data)
        guard bytes.count > 12, bytes[0..<8].elementsEqual("FORGEEQ1".utf8) else { throw AnatomyModel.FormatError() }
        let headerSize = bytes[8..<12].enumerated().reduce(0) { $0 + Int($1.element) << (8 * $1.offset) }
        guard bytes.count >= 12 + headerSize else { throw AnatomyModel.FormatError() }
        let header = try JSONDecoder().decode(Header.self, from: Data(bytes[12..<(12 + headerSize)]))
        var at = 12 + headerSize
        func short(_ p: Int) -> UInt16 { UInt16(bytes[p]) | UInt16(bytes[p + 1]) << 8 }
        func part(_ item: Header.Part) throws -> Part {
            guard (0...65_536).contains(item.vertices), item.indices >= 0, item.indices % 3 == 0, bytes.count - at >= item.vertices * 10 + item.indices * 2 else { throw AnatomyModel.FormatError() }
            var positions: [Float] = [], normals: [Float] = []
            positions.reserveCapacity(item.vertices * 3)
            normals.reserveCapacity(item.vertices * 3)
            for v in 0..<item.vertices {
                let p = at + v * 10
                for k in 0..<3 {
                    positions.append(Float(Int16(bitPattern: short(p + 2 * k))) / 10_000)
                    normals.append(Float(Int8(bitPattern: bytes[p + 6 + k])) / 127)
                }
            }
            at += item.vertices * 10
            let indices = (0..<item.indices).map { short(at + 2 * $0) }
            at += item.indices * 2
            // Every part starts at a multiple of four.
            at += (4 - (at - 12 - headerSize) % 4) % 4
            guard indices.allSatisfy({ Int($0) < item.vertices }) else { throw AnatomyModel.FormatError() }
            return Part(look: item.look, positions: positions, normals: normals, indices: indices)
        }
        var machines: [String: Machine] = [:]
        for entry in header.models {
            let groups = try entry.machine.groups.map { group -> Group in
                guard group.pivot.count == 3 else { throw AnatomyModel.FormatError() }
                return Group(name: group.name, pivot: SIMD3(group.pivot[0], group.pivot[1], group.pivot[2]), parts: try group.parts.map(part))
            }
            let stack = try entry.machine.stack.map { item -> Stack in
                guard item.at.count == 3, (1...60).contains(item.plates), item.pitch > 0 else { throw AnatomyModel.FormatError() }
                return Stack(base: SIMD3(item.at[0], item.at[1], item.at[2]), plates: item.plates, pitch: item.pitch)
            }
            machines[entry.name] = Machine(groups: groups, stack: stack)
        }
        self.machines = machines
    }
}
