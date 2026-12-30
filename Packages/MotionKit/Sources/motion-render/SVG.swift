import Foundation
import MotionKit

struct Palette {
    var background, text: String
    var fill: [FillRole: String]
    static let light = Palette(background: "#FFFFFF", text: "#6C6C72", fill: [
        .body: "#DADBE1", .bodyShade: "#C3C5CD", .workingMusclePrimary: "#C8202F", .workingMuscleSecondary: "#E29BA1",
        .equipment: "#565A64", .equipmentShade: "#7A7F8A", .floor: "#F0F0F4", .gap: "#FFFFFF", .line: "#2E3038", .cloth: "#B9BCC6", .handWeight: "#3C3F48", .handWeightShade: "#6B6F7A"])
    static let dark = Palette(background: "#1C1C1E", text: "#98989F", fill: [
        .body: "#A3A5AF", .bodyShade: "#85878F", .workingMusclePrimary: "#EA3A48", .workingMuscleSecondary: "#A6555D",
        .equipment: "#5A5D66", .equipmentShade: "#737680", .floor: "#28282B", .gap: "#1C1C1E", .line: "#D9DAE0", .cloth: "#62646E", .handWeight: "#8F929C", .handWeightShade: "#6B6E78"])

    /// The editorial style is made of lines: quieter fills than the reference look.
    static func light(for style: String) -> Palette {
        style == "editorial" ? Palette(background: "#FFFFFF", text: "#6C6C72", fill: [
            .body: "#F1F1F4", .bodyShade: "#DCDDE4", .workingMusclePrimary: "#D12A39", .workingMuscleSecondary: "#F0A0A7",
            .equipment: "#777C89", .equipmentShade: "#A6ABB7", .floor: "#F2F2F5", .gap: "#FFFFFF",
            .line: "#282A33", .cloth: "#B4B9C5", .handWeight: "#4B4F5B", .handWeightShade: "#7F8492"]) : light
    }
    static func dark(for style: String) -> Palette {
        style == "editorial" ? Palette(background: "#1C1C1E", text: "#98989F", fill: [
            .body: "#7C7F8B", .bodyShade: "#686B77", .workingMusclePrimary: "#F2404F", .workingMuscleSecondary: "#C0717B",
            .equipment: "#5A5D67", .equipmentShade: "#43454D", .floor: "#27272A", .gap: "#1C1C1E",
            .line: "#C9CBD4", .cloth: "#4D505B", .handWeight: "#A0A3AF", .handWeightShade: "#70737F"]) : dark
    }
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
    /// Size of one picture when it is smaller than its cell; equipment that runs over the edge is clipped.
    var clip: [V2]?
    /// A caption under every cell of a row.
    var captions: [[String]]?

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
                let size = clip?[i] ?? cell, at = V2(Double(i) * cell.x + (cell.x - size.x) / 2, y + head + (cell.y - size.y) / 2)
                s += "<svg x=\"\(n(at.x))\" y=\"\(n(at.y))\" width=\"\(n(size.x))\" height=\"\(n(size.y))\" overflow=\"hidden\">\n\(svg(c, palette))\n</svg>\n"
                if let t = captions?[r][i] { s += "<text x=\"\(n((Double(i) + 1) * cell.x - 14))\" y=\"\(n(y + 16))\" font-size=\"11\" text-anchor=\"end\" fill=\"\(palette.text)\">\(t)</text>\n" }
            }
        }
        return s + "</svg>\n"
    }
}
