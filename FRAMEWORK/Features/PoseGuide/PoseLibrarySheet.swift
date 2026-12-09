import PhotosUI
import SwiftUI

/// Liquid Glass Pose Library sheet with category segmented control (Her / Him / Couples / Friends),
/// tag filter chips (Standing / Sitting / Walking / Close-ups), live thumbnail grid rendered via
/// `PoseFigureView`, and "Copy a Pose" photo-library pose extraction saved in SwiftData.
struct PoseLibrarySheet: View {
    @ObservedObject var store: CustomPoseStore
    let poseVisionService: PoseVisionService
    let activePoseID: String?
    let onSelectPose: (Pose) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var selectedCategory: PoseCategory = .her
    @State private var selectedTag: PoseTag? = nil

    // "Copy a Pose" photo picker & extraction state
    @State private var pickedPhotoItem: PhotosPickerItem? = nil
    @State private var isAnalyzingPhoto: Bool = false
    @State private var extractionErrorMessage: String? = nil
    @State private var pendingExtractedPose: ExtractedPhotoPose? = nil
    @State private var customPoseName: String = ""
    @State private var customPoseCategory: PoseCategory = .her
    @State private var customPoseTag: PoseTag = .standing
    @State private var customPoseHint: String = ""

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private var filteredPoses: [Pose] {
        store.allPoses.filter { pose in
            guard pose.category == selectedCategory else { return false }
            if let tag = selectedTag {
                return pose.tags.contains(tag)
            }
            return true
        }
    }

    var body: some View {
        ZStack {
            (reduceTransparency ? MinimalFilmTheme.background : MinimalFilmTheme.background.opacity(0.94))
                .ignoresSafeArea()

            VStack(spacing: 14) {
                headerBar

                if let extracted = pendingExtractedPose {
                    copyPoseSaveComposer(extracted: extracted)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                } else {
                    categorySegmentedControl
                    tagFilterChips

                    if let errorMsg = extractionErrorMessage {
                        friendlyErrorBanner(message: errorMsg)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    poseGrid
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 12)
            .animation(MinimalFilmTheme.springGlass, value: pendingExtractedPose != nil)
            .animation(MinimalFilmTheme.springSubtle, value: extractionErrorMessage)

            if isAnalyzingPhoto {
                analyzingPhotoOverlay
                    .transition(.opacity)
            }
        }
        .onAppear {
            store.loadIfNeeded()
        }
        .onChange(of: pickedPhotoItem) { newItem in
            guard let item = newItem else { return }
            handlePickedPhoto(item)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - Header ("POSE GUIDE", "Copy a Pose" PhotosPicker, Close)

    private var headerBar: some View {
        GlassPanelContainer(spacing: 10) {
            HStack(spacing: 10) {
                Text("POSE GUIDE")
                    .font(MinimalFilmTheme.mono(12, weight: .semibold))
                    .tracking(1.6)
                    .foregroundColor(MinimalFilmTheme.textPrimary)

                Spacer()

                if pendingExtractedPose == nil {
                    PhotosPicker(selection: $pickedPhotoItem, matching: .images) {
                        HStack(spacing: 6) {
                            Image(systemName: "photo.badge.plus")
                                .font(.system(size: 12.5, weight: .semibold))
                            Text("Copy a Pose")
                                .font(MinimalFilmTheme.caption(12.5, weight: .semibold))
                        }
                        .foregroundColor(MinimalFilmTheme.textPrimary)
                        .padding(.horizontal, 14)
                        .frame(height: 38)
                        .glassCapsule(isInteractive: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("pose_copy_from_photo_button")
                }

                Button {
                    HapticsManager.shared.tap()
                    if pendingExtractedPose != nil {
                        withAnimation(MinimalFilmTheme.springGlass) {
                            pendingExtractedPose = nil
                        }
                    } else {
                        dismiss()
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(MinimalFilmTheme.textPrimary)
                        .frame(width: 38, height: 38)
                        .glassCircle(isInteractive: true)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("pose_library_close_button")
            }
        }
    }

    // MARK: - Segmented Control (Her / Him / Couples / Friends)

    private var categorySegmentedControl: some View {
        HStack(spacing: 3) {
            ForEach(PoseCategory.allCases) { category in
                let isSelected = selectedCategory == category
                Button {
                    HapticsManager.shared.selection()
                    withAnimation(MinimalFilmTheme.springGlass) {
                        selectedCategory = category
                    }
                } label: {
                    Text(category.rawValue)
                        .font(MinimalFilmTheme.caption(12.5, weight: isSelected ? .semibold : .medium))
                        .foregroundColor(isSelected ? MinimalFilmTheme.background : MinimalFilmTheme.textPrimary.opacity(0.84))
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(
                            Capsule()
                                .fill(isSelected ? MinimalFilmTheme.amber : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("pose_category_\(category.rawValue.lowercased())")
            }
        }
        .padding(4)
        .glassCapsule()
    }

    // MARK: - Tag Filter Chips (All / Standing / Sitting / Walking / Close-ups)

    private var tagFilterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassPanelContainer(spacing: 8) {
                HStack(spacing: 8) {
                    tagChip(title: "All", isSelected: selectedTag == nil) {
                        HapticsManager.shared.selection()
                        withAnimation(MinimalFilmTheme.springSubtle) {
                            selectedTag = nil
                        }
                    }

                    ForEach(PoseTag.allCases) { tag in
                        tagChip(title: tag.rawValue, isSelected: selectedTag == tag) {
                            HapticsManager.shared.selection()
                            withAnimation(MinimalFilmTheme.springSubtle) {
                                selectedTag = (selectedTag == tag) ? nil : tag
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func tagChip(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(MinimalFilmTheme.mono(11, weight: isSelected ? .semibold : .regular))
                .foregroundColor(isSelected ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary.opacity(0.78))
                .padding(.horizontal, 14)
                .frame(height: 34)
                .glassCapsule(isActive: isSelected, isInteractive: true)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Pose Thumbnail Grid

    private var poseGrid: some View {
        ScrollView(.vertical, showsIndicators: false) {
            if filteredPoses.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "figure.stand")
                        .font(.system(size: 28, weight: .light))
                        .foregroundColor(MinimalFilmTheme.textSecondary)
                    Text("No poses in this filter")
                        .font(MinimalFilmTheme.headline(15, weight: .medium))
                        .foregroundColor(MinimalFilmTheme.textPrimary)
                    Text("Try selecting All tags or copy a pose from your photo library.")
                        .font(MinimalFilmTheme.caption(12))
                        .foregroundColor(MinimalFilmTheme.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(32)
                .frame(maxWidth: .infinity)
                .glassPanel(.roundedRect(MinimalFilmTheme.sheetRadius))
                .padding(.top, 20)
            } else {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(filteredPoses) { pose in
                        PoseThumbnailCard(
                            pose: pose,
                            isActive: pose.id == activePoseID,
                            onSelect: {
                                HapticsManager.shared.selection()
                                onSelectPose(pose)
                                dismiss()
                            },
                            onDeleteCustom: pose.isCustom ? {
                                HapticsManager.shared.tap()
                                withAnimation(MinimalFilmTheme.springGlass) {
                                    store.deleteCustomPose(id: pose.id)
                                }
                            } : nil
                        )
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    // MARK: - "Copy a Pose" Composer Card (Preview + Save to SwiftData)

    private func copyPoseSaveComposer(extracted: ExtractedPhotoPose) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 16) {
                VStack(spacing: 8) {
                    Text("DETECTED POSE PREVIEW")
                        .font(MinimalFilmTheme.mono(10.5, weight: .semibold))
                        .tracking(1.3)
                        .foregroundColor(MinimalFilmTheme.textSecondary)

                    ZStack {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(MinimalFilmTheme.background)
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(MinimalFilmTheme.border, lineWidth: 1)
                            )

                        PoseFigureView(
                            figures: [extracted.primaryJoints] + extracted.additionalFigures,
                            tint: MinimalFilmTheme.textPrimary,
                            opacity: 0.88,
                            autoFit: true,
                            strokeScale: 1.0
                        )
                        .padding(14)
                    }
                    .frame(height: 220)

                    Text("\(extracted.primaryJoints.count) joints detected" + (extracted.additionalFigures.isEmpty ? "" : " · 2 figures"))
                        .font(MinimalFilmTheme.mono(10.5, weight: .regular))
                        .foregroundColor(MinimalFilmTheme.textSecondary)
                }
                .padding(16)
                .glassPanel(.roundedRect(MinimalFilmTheme.sheetRadius))

                VStack(alignment: .leading, spacing: 12) {
                    Text("POSE NAME")
                        .font(MinimalFilmTheme.mono(10, weight: .semibold))
                        .tracking(1.2)
                        .foregroundColor(MinimalFilmTheme.textSecondary)

                    TextField("e.g. Rooftop Turn", text: $customPoseName)
                        .font(MinimalFilmTheme.body(15, weight: .medium))
                        .foregroundColor(MinimalFilmTheme.textPrimary)
                        .padding(.horizontal, 14)
                        .frame(height: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(MinimalFilmTheme.background)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(MinimalFilmTheme.border, lineWidth: 1)
                        )

                    Text("CATEGORY")
                        .font(MinimalFilmTheme.mono(10, weight: .semibold))
                        .tracking(1.2)
                        .foregroundColor(MinimalFilmTheme.textSecondary)

                    HStack(spacing: 6) {
                        ForEach(PoseCategory.allCases) { cat in
                            let selected = customPoseCategory == cat
                            Button {
                                HapticsManager.shared.selection()
                                customPoseCategory = cat
                            } label: {
                                Text(cat.rawValue)
                                    .font(MinimalFilmTheme.caption(12, weight: selected ? .semibold : .regular))
                                    .foregroundColor(selected ? MinimalFilmTheme.background : MinimalFilmTheme.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 34)
                                    .background(
                                        Capsule()
                                            .fill(selected ? MinimalFilmTheme.amber : Color.white.opacity(0.08))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("TAG")
                        .font(MinimalFilmTheme.mono(10, weight: .semibold))
                        .tracking(1.2)
                        .foregroundColor(MinimalFilmTheme.textSecondary)

                    HStack(spacing: 6) {
                        ForEach(PoseTag.allCases) { tag in
                            let selected = customPoseTag == tag
                            Button {
                                HapticsManager.shared.selection()
                                customPoseTag = tag
                            } label: {
                                Text(tag.rawValue)
                                    .font(MinimalFilmTheme.mono(10.5, weight: selected ? .semibold : .regular))
                                    .foregroundColor(selected ? MinimalFilmTheme.background : MinimalFilmTheme.textPrimary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 32)
                                    .background(
                                        Capsule()
                                            .fill(selected ? MinimalFilmTheme.amber : Color.white.opacity(0.08))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("COACHING HINT")
                        .font(MinimalFilmTheme.mono(10, weight: .semibold))
                        .tracking(1.2)
                        .foregroundColor(MinimalFilmTheme.textSecondary)

                    TextField("Short cue shown above the shutter", text: $customPoseHint)
                        .font(MinimalFilmTheme.body(14))
                        .foregroundColor(MinimalFilmTheme.textPrimary)
                        .padding(.horizontal, 14)
                        .frame(height: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(MinimalFilmTheme.background)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(MinimalFilmTheme.border, lineWidth: 1)
                        )
                }
                .padding(16)
                .glassPanel(.roundedRect(MinimalFilmTheme.sheetRadius))

                HStack(spacing: 10) {
                    FilmActionButton(title: "Cancel", isPrimary: false) {
                        withAnimation(MinimalFilmTheme.springGlass) {
                            pendingExtractedPose = nil
                        }
                    }

                    FilmActionButton(title: "Save & Use Pose", icon: "checkmark", isPrimary: true) {
                        if let saved = store.saveCustomPose(
                            name: customPoseName,
                            category: customPoseCategory,
                            tags: [customPoseTag],
                            hint: customPoseHint,
                            extracted: extracted
                        ) {
                            selectedCategory = saved.category
                            selectedTag = nil
                            pendingExtractedPose = nil
                            HapticsManager.shared.success()
                            onSelectPose(saved)
                            dismiss()
                        }
                    }
                }
            }
            .padding(.bottom, 16)
        }
    }

    // MARK: - Friendly Error Banner & Analyzing Overlay

    private func friendlyErrorBanner(message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(MinimalFilmTheme.amber)

            Text(message)
                .font(MinimalFilmTheme.caption(12.5, weight: .medium))
                .foregroundColor(MinimalFilmTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            Button {
                withAnimation(MinimalFilmTheme.springSubtle) {
                    extractionErrorMessage = nil
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(MinimalFilmTheme.textSecondary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .glassPanel(.roundedRect(MinimalFilmTheme.cornerRadius), isActive: true)
    }

    private var analyzingPhotoOverlay: some View {
        ZStack {
            MinimalFilmTheme.background.opacity(0.65).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView()
                    .tint(MinimalFilmTheme.amber)
                    .scaleEffect(1.1)
                Text("Detecting pose joints…")
                    .font(MinimalFilmTheme.mono(12, weight: .medium))
                    .foregroundColor(MinimalFilmTheme.textPrimary)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .glassPanel(.roundedRect(MinimalFilmTheme.sheetRadius))
        }
    }

    // MARK: - Photo Picker Processing

    private func handlePickedPhoto(_ item: PhotosPickerItem) {
        extractionErrorMessage = nil
        isAnalyzingPhoto = true

        Task {
            defer {
                isAnalyzingPhoto = false
                pickedPhotoItem = nil
            }

            guard let data = try? await item.loadTransferable(type: Data.self) else {
                HapticsManager.shared.error()
                extractionErrorMessage = PoseExtractionError.unreadableImage.localizedDescription
                return
            }

            let result = await poseVisionService.extractPose(from: data)
            switch result {
            case .success(let extracted):
                HapticsManager.shared.success()
                customPoseName = "Copied Pose \(store.customPoses.count + 1)"
                customPoseCategory = extracted.suggestedCategory
                customPoseTag = .standing
                customPoseHint = "Align body with your copied silhouette."
                withAnimation(MinimalFilmTheme.springGlass) {
                    pendingExtractedPose = extracted
                }
            case .failure(let error):
                HapticsManager.shared.error()
                withAnimation(MinimalFilmTheme.springSubtle) {
                    extractionErrorMessage = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - Glass Thumbnail Cell (Reusing PoseFigureView)

private struct PoseThumbnailCard: View {
    let pose: Pose
    let isActive: Bool
    let onSelect: () -> Void
    let onDeleteCustom: (() -> Void)?

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(MinimalFilmTheme.background.opacity(0.72))

                    PoseFigureView(
                        pose: pose,
                        tint: isActive ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary,
                        opacity: 0.88,
                        autoFit: true,
                        strokeScale: 1.05
                    )
                    .padding(10)

                    if pose.isCustom {
                        Text("CUSTOM")
                            .font(MinimalFilmTheme.mono(8, weight: .semibold))
                            .foregroundColor(MinimalFilmTheme.background)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(MinimalFilmTheme.amber))
                            .padding(.trailing, onDeleteCustom != nil ? 34 : 8)
                            .padding(.top, 8)
                    }
                }
                .frame(height: 158)
                .padding([.top, .horizontal], 8)

                VStack(alignment: .leading, spacing: 3) {
                    Text(pose.name)
                        .font(MinimalFilmTheme.headline(13.5, weight: .semibold))
                        .foregroundColor(isActive ? MinimalFilmTheme.amber : MinimalFilmTheme.textPrimary)
                        .lineLimit(1)

                    Text(pose.tags.map(\.rawValue).joined(separator: " · "))
                        .font(MinimalFilmTheme.mono(9.5, weight: .regular))
                        .foregroundColor(MinimalFilmTheme.textSecondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .glassPanel(.roundedRect(MinimalFilmTheme.cornerRadius), isActive: isActive, isInteractive: true)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            if let onDeleteCustom {
                Button(action: onDeleteCustom) {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(MinimalFilmTheme.textPrimary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(MinimalFilmTheme.background.opacity(0.82)))
                }
                .buttonStyle(.plain)
                .padding(.top, 14)
                .padding(.trailing, 14)
                .accessibilityLabel("Delete custom pose")
            }
        }
        .accessibilityIdentifier("pose_card_\(pose.id)")
    }
}
