import SwiftUI

/// Liquid Glass / Reduce-Transparency compliant permission screen for Camera and Photo Library access.
struct PermissionFallbackView: View {
    let kind: PermissionKind
    let state: PermissionState
    let onPrimaryAction: () -> Void
    let onRetry: () -> Void
    var onDismiss: (() -> Void)? = nil

    private var isRestricted: Bool { state == .restricted }
    private var isNotDetermined: Bool { state == .notDetermined }

    var body: some View {
        ZStack {
            MinimalFilmTheme.background.ignoresSafeArea()

            VStack(spacing: 24) {
                if let onDismiss {
                    HStack {
                        Spacer()
                        Button {
                            HapticsManager.shared.tap()
                            onDismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(MinimalFilmTheme.textPrimary)
                                .frame(width: 40, height: 40)
                                .glassCircle(isInteractive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer()

                VStack(spacing: 20) {
                    FrameworkLogoView(size: 28, showWordmark: true)

                    VStack(spacing: 14) {
                        Image(systemName: kind.symbolName)
                            .font(.system(size: 28, weight: .light))
                            .foregroundColor(MinimalFilmTheme.textPrimary)
                            .frame(width: 62, height: 62)
                            .glassCircle(isActive: false)

                        Text(kind.title)
                            .font(MinimalFilmTheme.title(20, weight: .semibold))
                            .foregroundColor(MinimalFilmTheme.textPrimary)
                            .multilineTextAlignment(.center)

                        Text(isRestricted
                             ? "Access is restricted on this device (for example by Screen Time or device management)."
                             : kind.message)
                            .font(MinimalFilmTheme.body(14))
                            .foregroundColor(MinimalFilmTheme.textSecondary)
                            .multilineTextAlignment(.center)
                            .lineSpacing(3)
                    }

                    VStack(spacing: 10) {
                        if isNotDetermined {
                            FilmActionButton(
                                title: kind == .camera ? "Allow Camera Access" : "Allow Photos Access",
                                icon: kind.symbolName,
                                isPrimary: true,
                                action: onPrimaryAction
                            )
                        } else if !isRestricted {
                            FilmActionButton(
                                title: "Open Settings",
                                icon: "gearshape",
                                isPrimary: true,
                                action: onPrimaryAction
                            )
                        }

                        if !isNotDetermined {
                            FilmActionButton(
                                title: "Check Permission Again",
                                icon: "arrow.clockwise",
                                isPrimary: false,
                                action: onRetry
                            )
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(24)
                .glassPanel(.roundedRect(MinimalFilmTheme.sheetRadius))

                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
    }
}
