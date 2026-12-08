import SwiftUI

/// Calm Minimal Film fallback screen shown when Camera or Photo Library access is denied or restricted.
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
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(MinimalFilmTheme.textPrimary)
                                .frame(width: 34, height: 34)
                                .filmSurface(cornerRadius: 17)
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
                            .foregroundColor(MinimalFilmTheme.amber)
                            .frame(width: 60, height: 60)
                            .filmSurface(cornerRadius: MinimalFilmTheme.cornerRadius, isActive: true)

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
                .filmSurface(cornerRadius: MinimalFilmTheme.cornerRadius)

                Spacer()
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
        }
    }
}
