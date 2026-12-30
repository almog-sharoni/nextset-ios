import LiftCore
import LiftData
import SwiftUI

/// All plans: which one is active, how many workouts each has, and a button for a new plan.
///
/// A row opens the plan (``PlanScreen``), where it is renamed, made the active plan, duplicated or
/// deleted. A swipe deletes a plan (with Undo) or makes it the active one; dragging changes the order. Deleting the active plan
/// leaves no plan active until the user chooses one: nothing is picked silently.
///
/// Identifiers: `screen.plan.plans` (the list), `plans.row.<index>` (in list order), `plans.new`.
struct PlansListView: View {
    @Environment(AppServices.self) private var services
    @Environment(AppRouter.self) private var router

    @State private var plans: [PlanRecord] = []
    @State private var failure: (any Error)?
    @State private var hasLoaded = false
    @State private var saveError: String?

    var body: some View {
        List {
            if let failure {
                Section {
                    ErrorState(failure) { load() }
                        .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    if plans.isEmpty, hasLoaded {
                        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                            Text("No plan yet", comment: "Empty state title: no plan exists")
                                .font(.headline)
                                .accessibilityIdentifier("plans.empty")
                            Text("Create a plan to see your workouts here.", comment: "Empty state message: no plan exists")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, Theme.Spacing.xs)
                    }
                    ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                        row(plan)
                            .accessibilityIdentifier("plans.row.\(index)")
                    }
                    .onMove { offsets, destination in
                        var ids = plans.map(\.id)
                        ids.move(fromOffsets: offsets, toOffset: destination)
                        perform { try services.plans.reorderPlans(ids, now: services.now()) }
                    }

                    Button {
                        createPlan()
                    } label: {
                        Label {
                            Text("New plan", comment: "Plans list: button that creates a plan; also the name the new plan starts with")
                        } icon: {
                            Image(systemName: "plus")
                                .accessibilityHidden(true)
                        }
                    }
                    .accessibilityIdentifier("plans.new")
                } footer: {
                    Text(
                        "Today shows the workouts of the active plan. Deleting a plan keeps your workout history.",
                        comment: "Plans list: footer under the list of plans"
                    )
                }
            }
        }
        .accessibilityIdentifier("screen.plan.plans")
        .navigationTitle(Text("All plans", comment: "Plan editor: row that opens the list of all plans; also that screen's title"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: services.changes.plans) {
            load()
        }
        .planSaveErrorAlert($saveError)
    }

    private func row(_ plan: PlanRecord) -> some View {
        NavigationLink(value: PlanRoute.plan(plan.id)) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                // A plan name is data: shown as typed, in any language.
                Text(verbatim: plan.name)
                    .font(.headline)
                if plan.isActive {
                    Label {
                        Text("Active plan", comment: "Plan editor: marks the plan whose workouts Today shows")
                    } icon: {
                        Image(systemName: Theme.Symbol.positive)
                            .accessibilityHidden(true)
                            .foregroundStyle(Theme.positive)
                    }
                    .font(.subheadline)
                }
                Text(verbatim: PlanText.workoutCount(plan.days.count))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minHitTarget, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                perform { try services.plans.deletePlan(plan.id, now: services.now(), undo: services.undo) }
            } label: {
                Label {
                    Text("Delete", comment: "Button: delete something; it can be undone")
                } icon: {
                    Image(systemName: "trash")
                        .accessibilityHidden(true)
                }
            }
        }
        .swipeActions(edge: .leading) {
            if !plan.isActive {
                Button {
                    perform { try services.plans.setActivePlan(plan.id, now: services.now()) }
                } label: {
                    Label {
                        Text("Set as active plan", comment: "Plan editor: button that makes this plan the one Today shows")
                    } icon: {
                        Image(systemName: Theme.Symbol.positive)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
    }

    // MARK: Reading

    private func load() {
        do {
            plans = try services.plans.plans()
            failure = nil
        } catch {
            failure = error
        }
        hasLoaded = true
    }

    // MARK: Writing

    /// Runs a change, shows why it failed if it did, and reads the plans again.
    private func perform(_ change: () throws -> Void) {
        do {
            try change()
        } catch {
            saveError = String(describing: error)
        }
        load()
    }

    /// Creates a plan and opens it, so that it can be named and filled. It becomes the active plan
    /// only when no plan is active.
    private func createPlan() {
        var newID: UUID?
        perform {
            let name = String(localized: "New plan", comment: "Plans list: button that creates a plan; also the name the new plan starts with")
            newID = try services.plans.createPlan(name: name, now: services.now()).id
        }
        if let newID, router.selectedTab == .more {
            router[path: .more].append(PlanRoute.plan(newID))
        }
    }
}

#Preview("All plans") {
    NavigationStack {
        PlansListView()
    }
    .shellPreviewEnvironment()
}
