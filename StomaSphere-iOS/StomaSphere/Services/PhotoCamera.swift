import UIKit
import SwiftUI
import AVFoundation

@MainActor protocol PhotoCameraAccess {
    var available: Bool { get }
    func request() async -> Bool
}
@MainActor struct SystemPhotoCameraAccess: PhotoCameraAccess {
    var available: Bool { !AppRuntime.isolatedDemo && UIImagePickerController.isSourceTypeAvailable(.camera) }
    func request() async -> Bool { await AVCaptureDevice.requestAccess(for: .video) }
}
enum PhotoCameraDecision { case allowed, unavailable, denied }
@MainActor enum PhotoCameraGate {
    static func resolve(_ access: any PhotoCameraAccess) async -> PhotoCameraDecision {
        guard access.available else { return .unavailable }
        return await access.request() ? .allowed : .denied
    }
}
struct PhotoCameraView: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    let onCancel: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let controller = UIImagePickerController(); controller.sourceType = .camera
        controller.cameraCaptureMode = .photo; controller.mediaTypes = ["public.image"]; controller.allowsEditing = false
        controller.delegate = context.coordinator; return controller
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: PhotoCameraView
        init(parent: PhotoCameraView) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            guard let image = info[.originalImage] as? UIImage else { parent.onCancel(); return }
            parent.onImage(image)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.onCancel() }
    }
}
