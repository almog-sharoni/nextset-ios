import Foundation
import MotionKit

struct Palette {
    var background, text: String
    var fill: [FillRole: String]
    static let light = Palette(background: "#FFFFFF", text: "#6C6C72", fill: [
        .body: "#DADBE1", .bodyShade: "#C3C5CD", .workingMusclePrimary: "#C8202F", .workingMuscleSecondary: "#E29BA1",
        .equipment: "#565A64", .equipmentShade: "#7A7F8A", .floor: "#F0F0F4", .gap: "#FFFFFF"])
    static let dark = Palette(background: "#1C1C1E", text: "#98989F", fill: [
        .body: "#6A6C75", .bodyShade: "#54565E", .workingMusclePrimary: "#EA3A48", .workingMuscleSecondary: "#A5535B",
        .equipment: "#A5A8B2", .equipmentShade: "#C6C9D1", .floor: "#28282B", .gap: "#1C1C1E"])
}

func n(_ x: Double) -> String {
    let r = (x * 10).rounded() / 10
    return r == r.rounded() ? String(Int(r)) : String(r)
}

extension VectorPath {
    var svg: String {
        elements.map { e in
            switch e {
            case .move(let p): "M\(n(p.x)) \(n(p.y))"
            case .line(let p): "L\(n(p.x)) \(n(p.y))"
            case .quad(let p, let c): "Q\(n(c.x)) \(n(c.y)) \(n(p.x)) \(n(p.y))"
            case .cubic(let a, let b, let p): "C\(n(a.x)) \(n(a.y)) \(n(b.x)) \(n(b.y)) \(n(p.x)) \(n(p.y))"
            case .close: "Z"
            }
        }.joined()
    }
}

func svg(_ prims: [Primitive], _ palette: Palette) -> String {
    prims.map { p in
        let c = palette.fill[p.role] ?? "#F0F"
        let paint = p.stroke.map { "fill=\"none\" stroke=\"\(c)\" stroke-width=\"\(n($0))\" stroke-linecap=\"round\" stroke-linejoin=\"round\"" }
            ?? "fill=\"\(c)\""
        return "<path \(paint)\(p.opacity < 1 ? " opacity=\"\(n(p.opacity))\"" : "") d=\"\(p.path.svg)\"/>"
    }.joined(separator: "\n")
}

/// A grid of pictures with row and column titles.
struct Sheet {
    var palette: Palette
    var cell: V2
    var columns: [String]
    var rows: [(title: String, cells: [[Primitive]])]

    var text: String {
        let top = 30.0, head = 26.0
        let w = cell.x * Double(columns.count), h = top + (cell.y + head) * Double(rows.count)
        var s = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(n(w))\" height=\"\(n(h))\" viewBox=\"0 0 \(n(w)) \(n(h))\" "
        s += "font-family=\"-apple-system, Inter, Helvetica, sans-serif\">\n<rect width=\"100%\" height=\"100%\" fill=\"\(palette.background)\"/>\n"
        for (i, c) in columns.enumerated() {
            s += "<text x=\"\(n((Double(i) + 0.5) * cell.x))\" y=\"20\" font-size=\"12\" text-anchor=\"middle\" fill=\"\(palette.text)\">\(c)</text>\n"
        }
        for (r, row) in rows.enumerated() {
            let y = top + (cell.y + head) * Double(r)
            s += "<text x=\"12\" y=\"\(n(y + 16))\" font-size=\"13\" font-weight=\"600\" fill=\"\(palette.text)\">\(row.title)</text>\n"
            for (i, c) in row.cells.enumerated() {
                s += "<g transform=\"translate(\(n(Double(i) * cell.x)) \(n(y + head)))\">\n\(svg(c, palette))\n</g>\n"
            }
        }
        return s + "</svg>\n"
    }
}
