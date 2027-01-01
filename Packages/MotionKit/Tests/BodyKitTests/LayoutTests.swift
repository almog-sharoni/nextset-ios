@testable import BodyKit
import Testing

/// A compute kernel writes one point per thread: within one dispatch no point may appear twice.
@Test(arguments: [BodyMesh.Kind.man, .woman])
func noPassWritesAPointTwice(_ kind: BodyMesh.Kind) throws {
    let mesh = try Golden.mesh(kind)
    func unique(_ a: ArraySlice<UInt16>) -> Bool { Set(a).count == a.count }
    #expect(unique(mesh.openIndex[...]))
    for t in mesh.corrections { #expect(unique(mesh.correctionIndex[t.indexStart..<t.indexStart + t.count])) }
    for r in mesh.swells { #expect(unique(mesh.swellIndex[r.start..<r.start + r.count])) }
    for r in mesh.tauts { #expect(unique(mesh.tautIndex[r.start..<r.start + r.count])) }
    // The order of the passes: corrections in file order, then the swellings.
    #expect(mesh.corrections.map(\.joint) == Array(0..<BodyShape.joints.count))
    #expect(mesh.tauts.map(\.kind) == [7, 5])
}
