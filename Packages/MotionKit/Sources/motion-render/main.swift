import Foundation
import MotionKit

// motion-render --style capsule --out DIR [--only phases|angles|small|preview] [--movement ID] [--steps 24] [--yaws 36] [--yaw DEG]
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

for (theme, palette) in [("light", Palette.light), ("dark", Palette.dark)] {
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
        let sizes = [44.0, 64, 96, 140]
        try write("small-\(theme).svg", Sheet(palette: palette, cell: V2(150, 150), columns: sizes.map { "\(Int($0)) pt" },
            rows: movements.map { m in (m.name, sizes.map { picture(m, progress: 0.8, yaw: m.view.yaw, size: V2($0, $0)) }) }).text)
    }
}
if only == nil || only == "preview" {
    try write("preview.html", Preview.html(style: style, movements: movements,
                                           steps: Int(options["--steps"] ?? "") ?? 24, yaws: Int(options["--yaws"] ?? "") ?? 36))
}
