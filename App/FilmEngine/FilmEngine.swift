import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import Metal
import os
import UIKit

nonisolated enum FilmEngineError: Error {
    case decodeFailed, renderFailed, encodeFailed
}

/// Develops a JPEG with a film stock (PLAN §8.2). Owns the only CIContext; it never leaves the actor.
actor FilmEngine {
    nonisolated enum Quality: Sendable {
        case final, preview // preview = downscaled input, same 33³ cube as final
    }

    private static let previewMaxDimension: CGFloat = 1080
    private static let jpegQuality = 0.95

    private let lutCache: LUTCache
    private let context: CIContext
    private let sRGB = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

    init(lutCache: LUTCache = LUTCache()) {
        self.lutCache = lutCache
        if let device = MTLCreateSystemDefaultDevice() {
            context = CIContext(mtlDevice: device)
        } else {
            context = CIContext(options: [.useSoftwareRenderer: true])
        }
    }

    /// Returns an sRGB JPEG with the EXIF orientation baked in.
    /// `aspect`: the frame is cut to this shape around its centre; nil keeps the whole picture (imports).
    func process(_ jpeg: Data, profile: FilmProfile, quality: Quality = .final, aspect: CameraFrameAspect? = nil) async throws -> Data {
        switch quality {
        case .final:
            try await develop(jpeg, profile: profile, cubeDimension: ColorCubeBuilder.dimension, maxDimension: nil, aspect: aspect)
        case .preview:
            // Option A: same 33³ cube as final, only the input is downscaled.
            // This keeps color identical between preview and final; only resolution differs.
            // Profiling on a 12MP image at 1080px with a 33³ cube is well under 2s on iPhone 17 Pro.
            try await develop(
                jpeg,
                profile: profile,
                cubeDimension: ColorCubeBuilder.dimension,
                maxDimension: Self.previewMaxDimension
            )
        }
    }

    /// Preview uses the same 33³ cube as final so the developed image matches what the user saw.
    func preview(_ jpeg: Data, profile: FilmProfile, maxDimension: CGFloat = 1080) async throws -> Data {
        try await develop(jpeg, profile: profile, cubeDimension: ColorCubeBuilder.dimension, maxDimension: maxDimension)
    }

    /// PLAN §12.3: "ROLL 36" monospaced, bottom-right, opacity 0.35, height 2% of image width.
    func watermarked(_ jpeg: Data) async throws -> Data {
        let image = try decode(jpeg, maxDimension: nil)
        let width = image.extent.width
        let short = min(width, image.extent.height)
        let targetHeight = short * 0.02

        let text = NSAttributedString(string: "ROLL 36", attributes: [
            .font: UIFont.monospacedSystemFont(ofSize: targetHeight, weight: .medium),
            .foregroundColor: UIColor(white: 1, alpha: 0.35)
        ])
        let generator = CIFilter.attributedTextImageGenerator()
        generator.text = text
        guard let mark = generator.outputImage, mark.extent.height > 0 else { throw FilmEngineError.renderFailed }

        let s = targetHeight / mark.extent.height
        let margin = targetHeight
        let placed = mark
            .transformed(by: CGAffineTransform(translationX: -mark.extent.minX, y: -mark.extent.minY))
            .transformed(by: CGAffineTransform(scaleX: s, y: s))
            .transformed(by: CGAffineTransform(translationX: width - mark.extent.width * s - margin, y: margin))
        return try encode(placed.composited(over: image).cropped(to: image.extent), date: Self.captureDate(of: jpeg))
    }

    // MARK: - Pipeline

    private func develop(
        _ jpeg: Data, profile: FilmProfile, cubeDimension: Int, maxDimension: CGFloat?, aspect: CameraFrameAspect? = nil
    ) async throws -> Data {
        let start = ContinuousClock.now
        let cubeData = await lutCache.cube(for: profile, dimension: cubeDimension)
        let source = Self.cut(try decode(jpeg, maxDimension: maxDimension), to: aspect)
        let extent = source.extent
        // The short side: a picture held sideways gets the same grain as an upright one.
        let scale = min(extent.width, extent.height) / 1000

        // 1. ColorCube, applied to sRGB-encoded values (profile parameters are tuned that way).
        let cube = CIFilter.colorCubeWithColorSpace()
        cube.inputImage = source
        cube.cubeDimension = Float(cubeDimension)
        cube.cubeData = cubeData
        cube.colorSpace = sRGB
        guard var image = cube.outputImage else { throw FilmEngineError.renderFailed }

        // 2-3. Halation + bloom
        image = HalationRenderer.apply(to: image, profile: profile, scale: scale)

        // 4. Light sharpen to offset blur softness; before grain so it does not boost the grain contrast
        let sharpen = CIFilter.sharpenLuminance()
        sharpen.inputImage = image
        sharpen.sharpness = 0.3
        image = (sharpen.outputImage ?? image).cropped(to: extent)

        // 5. Grain
        image = GrainRenderer.apply(to: image, profile: profile, scale: scale)

        // 6. Vignette
        let vignette = CIFilter.vignetteEffect()
        vignette.inputImage = image
        vignette.center = CGPoint(x: extent.midX, y: extent.midY)
        vignette.radius = Float(hypot(extent.width, extent.height) / 2) // pixels; half-diagonal gives ~20% corner falloff at intensity 0.2
        vignette.intensity = Float(profile.vignetteIntensity)
        vignette.falloff = 0.5
        image = (vignette.outputImage ?? image).cropped(to: extent)

        let output = try encode(image, date: Self.captureDate(of: jpeg))
        let elapsed = ContinuousClock.now - start
        Log.film.info("Developed \(profile.id, privacy: .public) \(Int(extent.width))x\(Int(extent.height)) d\(cubeDimension) in \(elapsed.formatted(.units(allowed: [.milliseconds])), privacy: .public)")
        return output
    }

    private func decode(_ jpeg: Data, maxDimension: CGFloat?) throws -> CIImage {
        guard var image = CIImage(data: jpeg, options: [.applyOrientationProperty: true]) else {
            throw FilmEngineError.decodeFailed
        }
        image = image.transformed(by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY))
        if let maxDimension, max(image.extent.width, image.extent.height) > maxDimension {
            let filter = CIFilter.lanczosScaleTransform()
            filter.inputImage = image
            filter.scale = Float(maxDimension / max(image.extent.width, image.extent.height))
            filter.aspectRatio = 1
            guard let scaled = filter.outputImage else { throw FilmEngineError.renderFailed }
            let size = CGSize(width: scaled.extent.width.rounded(.down), height: scaled.extent.height.rounded(.down))
            image = scaled.cropped(to: CGRect(origin: .zero, size: size))
        }
        return image
    }

    /// Centre cut that follows the way the phone was held.
    nonisolated static func cut(_ image: CIImage, to aspect: CameraFrameAspect?) -> CIImage {
        guard let aspect else { return image }
        let size = image.extent.size, long = max(size.width, size.height), short = min(size.width, size.height)
        let wanted = CGFloat(aspect.ratio)
        let (newLong, newShort) = long / short > wanted ? (short * wanted, short) : (long, long / wanted)
        let target = size.width >= size.height ? CGSize(width: newLong, height: newShort) : CGSize(width: newShort, height: newLong)
        guard abs(target.width - size.width) > 1 || abs(target.height - size.height) > 1 else { return image }
        let rect = CGRect(
            x: ((size.width - target.width) / 2).rounded(.down), y: ((size.height - target.height) / 2).rounded(.down),
            width: target.width.rounded(.down), height: target.height.rounded(.down)
        )
        return image.cropped(to: rect).transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
    }

    /// EXIF text ("2026:11:20 08:30:00") of the picture that came in; 1.0 dropped it and Photos filed frames under the day they were saved.
    nonisolated static func captureDate(of jpeg: Data) -> String? {
        guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
              let all = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = all[kCGImagePropertyExifDictionary] as? [CFString: Any] else { return nil }
        return exif[kCGImagePropertyExifDateTimeOriginal] as? String
    }

    private func encode(_ picture: CIImage, date: String?) throws -> Data {
        var image = picture
        if let date {
            image = image.settingProperties([
                kCGImagePropertyExifDictionary as String: [
                    kCGImagePropertyExifDateTimeOriginal as String: date, kCGImagePropertyExifDateTimeDigitized as String: date
                ],
                kCGImagePropertyTIFFDictionary as String: [
                    kCGImagePropertyTIFFDateTime as String: date, kCGImagePropertyTIFFSoftware as String: "ROLL 36"
                ]
            ])
        }
        let options = [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): Self.jpegQuality]
        guard let data = context.jpegRepresentation(of: image, colorSpace: sRGB, options: options) else {
            throw FilmEngineError.encodeFailed
        }
        return data
    }
}
