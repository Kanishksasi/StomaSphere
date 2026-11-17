import SwiftUI
import SwiftData

struct CareCalendarView: View {
    let profileID: UUID
    @State private var selection = Date.now
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone

    var body: some View {
        let calendar = CareCalendarDates.calendar(timeZone: timeZone, locale: locale)
        ScrollView {
            if let month = calendar.dateInterval(of: .month, for: selection) {
                CalendarMonthView(profileID: profileID, month: month, calendar: calendar, selection: $selection)
                    .padding(16)
                    .frame(maxWidth: 620)
                    .frame(maxWidth: .infinity)
            }
        }
        .background(Theme.paper)
        .navigationTitle("Calendar & goals")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Today") { selection = .now }
                    .accessibilityIdentifier("calendar-today")
            }
        }
    }
}

private struct CalendarMonthView: View {
    let profileID: UUID
    let month: DateInterval
    let calendar: Calendar
    @Binding var selection: Date
    @Query private var intakes: [IntakeEntry]
    @Query private var outputs: [OutputEntry]
    @Query private var changes: [ApplianceChange]
    @Query private var photos: [PhotoEntry]
    @Query private var goals: [CareGoal]

    init(profileID: UUID, month: DateInterval, calendar: Calendar, selection: Binding<Date>) {
        self.profileID = profileID
        self.month = month
        self.calendar = calendar
        _selection = selection
        let start = month.start
        let end = month.end
        _intakes = Query(filter: #Predicate { !$0.isSample && $0.timestamp >= start && $0.timestamp < end }, sort: \IntakeEntry.timestamp)
        _outputs = Query(filter: #Predicate { !$0.isSample && $0.timestamp >= start && $0.timestamp < end }, sort: \OutputEntry.timestamp)
        _changes = Query(filter: #Predicate { !$0.isSample && $0.timestamp >= start && $0.timestamp < end }, sort: \ApplianceChange.timestamp)
        _photos = Query(filter: #Predicate { !$0.isSample && !$0.pendingDeletion && $0.timestamp >= start && $0.timestamp < end }, sort: \PhotoEntry.timestamp)
        let key = CareGoalPeriod.month.key(containing: start, calendar: calendar)
        let period = CareGoalPeriod.month.rawValue
        _goals = Query(filter: #Predicate { $0.profileID == profileID && $0.periodRaw == period && $0.periodKey == key })
    }

    var body: some View {
        let loggedDays = Set((intakes.map(\.timestamp) + outputs.map(\.timestamp) + changes.map(\.timestamp) + photos.map(\.timestamp))
            .map { calendar.startOfDay(for: $0) })
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                CalendarPeriodHeader(
                    title: month.start.formatted(Date.FormatStyle(date: nil, time: nil, calendar: calendar, timeZone: calendar.timeZone).month(.wide).year()),
                    previousLabel: "Previous month", nextLabel: "Next month",
                    previous: { moveMonth(-1) }, next: { moveMonth(1) }
                )
                MonthDayGrid(calendar: calendar, month: month, loggedDays: loggedDays, selection: $selection)
                HStack(spacing: 6) {
                    Circle().fill(Theme.forest).frame(width: 4, height: 4).accessibilityHidden(true)
                    Text("Days with care records").font(.caption).foregroundStyle(Theme.muted)
                }
            }
            .padding(12)
            .background(.background, in: RoundedRectangle(cornerRadius: 22))

            NavigationLink {
                CareGoalsView(profileID: profileID, date: selection)
            } label: {
                CareCard {
                    HStack {
                        Label("Weekly & monthly goals", systemImage: "checklist").font(.headline)
                        Spacer()
                        Image(systemName: "chevron.right").accessibilityHidden(true)
                    }
                    Text(goals.isEmpty ? "Plan your week or month" : "\(goals.filter(\.completed).count) of \(goals.count) monthly goals complete")
                        .font(.subheadline).foregroundStyle(Theme.muted)
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("open-care-goals")

            dayDetails
            monthTotals
        }
    }

    private var dayDetails: some View {
        let day = calendar.startOfDay(for: selection)
        let matches: (Date) -> Bool = { calendar.isDate($0, inSameDayAs: day) }
        let items = intakes.filter { matches($0.timestamp) }
        let food = items.filter { $0.kind == .food }
        let fluids = items.filter { $0.kind == .fluid }
        let output = outputs.filter { matches($0.timestamp) }
        let appliance = changes.filter { matches($0.timestamp) }
        let photos = photos.filter { matches($0.timestamp) }

        return CareCard {
            Text(day.formatted(Date.FormatStyle(date: nil, time: nil, calendar: calendar, timeZone: calendar.timeZone).weekday(.wide).month(.abbreviated).day()))
                .font(.headline).accessibilityAddTraits(.isHeader)
            if items.isEmpty && output.isEmpty && appliance.isEmpty && photos.isEmpty {
                Text("No care records for this day.").font(.subheadline).foregroundStyle(Theme.muted)
                    .accessibilityIdentifier("calendar-day-empty")
            }
            if !food.isEmpty {
                activityHeading("Food", symbol: "fork.knife")
                ForEach(food) { Text("\($0.name), \($0.amount.careFormatted) \($0.unit)") }
            }
            if !fluids.isEmpty {
                activityHeading("Fluid intake · \(fluids.reduce(0) { $0 + $1.fluidML }.careFormatted) mL", symbol: "drop")
                ForEach(fluids) { Text("\($0.name), \($0.amount.careFormatted) \($0.unit)") }
            }
            if !output.isEmpty {
                activityHeading("Ostomy output", symbol: "list.clipboard")
                ForEach(output) { Text("\($0.amountML.careFormatted) mL · \($0.colorRaw)") }
            }
            if !appliance.isEmpty {
                activityHeading("Appliance changes", symbol: "clock.arrow.circlepath")
                ForEach(appliance) { Text("\($0.item.name) changed") }
            }
            if !photos.isEmpty {
                activityHeading("Stoma & skin check-ins", symbol: "camera")
                ForEach(photos) { Text("\($0.kind.rawValue) photo") }
            }
        }
        .font(.subheadline)
    }

    private var monthTotals: some View {
        let fluids = intakes.filter { $0.kind == .fluid }
        let foodCount = intakes.count - fluids.count
        return CareCard {
            Text("Month totals").font(.headline).accessibilityAddTraits(.isHeader)
            LabeledContent("Food entries", value: foodCount.formatted())
            LabeledContent("Fluid intake", value: fluids.isEmpty ? "No entries" : "\(fluids.reduce(0) { $0 + $1.fluidML }.careFormatted) mL")
            LabeledContent("Ostomy output", value: outputs.isEmpty ? "No entries" : "\(outputs.reduce(0) { $0 + $1.amountML }.careFormatted) mL")
            LabeledContent("Appliance changes", value: changes.count.formatted())
            LabeledContent("Stoma & skin check-ins", value: photos.count.formatted())
        }
        .font(.subheadline)
    }

    private func activityHeading(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func moveMonth(_ offset: Int) {
        guard let next = calendar.date(byAdding: .month, value: offset, to: month.start) else { return }
        selection = calendar.isDate(next, equalTo: .now, toGranularity: .month) ? .now : next
    }
}

private struct MonthDayGrid: View {
    let calendar: Calendar
    let month: DateInterval
    let loggedDays: Set<Date>
    @Binding var selection: Date

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 2), count: 7)
        let offset = (calendar.component(.weekday, from: month.start) - calendar.firstWeekday + 7) % 7
        LazyVGrid(columns: columns, spacing: 2) {
            ForEach(0..<7) { index in
                Text(calendar.veryShortStandaloneWeekdaySymbols[(calendar.firstWeekday - 1 + index) % 7])
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                    .accessibilityHidden(true)
            }
            ForEach(0..<offset, id: \.self) { _ in Color.clear.accessibilityHidden(true) }
            ForEach(CareCalendarDates.days(in: month, calendar: calendar), id: \.self) { date in
                dayButton(date)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func dayButton(_ date: Date) -> some View {
        let selected = calendar.isDate(date, inSameDayAs: selection)
        let today = calendar.isDateInToday(date)
        let logged = loggedDays.contains(calendar.startOfDay(for: date))
        return Button { selection = date } label: {
            VStack(spacing: 3) {
                Text(calendar.component(.day, from: date), format: .number)
                    .font(.subheadline.weight(selected || today ? .bold : .regular))
                Circle().fill(logged ? (selected ? Color.white : Theme.forest) : .clear)
                    .frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(selected ? .white : Theme.ink)
            .background(selected ? Theme.forest : .clear, in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                if today && !selected { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.teal, lineWidth: 1) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.formatted(Date.FormatStyle(date: .complete, time: .omitted, calendar: calendar, timeZone: calendar.timeZone)))
        .accessibilityValue(logged ? "Care records" : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct CalendarPeriodHeader: View {
    let title: String
    let previousLabel: String
    let nextLabel: String
    let previous: () -> Void
    let next: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button(action: previous) {
                Image(systemName: "chevron.backward").frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel(previousLabel)
            Text(title)
                .font(.headline).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            Button(action: next) {
                Image(systemName: "chevron.forward").frame(width: 44, height: 44).contentShape(Rectangle())
            }.accessibilityLabel(nextLabel)
        }
        .foregroundStyle(Theme.ink)
        .buttonStyle(.plain)
    }
}

#Preview {
    NavigationStack { CareCalendarView(profileID: UUID()) }
        .modelContainer(for: [IntakeEntry.self, OutputEntry.self, ApplianceChange.self, PhotoEntry.self, CareGoal.self], inMemory: true)
        .tint(Theme.forest)
}
