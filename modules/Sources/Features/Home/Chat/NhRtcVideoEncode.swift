//
//  NhRtcMediaController.swift
//  Home
//
//  Live 1:1 WebRTC audio + video controller backed by the isolated
//  BlackhawkRtc.xcframework (str0m + pure-Rust Opus + VideoToolbox + AVAudioEngine).
//

import AVFoundation
import BlackhawkRtc
import CoreMedia
import CoreVideo
import Foundation
import UIKit
import VideoToolbox

extension NhRtcMediaController {
    // MARK: - VideoToolbox H.264 Bridge

    func ensureCompressionSession(width: Int32, height: Int32, engine: CallEngine) {
        lock.lock()
        let already = compressionSession != nil
        lock.unlock()
        if already { return }
        engineBox.store(engine)
        let refcon = Unmanaged.passUnretained(engineBox).toOpaque()
        var session: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: nil,
            width: width,
            height: height,
            codecType: kCMVideoCodecType_H264,
            encoderSpecification: nil,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: { outputCallbackRefCon, _, status, _, sampleBuffer in
                guard status == noErr,
                      let refcon = outputCallbackRefCon,
                      let sampleBuffer else { return }
                let box = Unmanaged<RtcEngineBox>.fromOpaque(refcon).takeUnretainedValue()
                guard let eng = box.current() else { return }
                NhRtcMediaController.forwardCompressedSampleBuffer(sampleBuffer, to: eng)
            },
            refcon: refcon,
            compressionSessionOut: &session
        )
        guard status == noErr, let session else { return }
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_H264_Baseline_AutoLevel)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: 30 as CFNumber)
        VTSessionSetProperty(session, key: kVTCompressionPropertyKey_AverageBitRate, value: 450_000 as CFNumber)
        VTCompressionSessionPrepareToEncodeFrames(session)
        lock.lock()
        if compressionSession == nil {
            compressionSession = session
            lock.unlock()
        } else {
            lock.unlock()
            VTCompressionSessionInvalidate(session)
        }
    }

    static func forwardCompressedSampleBuffer(_ sampleBuffer: CMSampleBuffer, to engine: CallEngine) {
        guard let dataBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }
        var annexB = Data()
        let startCode = Data([0, 0, 0, 1])

        let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[CFString: Any]]
        let isKeyframe = !(attachments?.first?[kCMSampleAttachmentKey_NotSync] as? Bool ?? false)

        if isKeyframe, let fmt = CMSampleBufferGetFormatDescription(sampleBuffer) {
            var spsPtr: UnsafePointer<UInt8>?
            var spsLen = 0
            var ppsPtr: UnsafePointer<UInt8>?
            var ppsLen = 0
            let spsStatus = CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
                fmt,
                parameterSetIndex: 0,
                parameterSetPointerOut: &spsPtr,
                parameterSetSizeOut: &spsLen,
                parameterSetCountOut: nil,
                nalUnitHeaderLengthOut: nil
            )
            if spsStatus == noErr, let spsPtr {
                annexB.append(startCode)
                annexB.append(spsPtr, count: spsLen)
            }
            let ppsStatus = CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
                fmt,
                parameterSetIndex: 1,
                parameterSetPointerOut: &ppsPtr,
                parameterSetSizeOut: &ppsLen,
                parameterSetCountOut: nil,
                nalUnitHeaderLengthOut: nil
            )
            if ppsStatus == noErr, let ppsPtr {
                annexB.append(startCode)
                annexB.append(ppsPtr, count: ppsLen)
            }
        }

        var totalLen = 0
        var ptr: UnsafeMutablePointer<Int8>?
        guard CMBlockBufferGetDataPointer(dataBuffer, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &totalLen, dataPointerOut: &ptr) == noErr,
              let ptr else { return }
        var offset = 0
        while offset + 4 <= totalLen {
            var nalLenBE: UInt32 = 0
            memcpy(&nalLenBE, ptr.advanced(by: offset), 4)
            let nalLen = Int(CFSwapInt32BigToHost(nalLenBE))
            offset += 4
            guard nalLen > 0, offset + nalLen <= totalLen else { break }
            annexB.append(startCode)
            annexB.append(UnsafeBufferPointer(start: UnsafeRawPointer(ptr.advanced(by: offset)).assumingMemoryBound(to: UInt8.self), count: nalLen))
            offset += nalLen
        }
        guard !annexB.isEmpty else { return }
        let pts = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let ts90k = pts.isValid ? UInt32(max(0, CMTimeConvertScale(pts, timescale: 90_000, method: .default).value)) : 0
        try? engine.pushEncodedVideo(
            frame: RtcVideoFrame(
                codec: .h264,
                keyframe: isKeyframe,
                timestamp90khz: ts90k,
                payload: annexB
            )
        )
    }

    func startVideoDecodeLoopIfNeeded() {
        lock.lock()
        if videoDecodeTimer != nil {
            lock.unlock()
            return
        }
        let timer = DispatchSource.makeTimerSource(queue: videoDecodeQueue)
        timer.schedule(deadline: .now() + .milliseconds(16), repeating: .milliseconds(16))
        timer.setEventHandler { [weak self] in
            self?.pumpVideoDecode()
        }
        videoDecodeTimer = timer
        lock.unlock()
        timer.resume()
    }

    func startCameraCaptureIfAuthorized() {
        #if os(iOS)
        guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else { return }
        if resumeExistingCapture() { return }
        captureQueue.async { [weak self] in
            self?.installFrontCamera()
        }
        #endif
    }

    func resumeExistingCapture() -> Bool {
        lock.lock()
        if let existing = captureSession {
            lock.unlock()
            captureQueue.async {
                if !existing.isRunning {
                    existing.startRunning()
                }
            }
            return true
        }
        lock.unlock()
        return false
    }

    func installFrontCamera() {
        lock.lock()
        let ready = engine != nil && activeVideo && captureSession == nil
        lock.unlock()
        guard ready else { return }
        guard let built = makeFrontCameraSession() else { return }
        guard storeRunningCamera(built.session, owner: built.owner) else { return }
        built.session.startRunning()
    }

    func makeFrontCameraSession() -> (session: AVCaptureSession, owner: CameraCaptureDelegate)? {
        let session = AVCaptureSession()
        session.beginConfiguration()
        applyCapturePreset(session)
        enableMultitaskingCameraAccess(session)
        guard let owner = addFrontCameraIO(to: session) else {
            session.commitConfiguration()
            return nil
        }
        session.commitConfiguration()
        return (session, owner)
    }

    func applyCapturePreset(_ session: AVCaptureSession) {
        if session.canSetSessionPreset(.vga640x480) {
            session.sessionPreset = .vga640x480
        } else if session.canSetSessionPreset(.low) {
            session.sessionPreset = .low
        }
    }

    func enableMultitaskingCameraAccess(_ session: AVCaptureSession) {
        if #available(iOS 16.0, *), session.isMultitaskingCameraAccessSupported {
            session.isMultitaskingCameraAccessEnabled = true
        }
    }

    func addFrontCameraIO(to session: AVCaptureSession) -> CameraCaptureDelegate? {
        let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
            ?? AVCaptureDevice.default(for: .video)
        guard let device,
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            return nil
        }
        session.addInput(input)
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        ]
        let delegate = CameraCaptureDelegate(owner: self)
        output.setSampleBufferDelegate(delegate, queue: captureQueue)
        guard session.canAddOutput(output) else { return nil }
        session.addOutput(output)
        if let conn = output.connection(with: .video), conn.isVideoMirroringSupported {
            conn.isVideoMirrored = true
        }
        return delegate
    }

    func storeRunningCamera(_ session: AVCaptureSession, owner: CameraCaptureDelegate) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard engine != nil, activeVideo else { return false }
        captureSession = session
        cameraOutputOwner = owner
        return true
    }

    func stopCameraCapture() {
        lock.lock()
        let session = captureSession
        captureSession = nil
        cameraOutputOwner = nil
        lock.unlock()
        guard let session else { return }
        let halt = {
            if session.isRunning {
                session.stopRunning()
            }
        }
        if DispatchQueue.getSpecific(key: Self.captureQueueToken) != nil {
            halt()
        } else {
            captureQueue.sync(execute: halt)
        }
    }
}
