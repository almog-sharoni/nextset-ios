import SwiftUI
import UIKit

/// The system share sheet. Used instead of `ShareLink` because it reports whether the file was
/// really shared, so that the "last backup" date is never set by a cancelled share.
struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    let onFinish: @MainActor (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        let onFinish = onFinish
        controller.completionWithItemsHandler = { _, completed, _, _ in
            MainActor.assumeIsolated { onFinish(completed) }
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
