import SwiftUI
import SwiftData
import Charts

struct TodayView: View {
    let profile: CareProfile
    @Query(sort: \IntakeEntry.timestamp, order: .reverse) private var intakes: [IntakeEntry]
    @Query(sort: \OutputEntry.timestamp, order: .reverse) private var outputs: [OutputEntry]
    @State private var route: EntryRoute?
    @State private var days = 7
    private var todayIntakes: [IntakeEntry] { intakes.filter { Calendar.current.isDateInToday($0.timestamp) } }
    private var todayOutputs: [OutputEntry] { outputs.filter { Calendar.current.isDateInToday($0.timestamp) } }
    private var fluidTotal: Double { todayIntakes.reduce(0) { $0 + $1.fluidML } }
    private var outputTotal: Double { todayOutputs.reduce(0) { $0 + $1.amountML } }
    private var recent: [IntakeEntry] {
        var seen = Set<String>()
        return Array(intakes.filter { seen.insert($0.kindRaw + "|" + $0.name.lowercased()).inserted }.prefix(4))
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack { BrandMark(); Spacer(); if profile.isDemo || AppRuntime.isolatedDemo { Text("DEMO").font(.caption2.bold()).foregroundStyle(Theme.forest).padding(8).background(Theme.sage, in: Capsule()) } }
                VStack(alignment: .leading, spacing: 12) {
                    Label(Date.now.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()), systemImage: "sun.max").font(.caption).foregroundStyle(Theme.muted)
                    Text("A little care.\nA lot of confidence.").font(.system(.largeTitle, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                    Text("One small check-in at a time, \(profile.displayName).").font(.subheadline).foregroundStyle(Theme.muted)
                }.padding(24).frame(maxWidth: .infinity, alignment: .leading).background(Theme.sage, in: RoundedRectangle(cornerRadius: 25))
                HStack(spacing: 14) {
                    metric(title: "Fluid intake", value: fluidTotal.careFormatted, unit: "mL logged", symbol: "drop.fill", color: Theme.blue)
                    metric(title: "Ostomy output", value: outputTotal.careFormatted, unit: todayOutputs.isEmpty ? "No output logged" : "mL · \(todayOutputs.count) \(todayOutputs.count == 1 ? "entry" : "entries")", symbol: "chart.bar.xaxis", color: Theme.apricot)
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("A quick check-in").font(.system(.title3, design: .rounded, weight: .bold))
                    HStack(spacing: 10) {
                        quick("Food", symbol: "fork.knife", color: Theme.forest) { route = .intake(kind: .food, entry: nil, name: "") }
                        quick("Fluids", symbol: "drop", color: Theme.blue) { route = .intake(kind: .fluid, entry: nil, name: "") }
                        quick("Output", symbol: "list.clipboard", color: Theme.apricot) { route = .output(nil) }
                    }
                }
                NavigationLink { CareCalendarView(profileID: profile.id) } label: {
                    Label("Calendar & goals", systemImage: "calendar").frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(CareButtonStyle(secondary: true)).accessibilityIdentifier("open-care-calendar")
                CareCard {
                    Label("Pouch emptyings today", systemImage: "repeat").font(.headline)
                    let known = todayOutputs.compactMap(\.emptyingCount)
                    Text(known.isEmpty ? "Frequency not recorded" : "\(known.reduce(0, +)) logged emptyings").font(.title3.weight(.semibold))
                    Text("\(todayOutputs.filter { $0.emptyingCount == nil }.count) entries with unknown frequency. Logged counts may be incomplete.").font(.caption).foregroundStyle(Theme.muted)
                }
                NavigationLink { PhotoJournalView(profile: profile) } label: {
                    Label("Stoma & skin photos", systemImage: "camera").frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(CareButtonStyle(secondary: true)).accessibilityIdentifier("open-photo-journal")
                CareHomePanel(profile: profile)
                NavigationLink { ReportView(profileID: profile.id) } label: { Label("Create a care report", systemImage: "doc.richtext").frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(CareButtonStyle(secondary: true)).accessibilityIdentifier("open-care-report")
                NavigationLink { RewardsView(profile: profile) } label: { Label("Little wins & play timer", systemImage: "star.circle").frame(maxWidth: .infinity, minHeight: 44) }.buttonStyle(CareButtonStyle(secondary: true)).accessibilityIdentifier("open-rewards")
                if let latest = todayOutputs.first, !latest.flags.isEmpty {
                    ForEach(latest.flags) { ConcernBanner(flag: $0) }
                }
                CareCard {
                    HStack { Text("Your output rhythm").font(.headline); Spacer(); Picker("Chart period", selection: $days) { Text("7 days").tag(7); Text("14 days").tag(14) }.pickerStyle(.segmented).frame(maxWidth: 170) }
                    OutputChart(outputs: outputs, days: days)
                    Text("Blank days mean no entries, not zero output. Today may be incomplete.").font(.caption2).foregroundStyle(Theme.muted)
                }
                if profile.outputRange.personalized || ReleaseScope.experimentalFeatures { OutputReferenceCard(profile: profile, total: outputTotal, hasEntries: !todayOutputs.isEmpty) }
                if !recent.isEmpty {
                    CareCard {
                        Text("Log a familiar item").font(.headline)
                        Text("Tap to prefill. Check the amount and time before saving.").font(.caption).foregroundStyle(Theme.muted)
                        ForEach(recent) { entry in
                            Button { route = .intake(kind: entry.kind, entry: nil, name: entry.name) } label: {
                                HStack { Image(systemName: entry.kind == .food ? "fork.knife" : "drop").frame(width: 24); Text(entry.name).lineLimit(2); Spacer(); Image(systemName: "plus.circle") }.font(.subheadline).frame(minHeight: 44)
                            }.accessibilityLabel("Log \(entry.name) again")
                        }
                    }
                }
                if profile.isDemo || AppRuntime.isolatedDemo { Text("Fictional sample entries are labeled in your journal. They are included in totals and charts.").font(.caption).foregroundStyle(Theme.muted) }
                LocalOnlyFooter()
            }.padding(20).frame(maxWidth: 700).frame(maxWidth: .infinity)
        }.background(Theme.paper).toolbar(.hidden, for: .navigationBar)
            .sheet(item: $route) { EntrySheet(route: $0, profile: profile) }
    }
    private func metric(title: String, value: String, unit: String, symbol: String, color: Color) -> some View {
        CareCard {
            Label(title, systemImage: symbol).font(.caption).foregroundStyle(color)
            Text(value).font(.system(.title, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink).minimumScaleFactor(0.6).lineLimit(1)
            Text(unit).font(.caption2).foregroundStyle(Theme.muted)
        }.accessibilityElement(children: .combine)
    }
    private func quick(_ text: String, symbol: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 9) { Image(systemName: symbol).font(.title2); Text(text).font(.subheadline.weight(.semibold)) }
                .foregroundStyle(color).frame(maxWidth: .infinity, minHeight: 92).background(.background, in: RoundedRectangle(cornerRadius: 17))
        }.accessibilityIdentifier("quick-\(text.lowercased())").accessibilityLabel("Log \(text.lowercased())")
    }
}
struct OutputChart: View {
    let outputs: [OutputEntry]
    let days: Int
    private var daily: [DailyOutput] { CareRules.dailyOutput(outputs.map { ($0.timestamp, $0.amountML) }, ending: Date(), days: days) }
    var body: some View {
        if daily.allSatisfy({ $0.count == 0 }) {
            ContentUnavailableView("Your rhythm starts here", systemImage: "chart.bar", description: Text("Logged output will appear over time.")).frame(minHeight: 180)
        } else {
            Chart(daily) { item in
                if item.count > 0 {
                    BarMark(x: .value("Day", item.date, unit: .day), y: .value("Output (mL)", item.total))
                        .foregroundStyle(Theme.apricot.gradient).cornerRadius(5)
                        .annotation(position: .top) { if item.total == 0 { Text("0").font(.caption2).foregroundStyle(Theme.apricot) } }
                        .accessibilityLabel(item.date.formatted(date: .abbreviated, time: .omitted))
                        .accessibilityValue("\(item.total.careFormatted) milliliters, \(item.count) entries")
                }
            }.chartXScale(domain: (daily.first?.date ?? Date())...(Calendar.current.date(byAdding: .day, value: 1, to: daily.last?.date ?? Date()) ?? Date()))
                .chartXAxis { AxisMarks(values: .stride(by: .day, count: days == 7 ? 1 : 2)) { _ in AxisValueLabel(format: .dateTime.weekday(.abbreviated)) } }
                .chartYAxisLabel("mL logged", position: .leading)
                .chartYScale(domain: 0...max(100, (daily.map(\.total).max() ?? 0) * 1.15))
                .frame(height: 190)
        }
    }
}
struct OutputReferenceCard: View {
    let profile: CareProfile
    let total: Double
    let hasEntries: Bool
    var body: some View {
        CareCard {
            Label(profile.outputRange.personalized ? "Your provider-set range" : "Project reference · not a pediatric target", systemImage: "info.circle").font(.subheadline.weight(.semibold))
            Text("\(profile.outputRange.lower.careFormatted)–\(profile.outputRange.upper.careFormatted) mL / day").font(.system(.title3, design: .rounded, weight: .bold))
            Text(hasEntries ? "Today: \(total.careFormatted) mL logged so far." : "No output logged today. This does not mean no output occurred.").font(.subheadline)
            Text(profile.outputRange.personalized ? "Entered by your caregiver from your provider’s plan. Today’s total may be incomplete; follow that plan for next steps." : ClinicalContent.pediatricCaveat).font(.caption).foregroundStyle(Theme.muted)
            if ReleaseScope.experimentalFeatures {
                let reference = ClinicalContent.outputReference(for: profile.ostomy)
                Text("\(profile.ostomy.rawValue) reference: \(reference.consistency). \(reference.color).").font(.caption).foregroundStyle(Theme.muted)
                SourceLabel(source: reference.source)
            }
        }
    }
}
