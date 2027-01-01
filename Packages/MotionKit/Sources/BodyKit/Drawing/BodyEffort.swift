import MotionKit

/// How the body works at one moment: what a look needs to know beside the pose.
public struct BodyEffort: Sendable, Equatable {
    /// Place on the path, 0 = start, 1 = turning point. A living body may pass both ends a little.
    public var progress: Double
    /// Shortness of the working muscle, 0 stretched ... 1 short.
    public var short: Double
    /// How hard it works, 0...1.
    public var tense: Double
    /// How far the chest is open: below 0 after breathing out, 0 at rest.
    public var chest: Double

    public init(progress: Double, short: Double, tense: Double = 1, chest: Double = 0) {
        self.progress = progress; self.short = short; self.tense = tense; self.chest = chest
    }
    /// A still picture: full effort, no breath.
    public init(_ movement: Movement, still progress: Double) {
        self.init(progress: progress, short: movement.tempo.liftFirst ? progress : 1 - progress)
    }
    /// This moment of a body that lives.
    public init(_ life: AnatomyLife) {
        self.init(progress: life.progress, short: life.short, tense: life.load, chest: life.chest)
    }
}
