//
//  NhRtcVideoEncode.swift
//  Home
//
//  The camera of a call and its H.264 encoder.
//

import AVFoundation
import BlackhawkRtc
import CoreMedia
import CoreVideo
import Foundation
import VideoToolbox

/// The video of one call: our camera on its way out, the peer's pictures on their way in.
final class NhCallVideo: @unchecked Sendable {
    private static let receiveInterval = DispatchTimeInterval.milliseconds(20)

    private let encoder: NhVideoEncoder
    private let camera: NhCallCamera
    private let decoder: NhVideoDecoder
    private let pop: @Sendable () -> RtcVideoFrame?
    private let receiveQueue = DispatchQueue(label: "com.nighthawkapps.rtc.videodecode", qos: .userInitiated)
    private var receiveTimer: DispatchSourceTimer?

    init(
        push: @escaping @Sendable (RtcVideoFrame) -> Void,
        pop: @escaping @Sendable () -> RtcVideoFrame?,
        show: @escaping @Sendable (NhRemotePicture) -> Void,
        preview: @escaping @Sendable (AVCaptureSession?) -> Void
    ) {
        let encoder = NhVideoEncoder(emit: push)
        self.encoder = encoder
        self.pop = pop
        camera = NhCallCamera(picture: encoder.encode, preview: preview)
        decoder = NhVideoDecoder(show: show)
    }

    func start(cameraOn: Bool) {
        setCameraOn(cameraOn)
        let timer = DispatchSource.makeTimerSource(queue: receiveQueue)
        timer.schedule(deadline: .now(), repeating: Self.receiveInterval)
        timer.setEventHandler { [pop, decoder] in
            while let frame = pop() {
                decoder.decode(frame)
            }
        }
        receiveTimer = timer
        timer.resume()
    }

    func setCameraOn(_ isOn: Bool) {
        if isOn {
            camera.start()
        } else {
            camera.stop()
        }
    }

    func tuneEncoder(bitrate: Int, keyframeWanted: Bool) {
        encoder.tune(bitrate: bitrate, keyframeWanted: keyframeWanted)
    }

    /// Returns when the camera is off and nothing is being encoded or decoded.
    func stop() {
        camera.stop()
        encoder.stop()
        receiveTimer?.cancel()
        receiveQueue.sync { decoder.stop() }
    }
}

/// Encodes camera pictures at the bitrate the call engine asks for.
final class NhVideoEncoder: @unchecked Sendable {
    static let framesPerSecond: Int32 = 15
    private static let secondsBetweenKeyframes = 2

    private let emit: @Sendable (RtcVideoFrame) -> Void
    private let lock = NSLock()
    private var session: VTCompressionSession?
    private var width: Int32 = 0
    private var height: Int32 = 0
    private var bitrate = 400_000
    private var keyframeWanted = false

    init(emit: @escaping @Sendable (RtcVideoFrame) -> Void) {
        self.emit = emit
    }

    /// `rotation` is the clockwise turn that puts `picture` upright.
    @Sendable
    func encode(_ picture: CVPixelBuffer, at time: CMTime, rotation: RtcVideoRotation) {
        lock.lock()
        defer { lock.unlock() }
        guard let session = sessionFor(picture) else { return }
        let options = keyframeWanted ? [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary : nil
        let status = VTCompressionSessionEncodeFrame(
            session,
            imageBuffer: picture,
            presentationTimeStamp: time,
            duration: CMTime(value: 1, timescale: Self.framesPerSecond),
            frameProperties: options,
            infoFlagsOut: nil
        ) { [emit] status, _, sampleBuffer in
            guard status == noErr, let sampleBuffer, let frame = Self.frame(from: sampleBuffer, rotation: rotation) else { return }
            emit(frame)
        }
        if status == noErr {
            keyframeWanted = false
        } else {
            // iOS takes the encoder away in the background. The next picture gets a new one.
            invalidate()
        }
    }

    func tune(bitrate: Int, keyframeWanted: Bool) {
        lock.lock()
        defer { lock.unlock() }
        self.keyframeWanted = self.keyframeWanted || keyframeWanted
        guard bitrate > 0, bitrate != self.bitrate else { return }
        self.bitrate = bitrate
        if let session {
            VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AverageBitRate, value: bitrate as CFNumber)
        }
    }

    func stop() {
        lock.lock()
        defer { lock.unlock() }
        invalidate()
    }

    private func sessionFor(_ picture: CVPixelBuffer) -> VTCompressionSession? {
        let newWidth = Int32(CVPixelBufferGetWidth(picture))
        let newHeight = Int32(CVPixelBufferGetHeight(picture))
        if let session, newWidth == width, newHeight == height { return session }
        invalidate()
        var created: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: nil,
            width: newWidth,
            height: newHeight,
            codecType: kCMVideoCodecType_H264,
            encoderSpecification: nil,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: nil,
            refcon: nil,
            compressionSessionOut: &created
        )
        guard status == noErr, let created else { return nil }
        let settings: [CFString: Any] = [
            kVTCompressionPropertyKey_RealTime: true,
            kVTCompressionPropertyKey_AllowFrameReordering: false,
            kVTCompressionPropertyKey_ProfileLevel: kVTProfileLevel_H264_Baseline_AutoLevel,
            kVTCompressionPropertyKey_ExpectedFrameRate: Self.framesPerSecond,
            kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration: Self.secondsBetweenKeyframes,
            kVTCompressionPropertyKey_AverageBitRate: bitrate
        ]
        VTSessionSetProperties(created, propertyDictionary: settings as CFDictionary)
        session = created
        width = newWidth
        height = newHeight
        return created
    }

    private func invalidate() {
        guard let session else { return }
        self.session = nil
        VTCompressionSessionInvalidate(session)
    }

    /// The engine wants Annex B, with the parameter sets in front of every keyframe.
    static func frame(from sampleBuffer: CMSampleBuffer, rotation: RtcVideoRotation) -> RtcVideoFrame? {
        guard let block = CMSampleBufferGetDataBuffer(sampleBuffer), let encoded = try? block.dataBytes() else { return nil }
        let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[CFString: Any]]
        let isKeyframe = attachments?.first?[kCMSampleAttachmentKey_NotSync] as? Bool != true
        var nals: [Data] = []
        if isKeyframe, let format = CMSampleBufferGetFormatDescription(sampleBuffer) {
            nals = [0, 1].compactMap { parameterSet($0, of: format) }
        }
        nals += NhH264.splitLengthPrefixed(encoded)
        guard !nals.isEmpty else { return nil }
        let time = CMTimeConvertScale(CMSampleBufferGetPresentationTimeStamp(sampleBuffer), timescale: 1_000_000, method: .default)
        return RtcVideoFrame(
            keyframe: isKeyframe,
            timestampUs: time.isValid ? UInt64(max(0, time.value)) : 0,
            rotation: rotation,
            payload: NhH264.annexB(nals)
        )
    }

    private static func parameterSet(_ index: Int, of format: CMFormatDescription) -> Data? {
        var bytes: UnsafePointer<UInt8>?
        var count = 0
        let status = CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
            format,
            parameterSetIndex: index,
            parameterSetPointerOut: &bytes,
            parameterSetSizeOut: &count,
            parameterSetCountOut: nil,
            nalUnitHeaderLengthOut: nil
        )
        guard status == noErr, let bytes else { return nil }
        return Data(bytes: bytes, count: count)
    }
}

/// The front camera during a call.
final class NhCallCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    typealias PictureHandler = @Sendable (_ picture: CVPixelBuffer, _ time: CMTime, _ rotation: RtcVideoRotation) -> Void

    private let picture: PictureHandler
    private let preview: @Sendable (AVCaptureSession?) -> Void
    private let queue = DispatchQueue(label: "com.nighthawkapps.rtc.camera", qos: .userInitiated)
    private var session: AVCaptureSession?
    /// Knows how the phone is held.
    private var horizon: AVCaptureDevice.RotationCoordinator?

    init(picture: @escaping PictureHandler, preview: @escaping @Sendable (AVCaptureSession?) -> Void) {
        self.picture = picture
        self.preview = preview
    }

    func start() {
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
        queue.async { [self] in
            guard session == nil else { return }
            session = makeSession()
            session?.startRunning()
            preview(session)
        }
    }

    /// Returns when the camera is off.
    func stop() {
        queue.sync {
            guard let session else { return }
            self.session = nil
            horizon = nil
            preview(nil)
            session.stopRunning()
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard session != nil, let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let rotation = RtcVideoRotation(degrees: horizon?.videoRotationAngleForHorizonLevelCapture ?? 0)
        picture(pixels, CMSampleBufferGetPresentationTimeStamp(sampleBuffer), rotation)
    }

    private func makeSession() -> AVCaptureSession? {
        let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            ?? AVCaptureDevice.default(for: .video)
        guard let device, let input = try? AVCaptureDeviceInput(device: device) else { return nil }
        let session = AVCaptureSession()
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        let output = AVCaptureVideoDataOutput()
        guard session.canAddInput(input), session.canAddOutput(output) else { return nil }
        session.addInput(input)
        session.addOutput(output)
        session.sessionPreset = session.canSetSessionPreset(.vga640x480) ? .vga640x480 : .low
        if session.isMultitaskingCameraAccessSupported {
            session.isMultitaskingCameraAccessEnabled = true
        }
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        ]
        output.setSampleBufferDelegate(self, queue: queue)
        limitFrameRate(of: device)
        horizon = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        return session
    }

    private func limitFrameRate(of device: AVCaptureDevice) {
        let rate = Double(NhVideoEncoder.framesPerSecond)
        let isSupported = device.activeFormat.videoSupportedFrameRateRanges.contains { ($0.minFrameRate...$0.maxFrameRate).contains(rate) }
        guard isSupported, (try? device.lockForConfiguration()) != nil else { return }
        device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: NhVideoEncoder.framesPerSecond)
        device.unlockForConfiguration()
    }
}

extension RtcVideoRotation {
    /// The nearest quarter turn.
    init(degrees: CGFloat) {
        let quarters = Int((degrees / 90).rounded()) % 4
        switch quarters < 0 ? quarters + 4 : quarters {
        case 1: self = .deg90
        case 2: self = .deg180
        case 3: self = .deg270
        default: self = .deg0
        }
    }
}
