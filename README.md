# FRAMEWORK — Minimal Film Camera Coach & Analog Film Editor

**FRAMEWORK** is an original SwiftUI iOS camera and analog film editor built around a calm **Minimal Film** aesthetic (`#0E0E0E` background, `#1A1A1A` surfaces, `#F2EFE9` warm white, `#8C8A85` stone secondary text, single warm amber `#E8A33D` accent, `16pt` corners, `1px` borders at `10%` white).

---

## Current Status: Phase 3A — Liquid Glass UI Redesign + macOS Cloud CI

1. **Liquid Glass Design System (`FRAMEWORK/DesignSystem/GlassPanel.swift`, `MinimalFilmTheme.swift`, `MinimalFilmComponents.swift`)**:
   - Single reusable `GlassPanel` modifier + `GlassPanelContainer` shared across every screen (`CameraView`, `ManualControlsSheet`, `FilmPickerView`, `CameraSettingsSheet`, `PermissionFallbackView`, `AutoFrameOverlayView`, `FilmShutterButton`, `FilmToastBanner`).
   - **iOS 26+ path** (double-guarded with `#if compiler(>=6.2)` and `#available(iOS 26.0, *)`): native `.glassEffect(Glass.regular[.tint(...)][.interactive()], in:)` with `Capsule`, `Circle`, and `RoundedRectangle` shapes inside `GlassEffectContainer(spacing:)`.
   - **iOS 16–25 fallback**: dark `.ultraThinMaterial` + `1px` white `15%` hairline (`MinimalFilmTheme.glassBorder`) + soft top-down inner specular highlight.
   - **Accessibility "Reduce Transparency"**: `@Environment(\.accessibilityReduceTransparency)` switches every glass surface cleanly to solid `#1A1A1A` (`MinimalFilmTheme.surface`) with crisp `1px` borders.
   - **Color Discipline**: Preserves the Minimal Film palette (`#0E0E0E`, `#1A1A1A`, `#F2EFE9`, `#8C8A85`) with warm amber `#E8A33D` reserved strictly for active states and the shutter ring.
2. **Camera (`FRAMEWORK/Features/Camera/`)**: Full-bleed edge-to-edge viewfinder (`AVCaptureVideoPreviewLayer` + Simulator Demo Mode) behind floating glass capsule controls (top bar: aspect ratio `3:4`/`4:5`/`1:1`/`9:16`, `RAW`, flash, settings; bottom deck: Auto Frame + SF Mono telemetry capsule, `60x60` Manual & Flip/Scene circles, glass-bezel shutter), **Auto Frame Vision Coach** (`AutoFrameVisionService` throttled to 4 Hz on a background queue + pure `CompositionAnalyzer` + hidden Settings debug toggle), floating glass **Manual Controls drawer** (`ManualControlsSheet`) leaving the live preview unblurred above it, and graceful Camera/Photos permission screen (`PermissionFallbackView`).
   - *Future work:* Live **Focus Peaking** overlay is deferred until a dedicated Metal `MTKView` live preview shader pipeline replaces `AVCaptureVideoPreviewLayer`.
3. **Film Picker (`FRAMEWORK/Features/FilmPicker/`)**: Edge-to-edge live Core Image + Metal developed photo canvas under floating glass top & bottom toolbars with `Original` + 3 analog film looks (**Color Negative**, **Portrait 400**, **Mono**), strength slider, hold-to-compare pill, and Camera Roll save. *(Note: The standalone Editor screen is not yet implemented and will adopt `GlassPanel` floating toolbars when built.)*
4. **Camera Roll Save (`FRAMEWORK/Services/Export/CameraRollExporter.swift`)**: Full-resolution render saved to Photos via `PHPhotoLibrary`.
5. **Unit Tests (`FRAMEWORKTests/`)**: Pure unit tests for `GlassRenderPath` (Reduce Transparency / iOS 26 / iOS 16–25 resolution), `CompositionAnalyzer` (10 fixture tests), aspect ratio cropping, telemetry formatting, manual focus clamping, and film look catalog.
6. **Cloud macOS Builds (`.github/workflows/`)**: `ios-build.yml` (iOS Simulator compile + `FRAMEWORKTests`) and independent `build-ipa.yml` (unsigned `arm64` `FRAMEWORK.ipa` artifact `FRAMEWORK-unsigned-ipa`).

---

## Building on GitHub Actions (No Mac Required)

Follow these steps from Windows to compile and test `FRAMEWORK` on a real GitHub macOS runner:

### 1. Push the `FRAMEWORK` folder to a new GitHub repository
1. On GitHub, create a new empty repository (for example, `framework-ios`) **without** a README or `.gitignore`.
2. Open PowerShell inside `d:\camera app\FRAMEWORK` and run:
   ```powershell
   cd "d:\camera app\FRAMEWORK"
   git init -b main
   git add .
   git commit -m "Initial FRAMEWORK Phase 1 + GitHub Actions iOS build"
   git remote add origin https://github.com/<your-username>/<your-repo>.git
   git push -u origin main
   ```
   *(If you prefer pushing the parent folder `d:\camera app` instead, a matching `.github/workflows/ios-build.yml` is also present at the workspace root and auto-detects `FRAMEWORK/project.yml`.)*

### 2. Run the macOS workflow
1. Open your repository on GitHub and click the **Actions** tab.
2. You should see **iOS Build & Unit Tests (FRAMEWORK)** running automatically from your push.
3. To re-run it manually anytime, click **iOS Build & Unit Tests (FRAMEWORK)** in the left sidebar → **Run workflow** → **Run workflow**.

### 3. Read the build and test logs
1. Click the workflow run, then click the **Build & Test iOS Simulator** job to inspect live step output directly in the browser.
2. To download the full raw logs (even if a step failed), scroll down to the **Artifacts** section on the workflow run summary page and click **`ios-build-logs`**.
3. Unzip `ios-build-logs.zip` to view:
   - `xcodegen.log` — XcodeGen project generation output
   - `xcodebuild-build.log` — Full Swift, SwiftUI, and Metal (`FilmShaders.metal`) compiler output
   - `xcodebuild-test.log` — `FRAMEWORKTests` unit test execution output
4. Copy any lines containing `error:` from those logs and paste them back to fix before starting Phase 2.

---

## Running Locally in Xcode (macOS)

1. Open `FRAMEWORK/FRAMEWORK.xcodeproj` in **Xcode 15.0+** (or run `xcodegen generate` in `FRAMEWORK/`).
2. Select the **FRAMEWORK** scheme and run on an iOS 16+ Simulator or physical iPhone (`Cmd + R`).
3. Run unit tests with `Cmd + U`, or capture automated Phase 1 Simulator screenshots:
   ```bash
   cd FRAMEWORK
   chmod +x scripts/capture_phase1_screenshots.sh
   ./scripts/capture_phase1_screenshots.sh "iPhone 16 Pro"
   ```

---

## Test on Device Checklist (Physical iPhone Required)

The iOS Simulator cannot exercise camera hardware, sensor RAW pipelines, optical focus actuators, or real-time Vision/Metal thermal behavior. Verify these items on a real iPhone running iOS 16+:

- [ ] **Camera & Photos Permissions & Fallback Screen:** Test first-launch prompts (`NSCameraUsageDescription`, `NSPhotoLibraryAddUsageDescription`), intentionally denying Camera and Photos access, verifying `PermissionFallbackView` appears cleanly, and confirming **Open Settings** + returning to the app recovers automatically.
- [ ] **Bayer RAW / Apple ProRAW (`.dng`) Capture:** Confirm `.dng` files write cleanly on supported iPhones, decode via `CIRAWFilter`, and fall back cleanly to HEIC on devices without ProRAW.
- [ ] **Manual Exposure Controls:** Verify `setExposureModeCustom(duration:iso:)` and `setExposureTargetBias` smoothly adjust live preview brightness within the active camera format's `minISO...maxISO` and duration bounds.
- [ ] **Manual Focus (`lensPosition`):** Verify smooth near-to-far focus pull with `setFocusModeLocked(lensPosition:)`, `AF/MF` toggle handoff, and tap-to-focus reset back to `AF` without focus hunting. (Focus peaking is deferred as future work.)
- [ ] **Auto Frame Vision Coach (iPhone 14 Live Camera):**
  - [ ] Enable **AUTO FRAME** and verify the live camera preview remains smooth (60fps, zero stutter) while Vision analyzes at ~3–5 Hz in the background.
  - [ ] Open **Settings (gear icon)** → toggle **Vision Detection Overlay** ON and confirm raw `SAL`, `FACE`, and `HUMAN` boxes align accurately over real subjects across `3:4`, `4:5`, `1:1`, and `9:16` (and check the debug Hz / ms readout).
  - [ ] Tilt the iPhone beyond ~2.5° on a clear horizon line and confirm `"Level the horizon"` + angled amber guide appear, then disappear when leveled.
  - [ ] Frame a person/face off-center, too close (clipped headroom), and too far away; confirm `"Move left"` / `"Move right"` / `"Tilt up"` / `"Zoom in X.Xx"` hints respond accurately and switch to `"Aligned"` with the gentle amber shutter glow and a single light haptic.
  - [ ] Flip to the front camera (`LENS`) and verify Vision face/saliency boxes are not horizontally mirrored.
- [ ] **My Frame Live Tracking Performance (Phase 2 Step C):** Verify sustained frame rate, smooth tracking, and loss recovery during `VNTrackObjectRequest` live tracking.
- [ ] **Metal Shader Export, Unit Test & Memory Pressure:** Run `testFilmRenderEngineOutputsCroppedImageForAllPhase1Looks` on a physical iPhone (skipped on Simulator via `XCTSkip`) and verify full-resolution (12MP / 48MP) `AnalogFilmProcessor` Metal rendering saves cleanly to Camera Roll without memory spikes or orientation rotation bugs.
- [ ] **Liquid Glass UI & Accessibility (Phase 3A):**
  - [ ] On **iOS 16–25** (e.g., iPhone 14): Verify `.ultraThinMaterial` + `1px` `15%` white hairline + top specular inner highlight remain legible over both bright sunlit scenes and dark indoor shadows.
  - [ ] On **iOS 26+** (when built with Xcode 26 / Swift 6.2+): Verify native `.glassEffect(...)` and `GlassEffectContainer` morph smoothly without visual clipping or tint washing out white SF Mono telemetry.
  - [ ] Enable **iOS Settings → Accessibility → Display & Text Size → Reduce Transparency** and confirm every glass panel across Camera, Manual Controls, Settings, Film Picker, and Permission Fallback switches cleanly to solid `#1A1A1A` with crisp borders.
  - [ ] Open **Manual Controls** over the live camera preview and verify the live feed above the floating drawer stays completely sharp/unblurred, adjusts in real time when dragging Focus / ISO / EV, and dismisses via drag-down, `×`, or tapping the live preview above.
  - [ ] Confirm touch targets (Aspect Ratio capsule, `RAW`, Flash, Settings, Auto Frame, Manual, Shutter, Flip/Scene, Film Picker Retake/Carousel/Save) feel comfortable and never clip on smaller screens (e.g. 375pt / 390pt widths).
- [ ] **Haptic Calibration:** Verify light shutter, alignment, mode-change, and slider haptics feel restrained and responsive on physical Taptic Engine hardware.
