import SwiftUI

/// About (docs/DESIGN.md 6.4): the plate, the version and three promises.
struct AboutView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                mark
                    .frame(width: 196, height: 196)
                    .padding(.top, Theme.Spacing.xxl)
                Text(verbatim: AboutView.appName())
                    .typeStyle(.largeSheetTitle)
                    .foregroundStyle(Theme.ink)
                    .padding(.top, Theme.Spacing.xl)
                Text("Version \(LTR.isolate(AboutView.versionText()))", comment: "About: the app version")
                    .typeStyle(.sentence)
                    .foregroundStyle(Theme.sub)
                    .accessibilityIdentifier("about.version")
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    if AppConfiguration.isICloudEnabled {
                        promise("lock", text: "Everything stays on this iPhone and in your iCloud.")
                    } else {
                        promise("lock", text: "Everything stays on this iPhone.")
                    }
                    promise("xmark", text: "No account, no ads, no tracking.")
                    promise("checkmark", text: "Works without a connection.")
                }
                .padding(.top, Theme.Spacing.xxl * 2)
            }
            .padding(.horizontal, Theme.Spacing.margin)
            .padding(.bottom, Theme.Spacing.xl)
            .frame(maxWidth: .infinity)
        }
        .screenBackground()
        .accessibilityIdentifier(AppDestination.about.screenAccessibilityIdentifier)
        .navigationTitle(Text(AppDestination.about.title))
        .navigationBarTitleDisplayMode(.inline)
    }

    /// A weight plate seen from the front.
    private var mark: some View {
        let colors = WorkoutColors.petrol
        return ZStack {
            PlateDisc(progress: nil)
            Circle().fill(colors.plate).padding(32)
            Circle().stroke(colors.onPlate.opacity(0.35), lineWidth: 3).padding(49)
            Circle().fill(colors.disc).frame(width: 30, height: 30)
        }
        .accessibilityHidden(true)
    }

    private func promise(_ systemImage: String, text: LocalizedStringResource) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.m) {
            Image(systemName: systemImage)
                .foregroundStyle(WorkoutColors.petrol.text)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(text)
                .typeStyle(.sentence)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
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
