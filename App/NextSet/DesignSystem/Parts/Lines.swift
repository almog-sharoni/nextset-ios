import SwiftUI

/// The 1 pt line between two rows.
struct RowLine: View {
    var body: some View {
        Rectangle().fill(Theme.line).frame(height: 1)
            .accessibilityHidden(true)
    }
}
