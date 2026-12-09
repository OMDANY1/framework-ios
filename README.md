# FRAMEWORK — Minimal Film Camera Coach & Analog Film Editor

**FRAMEWORK** is an original SwiftUI iOS camera and analog film editor built around a calm **Minimal Film** aesthetic (`#0E0E0E` background, `#1A1A1A` surfaces, `#F2EFE9` warm white, `#8C8A85` stone secondary text, single warm amber `#E8A33D` accent, `16pt` corners, `1px` borders at `10%` white).

---

## Current Status: Phase 2 — Step B (Auto Frame) + macOS Cloud CI

1. **Camera (`FRAMEWORK/Features/Camera/`)**: Full-screen viewfinder (`AVCaptureVideoPreviewLayer` sized cleanly to the active aspect gate + Simulator Demo Mode), measured viewfinder geometry (`CameraLayoutMetrics`) anchored right above the bottom info bar, aspect ratio switcher (`3:4`, `4:5`, `1:1`, `9:16`), **Auto Frame Vision Coach** (`AutoFrameVisionService` throttled to 4 Hz on a background queue + pure `CompositionAnalyzer` evaluating saliency, faces, humans, headroom, and horizon leveling, drawing a thin amber suggestion frame + short hint pill + amber aligned shutter glow & light haptic), hidden **Vision Detection Overlay** debug toggle inside Settings (`CameraSettingsSheet`), `.ultraThinMaterial` Manual Controls sheet (Flash, RAW toggle, Manual Focus `lensPosition` + AF/MF, ISO, Shutter, EV), and graceful Camera/Photos permission fallback screen (`PermissionFallbackView`).
   - *Future work:* Live **Focus Peaking** overlay is deferred until a dedicated Metal `MTKView` live preview shader pipeline replaces `AVCaptureVideoPreviewLayer`.
2. **Film Picker (`FRAMEWORK/Features/FilmPicker/`)**: Live Core Image + Metal preview on the captured photo with `Original` + 3 analog film looks (**Color Negative**, **Portrait 400**, **Mono**) and strength slider.
3. **Camera Roll Save (`FRAMEWORK/Services/Export/CameraRollExporter.swift`)**: Full-resolution render saved to Photos via `PHPhotoLibrary`.
4. **Unit Tests (`FRAMEWORKTests/`)**: Baseline unit tests for aspect ratio cropping, telemetry formatting, film look catalog, and Core Image / Metal rendering.
5. **Cloud macOS Build (`.github/workflows/ios-build.yml`)**: Automated GitHub Actions workflow on `macos-latest` that generates the project with XcodeGen, builds for the iOS Simulator, runs `FRAMEWORKTests`, and uploads full build/test logs as an artifact.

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
- [ ] **Haptic Calibration:** Verify light shutter, alignment, and slider haptics feel restrained and responsive on physical Taptic Engine hardware.
