import AVFoundation
import SwiftUI

struct CameraSessionPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> VideoPreviewUIView {
        let view = VideoPreviewUIView()
        view.clipsToBounds = true
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: VideoPreviewUIView, context: Context) {
        if uiView.previewLayer.session !== session {
            uiView.previewLayer.session = session
        }
    }

    final class VideoPreviewUIView: UIView {
        override class var layerClass: AnyClass {
            AVCaptureVideoPreviewLayer.self
        }

        var previewLayer: AVCaptureVideoPreviewLayer {
            // swiftlint:disable:next force_cast
            layer as! AVCaptureVideoPreviewLayer
        }
    }
}

/// Full-screen viewfinder switching cleanly between live AVFoundation camera and Simulator analog demo photography.
struct CameraPreviewView: View {
    @ObservedObject var cameraService: CameraService

    var body: some View {
        ZStack {
            MinimalFilmTheme.background

            if cameraService.isUsingSimulatorFeed {
                Image(cameraService.simulatorSceneName)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .clipped()
                    .animation(.easeInOut(duration: 0.35), value: cameraService.simulatorSceneName)
            } else {
                CameraSessionPreview(session: cameraService.session)
            }
        }
    }
}
