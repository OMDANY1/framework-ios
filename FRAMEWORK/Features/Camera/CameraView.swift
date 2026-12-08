import SwiftUI

/// Phase 1 Camera Screen: calm Minimal Film full-screen viewfinder with aspect ratio switcher
/// (3:4, 4:5, 1:1, 9:16), translucent .ultraThinMaterial HUD panels, SF Mono exposure readout,
/// gently amber-glowing shutter, and manual controls bottom sheet.
struct CameraView: View {
    @ObservedObject var viewModel: CameraViewModel
    let onCaptured: (CapturedShot) -> Void

    var body: some View {
        ZStack {
            // 1. Live Full-Screen Viewfinder
            CameraPreviewView(cameraService: viewModel.cameraService)

            // 2. Aspect Ratio Crop Matte + Minimal Hairline Grid + Tap-to-Focus
            GeometryReader { geo in
                let frameRect = computeViewportRect(in: geo.size)

                ZStack {
                    ViewfinderMaskShape(hole: frameRect)
                        .fill(MinimalFilmTheme.background.opacity(0.82), style: FillStyle(eoFill: true))
                        .allowsHitTesting(false)

                    // Thin 1px viewfinder frame border
                    Rectangle()
                        .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                        .frame(width: frameRect.width, height: frameRect.height)
                        .position(x: frameRect.midX, y: frameRect.midY)
                        .allowsHitTesting(false)

                    // Subtle rule-of-thirds composition hairlines
                    if viewModel.showGrid {
                        MinimalGridShape(rect: frameRect)
                            .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
                            .allowsHitTesting(false)
                    }

                    // Quiet rangefinder corner brackets indicating frame readiness
                    ViewfinderCornersShape(armRatio: 0.08)
                        .stroke(
                            viewModel.isFrameAligned ? MinimalFilmTheme.amber.opacity(0.75) : MinimalFilmTheme.textPrimary.opacity(0.45),
                            style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                        )
                        .frame(width: frameRect.width - 28, height: frameRect.height - 28)
                        .position(x: frameRect.midX, y: frameRect.midY)
                        .allowsHitTesting(false)

                    // Tap-to-focus minimal hairline square
                    if let pt = viewModel.focusPoint {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(MinimalFilmTheme.amber, lineWidth: 1.25)
                            .frame(width: 56, height: 56)
                            .position(pt)
                            .transition(.scale(scale: 1.25).combined(with: .opacity))
                            .allowsHitTesting(false)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    SpatialTapGesture()
                        .onEnded { tap in
                            guard frameRect.contains(tap.location) else { return }
                            let norm = CGPoint(
                                x: (tap.location.x - frameRect.minX) / max(frameRect.width, 1),
                                y: (tap.location.y - frameRect.minY) / max(frameRect.height, 1)
                            )
                            viewModel.focus(normalized: norm, viewLocation: tap.location)
                        }
                )
            }

            // 3. Brief mechanical dark shutter curtain dip
            MinimalFilmTheme.background
                .opacity(viewModel.shutterCurtainOpacity)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            // 4. Minimal Floating Blur Panels with Generous Breathing Room
            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 18)
                    .padding(.top, 10)

                Spacer()

                bottomDeck
                    .padding(.horizontal, 18)
                    .padding(.bottom, 18)
            }
        }
        .background(MinimalFilmTheme.background)
        .onAppear {
            viewModel.onAppear()
        }
        .onDisappear {
            viewModel.onDisappear()
        }
        .sheet(isPresented: $viewModel.showManualControls) {
            ManualControlsSheet(viewModel: viewModel)
        }
        .alert("Camera", isPresented: Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "")
        }
    }

    // MARK: - Top Translucent Bar (Brand Emblem, Aspect Switcher, Flash, RAW)

    private var topBar: some View {
        HStack(spacing: 10) {
            FrameworkLogoView(size: 22, showWordmark: false)
                .frame(width: 38, height: 38)
                .filmGlass(cornerRadius: 12)

            // Aspect Ratio Switcher (3:4, 4:5, 1:1, 9:16)
            HStack(spacing: 2) {
                ForEach(AspectRatioOption.allCases) { option in
                    let isSelected = viewModel.aspectRatio == option
                    Button {
                        viewModel.selectAspectRatio(option)
                    } label: {
                        Text(option.label)
                            .font(MinimalFilmTheme.mono(11, weight: isSelected ? .semibold : .regular))
                            .foregroundColor(isSelected ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary.opacity(0.75))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isSelected ? MinimalFilmTheme.amber.opacity(0.14) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("aspect_\(option.label)")
                }
            }
            .padding(3)
            .filmGlass(cornerRadius: 14)

            Spacer()

            // RAW indicator toggle
            Button {
                viewModel.toggleRAW()
            } label: {
                Text("RAW")
                    .font(MinimalFilmTheme.mono(11, weight: .semibold))
                    .foregroundColor(viewModel.settings.isRAWEnabled ? MinimalFilmTheme.amber : MinimalFilmTheme.textSecondary)
                    .padding(.horizontal, 10)
                    .frame(height: 38)
                    .filmGlass(cornerRadius: 12, isActive: viewModel.settings.isRAWEnabled)
            }
            .buttonStyle(.plain)

            // Flash quick toggle
            Button {
                viewModel.cycleFlash()
            } label: {
                Image(systemName: viewModel.settings.flash.symbolName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(viewModel.settings.flash == .off ? MinimalFilmTheme.textSecondary : MinimalFilmTheme.amber)
                    .frame(width: 38, height: 38)
                    .filmGlass(cornerRadius: 12, isActive: viewModel.settings.flash != .off)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Bottom Deck (SF Mono Telemetry Strip + Shutter + Manual Controls)

    private var bottomDeck: some View {
        VStack(spacing: 14) {
            // Quiet SF Mono Telemetry Bar + Manual Controls Trigger
            HStack(spacing: 12) {
                HStack(spacing: 10) {
                    Text(viewModel.settings.formattedISO)
                    Text("·").foregroundColor(MinimalFilmTheme.textSecondary)
                    Text("\(viewModel.settings.formattedShutter)s")
                    Text("·").foregroundColor(MinimalFilmTheme.textSecondary)
                    Text(viewModel.settings.formattedAperture)
                    if abs(viewModel.settings.exposureBias) >= 0.05 {
                        Text("·").foregroundColor(MinimalFilmTheme.textSecondary)
                        Text(viewModel.settings.formattedEV)
                            .foregroundColor(MinimalFilmTheme.amber)
                    }
                }
                .font(MinimalFilmTheme.mono(11, weight: .medium))
                .foregroundColor(MinimalFilmTheme.textPrimary)

                Spacer()

                Button {
                    viewModel.toggleGrid()
                } label: {
                    Image(systemName: "grid")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(viewModel.showGrid ? MinimalFilmTheme.amber : MinimalFilmTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .filmGlass(cornerRadius: MinimalFilmTheme.cornerRadius)

            // Main Control Strip: Manual Controls | Shutter | Flip / Scene
            HStack {
                // Manual Exposure Controls Button
                Button {
                    HapticsManager.shared.tap()
                    viewModel.showManualControls = true
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 15, weight: .medium))
                        Text("MANUAL")
                            .font(MinimalFilmTheme.mono(9, weight: .semibold))
                    }
                    .foregroundColor(
                        (!viewModel.settings.isAutoISO || !viewModel.settings.isAutoShutter || abs(viewModel.settings.exposureBias) >= 0.05)
                            ? MinimalFilmTheme.amber
                            : MinimalFilmTheme.textPrimary
                    )
                    .frame(width: 58, height: 54)
                    .filmGlass(cornerRadius: MinimalFilmTheme.cornerRadius)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("framework_manual_button")

                Spacer()

                // Gently Amber-Glowing Shutter Button
                FilmShutterButton(
                    isAligned: viewModel.isFrameAligned,
                    isCapturing: viewModel.isCapturing
                ) {
                    viewModel.capture(onCaptured: onCaptured)
                }

                Spacer()

                // Flip Camera (or cycle analog demo scene on Simulator)
                Button {
                    viewModel.flipOrCycleScene()
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: viewModel.cameraService.isUsingSimulatorFeed ? "photo.on.rectangle" : "arrow.triangle.2.circlepath")
                            .font(.system(size: 15, weight: .medium))
                        Text(viewModel.cameraService.isUsingSimulatorFeed ? "SCENE" : "LENS")
                            .font(MinimalFilmTheme.mono(9, weight: .semibold))
                    }
                    .foregroundColor(MinimalFilmTheme.textPrimary)
                    .frame(width: 58, height: 54)
                    .filmGlass(cornerRadius: MinimalFilmTheme.cornerRadius)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("framework_flip_button")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .filmGlass(cornerRadius: MinimalFilmTheme.cornerRadius)
        }
    }

    private func computeViewportRect(in size: CGSize) -> CGRect {
        let topSafe: CGFloat = 76
        let bottomSafe: CGFloat = 196
        let availH = max(size.height - topSafe - bottomSafe, 260)
        let availW = size.width

        if viewModel.aspectRatio == .nineSixteen {
            return CGRect(x: 0, y: 0, width: size.width, height: size.height)
        }

        let targetRatio = viewModel.aspectRatio.ratio
        var w = availW
        var h = w / targetRatio
        if h > availH {
            h = availH
            w = h * targetRatio
        }
        let x = (size.width - w) * 0.5
        let y = topSafe + (availH - h) * 0.5
        return CGRect(x: x, y: y, width: w, height: h)
    }
}

private struct ViewfinderMaskShape: Shape {
    let hole: CGRect

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.addRect(rect)
        p.addRect(hole)
        return p
    }
}

private struct MinimalGridShape: Shape {
    let rect: CGRect

    func path(in _: CGRect) -> Path {
        var p = Path()
        for i in 1...2 {
            let x = rect.minX + rect.width * CGFloat(i) / 3.0
            p.move(to: CGPoint(x: x, y: rect.minY))
            p.addLine(to: CGPoint(x: x, y: rect.maxY))

            let y = rect.minY + rect.height * CGFloat(i) / 3.0
            p.move(to: CGPoint(x: rect.minX, y: y))
            p.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return p
    }
}
