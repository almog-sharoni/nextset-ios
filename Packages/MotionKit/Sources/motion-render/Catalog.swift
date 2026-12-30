import Foundation
import MotionKit

/// Overview pictures of the whole library: cells with their own labels, in reading order.
enum Catalog {
    /// One labelled cell holds one or two pictures side by side.
    static func grid(_ movements: [Movement], palette: Palette, side: Double, cell: V2, columns: Int,
                     pictures: (Movement) -> [[Primitive]]) -> String {
        let rows = (movements.count + columns - 1) / columns
        let w = cell.x * Double(columns), h = cell.y * Double(rows)
        var s = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(n(w))\" height=\"\(n(h))\" viewBox=\"0 0 \(n(w)) \(n(h))\" "
        s += "font-family=\"-apple-system, Inter, Helvetica, sans-serif\">\n<rect width=\"100%\" height=\"100%\" fill=\"\(palette.background)\"/>\n"
        for (i, m) in movements.enumerated() {
            let x = Double(i % columns) * cell.x, y = Double(i / columns) * cell.y, list = pictures(m)
            let left = x + (cell.x - side * Double(list.count)) / 2
            for (k, p) in list.enumerated() {
                s += "<svg x=\"\(n(left + side * Double(k)))\" y=\"\(n(y + 4))\" width=\"\(n(side))\" height=\"\(n(side))\" overflow=\"hidden\">\n\(svg(p, palette))\n</svg>\n"
            }
            s += "<text x=\"\(n(x + cell.x / 2))\" y=\"\(n(y + side + 18))\" font-size=\"11\" text-anchor=\"middle\" fill=\"\(palette.text)\">\(m.name)</text>\n"
        }
        return s + "</svg>\n"
    }
}
