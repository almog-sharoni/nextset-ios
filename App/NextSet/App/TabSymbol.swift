import UIKit

/// The three symbols of the tab bar as drawn (docs/DESIGN.md 3): lines of 1.9 points in a field of 24. SF Symbols has no
/// rising line without axes, and turns the ones it has around in Hebrew: these are pictures and stay as they are.
@MainActor
enum TabSymbol {
    static func image(_ tab: AppTab) -> UIImage {
        if let made = images[tab] { return made }
        let image = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { _ in
            UIColor.black.set()
            draw(tab)
        }
        .withRenderingMode(.alwaysTemplate)
        images[tab] = image
        return image
    }

    private static var images: [AppTab: UIImage] = [:]

    private static func draw(_ tab: AppTab) {
        switch tab {
        case .today:
            stroke(UIBezierPath(ovalIn: CGRect(x: 3.2, y: 3.2, width: 17.6, height: 17.6)))
            stroke(UIBezierPath(ovalIn: CGRect(x: 9.2, y: 9.2, width: 5.6, height: 5.6)))
        case .plan:
            stroke(UIBezierPath(roundedRect: CGRect(x: 4.5, y: 3.8, width: 15, height: 16.6), cornerRadius: 3.4))
            line([(8.3, 9), (15.7, 9)])
            line([(8.3, 13), (15.7, 13)])
            line([(8.3, 17), (12.3, 17)])
        case .progress:
            line([(3.5, 18.5), (8.7, 12.3), (12.8, 15.7), (20.2, 6.7)])
            line([(15.6, 6.2), (20.3, 6.2), (20.3, 10.9)])
        }
    }

    private static func line(_ points: [(Double, Double)]) {
        let path = UIBezierPath()
        for (index, point) in points.enumerated() {
            let place = CGPoint(x: point.0, y: point.1)
            if index == 0 { path.move(to: place) } else { path.addLine(to: place) }
        }
        stroke(path)
    }

    private static func stroke(_ path: UIBezierPath) {
        path.lineWidth = 1.9
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }
}
