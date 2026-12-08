import CoreGraphics

/// Pure, testable viewfinder geometry calculator that anchors cropped viewfinders cleanly
/// right above the bottom info bar with balanced darkroom breathing room and no dead gap.
enum CameraLayoutMetrics {
    /// Tight, consistent breathing margin between the bottom of the viewfinder and the info bar.
    static let bottomInfoBarGap: CGFloat = 12
    /// Minimum breathing margin below the top HUD bar.
    static let topBarGap: CGFloat = 10

    /// Computes the exact active viewfinder crop rectangle inside a container of `containerSize`.
    /// - Parameters:
    ///   - containerSize: Full camera view size (including safe areas).
    ///   - aspectRatio: Active aspect ratio (`3:4`, `4:5`, `1:1`, `9:16`).
    ///   - topReserved: Vertical space occupied from container top down to the bottom of the top HUD bar.
    ///   - bottomReserved: Vertical space occupied from container bottom up to the top of the bottom info bar.
    static func viewportRect(
        in containerSize: CGSize,
        aspectRatio: AspectRatioOption,
        topReserved: CGFloat,
        bottomReserved: CGFloat
    ) -> CGRect {
        guard containerSize.width > 0, containerSize.height > 0 else { return .zero }

        // 9:16 fills the entire viewfinder edge-to-edge behind translucent HUD panels
        if aspectRatio == .nineSixteen {
            return CGRect(origin: .zero, size: containerSize)
        }

        let topBound = topReserved + topBarGap
        let bottomBound = max(topBound + 120, containerSize.height - bottomReserved - bottomInfoBarGap)
        let availableHeight = max(bottomBound - topBound, 120)
        let availableWidth = containerSize.width

        let targetRatio = aspectRatio.ratio
        var width = availableWidth
        var height = width / targetRatio

        if height > availableHeight {
            height = availableHeight
            width = height * targetRatio
        }

        let originX = (containerSize.width - width) * 0.5
        // Anchor directly above the bottom info bar for 3:4 & 4:5 (zero wasted gap),
        // and gently bias 1:1 slightly lower so it sits harmoniously close to the info bar.
        let originY: CGFloat
        if aspectRatio == .square {
            let leftover = availableHeight - height
            originY = topBound + leftover * 0.65
        } else {
            originY = bottomBound - height
        }

        return CGRect(x: originX, y: originY, width: width, height: height).integral
    }
}
