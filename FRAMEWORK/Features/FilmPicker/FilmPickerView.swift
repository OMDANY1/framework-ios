import SwiftUI

/// Phase 1 Film Picker: presented immediately after capture with live preview on the real photo,
/// 3 analog film looks (Color Negative, Portrait 400, Mono), intensity dial, hold-to-compare,
/// and full-resolution Save to Camera Roll.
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
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                headerBar
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 12)

                // Live GPU-Developed Photo Canvas (Hold anywhere to compare original)
                photoCanvas
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 18)
                    .padding(.bottom, 16)

                // Calm Darkroom Film Tray
                filmTray
            }
            .background(MinimalFilmTheme.background.ignoresSafeArea())

            if let toast = viewModel.toastMessage {
                FilmToastBanner(message: toast, isError: viewModel.toastIsError)
                    .padding(.top, 64)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .onAppear {
            viewModel.load()
        }
        .sheet(isPresented: $viewModel.showPhotoPermissionFallback) {
            PermissionFallbackView(
                kind: .photoLibraryAdd,
                isRestricted: viewModel.permissions.photoAddState == .restricted,
                onOpenSettings: { viewModel.permissions.openAppSettings() },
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

    // MARK: - Minimal Top Bar

    private var headerBar: some View {
        HStack {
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
                .padding(.horizontal, 12)
                .frame(height: 36)
                .filmSurface(cornerRadius: 12)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("filmpicker_retake_button")

            Spacer()

            VStack(spacing: 2) {
                Text(viewModel.selectedLook?.name ?? "Original")
                    .font(MinimalFilmTheme.headline(14, weight: .semibold))
                    .foregroundColor(MinimalFilmTheme.textPrimary)

                Text(viewModel.shot.settings.telemetrySummary)
                    .font(MinimalFilmTheme.mono(10, weight: .regular))
                    .foregroundColor(MinimalFilmTheme.textSecondary)
            }

            Spacer()

            // RAW / Ratio indicator pill
            Text(viewModel.shot.isRAW ? "RAW" : viewModel.shot.aspectRatio.label)
                .font(MinimalFilmTheme.mono(11, weight: .semibold))
                .foregroundColor(viewModel.shot.isRAW ? MinimalFilmTheme.amber : MinimalFilmTheme.textSecondary)
                .padding(.horizontal, 10)
                .frame(height: 36)
                .filmSurface(cornerRadius: 12, isActive: viewModel.shot.isRAW)
        }
    }

    // MARK: - Live Developed Photo Preview

    private var photoCanvas: some View {
        ZStack(alignment: .bottom) {
            GeometryReader { geo in
                ZStack {
                    MinimalFilmTheme.surface
                    if let img = (viewModel.isComparingOriginal ? viewModel.originalImage : viewModel.previewImage) ?? viewModel.originalImage {
                        Image(uiImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxWidth: geo.size.width, maxHeight: geo.size.height)
                            .clipShape(RoundedRectangle(cornerRadius: MinimalFilmTheme.cornerRadius, style: .continuous))
                    } else {
                        ProgressView()
                            .tint(MinimalFilmTheme.amber)
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !viewModel.isComparingOriginal {
                            HapticsManager.shared.selection()
                            viewModel.isComparingOriginal = true
                        }
                    }
                    .onEnded { _ in
                        viewModel.isComparingOriginal = false
                    }
            )

            // Quiet compare indicator pill
            Text(viewModel.isComparingOriginal ? "ORIGINAL" : "HOLD TO COMPARE")
                .font(MinimalFilmTheme.mono(10, weight: .medium))
                .tracking(0.8)
                .foregroundColor(viewModel.isComparingOriginal ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary.opacity(0.85))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .filmGlass(cornerRadius: 12, isActive: viewModel.isComparingOriginal)
                .padding(.bottom, 12)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Film Carousel & Save Tray

    private var filmTray: some View {
        VStack(spacing: 16) {
            // Look Strength Dial (shown when a film look is active)
            if let look = viewModel.selectedLook {
                VStack(spacing: 4) {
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
                }
                .padding(.horizontal, 20)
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
                        viewModel.selectLook(nil)
                    }

                    ForEach(FilmLook.phase1Looks) { look in
                        FilmStockCell(
                            code: look.code,
                            name: look.name,
                            thumbnail: viewModel.thumbnails[look.id] ?? viewModel.originalImage,
                            isSelected: viewModel.selectedLook == look
                        ) {
                            viewModel.selectLook(look)
                        }
                        .accessibilityIdentifier("film_look_\(look.id)")
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 2)
            }

            // Save to Camera Roll CTA
            FilmActionButton(
                title: viewModel.hasSavedCurrentLook ? "Saved to Camera Roll" : "Save to Camera Roll",
                icon: viewModel.hasSavedCurrentLook ? "checkmark" : "arrow.down.to.line",
                isPrimary: true,
                isLoading: viewModel.isSaving
            ) {
                viewModel.saveToCameraRoll()
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 18)
            .accessibilityIdentifier("filmpicker_save_button")
        }
        .padding(.top, 16)
        .background(
            MinimalFilmTheme.surface
                .overlay(
                    Rectangle()
                        .fill(MinimalFilmTheme.border)
                        .frame(height: 1),
                    alignment: .top
                )
        )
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

                    // Minimal film-stock code stamp (like 35mm film edge marking)
                    Text(code)
                        .font(MinimalFilmTheme.mono(8.5, weight: .semibold))
                        .foregroundColor(isSelected ? MinimalFilmTheme.background : MinimalFilmTheme.textPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? MinimalFilmTheme.amber : MinimalFilmTheme.background.opacity(0.75))
                        )
                        .padding(6)
                }
                .frame(width: 84, height: 102)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            isSelected ? MinimalFilmTheme.amber : MinimalFilmTheme.border,
                            lineWidth: isSelected ? 1.6 : 1
                        )
                )

                Text(name)
                    .font(MinimalFilmTheme.caption(11, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? MinimalFilmTheme.amber : MinimalFilmTheme.textSecondary)
                    .lineLimit(1)
            }
            .frame(width: 88)
            .animation(MinimalFilmTheme.springSubtle, value: isSelected)
        }
        .buttonStyle(.plain)
    }
}
