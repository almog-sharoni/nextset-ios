import SwiftUI

extension View {
    /// The workout as another phone shows it, for pictures of the UI tests: `-uiTestingPhone 375x667`. Debug builds only.
    @ViewBuilder
    func phoneSizeForTests() -> some View {
        #if DEBUG
        if let phone = PhoneSizeForTests.current {
            safeAreaPadding(.top, phone.top)
                .safeAreaPadding(.bottom, phone.bottom)
                .frame(width: phone.width, height: phone.height)
                .clipped()
                .border(Theme.line)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

#if DEBUG
/// A phone that is smaller than the one of the simulator, with its safe area.
private struct PhoneSizeForTests: Sendable {
    let width: CGFloat
    let height: CGFloat
    let top: CGFloat
    let bottom: CGFloat

    static let current: PhoneSizeForTests? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard LaunchEnvironment.isUITesting, let index = arguments.firstIndex(of: "-uiTestingPhone"), index + 1 < arguments.count else { return nil }
        return switch arguments[index + 1] {
        case "375x667": PhoneSizeForTests(width: 375, height: 667, top: 20, bottom: 0)
        case "375x812": PhoneSizeForTests(width: 375, height: 812, top: 44, bottom: 34)
        default: nil
        }
    }()
}
#endif
