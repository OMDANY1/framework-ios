import SwiftUI

/// Film Picker (Phase 3A Liquid Glass): photo displayed edge-to-edge under floating glass
/// top & bottom toolbars, keeping warm amber (#E8A33D) strictly for active look selection and primary CTA.
struct FilmPickerView: View {
    @StateObject private var viewModel: FilmPickerViewModel
    let onDismiss: () -> Void

    init(
        shot: CapturedShot,
        renderEngine: FilmRenderEngine,
        exporter: CameraRollExporter,
        permissions: PermissionsManager,
        onDismiss: @escaping () -> Void
    ) {
        _viewModel = StateObject(wrappedValue: FilmPickerViewModel(
            shot: shot,
            renderEngine: renderEngine,
            exporter: exporter,
            permissions: permissions
        ))
        self.onDismiss = onDismiss
    }

    var body: some View {
        ZStack {
            MinimalFilmTheme.background.ignoresSafeArea()

            // 1. Edge-to-Edge Live Developed Photo Canvas (Hold anywhere to compare original)
            photoCanvas
                .ignoresSafeArea()

            // 2. Floating Glass Top Bar, Compare Pill & Bottom Film Tray
            VStack(spacing: 0) {
                headerBar
                    .padding(.horizontal, 16)
                    .padding(.top, 10)

                Spacer()

                // Floating Glass Hold-to-Compare Capsule above tray
                Text(viewModel.isComparingOriginal ? "ORIGINAL" : "HOLD TO COMPARE")
                    .font(MinimalFilmTheme.mono(10, weight: .semibold))
                    .tracking(0.8)
                    .foregroundColor(viewModel.isComparingOriginal ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary.opacity(0.90))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .glassCapsule(isActive: viewModel.isComparingOriginal)
                    .padding(.bottom, 12)
                    .allowsHitTesting(false)
                    .animation(MinimalFilmTheme.springSubtle, value: viewModel.isComparingOriginal)

                // Floating Glass Bottom Film Toolbar
                filmTray
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
            }

            // 3. Floating Glass Toast Banner
            if let toast = viewModel.toastMessage {
                VStack {
                    FilmToastBanner(message: toast, isError: viewModel.toastIsError)
                        .padding(.top, 70)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .onAppear {
            viewModel.load()
        }
        .sheet(isPresented: $viewModel.showPhotoPermissionFallback) {
            PermissionFallbackView(
                kind: .photoLibraryAdd,
                state: viewModel.permissions.photoAddState,
                onPrimaryAction: { viewModel.permissions.openAppSettings() },
                onRetry: {
                    viewModel.permissions.refresh()
                    if viewModel.permissions.photoAddState.isGranted {
                        viewModel.showPhotoPermissionFallback = false
                        viewModel.saveToCameraRoll()
                    }
                },
                onDismiss: { viewModel.showPhotoPermissionFallback = false }
            )
        }
    }

    // MARK: - Edge-to-Edge Photo Canvas

    private var photoCanvas: some View {
        GeometryReader { geo in
            ZStack {
                MinimalFilmTheme.background
                if let img = (viewModel.isComparingOriginal ? viewModel.originalImage : viewModel.previewImage) ?? viewModel.originalImage {
                    Image(uiImage: img)
                        .resizable()
                        .aspectRatio(contentMode: viewModel.shot.aspectRatio == .nineSixteen ? .fill : .fit)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    ProgressView()
                        .tint(MinimalFilmTheme.amber)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !viewModel.isComparingOriginal {
                            HapticsManager.shared.selection()
                            withAnimation(MinimalFilmTheme.springSubtle) {
                                viewModel.isComparingOriginal = true
                            }
                        }
                    }
                    .onEnded { _ in
                        withAnimation(MinimalFilmTheme.springSubtle) {
                            viewModel.isComparingOriginal = false
                        }
                    }
            )
        }
    }

    // MARK: - Floating Glass Top Bar

    private var headerBar: some View {
        GlassPanelContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    HapticsManager.shared.tap()
                    onDismiss()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .semibold))
                        Text("Retake")
                            .font(MinimalFilmTheme.caption(13, weight: .medium))
                    }
                    .foregroundColor(MinimalFilmTheme.textPrimary)
                    .padding(.horizontal, 14)
                    .frame(height: MinimalFilmTheme.minTouchTarget)
                    .glassCapsule(isInteractive: true)
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("filmpicker_retake_button")

                Spacer(minLength: 4)

                VStack(spacing: 2) {
                    Text(viewModel.selectedLook?.name ?? "Original")
                        .font(MinimalFilmTheme.headline(13.5, weight: .semibold))
                        .foregroundColor(MinimalFilmTheme.textPrimary)

                    Text(viewModel.shot.settings.telemetrySummary)
                        .font(MinimalFilmTheme.mono(9.5, weight: .regular))
                        .foregroundColor(MinimalFilmTheme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 14)
                .frame(height: MinimalFilmTheme.minTouchTarget)
                .glassCapsule()

                Spacer(minLength: 4)

                Text(viewModel.shot.isRAW ? "RAW" : viewModel.shot.aspectRatio.label)
                    .font(MinimalFilmTheme.mono(11, weight: .semibold))
                    .foregroundColor(viewModel.shot.isRAW ? MinimalFilmTheme.amber : MinimalFilmTheme.textSecondary)
                    .padding(.horizontal, 12)
                    .frame(height: MinimalFilmTheme.minTouchTarget)
                    .glassCapsule(isActive: viewModel.shot.isRAW)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    // MARK: - Floating Glass Film Toolbar

    private var filmTray: some View {
        VStack(spacing: 14) {
            if let look = viewModel.selectedLook {
                FilmSlider(
                    label: "\(look.name) Strength",
                    value: Binding(
                        get: { viewModel.strength * 100.0 },
                        set: { viewModel.updateStrength($0 / 100.0) }
                    ),
                    range: 0...100,
                    defaultValue: 85,
                    formatter: { "\(Int(round($0)))%" }
                )
                .padding(.horizontal, 18)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            // Horizontal Carousel: Original + 3 Phase-1 Analog Looks
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    FilmStockCell(
                        code: "RAW",
                        name: "Original",
                        thumbnail: viewModel.thumbnails["original"] ?? viewModel.originalImage,
                        isSelected: viewModel.selectedLook == nil
                    ) {
                        withAnimation(MinimalFilmTheme.springGlass) {
                            viewModel.selectLook(nil)
                        }
                    }

                    ForEach(FilmLook.phase1Looks) { look in
                        FilmStockCell(
                            code: look.code,
                            name: look.name,
                            thumbnail: viewModel.thumbnails[look.id] ?? viewModel.originalImage,
                            isSelected: viewModel.selectedLook == look
                        ) {
                            withAnimation(MinimalFilmTheme.springGlass) {
                                viewModel.selectLook(look)
                            }
                        }
                        .accessibilityIdentifier("film_look_\(look.id)")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 2)
            }

            FilmActionButton(
                title: viewModel.hasSavedCurrentLook ? "Saved to Camera Roll" : "Save to Camera Roll",
                icon: viewModel.hasSavedCurrentLook ? "checkmark" : "arrow.down.to.line",
                isPrimary: !viewModel.hasSavedCurrentLook,
                isActive: viewModel.hasSavedCurrentLook,
                isLoading: viewModel.isSaving
            ) {
                viewModel.saveToCameraRoll()
            }
            .padding(.horizontal, 16)
            .accessibilityIdentifier("filmpicker_save_button")
        }
        .padding(.vertical, 16)
        .glassPanel(.roundedRect(MinimalFilmTheme.sheetRadius))
        .animation(MinimalFilmTheme.springGlass, value: viewModel.selectedLook?.id)
    }
}

// MARK: - Analog Film Packaging Thumbnail Cell

private struct FilmStockCell: View {
    let code: String
    let name: String
    let thumbnail: UIImage?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                ZStack(alignment: .topLeading) {
                    if let thumbnail {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else {
                        MinimalFilmTheme.surfaceSubtle
                    }

                    Text(code)
                        .font(MinimalFilmTheme.mono(8.5, weight: .semibold))
                        .foregroundColor(isSelected ? MinimalFilmTheme.background : MinimalFilmTheme.textPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(
                            Capsule()
                                .fill(isSelected ? MinimalFilmTheme.amber : MinimalFilmTheme.background.opacity(0.75))
                        )
                        .padding(6)
                }
                .frame(width: 84, height: 100)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            isSelected ? MinimalFilmTheme.amber : MinimalFilmTheme.glassBorder,
                            lineWidth: isSelected ? 1.8 : 1
                        )
                )

                Text(name)
                    .font(MinimalFilmTheme.caption(11, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary.opacity(0.78))
                    .lineLimit(1)
            }
            .frame(width: 88)
            .scaleEffect(isSelected ? 1.03 : 1.0)
            .animation(MinimalFilmTheme.springGlass, value: isSelected)
        }
        .buttonStyle(.plain)
    }
}
