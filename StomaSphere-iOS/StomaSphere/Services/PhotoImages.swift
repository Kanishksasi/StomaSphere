import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

struct PreparedPhoto: Sendable {
    let data: Data
    let width: Int
    let height: Int
    fileprivate init(data: Data, width: Int, height: Int) { self.data = data; self.width = width; self.height = height }
}
enum PhotoImageProcessor {
    static func prepare(data: Data) throws -> PreparedPhoto {
        guard !data.isEmpty else { throw PhotoError.invalidImage }
        guard data.count <= PhotoContent.maxInputBytes else { throw PhotoError.imageTooLarge }
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary), CGImageSourceGetCount(source) > 0,
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue,
              let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue, w > 0, h > 0 else { throw PhotoError.invalidImage }
        guard w <= PhotoContent.maxSourceEdge, h <= PhotoContent.maxSourceEdge, w * h <= PhotoContent.maxSourcePixels else { throw PhotoError.imageTooLarge }
        if CGImageSourceGetType(source) == UTType.gif.identifier as CFString, CGImageSourceGetCount(source) > 1 { throw PhotoError.invalidImage }
        let image = try thumbnail(source: source, edge: PhotoContent.maxStoredEdge)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw PhotoError.invalidImage }
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let flattened = context.makeImage() else { throw PhotoError.invalidImage }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { throw PhotoError.invalidImage }
        CGImageDestinationAddImage(destination, flattened, [kCGImageDestinationLossyCompressionQuality: 0.92, kCGImagePropertyOrientation: 1] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw PhotoError.invalidImage }
        return .init(data: output as Data, width: image.width, height: image.height)
    }
    #if canImport(UIKit)
    static func image(data: Data, edge: Int = PhotoContent.maxStoredEdge) throws -> UIImage {
        guard data.count <= PhotoContent.maxInputBytes, let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw PhotoError.invalidImage }
        return UIImage(cgImage: try thumbnail(source: source, edge: max(1, min(edge, PhotoContent.maxStoredEdge))))
    }
    #endif
    private static func thumbnail(source: CGImageSource, edge: Int) throws -> CGImage {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: edge, kCGImageSourceShouldCacheImmediately: true]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw PhotoError.invalidImage }
        return image
    }
}
#if canImport(UIKit)
@MainActor enum DemoPhotoArtwork {
    static func data(kind: PhotoKind, index: Int) throws -> Data {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let image = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600), format: format).image { renderer in
            let c = renderer.cgContext
            UIColor(red: 0.92, green: 0.95, blue: 0.88, alpha: 1).setFill(); c.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
            UIColor(red: 0.38, green: 0.57, blue: 0.64, alpha: 1).setFill(); c.fill(CGRect(x: 55, y: 55, width: 95 + index * 10, height: 70))
            UIColor(red: 0.65, green: 0.74, blue: 0.56, alpha: 1).setFill(); c.fill(CGRect(x: 650, y: 440, width: 85, height: 85))
            let style = NSMutableParagraphStyle(); style.alignment = .center
            let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 34, weight: .semibold), .foregroundColor: UIColor(red: 0.19, green: 0.37, blue: 0.31, alpha: 1), .paragraphStyle: style]
            "DEMO ILLUSTRATION\n\n\(kind.shortTitle) journal · \(index)\n\nNot a patient photo".draw(in: CGRect(x: 40, y: 170, width: 720, height: 300), withAttributes: attributes)
        }
        guard let data = image.pngData() else { throw PhotoError.invalidImage }; return data
    }
}
#endif
