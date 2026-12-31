import SnapshotTesting
import UIKit

@MainActor func allWindows() -> [UIWindow] {
    UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .flatMap(\.windows)
}

@MainActor func keyWindow() -> UIWindow? {
    allWindows().first(where: \.isKeyWindow)
}

@MainActor func run(_ snapshot: Async<UIImage>) async -> UIImage {
    await withCheckedContinuation { continuation in
        snapshot.run { continuation.resume(returning: $0) }
    }
}

/// The red, green, blue and alpha of the center pixel, or `nil` if the image can't be read.
func centerPixel(of image: UIImage) -> [UInt8]? {
    guard let cgImage = image.cgImage else {
        return nil
    }
    var pixel = [UInt8](repeating: 0, count: 4)
    pixel.withUnsafeMutableBytes { buffer in
        let context = CGContext(
            data: buffer.baseAddress,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.draw(
            cgImage,
            in: CGRect(x: -cgImage.width / 2, y: -cgImage.height / 2, width: cgImage.width, height: cgImage.height)
        )
    }
    return pixel
}
