import BodyKit
import Foundation
import MotionKit

/// Pictures as the drawing step of the app gets them, for the scripts that run the shader on Linux
/// (`scripts/body-shader-check.sh`, `scripts/anatomy-pictures.py`): blocks of a four-letter tag, uint32 number of bytes, bytes.
/// Everything comes from ``BodyScene``, as in the app's `Body3DFigure`.

/// One picture in the plain look: scene <movement> <man|woman> <place 0...1> <angle> <width> <height> <colours> <out>
func scene(_ a: [String]) throws {
    guard a.count == 8, let movement = Movement.withID(a[0]), let u = Double(a[2]), let yaw = Double(a[3]), let width = Double(a[4]), let height = Double(a[5]) else {
        throw Failure(description: "scene <movement> <man|woman> <place 0...1> <angle> <width> <height> <colours> <out>")
    }
    // Colours: "light" or "dark", then the 10 colours of the body and the 9 of the equipment, separated by commas.
    let hex = a[6].split(separator: ",").dropFirst().compactMap { UInt32($0, radix: 16) }
    guard hex.count == 19 else { throw Failure(description: "19 colours are needed") }
    let colours = BodyColours(body: hex[0], shade: hex[1], shorts: hex[2], top: hex[3], hair: hex[4], sock: hex[5], shoe: hex[6], sole: hex[7],
                              main: hex[8], helping: hex[9], gear: Array(hex[10...]))
    let look = NeutralLook(), view = look.view(of: movement)
    let picture = Body3DPicture(progress: u, deep: u, yaw: yaw.isNaN ? view.yaw : yaw, pitch: view.pitch, dark: a[6].hasPrefix("dark"), colours: colours)
    let scene = BodyScene(movement, look: look, dress: try look.dress(a[1] == "woman" ? .woman : .man))
    try write(scene, picture, aspect: width / height, to: URL(fileURLWithPath: a[7]))
}

/// A picture of `Tests/NextSetTests/AnatomyPictures/anatomy-pictures.json`: the page of the look drew it, and the drawing of the
/// app is compared with it.
struct PagePicture: Decodable {
    var file, movement, body, theme, main, helping: String
    var glow: String?
    var width, height: Int
    var place, yaw, pitch: Double
    /// A shot of its own: the place looked at, and metres from the top to the bottom.
    var at: [Double]?
    var size: Double?
    /// How wide it is on the screen, if less detail is wanted.
    var points: Double?
    /// Where the eye of the page stood.
    var eye: [Double]
}

/// Every picture of the list in the look of the app: pictures <list.json> <out folder>. Writes `<name>.bin` for each.
func pictures(_ a: [String]) throws {
    guard a.count == 2 else { throw Failure(description: "pictures <list.json> <out folder>") }
    func colour(_ s: String) -> UInt32 { UInt32(s.dropFirst(), radix: 16) ?? 0 }
    let look = AnatomyLook(), list = try JSONDecoder().decode([PagePicture].self, from: Data(contentsOf: URL(fileURLWithPath: a[0])))
    var dresses: [String: any BodyDress] = [:]
    for q in list {
        guard let movement = Movement.withID(q.movement) else { throw Failure(description: "no movement \(q.movement)") }
        let dress = try dresses[q.body] ?? look.dress(q.body == "woman" ? .woman : .man)
        dresses[q.body] = dress
        let scene = BodyScene(movement, look: look, dress: dress)
        // Nothing but the two working colours and the glow comes from the app's tokens.
        let tokens = BodyColours(body: 0, shade: 0, shorts: 0, top: 0, hair: 0, sock: 0, shoe: 0, sole: 0, main: colour(q.main), helping: colour(q.helping),
                                 glow: q.glow.map(colour), gear: Array(repeating: 0, count: GearMesh.kinds.count))
        var picture = Body3DPicture(progress: q.place, deep: q.place, yaw: q.yaw, pitch: q.pitch, dark: q.theme == "dark", colours: tokens, hasEdge: true, points: q.points)
        if let at = q.at, let size = q.size { picture.shot = BodyFraming.Shot(at: SIMD3(at[0], at[1], at[2]), size: size) }
        let name = q.file.replacingOccurrences(of: ".png", with: "")
        let eye = try write(scene, picture, aspect: Double(q.width) / Double(q.height), to: URL(fileURLWithPath: a[1]).appendingPathComponent("\(name).bin"))
        let off = eye - SIMD3(q.eye[0], q.eye[1], q.eye[2])
        print(String(format: "%@: eye %.2f mm from the page's", name, (off * off).sum().squareRoot() * 1000))
    }
}

/// One repetition of the living body as the view draws it, in equal steps of time: strip <movement> <man|woman> <light|dark>
/// <main rrggbb> <helping rrggbb> <pictures> <width> <height> <out prefix>. Writes `<prefix>-00.bin` and so on and prints the
/// moment of each. It is the second repetition after the start, from one rest to the next.
func strip(_ a: [String]) throws {
    guard a.count == 9, let movement = Movement.withID(a[0]), let main = UInt32(a[3], radix: 16), let helping = UInt32(a[4], radix: 16), let count = Int(a[5]), count > 0,
          let width = Double(a[6]), let height = Double(a[7]) else {
        throw Failure(description: "strip <movement> <man|woman> <light|dark> <main> <helping> <pictures> <width> <height> <out prefix>")
    }
    let look = AnatomyLook(), scene = BodyScene(movement, look: look, dress: try look.dress(a[1] == "woman" ? .woman : .man)), view = look.view(of: movement)
    let colours = BodyColours(body: 0, shade: 0, shorts: 0, top: 0, hair: 0, sock: 0, shoe: 0, sole: 0, main: main, helping: helping, gear: Array(repeating: 0, count: GearMesh.kinds.count))
    let step = 1.0 / 30
    var life = AnatomyLife(movement), all: [(life: AnatomyLife, time: Double)] = [], time = 0.0
    while life.repetitions < 3 {
        life.advance(step)
        time += step
        if life.repetitions == 2 { all.append((life, time)) }
    }
    let from = all[0].time
    for i in 0..<count {
        let now = all[i * all.count / count]
        let picture = Body3DPicture(progress: 0, deep: min(max(now.life.progress, 0), 1), yaw: view.yaw, pitch: view.pitch, dark: a[2] == "dark", colours: colours, life: now.life)
        try write(scene, picture, aspect: width / height, to: URL(fileURLWithPath: a[8] + String(format: "-%02d.bin", i)))
        let l = now.life
        print(String(format: "%.2f %.3f %.2f %.2f", now.time - from, l.progress, l.load, l.chest))
    }
}

/// Returns where the eye stands.
@discardableResult
private func write(_ scene: BodyScene, _ picture: Body3DPicture, aspect: Double, to url: URL) throws -> SIMD3<Double> {
    let body = scene.body, moment = scene.moment(picture)
    let studio = scene.studio(picture, moment: moment, aspect: aspect)
    var out = Data()
    func put<T>(_ tag: String, _ list: [T]) {
        out.append(contentsOf: Array(tag.utf8))
        let bytes = list.withUnsafeBytes { Data($0) }
        withUnsafeBytes(of: UInt32(bytes.count).littleEndian) { out.append(contentsOf: $0) }
        out.append(bytes)
    }
    var poser = scene.stage.poser
    scene.stage.move(&poser, to: moment)
    put("LOOK", Array(scene.look.name.utf8) + [0]); put("SIDE", [UInt32(scene.look.shadowSide)])
    // The compute step.
    let growth = scene.stage.growth
    let passes = body.setUpPasses + body.passes(bar: moment.body.bar != nil, growth: growth.map(\.points.count))
    put("FILE", Array(body.data))
    for (section, slot) in BodyShaders.Slot.sections { put("SECT", [UInt32(slot), UInt32(body.ranges[section]!.lowerBound)]) }
    put("ZOFF", [UInt32(body.ranges[.zone]!.lowerBound), UInt32(body.vertexCount), UInt32(body.triangleCount)])
    for p in passes { put("PASS", Array(p.kernel.rawValue.utf8) + [0]); put("NUMB", p.numbers) }
    put("MATR", moment.body.matrices); put("SHAP", moment.body.shapes); put("SWVA", moment.body.swelling + moment.growth)
    put("GROI", growth.flatMap(\.points)); put("GROD", growth.flatMap { $0.directions.map { SIMD4($0, 0) } })
    put("SETT", [moment.body.press, moment.body.flat(unitsPerMetre: body.scale)])
    put("POSI", poser.positions); put("NORM", poser.normals)
    // The picture.
    put("TRIS", scene.dress.triangles ?? body.triangles.map { UInt32($0) })
    put("WORK", body.work(main: scene.movement.primary, helping: scene.movement.secondary, sides: scene.movement.sides))
    for table in scene.dress.tables(in: scene.movement) { put("TABL", Array(table)) }
    for p in try scene.dress.pictures() { put("SIZE", [UInt32(p.width), UInt32(p.height), p.format == .grey ? 1 : 4, p.smaller ? 1 : 0]); put("PICT", Array(p.bytes)) }
    put("GVER", scene.gear.vertices); put("GTRI", scene.gear.triangles); put("GPAR", GearMesh.parts(moment.equipment))
    put("STUD", studio.numbers); put("NUMS", scene.numbers(picture))
    try out.write(to: url)
    return studio.eye.position
}
