import XCTest
@testable import FRAMEWORK

final class GlassPanelTests: XCTestCase {
    func testReduceTransparencyAlwaysForcesSolidSurface() {
        XCTAssertEqual(
            GlassRenderPath.resolve(
                reduceTransparency: true,
                isIOS26OrLater: true,
                supportsLiquidGlassCompiler: true
            ),
            .solidReduceTransparency
        )
        XCTAssertEqual(
            GlassRenderPath.resolve(
                reduceTransparency: true,
                isIOS26OrLater: false,
                supportsLiquidGlassCompiler: false
            ),
            .solidReduceTransparency
        )
    }

    func testLiquidGlassSelectedOnlyWhenIOS26AndSwift62CompilerAvailable() {
        XCTAssertEqual(
            GlassRenderPath.resolve(
                reduceTransparency: false,
                isIOS26OrLater: true,
                supportsLiquidGlassCompiler: true
            ),
            .liquidGlassIOS26
        )
    }

    func testMaterialFallbackOnIOS16Through25() {
        XCTAssertEqual(
            GlassRenderPath.resolve(
                reduceTransparency: false,
                isIOS26OrLater: false,
                supportsLiquidGlassCompiler: true
            ),
            .materialFallback
        )
    }

    func testMaterialFallbackWhenBuiltWithOlderXcodeCompiler() {
        XCTAssertEqual(
            GlassRenderPath.resolve(
                reduceTransparency: false,
                isIOS26OrLater: true,
                supportsLiquidGlassCompiler: false
            ),
            .materialFallback
        )
    }
}
