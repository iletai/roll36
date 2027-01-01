import Foundation

/// The looks of 1.1. 1.0 pulled contrast around a dark grey with a hard cut, which blew out bright skies and left several colour
/// films nearly alike. These bend instead of cutting, and mix the colour layers per film. A roll that was loaded before the update
/// keeps its first look (`FilmCatalog.firstLook`), so one roll never changes halfway.
nonisolated enum FilmLooks {
    struct Look: Sendable {
        var contrast: Double, pivot: Double
        /// What red, green and blue take from each other; every row adds up to 1.
        var mix: [SIMD3<Double>]
        /// How much each layer counts for a black and white film.
        var grey = SIMD3(0.2126, 0.7152, 0.0722)
        var saturation: Double, gain: SIMD3<Double>, lift: SIMD3<Double>, fade: Double
        var shadowTint: SIMD3<Double>, highlightTint: SIMD3<Double>, tintStrength: Double, grain: Double
    }

    static let all: [String: Look] = [
        "portra400": Look(
            contrast: 1.1, pivot: 0.44,
            mix: [SIMD3(0.9, 0.1, 0), SIMD3(0.05, 0.95, 0), SIMD3(0, 0.1, 0.9)],
            saturation: 1.05, gain: SIMD3(1.03, 1, 0.95), lift: SIMD3(0.012, 0.008, 0.01), fade: 0.035,
            shadowTint: SIMD3(0.97, 1, 1.02), highlightTint: SIMD3(1.05, 1, 0.92), tintStrength: 0.7, grain: 0.42
        ),
        "ektar100": Look(
            contrast: 1.45, pivot: 0.44,
            mix: [SIMD3(1.16, -0.16, 0), SIMD3(-0.04, 1.06, -0.02), SIMD3(0, -0.08, 1.08)],
            saturation: 1.18, gain: SIMD3(1.03, 1, 1), lift: SIMD3(0, 0, 0.004), fade: 0,
            shadowTint: SIMD3(0.97, 0.99, 1.06), highlightTint: SIMD3(1.03, 1, 0.97), tintStrength: 0.6, grain: 0.2
        ),
        "fuji400h": Look(
            contrast: 1.02, pivot: 0.42,
            mix: [SIMD3(0.94, 0.06, 0), SIMD3(0, 0.9, 0.1), SIMD3(0, 0.12, 0.88)],
            saturation: 0.92, gain: SIMD3(0.985, 1.02, 1.01), lift: SIMD3(0.008, 0.022, 0.026), fade: 0.05,
            shadowTint: SIMD3(0.9, 1.04, 1.06), highlightTint: SIMD3(1, 1.02, 0.98), tintStrength: 0.8, grain: 0.42
        ),
        "gold200": Look(
            contrast: 1.16, pivot: 0.42,
            mix: [SIMD3(0.88, 0.12, 0), SIMD3(0.06, 0.94, 0), SIMD3(0, 0.02, 0.98)],
            saturation: 1.15, gain: SIMD3(1.06, 1.01, 0.84), lift: SIMD3(0.016, 0.008, -0.004), fade: 0.03,
            shadowTint: SIMD3(1.02, 1, 0.92), highlightTint: SIMD3(1.05, 1.01, 0.84), tintStrength: 0.8, grain: 0.5
        ),
        "ultramax400": Look(
            contrast: 1.3, pivot: 0.44,
            mix: [SIMD3(1.06, -0.06, 0), SIMD3(0, 1, 0), SIMD3(0, -0.04, 1.04)],
            saturation: 1.18, gain: SIMD3(1.02, 1, 0.96), lift: SIMD3(0.006, 0.004, 0.012), fade: 0.015,
            shadowTint: SIMD3(0.95, 1, 1.08), highlightTint: SIMD3(1.05, 1.01, 0.92), tintStrength: 0.7, grain: 0.6
        ),
        "trix400": Look(
            contrast: 1.85, pivot: 0.43,
            mix: [SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1)],
            grey: SIMD3(0.42, 0.46, 0.12),
            saturation: 0, gain: SIMD3(1, 1, 1), lift: SIMD3(0, 0, 0), fade: 0,
            shadowTint: SIMD3(1, 1, 1), highlightTint: SIMD3(1, 1, 1), tintStrength: 0, grain: 0.7
        ),
        "hp5": Look(
            contrast: 1.05, pivot: 0.42,
            mix: [SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1)],
            grey: SIMD3(0.3, 0.58, 0.12),
            saturation: 0, gain: SIMD3(1, 1, 1), lift: SIMD3(0.02, 0.02, 0.02), fade: 0.05,
            shadowTint: SIMD3(1.01, 1, 0.98), highlightTint: SIMD3(1.01, 1, 0.98), tintStrength: 0.6, grain: 0.6
        ),
        "acros100": Look(
            contrast: 1.38, pivot: 0.47,
            mix: [SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1)],
            grey: SIMD3(0.18, 0.56, 0.26),
            saturation: 0, gain: SIMD3(1, 1, 1), lift: SIMD3(0, 0, 0), fade: 0,
            shadowTint: SIMD3(0.96, 1, 1.04), highlightTint: SIMD3(0.99, 1, 1.01), tintStrength: 0.7, grain: 0.25
        ),
        "cinestill800t": Look(
            contrast: 1.22, pivot: 0.4,
            mix: [SIMD3(0.92, 0, 0.08), SIMD3(0, 0.9, 0.1), SIMD3(-0.04, 0, 1.04)],
            saturation: 1.1, gain: SIMD3(0.9, 0.98, 1.14), lift: SIMD3(0, 0.012, 0.03), fade: 0.02,
            shadowTint: SIMD3(0.8, 1, 1.18), highlightTint: SIMD3(1.05, 0.99, 0.95), tintStrength: 0.85, grain: 0.7
        ),
        "portra800": Look(
            contrast: 1.2, pivot: 0.4,
            mix: [SIMD3(0.9, 0.1, 0), SIMD3(0, 1, 0), SIMD3(0, 0.06, 0.94)],
            saturation: 1.1, gain: SIMD3(1.06, 0.98, 0.95), lift: SIMD3(0.024, 0.008, 0.022), fade: 0.03,
            shadowTint: SIMD3(1.06, 0.95, 1.06), highlightTint: SIMD3(1.06, 1, 0.9), tintStrength: 0.8, grain: 0.75
        ),
        "expiredGold": Look(
            contrast: 0.84, pivot: 0.46,
            mix: [SIMD3(0.8, 0.2, 0), SIMD3(0.12, 0.88, 0), SIMD3(0, 0.2, 0.8)],
            saturation: 0.88, gain: SIMD3(1.05, 0.99, 0.8), lift: SIMD3(0.05, 0.026, 0.012), fade: 0.12,
            shadowTint: SIMD3(1.1, 0.96, 0.92), highlightTint: SIMD3(1.05, 1.01, 0.8), tintStrength: 1, grain: 0.6
        ),
        "expiredFuji": Look(
            contrast: 0.82, pivot: 0.46,
            mix: [SIMD3(0.84, 0.16, 0), SIMD3(0.08, 0.84, 0.08), SIMD3(0.06, 0, 0.94)],
            saturation: 0.78, gain: SIMD3(0.94, 1.03, 0.94), lift: SIMD3(0.026, 0.045, 0.04), fade: 0.13,
            shadowTint: SIMD3(0.92, 1.06, 1.04), highlightTint: SIMD3(1, 1.04, 0.86), tintStrength: 1, grain: 0.6
        ),
        "velvia50": Look(
            contrast: 1.6, pivot: 0.42,
            mix: [SIMD3(1.2, -0.16, -0.04), SIMD3(-0.1, 1.18, -0.08), SIMD3(0.02, -0.16, 1.14)],
            saturation: 1.28, gain: SIMD3(1.02, 1, 1.02), lift: SIMD3(0, 0, 0.004), fade: 0,
            shadowTint: SIMD3(1, 0.98, 1.07), highlightTint: SIMD3(1.03, 1, 0.98), tintStrength: 0.6, grain: 0.15
        ),
        "provia100": Look(
            contrast: 1.28, pivot: 0.45,
            mix: [SIMD3(1.06, -0.06, 0), SIMD3(0, 1, 0), SIMD3(0, -0.05, 1.05)],
            saturation: 1.08, gain: SIMD3(0.99, 1, 1.03), lift: SIMD3(0, 0, 0.006), fade: 0,
            shadowTint: SIMD3(0.97, 1, 1.05), highlightTint: SIMD3(1, 1, 1), tintStrength: 0.5, grain: 0.18
        )
    ]
}

extension FilmProfile {
    /// The film with its 1.1 look.
    nonisolated var tuned: FilmProfile {
        guard let look = FilmLooks.all[id] else { return self }
        var film = self
        (film.contrast, film.pivot, film.mix, film.grey) = (look.contrast, look.pivot, look.mix, look.grey)
        (film.saturation, film.gain, film.lift, film.fade) = (look.saturation, look.gain, look.lift, look.fade)
        (film.shadowTint, film.highlightTint, film.tintStrength) = (look.shadowTint, look.highlightTint, look.tintStrength)
        film.grainIntensity = look.grain
        if id == "cinestill800t" { (film.halationThreshold, film.halationRadius, film.bloomIntensity) = (0.70, 17, 0.16) }
        return film
    }
}
