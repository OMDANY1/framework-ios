import CoreImage
import CoreImage.CIFilterBuiltins
import Metal
import UIKit

/// GPU-backed Core Image + Metal darkroom engine powering Film Picker live previews and full-res Camera Roll exports.
final class FilmRenderEngine {
    let ciContext: CIContext
    private let hasMetal: Bool

    init() {
        if let device = FilmMetalLibrary.shared.device {
            self.ciContext = CIContext(
                mtlDevice: device,
                options: [
                    .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB) as Any,
                    .cacheIntermediates: true
                ]
            )
            self.hasMetal = true
        } else {
            self.ciContext = CIContext(options: [.useSoftwareRenderer: false])
            self.hasMetal = false
        }
    }

    // MARK: - Source Decoding (RAW via CIRAWFilter -> Processed HEIC/JPEG -> Bundled Demo)

    func loadSourceCIImage(from shot: CapturedShot, maxDimension: CGFloat? = nil) -> CIImage? {
        var source: CIImage?

        if let rawURL = shot.rawTempURL,
           FileManager.default.fileExists(atPath: rawURL.path),
           let rawFilter = CIRAWFilter(imageURL: rawURL) {
            rawFilter.isDraftModeEnabled = (maxDimension != nil && (maxDimension ?? 4096) <= 1500)
            source = rawFilter.outputImage
        }

        if source == nil {
            source = CIImage(data: shot.processedData, options: [.applyOrientationProperty: true])
        }

        if source == nil, let assetName = shot.simulatorAssetName, let img = UIImage(named: assetName) {
            source = CIImage(image: img)
        }

        guard var image = source else { return nil }
        if let maxDim = maxDimension {
            image = downscaleIfNeeded(image, maxDimension: maxDim)
        }
        return image
    }

    // MARK: - Render Photo With Film Look

    func render(
        source: CIImage,
        aspectRatio: AspectRatioOption,
        look: FilmLook?,
        strength: Double = 0.85,
        seed: Double = 1.0
    ) -> UIImage? {
        let output = applyLook(look, strength: strength, aspectRatio: aspectRatio, to: source, seed: seed)
        guard let cgImage = ciContext.createCGImage(output, from: output.extent) else {
            return nil
        }
        return UIImage(cgImage: cgImage, scale: 1.0, orientation: .up)
    }

    func renderThumbnail(
        source: CIImage,
        aspectRatio: AspectRatioOption,
        look: FilmLook?
    ) -> UIImage? {
        let small = downscaleIfNeeded(source, maxDimension: 300)
        return render(source: small, aspectRatio: aspectRatio, look: look, strength: 0.90, seed: 2.0)
    }

    private func applyLook(
        _ look: FilmLook?,
        strength: Double,
        aspectRatio: AspectRatioOption,
        to source: CIImage,
        seed: Double
    ) -> CIImage {
        // 1. Aspect Ratio Crop normalized to (0, 0)
        let crop = aspectRatio.cropRect(in: source.extent)
        var image = source
            .cropped(to: crop)
            .transformed(by: CGAffineTransform(translationX: -crop.origin.x, y: -crop.origin.y))

        let extent = image.extent
        let amount = min(max(strength, 0.0), 1.0)
        guard let look, amount > 0.005 else {
            return image
        }

        // 2. Exposure trim
        if abs(look.exposureEV * amount) > 0.005 {
            let exp = CIFilter.exposureAdjust()
            exp.inputImage = image
            exp.ev = Float(look.exposureEV * amount)
            image = exp.outputImage ?? image
        }

        // 3. Emulsion color temperature & tint
        if abs(look.warmth) > 0.005 || abs(look.tint) > 0.005 {
            let wb = CIFilter.temperatureAndTint()
            wb.inputImage = image
            wb.neutral = CIVector(x: 6500, y: 0)
            wb.targetNeutral = CIVector(
                x: CGFloat(6500 - look.warmth * amount * 2100),
                y: CGFloat(look.tint * amount * 55)
            )
            image = wb.outputImage ?? image
        }

        // 4. Contrast & saturation (handles B&W silver gelatin when saturation == 0)
        let targetContrast = 1.0 + look.contrast * amount
        let targetSat = 1.0 + (look.saturation - 1.0) * amount
        if abs(targetContrast - 1.0) > 0.005 || abs(targetSat - 1.0) > 0.005 {
            let cc = CIFilter.colorControls()
            cc.inputImage = image
            cc.contrast = Float(max(0.4, targetContrast))
            cc.saturation = Float(max(0.0, targetSat))
            image = cc.outputImage ?? image
        }

        // 5. Metal analog film kernel (highlight shoulder roll-off, split-tone, matte fade, silver grain)
        if hasMetal && FilmMetalLibrary.shared.analogFilmPipeline() != nil {
            let sVec = SIMD4<Float>(Float(look.shadowTintRGB.0), Float(look.shadowTintRGB.1), Float(look.shadowTintRGB.2), 1)
            let hVec = SIMD4<Float>(Float(look.highlightTintRGB.0), Float(look.highlightTintRGB.1), Float(look.highlightTintRGB.2), 1)

            if let processed = try? AnalogFilmProcessor.apply(
                withExtent: extent,
                inputs: [image],
                arguments: [
                    "strength": amount,
                    "fade": look.fade,
                    "highlightRolloff": look.highlightRolloff,
                    "grainAmount": look.grainAmount,
                    "shadowTint": sVec,
                    "highlightTint": hVec,
                    "seed": seed
                ]
            ) {
                image = processed
            }
        }

        // 6. Subtle lens optical vignette
        if look.vignette * amount > 0.01 {
            let vig = CIFilter.vignette()
            vig.inputImage = image
            vig.intensity = Float(look.vignette * amount * 1.8)
            vig.radius = Float(max(extent.width, extent.height) * 0.6 / 500.0 + 1.3)
            image = (vig.outputImage ?? image).cropped(to: extent)
        }

        return image.cropped(to: extent)
    }

    private func downscaleIfNeeded(_ image: CIImage, maxDimension: CGFloat) -> CIImage {
        let maxSide = max(image.extent.width, image.extent.height)
        guard maxSide > maxDimension, maxSide > 0 else { return image }
        let scale = maxDimension / maxSide
        let scaled = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        return scaled.transformed(by: CGAffineTransform(translationX: -scaled.extent.origin.x, y: -scaled.extent.origin.y))
    }
}
