import CoreImage
import Foundation
import Metal

/// Shared Metal compute pipeline holder for FRAMEWORK's analog film shaders.
final class FilmMetalLibrary {
    static let shared = FilmMetalLibrary()

    let device: MTLDevice?
    private let library: MTLLibrary?
    private var analogPipeline: MTLComputePipelineState?
    private let lock = NSLock()

    private init() {
        let dev = MTLCreateSystemDefaultDevice()
        self.device = dev
        self.library = (try? dev?.makeDefaultLibrary(bundle: Bundle(for: FilmMetalLibrary.self)))
            ?? dev?.makeDefaultLibrary()
    }

    func analogFilmPipeline() -> MTLComputePipelineState? {
        lock.lock()
        defer { lock.unlock() }
        if let analogPipeline { return analogPipeline }
        guard let device, let library,
              let fn = library.makeFunction(name: "analogFilmKernel"),
              let state = try? device.makeComputePipelineState(function: fn) else {
            return nil
        }
        analogPipeline = state
        return state
    }
}

private struct AnalogFilmParamsBuffer {
    var strength: Float
    var fade: Float
    var highlightRolloff: Float
    var grainAmount: Float
    var shadowTint: SIMD4<Float>
    var highlightTint: SIMD4<Float>
    var seed: Float
}

/// Core Image processor executing `analogFilmKernel` directly on Metal with 16-bit half-float precision.
final class AnalogFilmProcessor: CIImageProcessorKernel {
    override class func formatForInput(at input: Int32) -> CIFormat { .RGBAh }
    override class var outputFormat: CIFormat { .RGBAh }
    override class var synchronizeInputs: Bool { false }
    override class func roi(forInput input: Int32, arguments: [String: Any]?, outputRect: CGRect) -> CGRect {
        outputRect
    }

    override class func process(
        with inputs: [CIImageProcessorInput]?,
        arguments: [String: Any]?,
        output: CIImageProcessorOutput
    ) throws {
        guard
            let input = inputs?.first,
            let inTex = input.metalTexture,
            let outTex = output.metalTexture,
            let cmdBuf = output.metalCommandBuffer,
            let pipeline = FilmMetalLibrary.shared.analogFilmPipeline(),
            let encoder = cmdBuf.makeComputeCommandEncoder()
        else { return }

        var params = AnalogFilmParamsBuffer(
            strength: Float((arguments?["strength"] as? Double) ?? 1.0),
            fade: Float((arguments?["fade"] as? Double) ?? 0.0),
            highlightRolloff: Float((arguments?["highlightRolloff"] as? Double) ?? 0.0),
            grainAmount: Float((arguments?["grainAmount"] as? Double) ?? 0.0),
            shadowTint: (arguments?["shadowTint"] as? SIMD4<Float>) ?? SIMD4<Float>(0, 0, 0, 1),
            highlightTint: (arguments?["highlightTint"] as? SIMD4<Float>) ?? SIMD4<Float>(1, 1, 1, 1),
            seed: Float((arguments?["seed"] as? Double) ?? 1.0)
        )

        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(inTex, index: 0)
        encoder.setTexture(outTex, index: 1)
        encoder.setBytes(&params, length: MemoryLayout<AnalogFilmParamsBuffer>.stride, index: 0)

        let w = pipeline.threadExecutionWidth
        let h = max(1, pipeline.maxTotalThreadsPerThreadgroup / max(w, 1))
        let groupSize = MTLSize(width: w, height: h, depth: 1)
        let gridSize = MTLSize(width: outTex.width, height: outTex.height, depth: 1)
        encoder.dispatchThreads(gridSize, threadsPerThreadgroup: groupSize)
        encoder.endEncoding()
    }
}
