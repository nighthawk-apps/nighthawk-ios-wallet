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
    func pumpVideoDecode() {
        lock.lock()
        let eng = engine
        lock.unlock()
        guard let frame = eng?.popEncodedVideo(), frame.codec == .h264 else { return }
        let avccData = ingestParameterSets(splitAnnexB(frame.payload))
        ensureH264FormatDescription()
        guard !avccData.isEmpty, formatDescription != nil else { return }
        ensureDecompressionSession()
        guard let sess = decompressionSession, let fmt = formatDescription else { return }
        decodeAvccSample(session: sess, avccData: avccData, format: fmt, timestamp90khz: frame.timestamp90khz)
    }

    func ingestParameterSets(_ nals: [Data]) -> Data {
        var avccData = Data()
        for nal in nals {
            guard let first = nal.first else { continue }
            let nalType = first & 0x1F
            if nalType == 7 {
                if cachedSps != nal {
                    cachedSps = nal
                    formatDescription = nil
                }
            } else if nalType == 8 {
                if cachedPps != nal {
                    cachedPps = nal
                    formatDescription = nil
                }
            } else {
                appendAvccLengthPrefixed(&avccData, nal)
            }
        }
        return avccData
    }

    func appendAvccLengthPrefixed(_ avccData: inout Data, _ nal: Data) {
        var lenBE = CFSwapInt32HostToBig(UInt32(nal.count))
        withUnsafeBytes(of: &lenBE) { avccData.append(contentsOf: $0) }
        avccData.append(nal)
    }

    func ensureH264FormatDescription() {
        guard formatDescription == nil, let sps = cachedSps, let pps = cachedPps else { return }
        sps.withUnsafeBytes { spsBuf in
            pps.withUnsafeBytes { ppsBuf in
                installH264Format(spsBuf: spsBuf, spsCount: sps.count, ppsBuf: ppsBuf, ppsCount: pps.count)
            }
        }
    }

    func installH264Format(spsBuf: UnsafeRawBufferPointer, spsCount: Int, ppsBuf: UnsafeRawBufferPointer, ppsCount: Int) {
        guard let spsBase = spsBuf.bindMemory(to: UInt8.self).baseAddress,
              let ppsBase = ppsBuf.bindMemory(to: UInt8.self).baseAddress else { return }
        let ptrs = [spsBase, ppsBase]
        let sizes = [spsCount, ppsCount]
        var fmt: CMVideoFormatDescription?
        if CMVideoFormatDescriptionCreateFromH264ParameterSets(
            allocator: nil,
            parameterSetCount: 2,
            parameterSetPointers: ptrs,
            parameterSetSizes: sizes,
            nalUnitHeaderLength: 4,
            formatDescriptionOut: &fmt
        ) == noErr {
            formatDescription = fmt
        }
    }

    func ensureDecompressionSession() {
        guard let fmt = formatDescription else { return }
        if let existing = decompressionSession {
            if VTDecompressionSessionCanAcceptFormatDescription(existing, formatDescription: fmt) {
                return
            }
            decompressionSession = nil
            VTDecompressionSessionWaitForAsynchronousFrames(existing)
            VTDecompressionSessionInvalidate(existing)
        }
        var sess: VTDecompressionSession?
        let attrs: [CFString: Any] = [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA
        ]
        var callbackRecord = VTDecompressionOutputCallbackRecord(
            decompressionOutputCallback: { refcon, _, status, _, imageBuffer, _, _ in
                guard status == noErr, let refcon, let imageBuffer else { return }
                let box = Unmanaged<RtcDecodeOwnerBox>.fromOpaque(refcon).takeUnretainedValue()
                box.owner?.onRemoteDecodedFrame?(imageBuffer)
            },
            decompressionOutputRefCon: Unmanaged.passUnretained(decodeOwnerBox).toOpaque()
        )
        if VTDecompressionSessionCreate(
            allocator: nil,
            formatDescription: fmt,
            decoderSpecification: nil,
            imageBufferAttributes: attrs as CFDictionary,
            outputCallback: &callbackRecord,
            decompressionSessionOut: &sess
        ) == noErr {
            decompressionSession = sess
        }
    }

    func decodeAvccSample(
        session: VTDecompressionSession,
        avccData: Data,
        format: CMFormatDescription,
        timestamp90khz: UInt32
    ) {
        var blockBuf: CMBlockBuffer?
        let count = avccData.count
        guard CMBlockBufferCreateWithMemoryBlock(
            allocator: nil,
            memoryBlock: nil,
            blockLength: count,
            blockAllocator: nil,
            customBlockSource: nil,
            offsetToData: 0,
            dataLength: count,
            flags: 0,
            blockBufferOut: &blockBuf
        ) == noErr, let blockBuf else { return }
        avccData.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            CMBlockBufferReplaceDataBytes(
                with: base,
                blockBuffer: blockBuf,
                offsetIntoDestination: 0,
                dataLength: count
            )
        }
        var sampleBuf: CMSampleBuffer?
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: 15),
            presentationTimeStamp: CMTime(value: CMTimeValue(timestamp90khz), timescale: 90_000),
            decodeTimeStamp: .invalid
        )
        var size = count
        guard CMSampleBufferCreateReady(
            allocator: nil,
            dataBuffer: blockBuf,
            formatDescription: format,
            sampleCount: 1,
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleSizeEntryCount: 1,
            sampleSizeArray: &size,
            sampleBufferOut: &sampleBuf
        ) == noErr, let sampleBuf else { return }
        VTDecompressionSessionDecodeFrame(
            session,
            sampleBuffer: sampleBuf,
            flags: [._EnableAsynchronousDecompression],
            frameRefcon: nil,
            infoFlagsOut: nil
        )
    }

    func splitAnnexB(_ data: Data) -> [Data] {
        var starts: [(Int, Int)] = []
        let bytes = [UInt8](data)
        var i = 0
        while i + 3 <= bytes.count {
            if i + 4 <= bytes.count && bytes[i] == 0 && bytes[i + 1] == 0 && bytes[i + 2] == 0 && bytes[i + 3] == 1 {
                starts.append((i, 4))
                i += 4
            } else if bytes[i] == 0 && bytes[i + 1] == 0 && bytes[i + 2] == 1 {
                starts.append((i, 3))
                i += 3
            } else {
                i += 1
            }
        }
        guard !starts.isEmpty else { return data.isEmpty ? [] : [data] }
        var out: [Data] = []
        for idx in 0..<starts.count {
            let start = starts[idx].0 + starts[idx].1
            let end = idx + 1 < starts.count ? starts[idx + 1].0 : bytes.count
            if start < end {
                out.append(Data(bytes[start..<end]))
            }
        }
        return out
    }

    /// Stops the decode timer, then waits for any decode already on `videoDecodeQueue`
    /// before the sessions are taken and invalidated. A pump holds its own reference to
    /// the decompression session, so invalidating first could tear it down mid-decode.
    func stopVideoToolbox() {
        lock.lock()
        let vTimer = videoDecodeTimer
        videoDecodeTimer = nil
        lock.unlock()
        vTimer?.cancel()
        if DispatchQueue.getSpecific(key: Self.videoDecodeQueueToken) == nil {
            videoDecodeQueue.sync {}
        }
        lock.lock()
        let comp = compressionSession
        let decomp = decompressionSession
        compressionSession = nil
        decompressionSession = nil
        formatDescription = nil
        cachedSps = nil
        cachedPps = nil
        lock.unlock()
        if let comp {
            VTCompressionSessionCompleteFrames(comp, untilPresentationTimeStamp: .invalid)
            VTCompressionSessionInvalidate(comp)
        }
        if let decomp {
            VTDecompressionSessionWaitForAsynchronousFrames(decomp)
            VTDecompressionSessionInvalidate(decomp)
        }
    }
}
