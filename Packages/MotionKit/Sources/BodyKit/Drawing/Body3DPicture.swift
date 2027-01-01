/// What one picture of a 3D body shows.
public struct Body3DPicture: Sendable {
    /// Place on the path of the repetition, 0...1.
    public var progress: Double
    /// Where the camera of a squat is, 0...1: the place on the path, eased.
    public var deep: Double
    public var yaw: Double
    public var pitch: Double
    public var zoom: Double
    public var dark: Bool
    /// The app's tokens; the look may put its own tones on body and equipment.
    public var colours: BodyColours
    /// 0xRRGGBB, or `nil` for a picture that lets the page shine through.
    public var page: UInt32?
    /// The shade on the floor runs to the edge of the picture and is cut there. Off, it is gone before: a clear picture on a page
    /// must not show its frame.
    public var hasEdge: Bool
    /// Looks at this place instead of holding the whole exercise. `deep` and `zoom` do not count then.
    public var shot: BodyFraming.Shot?

    public init(progress: Double, deep: Double, yaw: Double, pitch: Double, zoom: Double = 1, dark: Bool = false, colours: BodyColours,
                page: UInt32? = nil, hasEdge: Bool = false, shot: BodyFraming.Shot? = nil) {
        self.progress = progress; self.deep = deep; self.yaw = yaw; self.pitch = pitch; self.zoom = zoom; self.dark = dark
        self.colours = colours; self.page = page; self.hasEdge = hasEdge; self.shot = shot
    }
}
