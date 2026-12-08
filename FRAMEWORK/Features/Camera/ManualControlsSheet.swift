import SwiftUI

/// Translucent darkroom bottom sheet for manual camera controls:
/// Flash, RAW toggle, ISO, Shutter Speed, Exposure Compensation (EV), and Manual Focus (`lensPosition` + AF/MF).
struct ManualControlsSheet: View {
    @ObservedObject var viewModel: CameraViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 14) {
                // Sheet Header
                HStack {
                    Text("MANUAL CONTROLS")
                        .font(MinimalFilmTheme.mono(12, weight: .semibold))
                        .tracking(1.6)
                        .foregroundColor(MinimalFilmTheme.textPrimary)

                    Spacer()

                    Button("Reset") {
                        viewModel.resetManualExposure()
                    }
                    .font(MinimalFilmTheme.caption(13, weight: .medium))
                    .foregroundColor(MinimalFilmTheme.textSecondary)

                    Button {
                        HapticsManager.shared.tap()
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(MinimalFilmTheme.textPrimary)
                            .frame(width: 30, height: 30)
                            .filmSurface(cornerRadius: 15)
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 10)
                }

                // Flash Mode + RAW Capture Toggle Row
                HStack(spacing: 12) {
                    HStack(spacing: 4) {
                        ForEach(FlashOption.allCases) { option in
                            let selected = viewModel.settings.flash == option
                            Button {
                                HapticsManager.shared.selection()
                                viewModel.settings.flash = option
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: option.symbolName)
                                        .font(.system(size: 11, weight: .medium))
                                    Text(option.rawValue)
                                        .font(MinimalFilmTheme.mono(11, weight: .medium))
                                }
                                .foregroundColor(selected ? MinimalFilmTheme.background : MinimalFilmTheme.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: MinimalFilmTheme.smallRadius, style: .continuous)
                                        .fill(selected ? MinimalFilmTheme.amber : Color.clear)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(4)
                    .filmSurface(cornerRadius: MinimalFilmTheme.cornerRadius)

                    Spacer()

                    // RAW DNG Toggle
                    Button {
                        viewModel.toggleRAW()
                    } label: {
                        HStack(spacing: 7) {
                            Circle()
                                .fill(viewModel.settings.isRAWEnabled ? MinimalFilmTheme.amber : MinimalFilmTheme.textSecondary.opacity(0.4))
                                .frame(width: 6, height: 6)
                            Text("RAW")
                                .font(MinimalFilmTheme.mono(12, weight: .semibold))
                                .foregroundColor(viewModel.settings.isRAWEnabled ? MinimalFilmTheme.amber : MinimalFilmTheme.textSecondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .filmSurface(cornerRadius: MinimalFilmTheme.cornerRadius, isActive: viewModel.settings.isRAWEnabled)
                    }
                    .buttonStyle(.plain)
                    .disabled(!viewModel.cameraService.isRAWSupported)
                }

                // Manual Focus Card (AF / MF Toggle + Near-to-Far lensPosition slider)
                VStack(spacing: 10) {
                    HStack {
                        Text("FOCUS")
                            .font(MinimalFilmTheme.mono(11, weight: .semibold))
                            .foregroundColor(MinimalFilmTheme.textSecondary)
                        Spacer()
                        Text(viewModel.settings.formattedFocus)
                            .font(MinimalFilmTheme.mono(12, weight: .medium))
                            .foregroundColor(viewModel.settings.isAutoFocus ? MinimalFilmTheme.textSecondary : MinimalFilmTheme.amber)
                        afMfTogglePill(isAutoFocus: viewModel.settings.isAutoFocus) {
                            viewModel.toggleAutoFocus()
                        }
                    }

                    FilmSlider(
                        label: "Near — Far",
                        value: Binding(
                            get: { viewModel.settings.lensPosition },
                            set: { viewModel.setLensPosition($0) }
                        ),
                        range: 0.0...1.0,
                        defaultValue: 0.5,
                        formatter: { pos in
                            if pos <= 0.03 { return "NEAR" }
                            if pos >= 0.97 { return "∞" }
                            return String(format: "%.2f", pos)
                        }
                    )
                    .disabled(!viewModel.cameraService.isManualFocusSupported)
                    .opacity(viewModel.cameraService.isManualFocusSupported ? 1.0 : 0.45)

                    HStack {
                        Text("NEAR")
                        Spacer()
                        Text("INFINITY ∞")
                    }
                    .font(MinimalFilmTheme.mono(9, weight: .regular))
                    .foregroundColor(MinimalFilmTheme.textSecondary.opacity(0.7))
                }
                .padding(14)
                .filmSurface()

                // ISO Card
                VStack(spacing: 10) {
                    HStack {
                        Text("ISO")
                            .font(MinimalFilmTheme.mono(11, weight: .semibold))
                            .foregroundColor(MinimalFilmTheme.textSecondary)
                        Spacer()
                        autoManualPill(isAuto: viewModel.settings.isAutoISO) {
                            viewModel.toggleAutoISO()
                        }
                    }
                    FilmSlider(
                        label: "Sensitivity",
                        value: Binding(
                            get: { viewModel.settings.iso },
                            set: { viewModel.setISO($0) }
                        ),
                        range: viewModel.cameraService.minISO...viewModel.cameraService.maxISO,
                        defaultValue: 400,
                        formatter: { "ISO \(Int(round($0)))" }
                    )
                }
                .padding(14)
                .filmSurface()

                // Shutter Speed Detents Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("SHUTTER")
                            .font(MinimalFilmTheme.mono(11, weight: .semibold))
                            .foregroundColor(MinimalFilmTheme.textSecondary)
                        Spacer()
                        Text("\(viewModel.settings.formattedShutter)s")
                            .font(MinimalFilmTheme.mono(12, weight: .medium))
                            .foregroundColor(MinimalFilmTheme.amber)
                        autoManualPill(isAuto: viewModel.settings.isAutoShutter) {
                            viewModel.toggleAutoShutter()
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(ShutterDetent.stops) { stop in
                                let selected = !viewModel.settings.isAutoShutter &&
                                    abs(viewModel.settings.shutterSpeedSeconds - stop.seconds) < 0.0005
                                Button {
                                    HapticsManager.shared.selection()
                                    viewModel.setShutterSpeed(stop.seconds)
                                } label: {
                                    Text(stop.label)
                                        .font(MinimalFilmTheme.mono(11, weight: .medium))
                                        .foregroundColor(selected ? MinimalFilmTheme.background : MinimalFilmTheme.textPrimary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 7)
                                        .background(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .fill(selected ? MinimalFilmTheme.amber : MinimalFilmTheme.surfaceSubtle)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(14)
                .filmSurface()

                // Exposure Compensation (EV) Card
                FilmSlider(
                    label: "Exposure Compensation",
                    value: Binding(
                        get: { viewModel.settings.exposureBias },
                        set: { viewModel.setExposureBias($0) }
                    ),
                    range: -2.0...2.0,
                    defaultValue: 0.0,
                    formatter: { String(format: "%+.1f EV", $0) }
                )
                .padding(14)
                .filmSurface()
            }
            .padding(20)
        }
        .background(MinimalFilmTheme.background.opacity(0.94))
        .presentationDetents([.height(575), .large])
        .presentationDragIndicator(.visible)
    }

    private func autoManualPill(isAuto: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(isAuto ? "AUTO" : "MANUAL")
                .font(MinimalFilmTheme.mono(10, weight: .semibold))
                .foregroundColor(isAuto ? MinimalFilmTheme.textPrimary : MinimalFilmTheme.amber)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(MinimalFilmTheme.surfaceSubtle)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isAuto ? MinimalFilmTheme.border : MinimalFilmTheme.borderActive, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func afMfTogglePill(isAutoFocus: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 2) {
                Text("AF")
                    .foregroundColor(isAutoFocus ? MinimalFilmTheme.background : MinimalFilmTheme.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isAutoFocus ? MinimalFilmTheme.textPrimary : Color.clear)
                    )

                Text("MF")
                    .foregroundColor(!isAutoFocus ? MinimalFilmTheme.background : MinimalFilmTheme.textSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(!isAutoFocus ? MinimalFilmTheme.amber : Color.clear)
                    )
            }
            .font(MinimalFilmTheme.mono(10, weight: .semibold))
            .padding(2)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(MinimalFilmTheme.surfaceSubtle)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isAutoFocus ? MinimalFilmTheme.border : MinimalFilmTheme.borderActive, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!viewModel.cameraService.isManualFocusSupported)
        .accessibilityIdentifier("manual_focus_af_mf_toggle")
    }
}
