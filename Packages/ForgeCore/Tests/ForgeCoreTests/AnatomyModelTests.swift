import Foundation
import Testing
@testable import ForgeCore

@Suite struct AnatomyModelTests {
    private func file(indices: [UInt8] = [0, 0, 1, 0, 2, 0]) -> Data {
        var head = Array(#"{"bones":["pelvis","handR","handL"],"joints":[[0,0,1],[-1,0,1],[1,0,1]],"parts":[{"kind":"muscle","muscle":"chest","mirrored":true,"vertices":3,"indices":3}]}"#.utf8)
        while head.count % 4 != 0 { head.append(32) }
        var out = Data("FORGE3D2".utf8)
        out.append(contentsOf: [UInt8(head.count), 0, 0, 0])
        out.append(contentsOf: head)
        // x = 1 m, y = -1 m, z = 0; normal +x; half light; fibre 1 mm across, -1 mm along; follows the right hand and the pelvis.
        let vertex: [UInt8] = [0x80, 0x3E, 0x80, 0xC1, 0, 0, 127, 0, 0, 128, 32, 0, 0xE0, 0xFF, 1, 0, 0, 0, 204, 51, 0, 0]
        for _ in 0..<3 { out.append(contentsOf: vertex) }
        out.append(contentsOf: indices)
        return out
    }

    @Test func readsAndMirrors() throws {
        let parts = try AnatomyModel(data: file()).parts
        #expect(parts.count == 2 && parts.allSatisfy { $0.muscle == .chest && $0.tissue == .muscle })
        #expect(Array(parts[0].positions.prefix(3)) == [1, -1, 0] && parts[0].normals[0] == 1 && Array(parts[0].fibres.prefix(2)) == [1, -1])
        #expect(parts[1].positions[0] == -1 && parts[1].positions[1] == -1 && parts[1].normals[0] == -1)
        #expect(parts[0].indices == [0, 1, 2] && parts[1].indices == [0, 2, 1])
        #expect(Array(parts[0].bones.prefix(4)) == [1, 0, 0, 0] && Array(parts[1].bones.prefix(4)) == [2, 0, 0, 0])
        #expect(Array(parts[0].weights.prefix(4)) == [0.8, 0.2, 0, 0])
        #expect(try AnatomyModel(data: file()).joints[1] == SIMD3(-1, 0, 1))
    }

    @Test func refusesBrokenFiles() {
        #expect(throws: AnatomyModel.FormatError.self) { try AnatomyModel(data: Data()) }
        #expect(throws: AnatomyModel.FormatError.self) { try AnatomyModel(data: Data(repeating: 1, count: 100)) }
        #expect(throws: AnatomyModel.FormatError.self) { try AnatomyModel(data: self.file().dropLast()) }
        #expect(throws: AnatomyModel.FormatError.self) { try AnatomyModel(data: self.file(indices: [0, 0, 1, 0, 9, 0])) }
    }
}
