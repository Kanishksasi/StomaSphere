import SwiftUI
import SwiftData

struct CareGoalsView: View {
    let profileID: UUID
    @Environment(\.modelContext) private var context
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    @Query private var goals: [CareGoal]
    @State private var period: CareGoalPeriod = .week
    @State private var date: Date
    @State private var editor: GoalEditorRoute?
    @State private var showSaveError = false

    init(profileID: UUID, date: Date) {
        self.profileID = profileID
        _date = State(initialValue: date)
        _goals = Query(filter: #Predicate { $0.profileID == profileID }, sort: \CareGoal.createdAt)
    }

    var body: some View {
        let calendar = CareCalendarDates.calendar(timeZone: timeZone, locale: locale)
        let key = period.key(containing: date, calendar: calendar)
        let visible = goals.filter { $0.periodRaw == period.rawValue && $0.periodKey == key }
        let completed = visible.filter(\.completed).count
        List {
            Section {
                Picker("Goal period", selection: $period) {
                    ForEach(CareGoalPeriod.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).accessibilityIdentifier("goal-period")
                CalendarPeriodHeader(
                    title: periodTitle(calendar: calendar),
                    previousLabel: period == .week ? "Previous week" : "Previous month",
                    nextLabel: period == .week ? "Following week" : "Next month",
                    previous: { move(-1, calendar: calendar) }, next: { move(1, calendar: calendar) }
                )
                HStack {
                    Button(period == .week ? "This week" : "This month") { date = .now }
                    if period == .week {
                        Spacer()
                        Button("Next week") {
                            date = calendar.date(byAdding: .weekOfYear, value: 1, to: period.start(containing: .now, calendar: calendar)) ?? .now
                        }
                    }
                }.buttonStyle(.borderless)
            }
            Section {
                if visible.isEmpty {
                    Text(period == .week ? "No goals for this week." : "No goals for this month.")
                        .foregroundStyle(Theme.muted).accessibilityIdentifier("goals-empty")
                } else {
                    ProgressView(value: Double(completed), total: Double(visible.count)) {
                        Text("\(completed) of \(visible.count) goals complete")
                    }.accessibilityIdentifier("goal-progress")
                }
                ForEach(visible) { goal in
                    goalRow(goal)
                }
                Button("Add goal", systemImage: "plus") { editor = .add }
                    .frame(minHeight: 44).accessibilityIdentifier("add-care-goal")
            } header: {
                Text(period == .week ? "Weekly goals" : "Monthly goals")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle("Goals")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editor) { route in
            CareGoalEditor(profileID: profileID, period: period, periodKey: key, route: route)
        }
        .alert("Couldn’t update goal", isPresented: $showSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Try again to save your change.")
        }
    }

    private func goalRow(_ goal: CareGoal) -> some View {
        HStack(spacing: 6) {
            Button {
                goal.completed.toggle()
                do { try context.save() }
                catch {
                    context.rollback()
                    showSaveError = true
                }
            } label: {
                Image(systemName: goal.completed ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(goal.completed ? "Reopen \(goal.title)" : "Complete \(goal.title)")
            .accessibilityIdentifier("toggle-care-goal")
            Button { editor = .edit(goal) } label: {
                HStack {
                    Text(goal.title)
                        .foregroundStyle(goal.completed ? Theme.muted : Theme.ink)
                        .strikethrough(goal.completed)
                    Spacer(minLength: 8)
                    Image(systemName: "pencil").font(.subheadline).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Edit \(goal.title)")
            .accessibilityValue(goal.completed ? "Complete" : "Open")
        }
    }

    private func periodTitle(calendar: Calendar) -> String {
        let start = period.start(containing: date, calendar: calendar)
        let style = Date.FormatStyle(date: nil, time: nil, locale: locale, calendar: calendar, timeZone: timeZone)
        if period == .month { return start.formatted(style.month(.wide).year()) }
        let end = calendar.date(byAdding: .day, value: 6, to: start) ?? start
        let startStyle = calendar.isDate(start, equalTo: end, toGranularity: .year) ? style.month(.abbreviated).day() : style.month(.abbreviated).day().year()
        return "\(start.formatted(startStyle)) – \(end.formatted(style.month(.abbreviated).day().year()))"
    }

    private func move(_ offset: Int, calendar: Calendar) {
        date = calendar.date(byAdding: period.component, value: offset, to: period.start(containing: date, calendar: calendar)) ?? date
    }
}

private enum GoalEditorRoute: Identifiable {
    case add
    case edit(CareGoal)

    var id: String {
        switch self {
        case .add: "new"
        case .edit(let goal): goal.id.uuidString
        }
    }

    var goal: CareGoal? {
        switch self {
        case .add: nil
        case .edit(let goal): goal
        }
    }
}

private struct CareGoalEditor: View {
    let profileID: UUID
    let period: CareGoalPeriod
    let periodKey: Int
    let route: GoalEditorRoute
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var confirmDelete = false
    @State private var error: String?

    init(profileID: UUID, period: CareGoalPeriod, periodKey: Int, route: GoalEditorRoute) {
        self.profileID = profileID
        self.period = period
        self.periodKey = periodKey
        self.route = route
        _title = State(initialValue: route.goal?.title ?? "")
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section(period == .week ? "Weekly goal" : "Monthly goal") {
                    TextField("Goal", text: $title, axis: .vertical)
                        .lineLimit(2...4).accessibilityIdentifier("care-goal-title")
                    if trimmedTitle.count > CareGoal.titleLimit {
                        Text("Use \(CareGoal.titleLimit) characters or fewer.").font(.caption).foregroundStyle(Theme.muted)
                    }
                }
                if route.goal != nil {
                    Section { Button("Delete goal", role: .destructive) { confirmDelete = true } }
                }
                if let error { Section { Text(error).foregroundStyle(.red) } }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(route.goal == nil ? "Add goal" : "Edit goal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(trimmedTitle.isEmpty || trimmedTitle.count > CareGoal.titleLimit)
                        .accessibilityIdentifier("save-care-goal")
                }
            }
            .confirmationDialog("Delete this goal?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete goal", role: .destructive, action: delete)
            }
        }
    }

    private func save() {
        if let goal = route.goal { goal.title = trimmedTitle }
        else { context.insert(CareGoal(profileID: profileID, period: period, periodKey: periodKey, title: trimmedTitle)) }
        commit(errorMessage: "Couldn’t save this goal. Try again.")
    }

    private func delete() {
        guard let goal = route.goal else { return }
        context.delete(goal)
        commit(errorMessage: "Couldn’t delete this goal. Try again.")
    }

    private func commit(errorMessage: String) {
        do {
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            self.error = errorMessage
        }
    }
}
