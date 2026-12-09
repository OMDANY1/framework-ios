import SwiftUI

/// Camera Screen (Phase 3A Liquid Glass): full-bleed edge-to-edge viewfinder beneath
/// floating glass capsule controls with generous spacing and larger touch targets,
/// plus a floating glass Manual Controls drawer that leaves the live preview unblurred above it.
struct CameraView: View {
    @ObservedObject var viewModel: CameraViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let onCaptured: (CapturedShot) -> Void

    @State private var topBarGlobalMaxY: CGFloat = 0
    @State private var bottomDeckGlobalMinY: CGFloat = 0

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
        .sheet(isPresented: $viewModel.showSettings) {
            CameraSettingsSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $viewModel.showPoseLibrary) {
            PoseLibrarySheet(
                store: viewModel.poseStore,
                poseVisionService: viewModel.poseVisionService,
                activePoseID: viewModel.activePose?.id
            ) { pose in
                viewModel.selectPose(pose)
            }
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

    // MARK: - Full-Bleed Viewfinder Under Floating Glass Capsules

    private var cameraInterface: some View {
        ZStack {
            // 1. True Full-Bleed Edge-to-Edge Live Viewfinder + Subtle Aspect Framing + Auto Frame Overlay
            GeometryReader { fullGeo in
                let fullSize = fullGeo.size
                let fullScreenRect = CGRect(origin: .zero, size: fullSize)
                let fullScreenRatio = fullSize.height > 0 ? (fullSize.width / fullSize.height) : AspectRatioOption.nineSixteen.ratio
                let globalFrame = fullGeo.frame(in: .global)
                let topReserved = topBarGlobalMaxY > globalFrame.minY
                    ? max(topBarGlobalMaxY - globalFrame.minY, 88)
                    : 108
                let bottomReserved = bottomDeckGlobalMinY > globalFrame.minY && globalFrame.maxY > bottomDeckGlobalMinY
                    ? max(globalFrame.maxY - bottomDeckGlobalMinY, 176)
                    : 204
                let cropRect = CameraLayoutMetrics.viewportRect(
                    in: fullSize,
                    aspectRatio: viewModel.aspectRatio,
                    topReserved: topReserved,
                    bottomReserved: bottomReserved
                )

                ZStack {
                    CameraPreviewView(cameraService: viewModel.cameraService)
                        .frame(width: fullSize.width, height: fullSize.height)
                        .clipped()

                    // Translucent aspect-ratio crop framing outside active crop (keeps live preview visible behind glass)
                    if viewModel.aspectRatio != .nineSixteen {
                        ViewfinderCropMaskShape(hole: cropRect)
                            .fill(
                                MinimalFilmTheme.background.opacity(reduceTransparency ? 0.88 : 0.48),
                                style: FillStyle(eoFill: true)
                            )
                            .allowsHitTesting(false)
                            .animation(MinimalFilmTheme.springGlass, value: cropRect)

                        Rectangle()
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                            .frame(width: cropRect.width, height: cropRect.height)
                            .position(x: cropRect.midX, y: cropRect.midY)
                            .allowsHitTesting(false)
                            .animation(MinimalFilmTheme.springGlass, value: cropRect)
                    }

                    // Subtle rule-of-thirds composition hairlines inside active crop
                    if viewModel.showGrid {
                        MinimalGridShape(rect: cropRect)
                            .stroke(Color.white.opacity(0.11), lineWidth: 0.75)
                            .allowsHitTesting(false)
                    }

                    // Auto Frame Vision Suggestion OR Pose Guide Silhouette Overlay
                    if let activePose = viewModel.activePose {
                        PoseCameraOverlayView(
                            pose: activePose,
                            isMatched: viewModel.poseMatchResult.isMatched,
                            offset: $viewModel.poseOverlayOffset,
                            scale: $viewModel.poseOverlayScale
                        )
                        .allowsHitTesting(!viewModel.showManualControls)
                        .transition(.opacity)
                    } else if viewModel.isAutoFrameEnabled {
                        AutoFrameOverlayView(
                            previewRect: fullScreenRect,
                            hintTopInset: topReserved + 12,
                            suggestion: viewModel.suggestion,
                            showDebugDetections: viewModel.showVisionDebugOverlay
                        )
                    } else {
                        ViewfinderCornersShape(armRatio: 0.07)
                            .stroke(
                                MinimalFilmTheme.textPrimary.opacity(0.32),
                                style: StrokeStyle(lineWidth: 1.25, lineCap: .round, lineJoin: .round)
                            )
                            .frame(width: max(cropRect.width - 28, 40), height: max(cropRect.height - 28, 40))
                            .position(x: cropRect.midX, y: cropRect.midY)
                            .allowsHitTesting(false)
                    }

                    // Tap-to-focus minimal hairline reticle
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
                            // Tapping live preview above the Manual Controls drawer dismisses it cleanly
                            if viewModel.showManualControls {
                                HapticsManager.shared.tap()
                                withAnimation(MinimalFilmTheme.springGlass) {
                                    viewModel.showManualControls = false
                                }
                                return
                            }
                            let norm = CGPoint(
                                x: min(max(tap.location.x / max(fullSize.width, 1), 0), 1),
                                y: min(max(tap.location.y / max(fullSize.height, 1), 0), 1)
                            )
                            viewModel.focus(normalized: norm, viewLocation: tap.location)
                        }
                )
                .onAppear {
                    viewModel.updateViewportRatio(fullScreenRatio)
                }
                .onChange(of: fullScreenRatio) { newRatio in
                    viewModel.updateViewportRatio(newRatio)
                }
            }
            .ignoresSafeArea()

            // 2. Brief mechanical dark shutter curtain dip
            MinimalFilmTheme.background
                .opacity(viewModel.shutterCurtainOpacity)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            // 3. Safe-Area-Respecting Floating Glass Top Bar + Bottom Deck OR Floating Glass Manual Controls Sheet
            VStack(spacing: 0) {
                topBar
                    .background(
                        GeometryReader { g in
                            Color.clear.preference(key: TopBarGlobalMaxYKey.self, value: g.frame(in: .global).maxY)
                        }
                    )
                    .padding(.horizontal, 14)
                    .padding(.top, 8)

                // Active Pose Guide floating glass chip (pose name + reset + close)
                if let activePose = viewModel.activePose {
                    PoseActiveGlassChip(
                        poseName: activePose.name,
                        isMatched: viewModel.poseMatchResult.isMatched,
                        isTransformed: viewModel.isPoseTransformed,
                        onResetTransform: { viewModel.resetPoseTransform() },
                        onOpenLibrary: {
                            HapticsManager.shared.tap()
                            viewModel.showPoseLibrary = true
                        },
                        onClose: { viewModel.clearActivePose() }
                    )
                    .padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                Spacer()

                if viewModel.showManualControls {
                    ManualControlsSheet(viewModel: viewModel) {
                        withAnimation(MinimalFilmTheme.springGlass) {
                            viewModel.showManualControls = false
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    if viewModel.activePose != nil {
                        PoseHintBanner(
                            hintText: viewModel.activePoseHintText,
                            isMatched: viewModel.poseMatchResult.isMatched
                        )
                        .padding(.horizontal, 18)
                        .padding(.bottom, 10)
                        .allowsHitTesting(false)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    bottomDeck
                        .background(
                            GeometryReader { g in
                                Color.clear.preference(key: BottomDeckGlobalMinYKey.self, value: g.frame(in: .global).minY)
                            }
                        )
                        .padding(.horizontal, 14)
                        .padding(.bottom, 14)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(MinimalFilmTheme.springGlass, value: viewModel.showManualControls)
            .animation(MinimalFilmTheme.springGlass, value: viewModel.activePose?.id)
        }
        .onPreferenceChange(TopBarGlobalMaxYKey.self) { maxY in
            if maxY > 0 { topBarGlobalMaxY = maxY }
        }
        .onPreferenceChange(BottomDeckGlobalMinYKey.self) { minY in
            if minY > 0 { bottomDeckGlobalMinY = minY }
        }
    }

    // MARK: - Top Floating Glass Capsules (Aspect Ratio, RAW, Flash, Settings)

    private var topBar: some View {
        GlassPanelContainer(spacing: 8) {
            HStack(spacing: 8) {
                // Aspect Ratio Floating Glass Capsule (44pt total height, generous touch targets)
                HStack(spacing: 2) {
                    ForEach(AspectRatioOption.allCases) { option in
                        let isSelected = viewModel.aspectRatio == option
                        Button {
                            viewModel.selectAspectRatio(option)
                        } label: {
                            Text(option.label)
                                .font(MinimalFilmTheme.mono(11, weight: isSelected ? .semibold : .regular))
                                .foregroundColor(isSelected ? MinimalFilmTheme.background : MinimalFilmTheme.textPrimary.opacity(0.88))
                                .padding(.horizontal, 7.5)
                                .frame(height: 36)
                                .background(
                                    Capsule()
                                        .fill(isSelected ? MinimalFilmTheme.amber : Color.clear)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("aspect_\(option.label)")
                    }
                }
                .padding(4)
                .glassCapsule()

                Spacer(minLength: 2)

                HStack(spacing: 8) {
                    // RAW Floating Glass Capsule
                    Button {
                        withAnimation(MinimalFilmTheme.springGlass) {
                            viewModel.toggleRAW()
                        }
                    } label: {
                        Text("RAW")
                            .font(MinimalFilmTheme.mono(11, weight: .semibold))
                            .foregroundColor(viewModel.settings.isRAWEnabled ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary.opacity(0.78))
                            .padding(.horizontal, 11)
                            .frame(height: MinimalFilmTheme.minTouchTarget)
                            .glassCapsule(isActive: viewModel.settings.isRAWEnabled, isInteractive: true)
                    }
                    .buttonStyle(.plain)

                    // Flash Floating Glass Circle (44x44)
                    Button {
                        withAnimation(MinimalFilmTheme.springGlass) {
                            viewModel.cycleFlash()
                        }
                    } label: {
                        Image(systemName: viewModel.settings.flash.symbolName)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(viewModel.settings.flash == .off ? MinimalFilmTheme.textPrimary.opacity(0.78) : MinimalFilmTheme.amber)
                            .frame(width: MinimalFilmTheme.minTouchTarget, height: MinimalFilmTheme.minTouchTarget)
                            .glassCircle(isActive: viewModel.settings.flash != .off, isInteractive: true)
                    }
                    .buttonStyle(.plain)

                    // Settings Floating Glass Circle (44x44, houses hidden Vision debug toggle)
                    Button {
                        HapticsManager.shared.tap()
                        viewModel.showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(viewModel.showVisionDebugOverlay ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary.opacity(0.78))
                            .frame(width: MinimalFilmTheme.minTouchTarget, height: MinimalFilmTheme.minTouchTarget)
                            .glassCircle(isActive: viewModel.showVisionDebugOverlay, isInteractive: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("camera_settings_button")
                }
            }
        }
    }

    // MARK: - Bottom Floating Glass Deck (Auto Frame + Telemetry Capsule & Generously Spaced Shutter Row)

    private var bottomDeck: some View {
        GlassPanelContainer(spacing: 14) {
            VStack(spacing: 14) {
                // Floating Glass Mode Capsules (AUTO + POSE) & SF Mono Telemetry Pill
                HStack(spacing: 8) {
                    HStack(spacing: 4) {
                        Button {
                            viewModel.toggleAutoFrame()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "viewfinder")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text("AUTO")
                                    .font(MinimalFilmTheme.mono(10.5, weight: .semibold))
                            }
                            .foregroundColor(viewModel.isAutoFrameEnabled ? MinimalFilmTheme.background : MinimalFilmTheme.textPrimary)
                            .padding(.horizontal, 10)
                            .frame(height: 36)
                            .background(
                                Capsule()
                                    .fill(viewModel.isAutoFrameEnabled ? MinimalFilmTheme.amber : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("camera_auto_frame_toggle")

                        Button {
                            HapticsManager.shared.selection()
                            viewModel.showPoseLibrary = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "figure.stand")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text("POSE")
                                    .font(MinimalFilmTheme.mono(10.5, weight: .semibold))
                            }
                            .foregroundColor(viewModel.activePose != nil ? MinimalFilmTheme.background : MinimalFilmTheme.textPrimary)
                            .padding(.horizontal, 10)
                            .frame(height: 36)
                            .background(
                                Capsule()
                                    .fill(viewModel.activePose != nil ? MinimalFilmTheme.amber : Color.clear)
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("camera_pose_guide_button")
                    }
                    .padding(4)
                    .glassCapsule(isActive: viewModel.isAutoFrameEnabled || viewModel.activePose != nil)

                    Spacer(minLength: 2)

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
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 12)
                    .frame(height: MinimalFilmTheme.minTouchTarget)
                    .glassCapsule()
                }

                // Generously Spaced Floating Glass Shutter Deck
                HStack {
                    // Manual Controls Glass Circle (58x58 touch target)
                    Button {
                        HapticsManager.shared.selection()
                        withAnimation(MinimalFilmTheme.springGlass) {
                            viewModel.showManualControls = true
                        }
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 16, weight: .medium))
                            Text("MANUAL")
                                .font(MinimalFilmTheme.mono(8.5, weight: .semibold))
                        }
                        .foregroundColor(
                            viewModel.settings.hasManualOverrides
                                ? MinimalFilmTheme.amber
                                : MinimalFilmTheme.textPrimary
                        )
                        .frame(width: 60, height: 60)
                        .glassCircle(isActive: viewModel.settings.hasManualOverrides, isInteractive: true)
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

                    // Flip Lens / Cycle Simulator Scene Glass Circle (60x60 touch target)
                    Button {
                        withAnimation(MinimalFilmTheme.springGlass) {
                            viewModel.flipOrCycleScene()
                        }
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: viewModel.cameraService.isUsingSimulatorFeed ? "photo.on.rectangle" : "arrow.triangle.2.circlepath")
                                .font(.system(size: 16, weight: .medium))
                            Text(viewModel.cameraService.isUsingSimulatorFeed ? "SCENE" : "LENS")
                                .font(MinimalFilmTheme.mono(8.5, weight: .semibold))
                        }
                        .foregroundColor(MinimalFilmTheme.textPrimary)
                        .frame(width: 60, height: 60)
                        .glassCircle(isInteractive: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("framework_flip_button")
                }
                .padding(.horizontal, 12)
            }
        }
    }
}

private struct TopBarGlobalMaxYKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct BottomDeckGlobalMinYKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 {
            value = value == 0 ? next : min(value, next)
        }
    }
}

private struct ViewfinderCropMaskShape: Shape {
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
