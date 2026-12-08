import UIKit

/// Restrained, tactile haptic feedback calibrated for a calm analog rangefinder feel.
@MainActor
final class HapticsManager {
    static let shared = HapticsManager()

    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let softImpact = UIImpactFeedbackGenerator(style: .soft)
    private let selectionGenerator = UISelectionFeedbackGenerator()
    private let notificationGenerator = UINotificationFeedbackGenerator()

    private var lastSliderTick: CFTimeInterval = 0

    private init() {
        lightImpact.prepare()
        softImpact.prepare()
        selectionGenerator.prepare()
        notificationGenerator.prepare()
    }

    /// Mechanical rangefinder shutter release tap.
    func shutter() {
        lightImpact.impactOccurred(intensity: 0.90)
        lightImpact.prepare()
    }

    /// Crisp quiet click for aspect ratio, flash, RAW toggle, and film look selection.
    func selection() {
        selectionGenerator.selectionChanged()
        selectionGenerator.prepare()
    }

    /// Gentle tactile pulse when framing enters alignment.
    func aligned() {
        softImpact.impactOccurred(intensity: 0.65)
        softImpact.prepare()
    }

    /// Rate-limited delicate detent while dialing ISO, EV, or look strength.
    func sliderTick() {
        let now = CACurrentMediaTime()
        guard now - lastSliderTick > 0.055 else { return }
        lastSliderTick = now
        lightImpact.impactOccurred(intensity: 0.40)
        lightImpact.prepare()
    }

    /// Light feedback for buttons and sheets.
    func tap() {
        lightImpact.impactOccurred(intensity: 0.55)
        lightImpact.prepare()
    }

    /// Quiet confirmation when saved to Camera Roll.
    func success() {
        notificationGenerator.notificationOccurred(.success)
        notificationGenerator.prepare()
    }

    func error() {
        notificationGenerator.notificationOccurred(.error)
        notificationGenerator.prepare()
    }
}
