import UIKit

/// Validates, downsizes and re-encodes user images before upload. Output is always JPEG without metadata (strips EXIF/location).
enum ImageProcessor {
    static let maxInputBytes = 20_000_000
    static let maxOutputBytes = 2_000_000

    static func prepare(_ data: Data, maxDimension: CGFloat = 1600) throws -> Data {
        guard data.count <= maxInputBytes else { throw AppError.upload(.tooLarge) }
        guard let image = UIImage(data: data) else { throw AppError.upload(.unsupportedFormat) }
        let longest = max(image.size.width, image.size.height)
        let scale = min(1, maxDimension / max(longest, 1))
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        for quality in [0.8, 0.6, 0.4] {
            if let out = resized.jpegData(compressionQuality: quality), out.count <= maxOutputBytes { return out }
        }
        throw AppError.upload(.tooLarge)
    }
}
