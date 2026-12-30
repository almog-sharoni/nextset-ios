// The drawing itself. Every number is our own: x is measured outwards from the midline, y from the crown.
// Only one half is written down; the other is its mirror image.

enum Figure {
    /// Right half of the silhouette, crown to crotch. Both ends lie on the midline.
    static let halfOutline: [Node] = [
        // head with an ear and a jaw, short neck, shoulder
        s(0, 4), s(5.4, 5.2), s(8.8, 9.4), s(9.6, 15), s(9.2, 19), s(10, 20.8), s(9.2, 23.8), s(7.6, 27),
        s(5.6, 29.6), s(5.8, 32.6), s(7.6, 35.2), s(12.6, 37), s(20, 38.6), s(26.4, 41), s(30.6, 45),
        s(32.6, 51), s(32.6, 58), s(33.2, 66), s(33.6, 74), s(34, 80), s(36.6, 87), s(38.6, 95), s(39, 104),
        s(39.2, 111),
        // hand: thumb, then the closed fingers
        s(41, 115), s(43, 119.2), s(43.6, 123.6), s(42.3, 124.8), s(40.9, 122.8), c(40.2, 120.6),
        s(40.8, 125.6), s(40.2, 130.4), s(38.4, 132.6), s(36.2, 132.2), s(34.6, 129), s(33.8, 123), s(33.8, 117),
        c(34, 112),
        // inner arm
        s(31, 104), s(27.4, 95), s(25, 87), s(23.6, 80), s(21.8, 72), s(20, 65), c(18.4, 59),
        // flank, waist, hip
        s(17.6, 66), s(15.4, 76), s(14.4, 83), s(15.8, 91), s(18.6, 99), s(19.8, 108),
        // outer leg
        s(19.4, 120), s(17.4, 133), s(15, 143), s(14.6, 149), s(16.8, 156), s(17.2, 163), s(14.8, 173),
        s(11, 183), s(10.2, 187.6),
        // foot
        s(11.4, 191.4), s(14.8, 194.6), s(16.4, 197.6), s(15.4, 199.5), s(11, 199.8), s(6.4, 199.6),
        s(4.4, 198), s(4.4, 194), s(5.4, 189.6), s(5, 186),
        // inner leg
        s(3.8, 177), s(2.2, 167), s(2.6, 158), s(4.6, 151), s(4.4, 145), s(3.8, 139), s(2.8, 128),
        s(1.4, 115), c(0, 108),
    ]

    /// A short neutral haircut, so the head reads as a head. One half per view, mirrored like the muscles.
    static let frontHair: [Node] = [
        c(0, 4.6), s(5, 5.9), s(8.2, 9.8), s(8.9, 15), c(8.5, 18.4), s(7.4, 12.8), s(4.4, 10.8), c(0, 11.4),
    ]
    static let backHair: [Node] = [
        c(0, 4.3), s(5.3, 5.5), s(8.6, 9.6), s(9.3, 15), s(8.8, 19.5), c(8, 21.5), s(5.6, 24.6), s(4.4, 28), c(0, 29.6),
    ]

    static let outline: [Node] = halfOutline
        + halfOutline.dropFirst().dropLast().reversed().map { Node(p: .init(-$0.p.x, $0.p.y), sharp: $0.sharp) }
}
