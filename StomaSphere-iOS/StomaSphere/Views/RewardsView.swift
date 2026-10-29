import SwiftUI
import SwiftData

struct RewardsView: View {
    let profile: CareProfile
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var settings: [RewardSettings]
    @Query private var prizes: [RewardPrize]
    @Query(sort: \RewardEvent.sequence, order: .reverse) private var events: [RewardEvent]
    @State private var authenticate = false
    @State private var parent = false
    @State private var pendingParent = false
    @State private var status: String?
    private var preferences: RewardSettings? { settings.first { $0.profileID == profile.id } }
    private var activePrizes: [RewardPrize] { prizes.filter { $0.profileID == profile.id && !$0.archived }.sorted { $0.name < $1.name } }
    var body: some View {
        List {
            Section {
                Label(balanceTitle, systemImage: "star.circle.fill").font(.title2.bold()).foregroundStyle(Theme.forest).accessibilityElement(children: .ignore).accessibilityLabel(balanceTitle).accessibilityIdentifier("reward-balance")
                Text(preferences?.enabled == true ? "Small check-ins, celebrated together." : "Rewards are optional and currently off.").font(.subheadline)
                if ProcessInfo.processInfo.arguments.contains("-demo") { Text("Fictional demo · parent PIN: 246810").font(.caption).foregroundStyle(Theme.muted) }
            }
            if let row = preferences, let end = row.timerEnd {
                Section("Play timer") {
                    TimelineView(.periodic(from: Date(), by: 1)) { timeline in
                        let left = RewardRules.remaining(start: row.timerStart, end: end, now: timeline.date)
                        Text(left > 0 ? String(format: "%d:%02d remaining", left / 60, left % 60) : "Timer finished. Time for a pause.").font(.title3.monospacedDigit()).accessibilityIdentifier("game-countdown")
                    }
                    Button("Stop timer") { act { try RewardStore.shared.stopTimer(profile: profile.id, context: context) }; Task { await GameTimerNotifications.shared.refresh(profile: profile.id, context: context) } }.frame(minHeight: 44).accessibilityIdentifier("stop-game-timer")
                }
            }
            Section("Family prizes") {
                if activePrizes.isEmpty { Text("A parent can add a prize your family chooses.").foregroundStyle(Theme.muted) }
                ForEach(activePrizes) { prize in VStack(alignment: .leading, spacing: 6) { Text(prize.name).font(.headline); Text("\(prize.cost) tokens · ask a parent to redeem").font(.subheadline).foregroundStyle(Theme.muted) }.padding(.vertical, 6) }
            }
            Section {
                Button("Parent controls", systemImage: "lock.shield") { authenticate = true }.frame(minHeight: 44).accessibilityIdentifier("open-parent-controls")
                Text(RewardContent.earningNote).font(.caption)
                Text("Tokens update when you open Rewards. Older check-ins from before setup and normal sample logs do not count.").font(.caption).foregroundStyle(Theme.muted)
                Text(RewardContent.kindness).font(.caption).foregroundStyle(Theme.muted)
                Text(RewardContent.timerNote).font(.caption).foregroundStyle(Theme.muted)
                if let status { Text(status).font(.caption).foregroundStyle(Theme.forest).accessibilityIdentifier("rewards-status") }
                if let message = GameTimerNotifications.shared.message { Text(message).font(.caption).foregroundStyle(Theme.muted) }
                SourceLabel(source: RewardContent.source)
            }
            let history = events.filter { $0.profileID == profile.id }
            if !history.isEmpty {
                Section("Recent rewards") {
                    ForEach(history.prefix(10), id: \.key) { event in HStack { VStack(alignment: .leading) { Text(event.title); Text(event.at.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(Theme.muted) }; Spacer(); Text(event.delta > 0 ? "+\(event.delta)" : "\(event.delta)").monospacedDigit() } }
                    if history.count > 10 { Text("Latest 10 of \(history.count) reward events. All events are retained locally.").font(.caption).foregroundStyle(Theme.muted) }
                }
            }
        }.scrollContentBackground(.hidden).background(Theme.paper).navigationTitle("Little wins").navigationBarTitleDisplayMode(.inline)
            .task { await refresh() }
            .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await refresh() } } }
            .sheet(isPresented: $authenticate, onDismiss: { if pendingParent && ParentGate.shared.unlocked { parent = true }; pendingParent = false }) { ParentPINSheet { pendingParent = true } }
            .sheet(isPresented: $parent, onDismiss: { ParentGate.shared.lock(); Task { await refresh() } }) { ParentControlsView(profile: profile) }
    }
    private func act(_ action: () throws -> Void) { do { try action(); status = nil } catch { status = error.localizedDescription } }
    private var balanceTitle: String { if let value = try? RewardStore.shared.balance(profile.id, context: context) { return "\(value) tokens" }; return "Token balance unavailable" }
    @MainActor private func refresh() async { act { try RewardStore.shared.sync(profile.id, context: context) }; await GameTimerNotifications.shared.refresh(profile: profile.id, context: context) }
}

struct ParentPINSheet: View {
    let onUnlocked: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var configured: Bool?
    @State private var pin = ""
    @State private var confirmation = ""
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                Section { Text(configured == false ? "An adult sets a parent PIN before enabling rewards." : "Enter the parent PIN to manage prizes and play time."); Text(RewardContent.pinNote).font(.caption).foregroundStyle(Theme.muted) }
                if let configured {
                    Section {
                        SecureField("Six-digit PIN", text: $pin).keyboardType(.numberPad).privacySensitive().accessibilityIdentifier("parent-pin")
                        if !configured { SecureField("Confirm PIN", text: $confirmation).keyboardType(.numberPad).privacySensitive().accessibilityIdentifier("parent-pin-confirm") }
                    }
                }
                if let error { Section { Text(error).foregroundStyle(.red).accessibilityIdentifier("parent-pin-error") } }
            }.navigationTitle(configured == false ? "Set a parent PIN" : "Parent unlock").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button(configured == false ? "Set PIN" : "Unlock", action: unlock).disabled(configured == nil).accessibilityIdentifier("submit-parent-pin") }
                }
                .task { do { configured = try ParentGate.shared.configured() } catch { self.error = error.localizedDescription } }
                .onDisappear { pin = ""; confirmation = "" }
        }
    }
    private func unlock() {
        do {
            if configured == false { try ParentGate.shared.setup(pin, confirmation: confirmation) } else { try ParentGate.shared.unlock(pin) }
            pin = ""; confirmation = ""; onUnlocked(); dismiss()
        } catch { pin = ""; confirmation = ""; self.error = error.localizedDescription }
    }
}

struct ParentControlsView: View {
    let profile: CareProfile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var settings: [RewardSettings]
    @Query private var prizes: [RewardPrize]
    @State private var minutes = RewardContent.defaultMinutes
    @State private var addPrize = false
    @State private var editing: RewardPrize?
    @State private var redeeming: RewardPrize?
    @State private var changePIN = false
    @State private var status: String?
    private var row: RewardSettings? { settings.first { $0.profileID == profile.id } }
    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: Date(), by: 1)) { _ in
                if ParentGate.shared.unlocked { controls }
                else { ContentUnavailableView("Parent controls locked", systemImage: "lock", description: Text("Close this screen and unlock again. Care logging stays available.")) }
            }.navigationTitle("Parent controls").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("close-parent-controls") } }
                .sheet(isPresented: $addPrize) { PrizeEditor(profile: profile.id) }
                .sheet(item: $editing) { PrizeEditor(profile: profile.id, existing: $0) }
                .sheet(isPresented: $changePIN) { ChangeParentPINView() }
                .alert("Redeem this family prize?", isPresented: Binding(get: { redeeming != nil }, set: { if !$0 { redeeming = nil } })) {
                    Button("Redeem \(redeeming?.cost ?? 0) tokens") { if let prize = redeeming { act { try RewardStore.shared.redeem(prize, context: context); status = "Prize redeemed. Arrange it together; nothing is ordered or sent." } }; redeeming = nil }.accessibilityIdentifier("confirm-redemption")
                    Button("Cancel", role: .cancel) { redeeming = nil }
                } message: { Text(redeeming?.name ?? "") }
                .onAppear { minutes = row?.timerMinutes ?? RewardContent.defaultMinutes }
        }
    }
    private var controls: some View {
        Form {
            Section {
                Text("Parent session lasts up to five minutes and locks when the app leaves the foreground.").font(.caption).foregroundStyle(Theme.muted)
                Button(row?.enabled == true ? "Pause rewards" : "Enable rewards") { let enabled = row?.enabled != true; act { try RewardStore.shared.setEnabled(enabled, profile: profile.id, context: context); status = enabled ? "Rewards enabled from now. Existing logs are excluded." : "Rewards paused. Tokens and prizes are kept." }; Task { await GameTimerNotifications.shared.refresh(profile: profile.id, context: context) } }.frame(minHeight: 44).accessibilityIdentifier("toggle-rewards")
                Text("\((try? RewardStore.shared.balance(profile.id, context: context)) ?? 0) tokens available").font(.headline).accessibilityIdentifier("parent-balance")
                if let status { Text(status).font(.caption).foregroundStyle(Theme.forest).accessibilityIdentifier("parent-status") }
            }
            Section("Prizes") {
                ForEach(prizes.filter { $0.profileID == profile.id && !$0.archived }.sorted { $0.name < $1.name }) { prize in
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(prize.name) · \(prize.cost) tokens").font(.headline)
                        HStack {
                            Button("Edit") { editing = prize }.buttonStyle(.borderless).frame(minHeight: 44).accessibilityIdentifier("edit-prize-" + prize.id.uuidString)
                            Spacer()
                            Button("Redeem") { redeeming = prize }.buttonStyle(.borderless).frame(minHeight: 44).disabled(row?.enabled != true || ((try? RewardStore.shared.balance(profile.id, context: context)) ?? 0) < prize.cost).accessibilityIdentifier("redeem-prize-" + prize.id.uuidString)
                        }
                    }
                }
                Button("Add a family prize", systemImage: "plus.circle") { addPrize = true }.frame(minHeight: 44).accessibilityIdentifier("add-family-prize")
            }
            Section("Play timer") {
                Stepper("\(minutes) minutes", value: $minutes, in: RewardContent.timerRange).accessibilityIdentifier("game-minutes")
                Button("Start play timer") {
                    act { try RewardStore.shared.startTimer(profile: profile.id, minutes: minutes, context: context); status = "Play timer started. Leaving the app does not reset it." }
                    Task { await GameTimerNotifications.shared.refresh(profile: profile.id, context: context, request: true) }
                }.frame(minHeight: 44).disabled(row?.enabled != true).accessibilityIdentifier("start-game-timer")
                Text(RewardContent.timerNote).font(.caption).foregroundStyle(Theme.muted)
                if let message = GameTimerNotifications.shared.message { Text(message).font(.caption).foregroundStyle(Theme.muted) }
            }
            Section { Button("Change parent PIN") { changePIN = true }.frame(minHeight: 44); Text(RewardContent.pinNote).font(.caption).foregroundStyle(Theme.muted) }
        }.scrollContentBackground(.hidden).background(Theme.paper)
    }
    private func act(_ action: () throws -> Void) { status = nil; do { try action() } catch { status = error.localizedDescription } }
}

struct PrizeEditor: View {
    let profile: UUID
    let existing: RewardPrize?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var cost: Int?
    @State private var error: String?
    @State private var archive = false
    init(profile: UUID, existing: RewardPrize? = nil) { self.profile = profile; self.existing = existing; _name = State(initialValue: existing?.name ?? ""); _cost = State(initialValue: existing?.cost ?? 5) }
    var body: some View {
        NavigationStack {
            Form {
                Section { TextField("Prize name", text: $name).accessibilityIdentifier("prize-name"); TextField("Token cost", value: $cost, format: .number).keyboardType(.numberPad).accessibilityIdentifier("prize-cost"); Text("A family promise, not a purchase. Your parent arranges the prize.").font(.caption).foregroundStyle(Theme.muted) }
                if let error { Text(error).foregroundStyle(.red).accessibilityIdentifier("prize-error") }
                if existing != nil { Button("Archive prize", role: .destructive) { archive = true }.frame(minHeight: 44).accessibilityIdentifier("archive-prize") }
            }.navigationTitle(existing == nil ? "New family prize" : "Edit family prize").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Save") { do { try RewardStore.shared.prize(profile: profile, existing: existing, name: name, cost: cost ?? 0, context: context); dismiss() } catch { self.error = error.localizedDescription } }.accessibilityIdentifier("save-prize") } }
                .confirmationDialog("Archive this prize?", isPresented: $archive, titleVisibility: .visible) { Button("Archive", role: .destructive) { do { if let existing { try RewardStore.shared.archive(existing, context: context) }; dismiss() } catch { self.error = error.localizedDescription } } } message: { Text("Earlier redemptions stay in reward history.") }
        }
    }
}
struct ChangeParentPINView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var pin = ""
    @State private var confirmation = ""
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                SecureField("New six-digit PIN", text: $pin).keyboardType(.numberPad).privacySensitive()
                SecureField("Confirm new PIN", text: $confirmation).keyboardType(.numberPad).privacySensitive()
                if let error { Text(error).foregroundStyle(.red) }
                Text("Changing the PIN locks parent controls. Unlock again with the new PIN.").font(.caption)
            }.navigationTitle("Change PIN").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }; ToolbarItem(placement: .confirmationAction) { Button("Save") { do { try ParentGate.shared.change(pin, confirmation: confirmation); pin = ""; confirmation = ""; dismiss() } catch { self.error = error.localizedDescription } } } }
                .onDisappear { pin = ""; confirmation = "" }
        }
    }
}
