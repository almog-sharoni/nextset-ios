import SwiftUI

/// Temporary: proves that the localization checks fail on a string that is not in the String Catalog.
/// This file exists only on the branch canary/shell-l10n.
struct L10nCanary: View {
    let count: Int

    var body: some View {
        VStack {
            Text("Canary string that is not in the catalog")
            Text("Canary with \(count) interpolated values")
        }
    }
}
