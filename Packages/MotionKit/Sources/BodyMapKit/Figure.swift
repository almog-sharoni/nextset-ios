// The drawing itself. Every number is our own: x is measured outwards from the midline, y from the crown.
// Only one half is written down; the other is its mirror image.

enum Figure {
    /// Right half of the silhouette, crown to crotch. Both ends lie on the midline.
    static let halfOutline: [Node] = [
        s(0, 3), s(5.2, 4.4), s(8.4, 9.4), s(8.8, 15), s(7.8, 21), s(5.6, 26),
        s(5.4, 29), s(6.4, 33), s(11, 36), s(18, 38), s(24, 40), s(28.2, 44.5), s(30, 51), s(30, 58),
        s(31.2, 66), s(32, 74), s(33, 80), s(36, 87), s(38, 95), s(38.6, 104), s(39.4, 111),
        // hand
        s(42, 116), s(43.6, 122), s(42.6, 124), s(40.6, 121), s(40.8, 127), s(38.8, 131), s(36, 130.5),
        s(34.4, 125), s(34, 118), c(34, 112.5),
        // inner arm
        s(31, 104), s(27.6, 95), s(25.6, 87), s(24.6, 80), s(22.4, 72), s(20.4, 65), c(18.6, 59),
        // flank, waist, hip
        s(17.6, 66), s(15.4, 76), s(14.4, 83), s(15.8, 91), s(18.6, 99), s(19.8, 108),
        // outer leg
        s(19.4, 120), s(17.4, 133), s(14.8, 143), s(14.2, 149), s(15.8, 156), s(16, 163), s(13.6, 173),
        s(10.6, 183), s(9.8, 189), s(11.4, 193.5), s(14.2, 197), s(13, 199.5),
        // foot, inner leg
        s(8, 200), s(4.6, 199), s(4.6, 193), s(5.2, 187), s(4.2, 177), s(3, 167), s(3.6, 158),
        s(5, 151), s(4.6, 145), s(3.8, 139), s(2.8, 128), s(1.4, 115), c(0, 108),
    ]

    static let outline: [Node] = halfOutline
        + halfOutline.dropFirst().dropLast().reversed().map { Node(p: .init(-$0.p.x, $0.p.y), sharp: $0.sharp) }
}
