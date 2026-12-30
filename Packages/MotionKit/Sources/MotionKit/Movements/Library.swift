import Foundation

extension Movement {
    /// Every movement that is ready. One file per movement. **Register a new one in the list file of its batch**
    /// (`LibraryUpper`, `LibraryArms`, `LibraryLegs`), not here, so that people adding movements side by side never
    /// touch the same file.
    public static let all: [Movement] = upper + arms + legs
}
