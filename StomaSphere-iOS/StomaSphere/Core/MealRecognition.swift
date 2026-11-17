import Foundation
import Vision
#if os(macOS)
import CoreML
#endif

enum MealRecognition {
    private static let names = [
        "apple": "Apple", "banana": "Banana", "pear": "Pear", "peach": "Peach",
        "carrot": "Carrot", "potato": "Potato", "sweet_potato": "Sweet potato",
        "butternut_squash": "Butternut squash", "rice": "Rice", "white_rice": "White rice",
        "oatmeal": "Oatmeal", "grits": "Grits", "egg": "Egg", "eggs": "Egg",
        "chicken": "Chicken", "fish": "Fish", "white_fish": "White fish",
        "ground_beef": "Ground beef", "yogurt": "Yogurt", "yoghurt": "Yogurt",
        "cheese": "Cheese", "cheddar": "Cheddar", "mozzarella": "Mozzarella"
    ]

    static func suggestions(for uprightJPEG: Data) throws -> [String] {
        let request = VNClassifyImageRequest()
        request.revision = VNClassifyImageRequestRevision2
        #if os(macOS)
        // The benchmark hosts may have no usable Neural Engine.
        for (stage, devices) in (try? request.supportedComputeStageDevices) ?? [:] {
            if let cpu = devices.first(where: {
                if case .cpu = $0 { return true }
                return false
            }) {
                request.setComputeDevice(cpu, for: stage)
            }
        }
        #endif
        try VNImageRequestHandler(data: uprightJPEG, orientation: .up).perform([request])
        var result: [String] = []
        for observation in (request.results ?? []).sorted(by: { $0.confidence > $1.confidence }) {
            guard observation.confidence >= 0.10 else { break }
            let label = observation.identifier.lowercased().replacingOccurrences(of: " ", with: "_")
            guard let name = names[label], !result.contains(name) else { continue }
            result.append(name)
            if result.count == 3 { break }
        }
        return result
    }
}
