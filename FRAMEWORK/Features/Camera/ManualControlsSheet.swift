import SwiftUI

/// Floating Liquid Glass manual controls drawer displayed directly over the lower portion of the
/// live camera preview so the viewfinder stays 100% visible, sharp, and unblurred above it.
struct ManualControlsSheet: View {
    @ObservedObject var viewModel: CameraViewModel
    let onDismiss: () -> Void

    @State private var dragOffsetY: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            // Drag-to-dismiss grabber & header
            VStack(spacing: 10) {
                Capsule()
                    .fill(MinimalFilmTheme.textPrimary.opacity(0.30))
                    .frame(width: 40, height: 4)
                    .padding(.top, 10)

                HStack(spacing: 12) {
                    Text("MANUAL CONTROLS")
                        .font(MinimalFilmTheme.mono(12, weight: .semibold))
                        .tracking(1.6)
                        .foregroundColor(MinimalFilmTheme.textPrimary)

                    Spacer()

                    Button {
                        withAnimation(MinimalFilmTheme.springGlass) {
                            viewModel.resetManualExposure()
                        }
                    } label: {
                        Text("Reset")
                            .font(MinimalFilmTheme.caption(13, weight: .medium))
                            .foregroundColor(MinimalFilmTheme.textSecondary)
                            .frame(minHeight: 36)
                            .padding(.horizontal, 10)
                    }
                    .buttonStyle(.plain)

                    Button {
                        HapticsManager.shared.tap()
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(MinimalFilmTheme.textPrimary)
                            .frame(width: 36, height: 36)
                            .glassCircle(isInteractive: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("manual_controls_close_button")
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 10)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        if value.translation.height > 0 {
                            dragOffsetY = value.translation.height
                        }
                    }
                    .onEnded { value in
                        if value.translation.height > 70 {
                            HapticsManager.shared.tap()
                            onDismiss()
                        }
                        withAnimation(MinimalFilmTheme.springGlass) {
                            dragOffsetY = 0
                        }
                    }
            )

            Rectangle()
                .fill(MinimalFilmTheme.border)
                .frame(height: 1)

            // Scrollable Manual Controls Stack (Flash/RAW, Focus, ISO, Shutter, EV)
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 12) {
                    // Flash Mode + RAW Capture Toggle Row
                    GlassPanelContainer(spacing: 10) {
                        HStack(spacing: 10) {
                            HStack(spacing: 4) {
                                ForEach(FlashOption.allCases) { option in
                                    let selected = viewModel.settings.flash == option
                                    Button {
                                        HapticsManager.shared.selection()
                                        withAnimation(MinimalFilmTheme.springGlass) {
                                            viewModel.settings.flash = option
                                        }
                                    } label: {
                                        HStack(spacing: 4) {
                                            Image(systemName: option.symbolName)
                                                .font(.system(size: 11, weight: .medium))
                                            Text(option.rawValue)
                                                .font(MinimalFilmTheme.mono(11, weight: .semibold))
                                        }
                                        .foregroundColor(selected ? MinimalFilmTheme.background : MinimalFilmTheme.textSecondary)
                                        .padding(.horizontal, 12)
                                        .frame(height: 36)
                                        .background(
                                            Capsule()
                                                .fill(selected ? MinimalFilmTheme.amber : Color.clear)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(4)
                            .glassCapsule()

                            Spacer()

                            Button {
                                withAnimation(MinimalFilmTheme.springGlass) {
                                    viewModel.toggleRAW()
                                }
                            } label: {
                                HStack(spacing: 7) {
                                    Circle()
                                        .fill(viewModel.settings.isRAWEnabled ? MinimalFilmTheme.amber : MinimalFilmTheme.textSecondary.opacity(0.4))
                                        .frame(width: 6, height: 6)
                                    Text("RAW")
                                        .font(MinimalFilmTheme.mono(12, weight: .semibold))
                                        .foregroundColor(viewModel.settings.isRAWEnabled ? MinimalFilmTheme.amber : MinimalFilmTheme.textSecondary)
                                }
                                .padding(.horizontal, 16)
                                .frame(height: MinimalFilmTheme.minTouchTarget)
                                .glassCapsule(isActive: viewModel.settings.isRAWEnabled, isInteractive: true)
                            }
                            .buttonStyle(.plain)
                            .disabled(!viewModel.cameraService.isRAWSupported)
                        }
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
                                withAnimation(MinimalFilmTheme.springGlass) {
                                    viewModel.toggleAutoFocus()
                                }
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
                    .innerControlContainer()

                    // ISO Card
                    VStack(spacing: 10) {
                        HStack {
                            Text("ISO")
                                .font(MinimalFilmTheme.mono(11, weight: .semibold))
                                .foregroundColor(MinimalFilmTheme.textSecondary)
                            Spacer()
                            autoManualPill(isAuto: viewModel.settings.isAutoISO) {
                                withAnimation(MinimalFilmTheme.springGlass) {
                                    viewModel.toggleAutoISO()
                                }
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
                    .innerControlContainer()

                    // Shutter Speed Detents Card
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("SHUTTER")
                                .font(MinimalFilmTheme.mono(11, weight: .semibold))
                                .foregroundColor(MinimalFilmTheme.textSecondary)
                            Spacer()
                            Text("\(viewModel.settings.formattedShutter)s")
                                .font(MinimalFilmTheme.mono(12, weight: .medium))
                                .foregroundColor(viewModel.settings.isAutoShutter ? MinimalFilmTheme.textSecondary : MinimalFilmTheme.amber)
                            autoManualPill(isAuto: viewModel.settings.isAutoShutter) {
                                withAnimation(MinimalFilmTheme.springGlass) {
                                    viewModel.toggleAutoShutter()
                                }
                            }
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(ShutterDetent.stops) { stop in
                                    let selected = !viewModel.settings.isAutoShutter &&
                                        abs(viewModel.settings.shutterSpeedSeconds - stop.seconds) < 0.0005
                                    Button {
                                        HapticsManager.shared.selection()
                                        withAnimation(MinimalFilmTheme.springSubtle) {
                                            viewModel.setShutterSpeed(stop.seconds)
                                        }
                                    } label: {
                                        Text(stop.label)
                                            .font(MinimalFilmTheme.mono(11, weight: .medium))
                                            .foregroundColor(selected ? MinimalFilmTheme.background : MinimalFilmTheme.textPrimary)
                                            .padding(.horizontal, 12)
                                            .frame(height: 34)
                                            .background(
                                                Capsule()
                                                    .fill(selected ? MinimalFilmTheme.amber : Color.white.opacity(0.08))
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(14)
                    .innerControlContainer()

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
                    .innerControlContainer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .frame(maxHeight: 340)
        }
        .glassPanel(.roundedRect(MinimalFilmTheme.sheetRadius))
        .offset(y: dragOffsetY)
    }

    private func autoManualPill(isAuto: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(isAuto ? "AUTO" : "MANUAL")
                .font(MinimalFilmTheme.mono(10, weight: .semibold))
                .foregroundColor(isAuto ? MinimalFilmTheme.textPrimary : MinimalFilmTheme.amber)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(
                    Capsule()
                        .fill(Color.white.opacity(0.08))
                )
                .overlay(
                    Capsule()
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
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(
                        Capsule()
                            .fill(isAutoFocus ? MinimalFilmTheme.textPrimary : Color.clear)
                    )

                Text("MF")
                    .foregroundColor(!isAutoFocus ? MinimalFilmTheme.background : MinimalFilmTheme.textSecondary)
                    .padding(.horizontal, 9)
                    .frame(height: 26)
                    .background(
                        Capsule()
                            .fill(!isAutoFocus ? MinimalFilmTheme.amber : Color.clear)
                    )
            }
            .font(MinimalFilmTheme.mono(10, weight: .semibold))
            .padding(2)
            .background(
                Capsule()
                    .fill(Color.white.opacity(0.08))
            )
            .overlay(
                Capsule()
                    .strokeBorder(isAutoFocus ? MinimalFilmTheme.border : MinimalFilmTheme.borderActive, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(!viewModel.cameraService.isManualFocusSupported)
        .accessibilityIdentifier("manual_focus_af_mf_toggle")
    }
}

private struct InnerControlContainerModifier: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: MinimalFilmTheme.cornerRadius, style: .continuous)
                    .fill(reduceTransparency ? MinimalFilmTheme.background : Color.black.opacity(0.24))
            )
            .overlay(
                RoundedRectangle(cornerRadius: MinimalFilmTheme.cornerRadius, style: .continuous)
                    .strokeBorder(MinimalFilmTheme.border, lineWidth: 1)
            )
    }
}

private extension View {
    func innerControlContainer() -> some View {
        modifier(InnerControlContainerModifier())
    }
}
