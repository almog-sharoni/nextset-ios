import SwiftUI

extension View {
    /// The workout as another phone shows it, for pictures of the UI tests: `-uiTestingPhone 375x667`. Debug builds only.
    @ViewBuilder
    func phoneSizeForTests() -> some View {
        #if DEBUG
        if let phone = PhoneSizeForTests.current {
            GeometryReader { proxy in
                // A phone that is larger than this one is drawn smaller.
                let zoom = min(1, proxy.size.width / phone.width, proxy.size.height / phone.height)
                safeAreaPadding(.top, phone.top)
                    .safeAreaPadding(.bottom, phone.bottom)
                    .frame(width: phone.width, height: phone.height)
                    .clipped()
                    .border(Theme.line)
                    .scaleEffect(zoom)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .ignoresSafeArea()
        } else {
            self
        }
        #else
        self
        #endif
    }
}

#if DEBUG
/// Another phone than the one of the simulator, with its safe area.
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
        case "393x852": PhoneSizeForTests(width: 393, height: 852, top: 59, bottom: 34)
        case "440x956": PhoneSizeForTests(width: 440, height: 956, top: 59, bottom: 34)
        case "320x568": PhoneSizeForTests(width: 320, height: 568, top: 20, bottom: 0)
        default: nil
        }
    }()
}
#endif
