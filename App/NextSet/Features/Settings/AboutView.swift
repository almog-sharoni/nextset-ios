import SwiftUI

/// The About screen (docs/DESIGN.md 4.6): the version and the privacy statement.
struct AboutView: View {
    var body: some View {
        List {
            Section {
                LabeledContent {
                    Text(verbatim: LTR.isolate(AboutView.versionText()))
                } label: {
                    Text("Version", comment: "About: the app version row")
                }
                .accessibilityIdentifier("about.version")
            } header: {
                Text(verbatim: AboutView.appName())
            }

            Section {
                privacyLine("hand.raised", text: "No analytics, no tracking, no ads.")
                privacyLine("server.rack", text: "No server and no account. NextSet works offline.")
                if AppConfiguration.isICloudEnabled {
                    privacyLine("iphone", text: "Your data stays on this iPhone and in your own iCloud.")
                } else {
                    privacyLine("iphone", text: "Your data stays on this iPhone.")
                }
                privacyLine("square.and.arrow.up", text: "A backup leaves the app only when you export it yourself.")
            } header: {
                Text("Privacy", comment: "About: heading of the privacy statement")
            }
        }
        .accessibilityIdentifier(MoreDestination.about.screenAccessibilityIdentifier)
        .navigationTitle(Text(MoreDestination.about.title))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func privacyLine(_ systemImage: String, text: LocalizedStringResource) -> some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
        }
    }

    /// "1.0 (1)": the marketing version and the build number of the bundle; "–" when the bundle has none.
    static func versionText(bundle: Bundle = .main) -> String {
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        switch (version, build) {
        case let (version?, build?): return "\(version) (\(build))"
        case let (version?, nil): return version
        case let (nil, build?): return "(\(build))"
        case (nil, nil): return "–"
        }
    }

    /// The app's name as on the Home Screen: "NextSet", in Hebrew "הסט הבא".
    static func appName(bundle: Bundle = .main) -> String {
        (bundle.localizedInfoDictionary?["CFBundleDisplayName"] as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? "NextSet"
    }
}

#Preview("About") {
    NavigationStack {
        AboutView()
    }
}

#Preview("About, Hebrew") {
    NavigationStack {
        AboutView()
    }
    .environment(\.locale, Locale(identifier: "he"))
    .environment(\.layoutDirection, .rightToLeft)
}
