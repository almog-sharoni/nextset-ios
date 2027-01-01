import BodyKit
import Foundation
import MotionKit

/// Writes one picture as the drawing step gets it, for `scripts/body-shader-check.sh`, which runs the shader on Linux:
/// blocks of a four-letter tag, uint32 number of bytes, bytes.
func scene(_ a: [String]) throws {
    guard a.count == 8, let movement = Movement.withID(a[0]), let u = Double(a[2]), let yaw = Double(a[3]), let width = Double(a[4]), let height = Double(a[5]) else {
        throw Failure(description: "scene <movement> <man|woman> <place 0...1> <angle> <width> <height> <colours> <out>")
    }
    let body = try BodyMesh(a[1] == "woman" ? .woman : .man), look = NeutralLook(), dark = a[6].hasPrefix("dark")
    // Colours: "light" or "dark", then the 10 colours of the body and the 9 of the equipment, separated by commas.
    let hex = a[6].split(separator: ",").dropFirst().compactMap { UInt32($0, radix: 16) }
    guard hex.count == 19 else { throw Failure(description: "19 colours are needed") }
    let colours = BodyColours(body: hex[0], shade: hex[1], shorts: hex[2], top: hex[3], hair: hex[4], sock: hex[5], shoe: hex[6], sole: hex[7],
                              main: hex[8], helping: hex[9], gear: Array(hex[10...]))
    let scene = BodyScene(movement, body: body), angle = yaw.isNaN ? movement.view.yaw : yaw, pitch = movement.view.pitch
    let fits = scene.stage.framing.fits(yaw: angle, pitch: pitch, fieldOfView: look.fieldOfView, aspect: width / height)
    let moment = scene.stage.moment(atProgress: u)
    let eye = BodyEye(scene.stage.framing.shot(fits, deep: u), yaw: angle, pitch: pitch, fieldOfView: look.fieldOfView, aspect: width / height)
    let studio = scene.studio(eye: eye, yaw: angle, moment: moment, light: look.light(dark: dark), colours: colours, floor: true)

    var out = Data()
    func put<T: BitwiseCopyable>(_ tag: String, _ list: [T]) {
        out.append(contentsOf: Array(tag.utf8))
        let bytes = list.withUnsafeBytes { Data($0) }
        withUnsafeBytes(of: UInt32(bytes.count).littleEndian) { out.append(contentsOf: $0) }
        out.append(bytes)
    }
    var poser = scene.stage.poser
    poser.pose(moment.body)
    let passes = body.setUpPasses + body.passes(bar: moment.body.bar != nil)
    put("FILE", Array(body.data))
    for (section, slot) in BodyShaders.Slot.sections { put("SECT", [UInt32(slot), UInt32(body.ranges[section]!.lowerBound)]) }
    put("ZOFF", [UInt32(body.ranges[.zone]!.lowerBound), UInt32(body.ranges[.triangle]!.lowerBound), UInt32(body.vertexCount), UInt32(body.triangleCount)])
    for p in passes { put("PASS", Array(p.kernel.rawValue.utf8) + [0]); put("NUMB", p.numbers) }
    put("MATR", moment.body.matrices); put("SHAP", moment.body.shapes); put("SWVA", moment.body.swelling)
    put("SETT", [moment.body.press, moment.body.flat(unitsPerMetre: body.scale)])
    put("POSI", poser.positions); put("NORM", poser.normals)
    put("WORK", body.work(main: movement.primary, helping: movement.secondary, sides: movement.sides))
    put("GVER", scene.gear.vertices); put("GTRI", scene.gear.triangles); put("GPAR", GearMesh.parts(moment.equipment))
    put("STUD", studio.numbers)
    try out.write(to: URL(fileURLWithPath: a[7]))
}
