import Foundation

enum AppRuntime {
    static let isolatedDemo = ProcessInfo.processInfo.arguments.contains("-demo") || ProcessInfo.processInfo.arguments.contains("-uitesting")
}

// Unvalidated clinical teaching and AI remain available only in developer builds.
// Release candidates do not expose or transmit to an AI provider.
enum ReleaseScope {
    #if DEBUG
    static let experimentalFeatures = true
    #else
    static let experimentalFeatures = false
    #endif
    static let aiDisclosure = "Meal photo suggestions run on this device. Food checks use rules recorded from your child’s care team. AI diagnosis and automatic caregiver sync are unavailable."
}
