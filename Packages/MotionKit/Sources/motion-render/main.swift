import Foundation
import MotionKit

// motion-render --style capsule --out DIR [--only phases|angles|small|frame|check|steady|speed|preview|catalog] [--movement ID] [--steps 16] [--yaws 36] [--yaw DEG]
var options: [String: String] = [:]
let args = Array(CommandLine.arguments.dropFirst())
var i = 0
while i + 1 < args.count { options[args[i]] = args[i + 1]; i += 2 }

guard let style = FigureStyles.named(options["--style"] ?? "capsule") else {
    print("Unknown style. Known: \(FigureStyles.all.map(\.name).joined(separator: ", "))"); exit(1)
}
let out = URL(fileURLWithPath: options["--out"] ?? "motion-render-out")
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let movements = Movement.all.filter { options["--movement"] == nil || $0.id == options["--movement"] }
let only = options["--only"]
func write(_ name: String, _ text: String) throws {
    try text.write(to: out.appendingPathComponent(name), atomically: true, encoding: .utf8)
    print(out.appendingPathComponent(name).path)
}
func picture(_ m: Movement, progress: Double, yaw: Double, size: V2) -> [Primitive] {
    let view = Projector(fitting: m, camera: Camera(yaw: yaw, pitch: m.view.pitch), size: size)
    let all = MotionRenderer.primitives(m.scene(atProgress: progress), style: style, in: view)
    let env = ProcessInfo.processInfo.environment
    if env["ITEMS"] != nil { print(Set(all.map(\.item)).sorted()) }
    return all.filter { p in !(env["SKIP"]?.split(separator: ",").contains { p.item == $0 } ?? false) }
}
@MainActor func numbers(_ key: String, _ standard: [Double]) -> [Double] { options[key]?.split(separator: ",").compactMap { Double($0) } ?? standard }

for (theme, palette) in [("light", Palette.light(for: style.name)), ("dark", Palette.dark(for: style.name))] {
    if only == nil || only == "phases" {
        let steps = [0, 0.25, 0.5, 0.75, 1.0]
        try write("phases-\(theme).svg", Sheet(palette: palette, cell: V2(300, 300), columns: ["start", "25 %", "50 %", "75 %", "turning point"],
            rows: movements.map { m in (m.name, steps.map { picture(m, progress: $0, yaw: options["--yaw"].flatMap(Double.init) ?? m.view.yaw, size: V2(300, 300)) }) }).text)
    }
    if only == nil || only == "angles" {
        // Eight angles inside the range the user may turn.
        for (tag, u) in [("start", 0.0), ("turn", 1.0)] {
            let yaws = movements.map { m in (0..<8).map { mix(m.turn.lowerBound, m.turn.upperBound, Double($0) / 7) } }
            var sheet = Sheet(palette: palette, cell: V2(240, 240), columns: (1...8).map { _ in "" },
                              rows: zip(movements, yaws).map { m, ys in (m.name, ys.map { picture(m, progress: u, yaw: $0, size: V2(240, 240)) }) })
            sheet.captions = yaws.map { $0.map { "\(Int($0.rounded()))°" } }
            try write("angles-\(tag)-\(theme).svg", sheet.text)
        }
    }
    if only == nil || only == "small" {
        // Real sizes in points, at the still of each movement: list row, card.
        let sizes = numbers("--sizes", [44, 64, 96, 120])
        var sheet = Sheet(palette: palette, cell: V2(150, 126), columns: sizes.map { "\(Int($0)) pt" },
            rows: movements.map { m in (m.name, sizes.map { picture(m, progress: m.still, yaw: m.view.yaw, size: V2($0, $0)) }) })
        sheet.clip = sizes.map { V2($0, $0) }
        try write("small-\(theme).svg", sheet.text)
    }
}
if only == "check" || only == "speed" || only == "steady" {
    // Joint angles at start and turning point, for authors of movements.
    func f(_ x: Double) -> String { String(format: "%.0f", x) }
    func v(_ p: V3) -> String { String(format: "(%.3f %.3f %.3f)", p.x, p.y, p.z) }
    if only == "check" { for m in movements {
        for u in [0.0, 0.25, 0.5, 0.75, 1.0] {
            let p = m.pose(atProgress: u)
            print("\(m.id) \(Int(u * 100)) %  miss \(String(format: "%.4f", p.miss)) m  spine \(f(p.spineFlexion))  hips \(v(p[.pelvis]))")
            for s in Side.allCases {
                print("  \(s.rawValue): knee \(f(p.flexion(knee: s))) hip \(f(p.flexion(hip: s))) ankle \(f(p.flexion(ankle: s))) elbow \(f(p.flexion(elbow: s)))"
                    + " shoulder \(f(p.elevation(shoulder: s))) wrist \(f(p.bend(wrist: s))) | shoulder \(v(p[.shoulder(s)])) elbow \(v(p[.elbow(s)])) grip \(v(p[.grip(s)])) knee \(v(p[.knee(s)]))")
            }
        }
    } }
    if only != "speed" { print("\nProblems:"); for m in movements {
        let inside = stride(from: m.turn.lowerBound, through: m.turn.upperBound, by: 5).map { $0 }
        var list: [String] = []
        if only == "check" {
            list += Inspector.technique(m)
            for u in [0, 0.5, 1] { list += Inspector.depth(m, style: style, yaws: inside, progress: [u]) }
            for y in [m.turn.lowerBound, m.view.yaw, m.turn.upperBound] { list += Inspector.depth(m, style: style, yaws: [y], progress: (0...20).map { Double($0) / 20 }) }
        }
        let turns = stride(from: m.turn.lowerBound, through: m.turn.upperBound, by: 1).map { $0 }, loop = (0...40).map { Double($0) / 40 }
        for u in [0, 0.25, 0.5, 0.75, 1] { list += Inspector.steady(m, style: style, yaws: turns, progress: [u]) }
        for y in inside + [m.view.yaw] { list += Inspector.steady(m, style: style, yaws: [y], progress: loop) }
        print(list.isEmpty ? "\(m.id): none" : list.joined(separator: "\n"))
    } }
    if only != "steady" { print("\nSpeed:"); for m in movements {
        let start = Date(), frames = 200
        var count = 0
        for i in 0..<frames {
            let view = Projector(fitting: m, camera: Camera(yaw: Double(i) * 1.8), size: V2(300, 300))
            count += MotionRenderer.primitives(m.scene(at: Double(i) / Double(frames)), style: style, in: view).count
        }
        let whole = Date().timeIntervalSince(start), again = Date()
        var items = 0
        for i in 0..<frames {
            let view = Projector(fitting: m, camera: Camera(yaw: Double(i) * 1.8), size: V2(300, 300))
            items += style.items(for: m.scene(at: Double(i) / Double(frames)), in: view).count
        }
        func ms(_ t: Double) -> String { String(format: "%.2f", t / Double(frames) * 1000) }
        print("\(m.id): \(count / frames) primitives, \(ms(whole)) ms per frame, of it shapes \(ms(Date().timeIntervalSince(again))) ms for \(items / frames) items")
    } }
    exit(0)
}
if only == "frame" {
    // One large picture per movement and angle, for looking closely: --yaw 0,90,180 --progress 0,1 --size 500
    let side = Double(options["--size"] ?? "") ?? 500, us = numbers("--progress", [0, 1])
    for m in movements {
        let yaws = numbers("--yaw", [m.turn.lowerBound, m.view.yaw, m.turn.upperBound])
        try write("frame-\(m.id).svg", Sheet(palette: options["--theme"] == "dark" ? .dark(for: style.name) : .light(for: style.name), cell: V2(side, side), columns: yaws.map { "\(Int($0))°" },
            rows: us.map { u in ("\(m.name) \(Int(u * 100)) %", yaws.map { picture(m, progress: u, yaw: $0, size: V2(side, side)) }) }).text)
    }
}
if only == "catalog" {
    // The whole library: thumbnails at 64 pt (--theme light and dark), start and turning point of each.
    for (theme, palette) in [("light", Palette.light(for: style.name)), ("dark", Palette.dark(for: style.name))] {
        try write("thumbs-\(theme).svg", Catalog.grid(movements, palette: palette, side: 64, cell: V2(160, 92), columns: 6) { m in
            [picture(m, progress: m.still, yaw: m.view.yaw, size: V2(64, 64))]
        })
    }
    try write("sheet-light.svg", Catalog.grid(movements, palette: .light(for: style.name), side: 220, cell: V2(460, 250), columns: 4) { m in
        [0, 1].map { picture(m, progress: $0, yaw: m.view.yaw, size: V2(220, 220)) }
    })
}
if only == nil || only == "preview" {
    try write("preview.html", Preview.html(style: style, movements: movements,
                                           steps: Int(options["--steps"] ?? "") ?? 16, yaws: Int(options["--yaws"] ?? "") ?? 24))
}
