import Foundation
import MotionKit

// motion-render --style capsule --out DIR [--only phases|angles|small|frame|check|preview] [--movement ID] [--steps 16] [--yaws 36] [--yaw DEG]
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
    return MotionRenderer.primitives(m.scene(atProgress: progress), style: style, in: view)
}

for (theme, palette) in [("light", Palette.light(for: style.name)), ("dark", Palette.dark(for: style.name))] {
    if only == nil || only == "phases" {
        let steps = [0, 0.25, 0.5, 0.75, 1.0]
        try write("phases-\(theme).svg", Sheet(palette: palette, cell: V2(300, 300), columns: ["start", "25 %", "50 %", "75 %", "turning point"],
            rows: movements.map { m in (m.name, steps.map { picture(m, progress: $0, yaw: options["--yaw"].flatMap(Double.init) ?? m.view.yaw, size: V2(300, 300)) }) }).text)
    }
    if only == nil || only == "angles" {
        let yaws = stride(from: 0.0, to: 360, by: 45).map { $0 }
        for (tag, u) in [("start", 0.0), ("turn", 1.0)] {
            try write("angles-\(tag)-\(theme).svg", Sheet(palette: palette, cell: V2(230, 250), columns: yaws.map { "\(Int($0))°" },
                rows: movements.map { m in (m.name, yaws.map { picture(m, progress: u, yaw: $0, size: V2(230, 250)) }) }).text)
        }
    }
    if only == nil || only == "small" {
        // Real sizes in points: list row, card, large card.
        let sizes = options["--sizes"]?.split(separator: ",").compactMap { Double($0) } ?? [44, 64, 96, 140]
        try write("small-\(theme).svg", Sheet(palette: palette, cell: V2(150, 150), columns: sizes.map { "\(Int($0)) pt" },
            rows: movements.map { m in (m.name, sizes.map { picture(m, progress: 0.8, yaw: m.view.yaw, size: V2($0, $0)) }) }).text)
    }
}
if only == "check" {
    // Joint angles at start and turning point, for authors of movements.
    func f(_ x: Double) -> String { String(format: "%.0f", x) }
    func v(_ p: V3) -> String { String(format: "(%.3f %.3f %.3f)", p.x, p.y, p.z) }
    for m in movements {
        for u in [0.0, 0.25, 0.5, 0.75, 1.0] {
            let p = m.pose(atProgress: u)
            print("\(m.id) \(Int(u * 100)) %  miss \(String(format: "%.4f", p.miss)) m  spine \(f(p.spineFlexion))  hips \(v(p[.pelvis]))")
            for s in Side.allCases {
                print("  \(s.rawValue): knee \(f(p.flexion(knee: s))) hip \(f(p.flexion(hip: s))) ankle \(f(p.flexion(ankle: s))) elbow \(f(p.flexion(elbow: s)))"
                    + " shoulder \(f(p.elevation(shoulder: s))) wrist \(f(p.bend(wrist: s))) | shoulder \(v(p[.shoulder(s)])) elbow \(v(p[.elbow(s)])) grip \(v(p[.grip(s)])) knee \(v(p[.knee(s)]))")
            }
        }
    }
    for m in movements {
        let extent = m.extent, start = Date(), frames = 120
        var count = 0
        for i in 0..<frames {
            let view = Projector(fitting: extent, camera: Camera(yaw: Double(i) * 3), size: V2(300, 300))
            count += MotionRenderer.primitives(m.scene(at: Double(i) / Double(frames)), style: style, in: view).count
        }
        print("\(m.id): \(count / frames) primitives per frame")
        print("\(m.id): \(String(format: "%.2f", Date().timeIntervalSince(start) / Double(frames) * 1000)) ms per frame")
    }
    exit(0)
}
if only == "frame" {
    // One large picture per movement and angle, for looking closely: --yaw 0,90,180 --progress 0,1 --size 500
    let side = Double(options["--size"] ?? "") ?? 500, us = (options["--progress"] ?? "0,1").split(separator: ",").compactMap { Double($0) }
    let yaws = (options["--yaw"] ?? "0,90,180").split(separator: ",").compactMap { Double($0) }
    for m in movements {
        try write("frame-\(m.id).svg", Sheet(palette: options["--theme"] == "dark" ? .dark(for: style.name) : .light(for: style.name), cell: V2(side, side), columns: yaws.map { "\(Int($0))°" },
            rows: us.map { u in ("\(m.name) \(Int(u * 100)) %", yaws.map { picture(m, progress: u, yaw: $0, size: V2(side, side)) }) }).text)
    }
}
if only == nil || only == "preview" {
    try write("preview.html", Preview.html(style: style, movements: movements,
                                           steps: Int(options["--steps"] ?? "") ?? 16, yaws: Int(options["--yaws"] ?? "") ?? 36))
}
