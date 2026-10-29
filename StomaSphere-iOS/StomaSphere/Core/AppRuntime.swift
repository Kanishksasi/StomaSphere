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
    static let aiDisclosure = "AI image analysis, diagnosis, food recommendations and automatic caregiver sync are not included in the initial production version."
}
