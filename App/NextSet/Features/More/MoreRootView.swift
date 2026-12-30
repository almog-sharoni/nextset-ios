import SwiftUI

/// Root screen of the More tab (docs/DESIGN.md 4.6): Plan, Exercise library, Settings, Backup, About.
///
/// The rows push a ``MoreDestination`` on the tab's `NavigationStack`; this view maps each destination
/// to its screen. Plan, Library and Backup are owned by their features (`PlanRootView`,
/// `LibraryRootView`, `BackupRootView`).
struct MoreRootView: View {
    var body: some View {
        List {
            Section {
                row(.plan)
                row(.library)
            }
            Section {
                row(.settings)
                row(.backup)
            }
            Section {
                row(.about)
            }
            if LaunchEnvironment.options.showsGallery {
                Section {
                    NavigationLink {
                        DesignGalleryView()
                    } label: {
                        Label {
                            Text(verbatim: "Design system gallery")
                        } icon: {
                            Image(systemName: "square.grid.2x2")
                        }
                    }
                    .accessibilityIdentifier("more.gallery")
                    NavigationLink {
                        SeamGalleryView()
                    } label: {
                        Label {
                            Text(verbatim: "Seams")
                        } icon: {
                            Image(systemName: "puzzlepiece")
                        }
                    }
                    .accessibilityIdentifier("more.seams")
                }
            }
        }
        .accessibilityIdentifier(AppTab.more.screenAccessibilityIdentifier)
        .navigationTitle(Text(AppTab.more.title))
        .navigationDestination(for: MoreDestination.self) { destination in
            switch destination {
            case .plan: PlanRootView()
            case .library: LibraryRootView()
            case .settings: SettingsView()
            case .backup: BackupRootView()
            case .about: AboutView()
            }
        }
    }

    private func row(_ destination: MoreDestination) -> some View {
        NavigationLink(value: destination) {
            Label {
                Text(destination.title)
            } icon: {
                Image(systemName: destination.systemImage)
            }
        }
        .accessibilityIdentifier(destination.rowAccessibilityIdentifier)
    }
}

#Preview("More") {
    NavigationStack {
        MoreRootView()
    }
    .shellPreviewEnvironment()
}

#Preview("More, Hebrew") {
    NavigationStack {
        MoreRootView()
    }
    .shellPreviewEnvironment()
    .environment(\.locale, Locale(identifier: "he"))
    .environment(\.layoutDirection, .rightToLeft)
}
