import Foundation

/// Generates CIColorCube data from a FilmProfile (PLAN §8.3). Values are sRGB-encoded (the engine applies the cube in sRGB space).
nonisolated enum ColorCubeBuilder {
    static let dimension = 33
    /// Smaller cube for live/preview renders (PLAN §8.6).
    static let previewDimension = 17

    /// RGBA float32, alpha = 1, red varies fastest (CIColorCube layout).
    static func makeCube(for profile: FilmProfile, dimension: Int = dimension) -> Data {
        let step = 1.0 / Double(dimension - 1)
        var values = [Float]()
        values.reserveCapacity(dimension * dimension * dimension * 4)
        for b in 0 ..< dimension {
            for g in 0 ..< dimension {
                for r in 0 ..< dimension {
                    let c = transform(SIMD3(Double(r) * step, Double(g) * step, Double(b) * step), profile)
                    values += [Float(c.x), Float(c.y), Float(c.z), 1]
                }
            }
        }
        return values.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    static func transform(_ rgb: SIMD3<Double>, _ p: FilmProfile) -> SIMD3<Double> {
        if let pivot = p.pivot { return bent(rgb, p, pivot: pivot) }
        var c = rgb

        // 1. Contrast around pivot 0.18 (keeps midtones stable)
        c = (c - 0.18) * p.contrast + 0.18

        // 2. Lift / Gain
        c = c * p.gain + p.lift

        // 3. Fade: raise black point, compress white point
        c = c * (1.0 - p.fade) + p.fade * 0.55

        // 4. Split tone by luminance
        let luma = luminance(c)
        let w = smoothstep(0.15, 0.85, luma) // 0 = shadows, 1 = highlights
        let tint = p.shadowTint * (1 - w) + p.highlightTint * w
        c *= 1 + (tint - 1) * p.tintStrength

        // 5. Saturation (or full desaturation for monochrome)
        let l = SIMD3(repeating: luminance(c))
        let sat = p.isMonochrome ? 0.0 : p.saturation
        c = l + (c - l) * sat

        // 6. Clamp
        return c.clamped(lowerBound: .zero, upperBound: .one)
    }

    // MARK: - Looks of 1.1

    private static func bent(_ rgb: SIMD3<Double>, _ p: FilmProfile, pivot: Double) -> SIMD3<Double> {
        // 1. Colour layers take a little from each other; a black and white film sums them up.
        var c = SIMD3((p.mix[0] * rgb).sum(), (p.mix[1] * rgb).sum(), (p.mix[2] * rgb).sum())
        if p.isMonochrome { c = SIMD3(repeating: (c * p.grey).sum()) }
        c = c.clamped(lowerBound: .zero, upperBound: .one)

        // 2. S-curve: shadows and highlights bend instead of being cut off
        c = SIMD3(curve(c.x, p.contrast, pivot), curve(c.y, p.contrast, pivot), curve(c.z, p.contrast, pivot))

        // 3. Base colour of the film, faded blacks
        c = c * p.gain + p.lift
        c = c * (1 - p.fade) + p.fade * 0.55

        // 4. Split tone
        let w = smoothstep(0.1, 0.9, luminance(c))
        c *= 1 + (p.shadowTint * (1 - w) + p.highlightTint * w - 1) * p.tintStrength

        // 5. Saturation
        if !p.isMonochrome {
            let l = SIMD3(repeating: luminance(c))
            c = l + (c - l) * p.saturation
        }

        // 6. Soft shoulder: a bright sky keeps its tone
        return SIMD3(shoulder(c.x), shoulder(c.y), shoulder(c.z)).clamped(lowerBound: .zero, upperBound: .one)
    }

    private static func curve(_ x: Double, _ contrast: Double, _ pivot: Double) -> Double {
        guard contrast > 1.0001 else { return (x - pivot) * contrast + pivot }
        let steepness = 5 * (contrast - 1) + 0.6
        func s(_ v: Double) -> Double { 1 / (1 + exp(-steepness * (v - pivot))) }
        return (s(x) - s(0)) / (s(1) - s(0))
    }

    private static func shoulder(_ x: Double) -> Double {
        x > 0.9 ? 0.9 + 0.1 * (1 - exp(-(x - 0.9) / 0.1)) : x
    }

    private static func luminance(_ c: SIMD3<Double>) -> Double {
        0.2126 * c.x + 0.7152 * c.y + 0.0722 * c.z
    }

    private static func smoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
        return t * t * (3 - 2 * t)
    }
}
