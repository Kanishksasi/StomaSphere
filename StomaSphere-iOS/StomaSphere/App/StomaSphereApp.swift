import AppIntents
import SwiftUI
import SwiftData
import UserNotifications

@main struct StomaSphereApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let result: Result<ModelContainer, Error>
    init() {
        result = Result {
            let schema = CareSchema.schema
            let demo = ProcessInfo.processInfo.arguments.contains("-demo")
            let configuration: ModelConfiguration
            if demo || ProcessInfo.processInfo.arguments.contains("-uitesting") {
                configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            } else {
                let base = URL.applicationSupportDirectory.appending(path: "StomaSphere", directoryHint: .isDirectory)
                try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
                try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: base.path)
                var directory = base
                var values = URLResourceValues(); values.isExcludedFromBackup = true
                try directory.setResourceValues(values)
                configuration = ModelConfiguration(schema: schema, url: base.appending(path: "Care.store"), cloudKitDatabase: .none)
            }
            let container = try ModelContainer(for: schema, configurations: configuration)
            if !AppRuntime.isolatedDemo {
                let base = URL.applicationSupportDirectory.appendingPathComponent("StomaSphere")
                for url in try FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: nil) where url.lastPathComponent.hasPrefix("Care.store") {
                    try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
                }
            }
            if demo {
                let context = ModelContext(container)
                let profile = CareProfile(nickname: "Alex", completed: true, demo: true)
                context.insert(profile)
                DemoData.insert(into: context)
                try CareStore.seedDemo(profile: profile, context: context)
                try context.save()
                try? PhotoJournalService.shared.seedDemo(context: context)
                try? RewardStore.seedDemo(profile: profile.id, context: context)
            }
            return container
        }
    }
    var body: some Scene {
        WindowGroup {
            switch result {
            case .success(let container): RootView().modelContainer(container).tint(Theme.forest)
            case .failure: ContentUnavailableView("Your care space couldn’t open", systemImage: "externaldrive.badge.exclamationmark", description: Text("Your saved data has not been reset. Close the app and try again. If this continues, ask the prototype team for help."))
            }
        }
    }
}
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) { completionHandler([.banner, .sound]) }
}
enum DemoData {
    static func insert(into context: ModelContext, now: Date = Date()) {
        let calendar = Calendar.current
        for day in -6...0 {
            guard let date = calendar.date(byAdding: .day, value: day, to: now) else { continue }
            let morning = calendar.date(bySettingHour: 8, minute: 0, second: 0, of: date) ?? date
            let at = min(morning, now)
            context.insert(IntakeEntry(kind: .food, name: "Toast & banana", amount: 1, unit: "serving", timestamp: at, isSample: true))
            context.insert(IntakeEntry(kind: .fluid, name: "Water", amount: day == 0 ? 350 : 900 + Double(day + 6) * 50, unit: "mL", timestamp: at, isSample: true))
            context.insert(OutputEntry(amountML: day == 0 ? 220 : 620 + Double((day + 6) % 3) * 90, timestamp: at, observation: .init(color: .yellow), notes: "Fictional sample entry", isSample: true))
        }
    }
}
