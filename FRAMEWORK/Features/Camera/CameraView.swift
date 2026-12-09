import SwiftUI

/// Camera Screen: calm Minimal Film viewfinder with dynamically balanced framing,
/// aspect ratio switcher (3:4, 4:5, 1:1, 9:16), Auto Frame Vision composition coach,
/// manual focus & exposure drawer, hidden Settings Vision debug overlay, and permission fallback screen.
struct CameraView: View {
    @ObservedObject var viewModel: CameraViewModel
    @Environment(\.scenePhase) private var scenePhase
    let onCaptured: (CapturedShot) -> Void

    @State private var topBarHeight: CGFloat = 46
    @State private var bottomDeckHeight: CGFloat = 152

    var body: some View {
        Group {
            if !viewModel.permissions.cameraState.isGranted {
                PermissionFallbackView(
                    kind: .camera,
                    state: viewModel.permissions.cameraState,
                    onPrimaryAction: {
                        if viewModel.permissions.cameraState.needsUserPrompt {
                            viewModel.requestCameraPermissionFromUserAction()
                        } else {
                            viewModel.permissions.openAppSettings()
                        }
                    },
                    onRetry: { viewModel.refreshPermissionAndStart() }
                )
            } else {
                cameraInterface
            }
        }
        .background(MinimalFilmTheme.background.ignoresSafeArea())
        .onAppear {
            viewModel.onAppear()
        }
        .onDisappear {
            viewModel.onDisappear()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                viewModel.refreshPermissionAndStart()
            }
        }
        .sheet(isPresented: $viewModel.showManualControls) {
            ManualControlsSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showSettings) {
            CameraSettingsSheet(viewModel: viewModel)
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

    // MARK: - Main Camera Viewfinder + 1:1 Sensor-Aligned Auto Frame Overlay

    private var cameraInterface: some View {
        GeometryReader { outerGeo in
            let safeTop = outerGeo.safeAreaInsets.top
            let safeBottom = outerGeo.safeAreaInsets.bottom
            let fullSize = CGSize(
                width: outerGeo.size.width,
                height: outerGeo.size.height + safeTop + safeBottom
            )
            let topReserved = safeTop + 8 + topBarHeight
            let bottomReserved = safeBottom + 14 + bottomDeckHeight
            let frameRect = CameraLayoutMetrics.viewportRect(
                in: fullSize,
                aspectRatio: viewModel.aspectRatio,
                topReserved: topReserved,
                bottomReserved: bottomReserved
            )
            let actualViewportRatio = frameRect.height > 0 ? (frameRect.width / frameRect.height) : viewModel.aspectRatio.ratio

            ZStack {
                MinimalFilmTheme.background.ignoresSafeArea()

                // 1 & 2. Unified full-screen coordinate space so CameraPreviewView, gate hairlines,
                // Auto Frame overlay, and tap-to-focus share the exact same origin on real devices.
                ZStack {
                    CameraPreviewView(cameraService: viewModel.cameraService)
                        .frame(width: max(frameRect.width, 1), height: max(frameRect.height, 1))
                        .clipped()
                        .position(x: frameRect.midX, y: frameRect.midY)

                    // Thin 1px viewfinder gate border
                    Rectangle()
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                        .frame(width: frameRect.width, height: frameRect.height)
                        .position(x: frameRect.midX, y: frameRect.midY)
                        .allowsHitTesting(false)

                    // Subtle rule-of-thirds composition hairlines
                    if viewModel.showGrid {
                        MinimalGridShape(rect: frameRect)
                            .stroke(Color.white.opacity(0.10), lineWidth: 0.75)
                            .allowsHitTesting(false)
                    }

                    // Auto Frame Vision Suggestion + Optional Debug Detections
                    if viewModel.isAutoFrameEnabled {
                        AutoFrameOverlayView(
                            viewportRect: frameRect,
                            suggestion: viewModel.suggestion,
                            showDebugDetections: viewModel.showVisionDebugOverlay
                        )
                    } else {
                        // Subtle idle rangefinder corner ticks when Auto Frame is off
                        ViewfinderCornersShape(armRatio: 0.07)
                            .stroke(
                                MinimalFilmTheme.textPrimary.opacity(0.32),
                                style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round)
                            )
                            .frame(width: max(frameRect.width - 28, 40), height: max(frameRect.height - 28, 40))
                            .position(x: frameRect.midX, y: frameRect.midY)
                            .allowsHitTesting(false)
                    }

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
                .ignoresSafeArea()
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

                // 3. Brief mechanical dark shutter curtain dip
                MinimalFilmTheme.background
                    .opacity(viewModel.shutterCurtainOpacity)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                // 4. Minimal Floating Blur Panels with Measured Heights
                VStack(spacing: 0) {
                    topBar
                        .background(
                            GeometryReader { g in
                                Color.clear.preference(key: TopBarHeightKey.self, value: g.size.height)
                            }
                        )
                        .padding(.horizontal, 18)
                        .padding(.top, 8)

                    Spacer()

                    bottomDeck
                        .background(
                            GeometryReader { g in
                                Color.clear.preference(key: BottomDeckHeightKey.self, value: g.size.height)
                            }
                        )
                        .padding(.horizontal, 18)
                        .padding(.bottom, 14)
                }
            }
            .onAppear {
                viewModel.updateViewportRatio(actualViewportRatio)
            }
            .onChange(of: actualViewportRatio) { newRatio in
                viewModel.updateViewportRatio(newRatio)
            }
            .onPreferenceChange(TopBarHeightKey.self) { h in
                if h > 0 { topBarHeight = h }
            }
            .onPreferenceChange(BottomDeckHeightKey.self) { h in
                if h > 0 { bottomDeckHeight = h }
            }
        }
    }

    // MARK: - Top Translucent Bar

    private var topBar: some View {
        HStack(spacing: 8) {
            FrameworkLogoView(size: 20, showWordmark: false)
                .frame(width: 36, height: 36)
                .filmGlass(cornerRadius: 12)

            HStack(spacing: 2) {
                ForEach(AspectRatioOption.allCases) { option in
                    let isSelected = viewModel.aspectRatio == option
                    Button {
                        viewModel.selectAspectRatio(option)
                    } label: {
                        Text(option.label)
                            .font(MinimalFilmTheme.mono(11, weight: isSelected ? .semibold : .regular))
                            .foregroundColor(isSelected ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary.opacity(0.75))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(isSelected ? MinimalFilmTheme.amber.opacity(0.14) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("aspect_\(option.label)")
                }
            }
            .padding(3)
            .filmGlass(cornerRadius: 13)

            Spacer()

            Button {
                viewModel.toggleRAW()
            } label: {
                Text("RAW")
                    .font(MinimalFilmTheme.mono(10.5, weight: .semibold))
                    .foregroundColor(viewModel.settings.isRAWEnabled ? MinimalFilmTheme.amber : MinimalFilmTheme.textSecondary)
                    .padding(.horizontal, 9)
                    .frame(height: 36)
                    .filmGlass(cornerRadius: 12, isActive: viewModel.settings.isRAWEnabled)
            }
            .buttonStyle(.plain)

            Button {
                viewModel.cycleFlash()
            } label: {
                Image(systemName: viewModel.settings.flash.symbolName)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(viewModel.settings.flash == .off ? MinimalFilmTheme.textSecondary : MinimalFilmTheme.amber)
                    .frame(width: 36, height: 36)
                    .filmGlass(cornerRadius: 12, isActive: viewModel.settings.flash != .off)
            }
            .buttonStyle(.plain)

            // Settings button (contains hidden Vision Detection Debug toggle)
            Button {
                HapticsManager.shared.tap()
                viewModel.showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(viewModel.showVisionDebugOverlay ? MinimalFilmTheme.amber : MinimalFilmTheme.textSecondary)
                    .frame(width: 36, height: 36)
                    .filmGlass(cornerRadius: 12, isActive: viewModel.showVisionDebugOverlay)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("camera_settings_button")
        }
    }

    // MARK: - Bottom Deck (SF Mono Telemetry + Auto Frame Pill + Shutter)

    private var bottomDeck: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                // Auto Frame Vision Coach Toggle Pill
                Button {
                    viewModel.toggleAutoFrame()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "viewfinder")
                            .font(.system(size: 11, weight: .semibold))
                        Text("AUTO FRAME")
                            .font(MinimalFilmTheme.mono(10, weight: .semibold))
                    }
                    .foregroundColor(viewModel.isAutoFrameEnabled ? MinimalFilmTheme.background : MinimalFilmTheme.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(viewModel.isAutoFrameEnabled ? MinimalFilmTheme.amber : MinimalFilmTheme.surfaceSubtle)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("camera_auto_frame_toggle")

                Spacer(minLength: 4)

                HStack(spacing: 6) {
                    Text(viewModel.settings.formattedISO)
                    Text("·").foregroundColor(MinimalFilmTheme.textSecondary)
                    Text("\(viewModel.settings.formattedShutter)s")
                    Text("·").foregroundColor(MinimalFilmTheme.textSecondary)
                    Text(viewModel.settings.formattedAperture)
                    if !viewModel.settings.isAutoFocus {
                        Text("·").foregroundColor(MinimalFilmTheme.textSecondary)
                        Text(viewModel.settings.formattedFocus)
                            .foregroundColor(MinimalFilmTheme.amber)
                    }
                }
                .font(MinimalFilmTheme.mono(10.5, weight: .medium))
                .foregroundColor(MinimalFilmTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .filmGlass(cornerRadius: MinimalFilmTheme.cornerRadius, isActive: viewModel.isAutoFrameEnabled)

            HStack {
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
                        viewModel.settings.hasManualOverrides
                            ? MinimalFilmTheme.amber
                            : MinimalFilmTheme.textPrimary
                    )
                    .frame(width: 58, height: 54)
                    .filmGlass(cornerRadius: MinimalFilmTheme.cornerRadius, isActive: viewModel.settings.hasManualOverrides)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("framework_manual_button")

                Spacer()

                FilmShutterButton(
                    isAligned: viewModel.isFrameAligned,
                    isCapturing: viewModel.isCapturing
                ) {
                    viewModel.capture(onCaptured: onCaptured)
                }

                Spacer()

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
            .padding(.vertical, 9)
            .filmGlass(cornerRadius: MinimalFilmTheme.cornerRadius)
        }
    }
}

private struct TopBarHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 46
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct BottomDeckHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 152
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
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
