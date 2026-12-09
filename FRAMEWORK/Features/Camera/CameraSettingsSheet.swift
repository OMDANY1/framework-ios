import SwiftUI

/// Liquid Glass Settings sheet housing camera preferences and the hidden Vision detection debug toggle.
struct CameraSettingsSheet: View {
    @ObservedObject var viewModel: CameraViewModel
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("SETTINGS")
                    .font(MinimalFilmTheme.mono(12, weight: .semibold))
                    .tracking(1.6)
                    .foregroundColor(MinimalFilmTheme.textPrimary)

                Spacer()

                Button {
                    HapticsManager.shared.tap()
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(MinimalFilmTheme.textPrimary)
                        .frame(width: 36, height: 36)
                        .glassCircle(isInteractive: true)
                }
                .buttonStyle(.plain)
            }

            // Viewfinder Preferences
            VStack(spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Composition Grid")
                            .font(MinimalFilmTheme.headline(14, weight: .medium))
                            .foregroundColor(MinimalFilmTheme.textPrimary)
                        Text("Rule-of-thirds hairlines in the viewfinder.")
                            .font(MinimalFilmTheme.caption(12, weight: .regular))
                            .foregroundColor(MinimalFilmTheme.textSecondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { viewModel.showGrid },
                        set: { newVal in
                            HapticsManager.shared.selection()
                            withAnimation(MinimalFilmTheme.springGlass) {
                                viewModel.showGrid = newVal
                            }
                        }
                    ))
                    .labelsHidden()
                    .tint(MinimalFilmTheme.amber)
                }
            }
            .padding(16)
            .glassPanel(.roundedRect(MinimalFilmTheme.cornerRadius))

            // Hidden Diagnostics Section (On-screen Vision detection boxes)
            VStack(alignment: .leading, spacing: 10) {
                Text("DIAGNOSTICS")
                    .font(MinimalFilmTheme.mono(10, weight: .semibold))
                    .tracking(1.4)
                    .foregroundColor(MinimalFilmTheme.textSecondary)

                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Vision Detection Overlay")
                            .font(MinimalFilmTheme.headline(14, weight: .medium))
                            .foregroundColor(MinimalFilmTheme.textPrimary)
                        Text("Show raw saliency, face, human, and horizon boxes while Auto Frame is active.")
                            .font(MinimalFilmTheme.caption(12, weight: .regular))
                            .foregroundColor(MinimalFilmTheme.textSecondary)
                    }
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { viewModel.showVisionDebugOverlay },
                        set: { newVal in
                            HapticsManager.shared.selection()
                            withAnimation(MinimalFilmTheme.springGlass) {
                                viewModel.showVisionDebugOverlay = newVal
                            }
                        }
                    ))
                    .labelsHidden()
                    .tint(MinimalFilmTheme.amber)
                    .accessibilityIdentifier("settings_vision_debug_toggle")
                }
            }
            .padding(16)
            .glassPanel(.roundedRect(MinimalFilmTheme.cornerRadius))

            Spacer()
        }
        .padding(20)
        .background(
            (reduceTransparency ? MinimalFilmTheme.background : MinimalFilmTheme.background.opacity(0.92))
                .ignoresSafeArea()
        )
        .presentationDetents([.height(340), .medium])
        .presentationDragIndicator(.visible)
    }
}
