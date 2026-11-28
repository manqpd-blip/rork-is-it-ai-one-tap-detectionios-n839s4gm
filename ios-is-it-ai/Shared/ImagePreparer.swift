import CoreGraphics
import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

/// A decoded image plus what we learned from its metadata.
nonisolated struct DecodedImage: @unchecked Sendable {
    let image: CGImage
    let isScreenshot: Bool
}

/// Decodes, crops, downscales and compresses images with ImageIO so uploads stay small and fast.
nonisolated enum ImagePreparer {
    /// Longest side sent to the detector.
    static let uploadDimension = 1280
    static let uploadQuality = 0.82
    /// Copy of the full screenshot kept in History when only part of it was checked.
    static let historyDimension = 1100
    static let historyQuality = 0.6

    /// Opens the image without decoding pixels yet.
    static func source(_ data: Data) -> CGImageSource? {
        CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
    }

    /// Screenshots carry "Screenshot" in their EXIF comment, have no camera info and match the screen size.
    static func isScreenshot(_ source: CGImageSource, screenPixels: CGSize?) -> Bool {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return false }
        let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
        guard orientation == 1 else { return false }
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        if let comment = exif?[kCGImagePropertyExifUserComment] as? String,
           comment.localizedCaseInsensitiveContains("screenshot") {
            return true
        }
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        if tiff?[kCGImagePropertyTIFFMake] != nil { return false }
        guard let screenPixels,
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return false }
        let screenW = Int(screenPixels.width.rounded()), screenH = Int(screenPixels.height.rounded())
        return (width == screenW && height == screenH) || (width == screenH && height == screenW)
    }

    /// Full-resolution decode, done once and reused for the crop.
    static func decodeFull(_ source: CGImageSource) -> CGImage? {
        CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }

    /// Hardware-friendly downscale straight from the file, honouring EXIF orientation (used for normal photos).
    static func thumbnailJPEG(_ source: CGImageSource, maxDimension: Int = uploadDimension, quality: Double = uploadQuality) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return encodeJPEG(image, quality: quality)
    }

    /// Crops (normalised rect, top-left origin), downscales and encodes.
    static func jpeg(_ image: CGImage, crop: CGRect? = nil, maxDimension: Int = uploadDimension, quality: Double = uploadQuality) -> Data? {
        var working = image
        if let crop {
            let full = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            let pixels = CGRect(
                x: crop.minX * CGFloat(image.width), y: crop.minY * CGFloat(image.height),
                width: crop.width * CGFloat(image.width), height: crop.height * CGFloat(image.height)
            ).integral.intersection(full)
            if !pixels.isNull, pixels.width >= 16, pixels.height >= 16, let cropped = image.cropping(to: pixels) {
                working = cropped
            }
        }
        guard let scaled = scaled(working, maxDimension: maxDimension) else { return nil }
        return encodeJPEG(scaled, quality: quality)
    }

    /// Returns the image unchanged when it's already small enough.
    static func scaled(_ image: CGImage, maxDimension: Int) -> CGImage? {
        let longest = max(image.width, image.height)
        guard longest > maxDimension else { return image }
        let scale = Double(maxDimension) / Double(longest)
        let width = max(1, Int((Double(image.width) * scale).rounded()))
        let height = max(1, Int((Double(image.height) * scale).rounded()))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    static func encodeJPEG(_ image: CGImage, quality: Double) -> Data? {
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }

    // MARK: Convenience

    static func jpeg(from image: UIImage, maxDimension: Int = uploadDimension) -> Data? {
        if let cgImage = image.cgImage, image.imageOrientation == .up {
            return jpeg(cgImage, maxDimension: maxDimension)
        }
        guard let data = image.jpegData(compressionQuality: 0.95), let source = source(data) else { return nil }
        return thumbnailJPEG(source, maxDimension: maxDimension)
    }

    static func jpeg(from data: Data) -> Data? {
        guard let source = source(data) else { return nil }
        return thumbnailJPEG(source)
    }
}
