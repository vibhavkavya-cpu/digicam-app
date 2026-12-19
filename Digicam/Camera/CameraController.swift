import AVFoundation
import CoreImage
import UIKit

/// The shoot modes of the iOS 12 Camera app, in carousel order.
enum CameraMode: Int, CaseIterable {
    case sloMo
    case video
    case photo
    case square
    case pano
    case timeLapse

    var title: String {
        switch self {
        case .sloMo: return "SLO-MO"
        case .video: return "VIDEO"
        case .photo: return "PHOTO"
        case .square: return "SQUARE"
        case .pano: return "PANO"
        case .timeLapse: return "TIMELAPSE"
        }
    }

    /// Modes that this build can capture. The other modes stay in the carousel
    /// to keep the iOS 12 look.
    var isSupported: Bool {
        self == .photo || self == .square || self == .video
    }

    /// Filters are available in PHOTO and SQUARE, as in iOS 12.
    var usesFilters: Bool {
        self == .photo || self == .square
    }
}

enum HDRMode {
    case auto
    case on
    case off
}

/// A tiny lock-protected box for values that several queues read and write.
final class LockedValue<Value> {
    private var value: Value
    private let lock = NSLock()

    init(_ value: Value) {
        self.value = value
    }

    func get() -> Value {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func set(_ newValue: Value) {
        lock.lock()
        value = newValue
        lock.unlock()
    }
}

protocol CameraControllerDelegate: AnyObject {
    func cameraController(_ controller: CameraController, didOutput frame: CIImage)
    func cameraControllerWillCapturePhoto(_ controller: CameraController)
    func cameraController(_ controller: CameraController, didCapture image: UIImage)
    func cameraController(_ controller: CameraController, didChangeRecording recording: Bool)
    func cameraController(_ controller: CameraController, didFinishVideoAt url: URL)
    func cameraController(_ controller: CameraController, didFailWith message: String, needsSettings: Bool)
}

/// Owns the capture session: live frames, photos, video recording, zoom,
/// focus, flash, torch and camera switching.
final class CameraController: NSObject {
    weak var delegate: CameraControllerDelegate?

    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "com.digicam.camera.session")
    private let videoQueue = DispatchQueue(label: "com.digicam.camera.video")
    private let processingQueue = DispatchQueue(label: "com.digicam.camera.processing", qos: .userInitiated)

    private var videoDevice: AVCaptureDevice?
    private var videoInput: AVCaptureDeviceInput?
    private var audioInput: AVCaptureDeviceInput?
    private var videoDataOutput: AVCaptureVideoDataOutput?
    private var photoOutput: AVCapturePhotoOutput?
    private var movieOutput: AVCaptureMovieFileOutput?
    private var configured = false

    private let positionValue = LockedValue<AVCaptureDevice.Position>(.back)
    private let filterValue = LockedValue<CameraFilter>(.iphone5s)
    private let hdrValue = LockedValue<Bool>(false)
    private let flashModeValue = LockedValue<AVCaptureDevice.FlashMode>(.auto)
    private let frameAspectValue = LockedValue<CGFloat>(0.75)
    private let isRecordingValue = LockedValue<Bool>(false)
    private let latestSnapshot = LockedValue<CIImage?>(nil)
    private var lastSnapshotTime: CFAbsoluteTime = 0

    private var currentMode: CameraMode = .photo

    private struct PendingPhoto {
        let filter: CameraFilter
        let square: Bool
        let hdr: Bool
    }
    private var pendingPhotos: [Int64: PendingPhoto] = [:]
    private let pendingLock = NSLock()

    private var pendingVideoFilter: CameraFilter = .original
    private var pendingVideoHDR = false

    // MARK: - State

    var position: AVCaptureDevice.Position {
        positionValue.get()
    }

    var filter: CameraFilter {
        get { filterValue.get() }
        set { filterValue.set(newValue) }
    }

    var hdrEnabled: Bool {
        get { hdrValue.get() }
        set { hdrValue.set(newValue) }
    }

    var flashMode: AVCaptureDevice.FlashMode {
        get { flashModeValue.get() }
        set { flashModeValue.set(newValue) }
    }

    var isRecording: Bool {
        isRecordingValue.get()
    }

    // MARK: - Lifecycle

    /// Asks for camera access and starts the session.
    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            startSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                guard let self = self else { return }
                if granted {
                    self.startSession()
                } else {
                    DispatchQueue.main.async {
                        self.delegate?.cameraController(self,
                                                        didFailWith: "Camera access is off. Turn it on in Settings to use the camera.",
                                                        needsSettings: true)
                    }
                }
            }
        default:
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.delegate?.cameraController(self,
                                                didFailWith: "Camera access is off. Turn it on in Settings to use the camera.",
                                                needsSettings: true)
            }
        }
    }

    private func startSession() {
        // Video mode needs the microphone. If access is denied, video still
        // records, without sound.
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in }
        }
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if !self.configured {
                self.configureSession()
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    private func configureSession() {
        session.beginConfiguration()
        session.sessionPreset = .photo

        for input in session.inputs {
            session.removeInput(input)
        }
        videoInput = nil
        audioInput = nil
        videoDevice = nil

        guard let device = cameraDevice(for: positionValue.get()),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            session.commitConfiguration()
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.delegate?.cameraController(self,
                                                didFailWith: "No camera is available on this device.",
                                                needsSettings: false)
            }
            return
        }
        session.addInput(input)
        videoInput = input
        videoDevice = device

        if videoDataOutput == nil {
            let output = AVCaptureVideoDataOutput()
            output.alwaysDiscardsLateVideoFrames = true
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
            output.setSampleBufferDelegate(self, queue: videoQueue)
            if session.canAddOutput(output) {
                session.addOutput(output)
                videoDataOutput = output
            }
        }

        if photoOutput == nil {
            let output = AVCapturePhotoOutput()
            if session.canAddOutput(output) {
                session.addOutput(output)
                photoOutput = output
            }
        }

        if movieOutput == nil {
            movieOutput = AVCaptureMovieFileOutput()
        }

        configureConnections()
        session.commitConfiguration()
        configured = true
    }

    private func cameraDevice(for position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
    }

    private func configureConnections() {
        if let connection = photoOutput?.connection(with: .video) {
            setPortrait(connection)
            if connection.isVideoMirroringSupported {
                // Saved photos are not mirrored, like the real Camera app.
                connection.isVideoMirrored = false
            }
        }
        if let connection = movieOutput?.connection(with: .video) {
            setPortrait(connection)
            if connection.isVideoMirroringSupported {
                connection.isVideoMirrored = false
            }
        }
        // The video data output stays in the sensor orientation. Frames are
        // turned upright (and mirrored for the front camera) in `uprightImage(from:)`.
    }

    private func setPortrait(_ connection: AVCaptureConnection) {
        if #available(iOS 17.0, *) {
            if connection.isVideoRotationAngleSupported(90) {
                connection.videoRotationAngle = 90
            }
        } else if connection.isVideoOrientationSupported {
            connection.videoOrientation = .portrait
        }
    }

    // MARK: - Modes

    func setMode(_ mode: CameraMode) {
        currentMode = mode
        sessionQueue.async { [weak self] in
            guard let self = self, self.configured else { return }
            self.session.beginConfiguration()
            if mode == .video {
                if self.session.canSetSessionPreset(.high) {
                    self.session.sessionPreset = .high
                }
                if let movie = self.movieOutput, !self.session.outputs.contains(movie), self.session.canAddOutput(movie) {
                    self.session.addOutput(movie)
                }
                self.addAudioInputIfPossible()
            } else {
                if let movie = self.movieOutput, self.session.outputs.contains(movie) {
                    self.session.removeOutput(movie)
                }
                self.removeAudioInput()
                if self.session.canSetSessionPreset(.photo) {
                    self.session.sessionPreset = .photo
                }
            }
            self.configureConnections()
            self.session.commitConfiguration()
        }
    }

    private func addAudioInputIfPossible() {
        guard audioInput == nil else { return }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { return }
        guard let device = AVCaptureDevice.default(for: .audio),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else { return }
        session.addInput(input)
        audioInput = input
    }

    private func removeAudioInput() {
        if let input = audioInput, session.inputs.contains(input) {
            session.removeInput(input)
        }
        audioInput = nil
    }

    // MARK: - Camera switching

    func switchCamera() {
        let newPosition: AVCaptureDevice.Position = (positionValue.get() == .back) ? .front : .back
        sessionQueue.async { [weak self] in
            guard let self = self else { return }
            guard let device = self.cameraDevice(for: newPosition),
                  let input = try? AVCaptureDeviceInput(device: device) else { return }
            let oldInput = self.videoInput

            self.session.beginConfiguration()
            if let old = oldInput, self.session.inputs.contains(old) {
                self.session.removeInput(old)
            }
            if self.session.canAddInput(input) {
                self.session.addInput(input)
                self.videoInput = input
                self.videoDevice = device
                self.positionValue.set(newPosition)
            } else if let old = oldInput, self.session.canAddInput(old) {
                self.session.addInput(old)
            }
            self.configureConnections()
            self.session.commitConfiguration()

            if self.videoDevice === device {
                do {
                    try device.lockForConfiguration()
                    device.videoZoomFactor = 1
                    device.unlockForConfiguration()
                } catch {}
            }
        }
    }

    // MARK: - Zoom, focus, torch

    func setZoom(_ factor: CGFloat) {
        sessionQueue.async { [weak self] in
            guard let self = self, let device = self.videoDevice else { return }
            let maxZoom = min(5, device.activeFormat.videoMaxZoomFactor)
            let clamped = max(1, min(factor, maxZoom))
            do {
                try device.lockForConfiguration()
                device.videoZoomFactor = clamped
                device.unlockForConfiguration()
            } catch {}
        }
    }

    /// Focus and exposure at a point in the preview view.
    func focus(atViewPoint point: CGPoint, viewSize: CGSize) {
        guard viewSize.width > 1, viewSize.height > 1 else { return }
        let mirrored = positionValue.get() == .front
        // Width / height of the upright frame, with the preview shown aspect-fill.
        let frameAspect = max(0.2, frameAspectValue.get())
        let viewAspect = viewSize.width / viewSize.height

        var contentW = viewSize.width
        var contentH = viewSize.height
        if frameAspect > viewAspect {
            contentH = viewSize.height
            contentW = contentH * frameAspect
        } else {
            contentW = viewSize.width
            contentH = contentW / frameAspect
        }
        let originX = (viewSize.width - contentW) / 2
        let originY = (viewSize.height - contentH) / 2
        let u = min(max((point.x - originX) / contentW, 0), 1)
        let v = min(max((point.y - originY) / contentH, 0), 1)

        // Device coordinates are fixed in landscape (origin top-left with the
        // home button on the right).
        let devicePoint: CGPoint
        if mirrored {
            devicePoint = CGPoint(x: 1 - v, y: u)
        } else {
            devicePoint = CGPoint(x: 1 - v, y: 1 - u)
        }

        sessionQueue.async { [weak self] in
            guard let self = self, let device = self.videoDevice else { return }
            do {
                try device.lockForConfiguration()
                if device.isFocusPointOfInterestSupported, device.isFocusModeSupported(.autoFocus) {
                    device.focusPointOfInterest = devicePoint
                    device.focusMode = .autoFocus
                }
                if device.isExposurePointOfInterestSupported, device.isExposureModeSupported(.autoExpose) {
                    device.exposurePointOfInterest = devicePoint
                    device.exposureMode = .autoExpose
                }
                device.isSubjectAreaChangeMonitoringEnabled = true
                device.unlockForConfiguration()
            } catch {}
        }
    }

    func setTorch(_ on: Bool) {
        sessionQueue.async { [weak self] in
            guard let self = self, let device = self.videoDevice, device.hasTorch else { return }
            do {
                try device.lockForConfiguration()
                if on {
                    try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
                } else {
                    device.torchMode = .off
                }
                device.unlockForConfiguration()
            } catch {}
        }
    }

    // MARK: - Photo capture

    func capturePhoto(square: Bool, hdr: Bool) {
        let pending = PendingPhoto(filter: filterValue.get(), square: square, hdr: hdr)
        sessionQueue.async { [weak self] in
            guard let self = self, self.session.isRunning, let output = self.photoOutput else { return }

            let settings: AVCapturePhotoSettings
            if output.availablePhotoCodecTypes.contains(.jpeg) {
                settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
            } else {
                settings = AVCapturePhotoSettings()
            }

            let flash = self.flashModeValue.get()
            if let device = self.videoDevice, device.position == .back,
               output.supportedFlashModes.contains(flash) {
                settings.flashMode = flash
            }
            settings.photoQualityPrioritization = .quality

            self.pendingLock.lock()
            self.pendingPhotos[settings.uniqueID] = pending
            self.pendingLock.unlock()

            output.capturePhoto(with: settings, delegate: self)
        }
    }

    private func processPhoto(data: Data, pending: PendingPhoto) -> UIImage? {
        guard var image = CIImage(data: data, options: [.applyOrientationProperty: true]) else { return nil }
        image = FilterEngine.normalized(image)

        if pending.square {
            let side = min(image.extent.width, image.extent.height)
            let e = image.extent
            let crop = CGRect(x: e.midX - side / 2, y: e.midY - side / 2, width: side, height: side)
            image = FilterEngine.normalized(image.cropped(to: crop))
        }

        // Match the 8 MP output of the old cameras: 3264 x 2448 (4:3) or 2448 x 2448.
        let maxDim = max(image.extent.width, image.extent.height)
        let target: CGFloat = pending.square ? 2448 : 3264
        if maxDim > target + 0.5 {
            let scale = target / maxDim
            image = FilterEngine.normalized(image.transformed(by: CGAffineTransform(scaleX: scale, y: scale)))
        }

        let output = FilterEngine.apply(pending.filter, to: image, hdr: pending.hdr, includeGrain: true)
        return FilterEngine.render(output)
    }

    private func reportPhotoFailure(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.delegate?.cameraController(self, didFailWith: message, needsSettings: false)
        }
    }

    // MARK: - Video recording

    func startRecording() {
        let filter = filterValue.get()
        let hdr = hdrValue.get()
        sessionQueue.async { [weak self] in
            guard let self = self, let movie = self.movieOutput, !movie.isRecording else { return }
            self.pendingVideoFilter = filter
            self.pendingVideoHDR = hdr
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("digicam-\(UUID().uuidString).mov")
            movie.startRecording(to: url, recordingDelegate: self)
        }
    }

    func stopRecording() {
        sessionQueue.async { [weak self] in
            guard let self = self, let movie = self.movieOutput, movie.isRecording else { return }
            movie.stopRecording()
        }
    }

    private func exportVideo(sourceURL: URL, filter: CameraFilter, hdr: Bool, completion: @escaping (URL?) -> Void) {
        let asset = AVURLAsset(url: sourceURL)
        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            completion(nil)
            return
        }
        let composition = AVVideoComposition(asset: asset) { request in
            let output = FilterEngine.apply(filter, to: request.sourceImage, hdr: hdr, includeGrain: false)
            request.finish(with: output.cropped(to: request.sourceImage.extent), context: nil)
        }
        let outURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("digicam-\(UUID().uuidString).mp4")
        exporter.videoComposition = composition
        exporter.outputURL = outURL
        exporter.outputFileType = .mp4
        exporter.shouldOptimizeForNetworkUse = true
        exporter.exportAsynchronously {
            DispatchQueue.main.async {
                if exporter.status == .completed {
                    try? FileManager.default.removeItem(at: sourceURL)
                    completion(outURL)
                } else {
                    completion(nil)
                }
            }
        }
    }

    // MARK: - Snapshot for filter thumbnails

    /// A small, unfiltered, square copy of the current scene, used to build
    /// live filter thumbnails. Safe to call from the main thread.
    func previewSnapshot() -> CIImage? {
        latestSnapshot.get()
    }

    /// Renders a 180 px square copy of a live frame. The capture system reuses
    /// the pixel buffer as soon as the callback returns, so the copy is made now.
    private func updateSnapshot(from upright: CIImage) {
        let e = upright.extent
        guard e.width > 1, e.height > 1 else { return }
        let side = min(e.width, e.height)
        let crop = CGRect(x: e.midX - side / 2, y: e.midY - side / 2, width: side, height: side)
        let scale = 180 / side
        let small = FilterEngine.normalized(upright.cropped(to: crop)
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale)))
        if let cg = FilterEngine.context.createCGImage(small, from: small.extent.integral) {
            latestSnapshot.set(CIImage(cgImage: cg))
        }
    }
}

// MARK: - Live frames

extension CameraController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let upright = uprightImage(from: pixelBuffer)
        frameAspectValue.set(upright.extent.width / max(upright.extent.height, 1))
        let now = CFAbsoluteTimeGetCurrent()
        if now - lastSnapshotTime > 0.25 {
            lastSnapshotTime = now
            updateSnapshot(from: upright)
        }
        let preview = FilterEngine.previewSize(upright)
        let filtered = FilterEngine.apply(filterValue.get(), to: preview, hdr: false, includeGrain: false)
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.delegate?.cameraController(self, didOutput: filtered)
        }
    }

    /// Turns a sensor buffer upright and mirrors it for the front camera, so
    /// the preview shows a mirror image.
    private func uprightImage(from pixelBuffer: CVPixelBuffer) -> CIImage {
        let raw = CIImage(cvPixelBuffer: pixelBuffer)
        let w = CVPixelBufferGetWidth(pixelBuffer)
        let h = CVPixelBufferGetHeight(pixelBuffer)
        let isFront = positionValue.get() == .front
        let oriented: CIImage
        if w > h {
            // Sensor buffers arrive in landscape. Turn them to portrait.
            oriented = raw.oriented(isFront ? .leftMirrored : .right)
        } else {
            oriented = isFront ? raw.oriented(.upMirrored) : raw
        }
        return FilterEngine.normalized(oriented)
    }
}

// MARK: - Photo capture delegate

extension CameraController: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, willCapturePhotoFor resolvedSettings: AVCaptureResolvedPhotoSettings) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.delegate?.cameraControllerWillCapturePhoto(self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let id = photo.resolvedSettings.uniqueID
        pendingLock.lock()
        let pending = pendingPhotos.removeValue(forKey: id)
        pendingLock.unlock()

        if error != nil {
            reportPhotoFailure("The photo could not be taken. Try again.")
            return
        }
        guard let pending = pending, let data = photo.fileDataRepresentation() else {
            reportPhotoFailure("The photo could not be taken. Try again.")
            return
        }
        processingQueue.async { [weak self] in
            guard let self = self else { return }
            if let image = self.processPhoto(data: data, pending: pending) {
                DispatchQueue.main.async {
                    self.delegate?.cameraController(self, didCapture: image)
                }
            } else {
                self.reportPhotoFailure("The photo could not be processed. Try again.")
            }
        }
    }
}

// MARK: - Video recording delegate

extension CameraController: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.isRecordingValue.set(true)
            self.delegate?.cameraController(self, didChangeRecording: true)
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        let filter = pendingVideoFilter
        let hdr = pendingVideoHDR
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.isRecordingValue.set(false)
            self.delegate?.cameraController(self, didChangeRecording: false)
        }
        processingQueue.async { [weak self] in
            guard let self = self else { return }
            if let error = error {
                let nsError = error as NSError
                let finishedOK = (nsError.userInfo[AVErrorRecordingSuccessfullyFinishedKey as String] as? Bool) ?? false
                if !finishedOK {
                    DispatchQueue.main.async {
                        self.delegate?.cameraController(self, didFailWith: "The video could not be recorded.", needsSettings: false)
                    }
                    return
                }
            }
            self.exportVideo(sourceURL: outputFileURL, filter: filter, hdr: hdr) { url in
                DispatchQueue.main.async {
                    if let url = url {
                        self.delegate?.cameraController(self, didFinishVideoAt: url)
                    } else {
                        self.delegate?.cameraController(self, didFailWith: "The video could not be saved.", needsSettings: false)
                    }
                }
            }
        }
    }
}
