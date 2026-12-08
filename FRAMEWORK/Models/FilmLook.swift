import Foundation

/// Original analog film emulsion profile rendered through FilmRenderEngine (Core Image + Metal).
struct FilmLook: Identifiable, Hashable {
    let id: String
    let code: String
    let name: String
    let note: String

    // Optical & chemical response parameters
    let exposureEV: Double
    let contrast: Double          // -0.5...0.5
    let saturation: Double        // 0...1.5 (0 = B&W silver gelatin)
    let warmth: Double            // -1...1
    let tint: Double              // -1...1
    let fade: Double              // 0...1 (matte shadow lift)
    let highlightRolloff: Double  // 0...1
    let shadowTintRGB: (Double, Double, Double)
    let highlightTintRGB: (Double, Double, Double)
    let grainAmount: Double       // 0...1
    let vignette: Double          // 0...1

    static func == (lhs: FilmLook, rhs: FilmLook) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    // MARK: - Phase 1 Film Emulsions (3 Original Looks)

    static let phase1Looks: [FilmLook] = [
        // 1. Color Negative — Classic 35mm daylight color negative
        FilmLook(
            id: "color_negative",
            code: "CN 200",
            name: "Color Negative",
            note: "Warm amber highs · balanced shadows",
            exposureEV: 0.08,
            contrast: 0.10,
            saturation: 1.04,
            warmth: 0.16,
            tint: -0.04,
            fade: 0.08,
            highlightRolloff: 0.35,
            shadowTintRGB: (0.04, 0.09, 0.10),
            highlightTintRGB: (1.00, 0.94, 0.83),
            grainAmount: 0.24,
            vignette: 0.16
        ),
        // 2. Portrait 400 — Creamy medium-format portrait negative
        FilmLook(
            id: "portrait_400",
            code: "PR 400",
            name: "Portrait 400",
            note: "Soft tonal roll-off · natural skin warmth",
            exposureEV: 0.14,
            contrast: -0.04,
            saturation: 0.96,
            warmth: 0.22,
            tint: 0.05,
            fade: 0.16,
            highlightRolloff: 0.50,
            shadowTintRGB: (0.10, 0.08, 0.07),
            highlightTintRGB: (1.00, 0.95, 0.88),
            grainAmount: 0.20,
            vignette: 0.10
        ),
        // 3. Mono — Darkroom silver-gelatin monochrome
        FilmLook(
            id: "mono",
            code: "BW 400",
            name: "Mono",
            note: "Deep silver blacks · fine analog grain",
            exposureEV: 0.04,
            contrast: 0.28,
            saturation: 0.0,
            warmth: 0.0,
            tint: 0.0,
            fade: 0.07,
            highlightRolloff: 0.25,
            shadowTintRGB: (0.04, 0.04, 0.05),
            highlightTintRGB: (0.98, 0.97, 0.95),
            grainAmount: 0.32,
            vignette: 0.22
        )
    ]

    static func look(id: String?) -> FilmLook? {
        guard let id else { return nil }
        return phase1Looks.first { $0.id == id }
    }
}
