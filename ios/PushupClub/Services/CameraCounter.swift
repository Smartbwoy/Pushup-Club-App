import AVFoundation
import Combine
import UIKit
import SwiftUI
import PushupCore

final class CameraCounter: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    @Published var status = "Place the phone flat with the front camera facing you."
    @Published var lowLight = false
    @Published var depth = 0.0
    @Published var ready = false
    var onRep: (() -> Void)?
    private let queue = DispatchQueue(label: "com.elevizion.pushupclub.camera", qos: .userInitiated)
    private var detector = OpticalRepDetector()
    private var device: AVCaptureDevice?
    private var configured = false
    private var counting = false
    private var reportingTime = 0.0

    func start() {
        queue.async { [weak self] in
            guard let self else { return }
            do {
                if !self.configured { try self.configure() }
                self.detector.reset(); self.counting = true; self.unlockExposure()
                if !self.session.isRunning { self.session.startRunning() }
            } catch { DispatchQueue.main.async { self.status = error.localizedDescription; self.ready = false } }
        }
    }
    func setCounting(_ enabled: Bool) {
        queue.async { [weak self] in
            guard let self else { return }
            if enabled && !self.counting { self.detector.reset(); self.unlockExposure() }
            self.counting = enabled
        }
    }
    func recalibrate() { queue.async { [weak self] in self?.detector.reset(); self?.unlockExposure() } }
    func stop() {
        queue.async { [weak self] in
            guard let self else { return }; self.counting = false
            if self.session.isRunning { self.session.stopRunning() }; self.unlockExposure()
        }
    }
    private func configure() throws {
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) else {
            throw NSError(domain: "Camera", code: 1, userInfo: [NSLocalizedDescriptionKey: "No front camera is available. Choose Tap mode."])
        }
        let input = try AVCaptureDeviceInput(device: camera)
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        output.setSampleBufferDelegate(self, queue: queue)
        session.beginConfiguration(); defer { session.commitConfiguration() }
        session.sessionPreset = .vga640x480
        guard session.canAddInput(input), session.canAddOutput(output) else {
            throw NSError(domain: "Camera", code: 2, userInfo: [NSLocalizedDescriptionKey: "The camera could not be started. Choose Tap mode."])
        }
        session.addInput(input); session.addOutput(output); device = camera; configured = true
    }
    private func unlockExposure() {
        guard let device, device.isExposureModeSupported(.continuousAutoExposure) else { return }
        do { try device.lockForConfiguration(); device.exposureMode = .continuousAutoExposure; device.unlockForConfiguration() } catch {}
    }
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard counting, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer), CVPixelBufferGetPlaneCount(buffer) > 0 else { return }
        CVPixelBufferLockBaseAddress(buffer, .readOnly); defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else { return }
        let width = CVPixelBufferGetWidthOfPlane(buffer, 0), height = CVPixelBufferGetHeightOfPlane(buffer, 0)
        let rowStride = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let bytes = base.assumingMemoryBound(to: UInt8.self)
        var sum = 0, samples = 0
        for y in stride(from: height * 3 / 10, to: height * 7 / 10, by: 4) {
            for x in stride(from: width * 3 / 10, to: width * 7 / 10, by: 4) { sum += Int(bytes[y * rowStride + x]); samples += 1 }
        }
        guard samples > 0 else { return }
        let uptime = ProcessInfo.processInfo.systemUptime
        let result = detector.process(luminance: Double(sum) / Double(samples), at: Int64(uptime * 1000))
        if result.calibrationCompleted, let device, device.isExposureModeSupported(.locked) {
            do { try device.lockForConfiguration(); device.exposureMode = .locked; device.unlockForConfiguration() } catch {}
        }
        if result.repDetected || uptime - reportingTime > 0.15 {
            reportingTime = uptime
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.lowLight = result.tooDark; self.depth = result.depth; self.ready = !result.calibrating
                self.status = result.countdown > 0 ? "Get into position · \(result.countdown)" : result.calibrating ? "Calibrating lighting…" : result.tooDark ? "More light is needed. Use Tap mode if counting is unreliable." : "Ready · move down and return to the top"
                if result.repDetected && !result.tooDark { self.onRep?() }
            }
        }
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
    func makeUIView(context: Context) -> Preview {
        let view = Preview(); view.previewLayer.session = session; view.previewLayer.videoGravity = .resizeAspectFill; return view
    }
    func updateUIView(_ uiView: Preview, context: Context) {}
}
