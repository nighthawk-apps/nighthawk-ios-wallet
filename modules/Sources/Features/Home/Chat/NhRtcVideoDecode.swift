//
//  NhRtcVideoDecode.swift
//  Home
//
//  Decodes the peer's H.264 video.
//

import BlackhawkRtc
import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation
import ImageIO
import VideoToolbox

/// One decoded picture of the peer.
public struct NhRemotePicture: @unchecked Sendable {
    public let pixels: CVPixelBuffer
    /// How to turn `pixels` for an upright picture: the peer's camera does not turn with the phone.
    public let orientation: CGImagePropertyOrientation
}

/// Decodes one call's video. Not thread-safe: use it on one queue.
final class NhVideoDecoder: @unchecked Sendable {
    private let show: @Sendable (NhRemotePicture) -> Void
    private(set) var format: CMVideoFormatDescription?
    private var parameterSets: [Data] = []
    private var session: VTDecompressionSession?

    init(show: @escaping @Sendable (NhRemotePicture) -> Void) {
        self.show = show
    }

    func decode(_ frame: RtcVideoFrame) {
        let nals = NhH264.splitAnnexB(frame.payload)
        useParameterSets(nals.filter { NhH264.isParameterSet($0) })
        let picture = nals.filter { !NhH264.isParameterSet($0) }
        guard !picture.isEmpty, let format, let session = sessionFor(format),
              let sampleBuffer = Self.sampleBuffer(NhH264.lengthPrefixed(picture), format: format, timestampUs: frame.timestampUs) else {
            return
        }
        let orientation = frame.rotation.orientation
        let status = VTDecompressionSessionDecodeFrame(
            session,
            sampleBuffer: sampleBuffer,
            flags: [],
            infoFlagsOut: nil
        ) { [show] status, _, pixels, _, _ in
            guard status == noErr, let pixels else { return }
            show(NhRemotePicture(pixels: pixels, orientation: orientation))
        }
        if status == kVTInvalidSessionErr {
            // iOS takes the decoder away in the background. The next keyframe starts a new one.
            stop()
        }
    }

    func stop() {
        parameterSets = []
        format = nil
        closeSession()
    }

    private func useParameterSets(_ sets: [Data]) {
        guard sets.count >= 2, sets != parameterSets else { return }
        parameterSets = sets
        format = Self.makeFormat(sets)
    }

    private func sessionFor(_ format: CMVideoFormatDescription) -> VTDecompressionSession? {
        if let session {
            if VTDecompressionSessionCanAcceptFormatDescription(session, formatDescription: format) { return session }
            closeSession()
        }
        VTDecompressionSessionCreate(
            allocator: nil,
            formatDescription: format,
            decoderSpecification: nil,
            imageBufferAttributes: [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA] as CFDictionary,
            outputCallback: nil,
            decompressionSessionOut: &session
        )
        return session
    }

    private func closeSession() {
        guard let session else { return }
        self.session = nil
        VTDecompressionSessionWaitForAsynchronousFrames(session)
        VTDecompressionSessionInvalidate(session)
    }

    private static func makeFormat(_ sets: [Data]) -> CMVideoFormatDescription? {
        let bytes = sets.map { [UInt8]($0) }
        var format: CMVideoFormatDescription?
        withPointers(to: bytes) { pointers in
            _ = CMVideoFormatDescriptionCreateFromH264ParameterSets(
                allocator: nil,
                parameterSetCount: pointers.count,
                parameterSetPointers: pointers,
                parameterSetSizes: bytes.map(\.count),
                nalUnitHeaderLength: Int32(NhH264.lengthSize),
                formatDescriptionOut: &format
            )
        }
        return format
    }

    /// Calls `body` while every array in `arrays` stays in place.
    private static func withPointers(
        to arrays: [[UInt8]],
        collected: [UnsafePointer<UInt8>] = [],
        _ body: ([UnsafePointer<UInt8>]) -> Void
    ) {
        guard let first = arrays.first else {
            body(collected)
            return
        }
        first.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return }
            withPointers(to: Array(arrays.dropFirst()), collected: collected + [base], body)
        }
    }

    private static func sampleBuffer(_ data: Data, format: CMVideoFormatDescription, timestampUs: UInt64) -> CMSampleBuffer? {
        guard let block = try? CMBlockBuffer(length: data.count, flags: .assureMemoryNow),
              (try? data.withUnsafeBytes { try block.replaceDataBytes(with: $0) }) != nil else {
            return nil
        }
        let time = CMTime(value: CMTimeValue(clamping: timestampUs), timescale: 1_000_000)
        let timing = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: time, decodeTimeStamp: .invalid)
        return try? CMSampleBuffer(
            dataBuffer: block,
            formatDescription: format,
            numSamples: 1,
            sampleTimings: [timing],
            sampleSizes: [data.count]
        )
    }
}

extension RtcVideoRotation {
    /// The same clockwise turn, as an image orientation.
    var orientation: CGImagePropertyOrientation {
        switch self {
        case .deg0: return .up
        case .deg90: return .right
        case .deg180: return .down
        case .deg270: return .left
        }
    }
}

/// The two ways H.264 units are strung together: start codes (Annex B) and length prefixes (VideoToolbox).
enum NhH264 {
    static let lengthSize = 4
    private static let startCode = Data([0, 0, 0, 1])

    /// The sequence and picture parameter sets, which describe the video.
    static func isParameterSet(_ nal: Data) -> Bool {
        guard let first = nal.first else { return false }
        return [7, 8].contains(first & 0x1F)
    }

    static func annexB(_ nals: [Data]) -> Data {
        nals.reduce(into: Data()) { $0 += startCode + $1 }
    }

    static func lengthPrefixed(_ nals: [Data]) -> Data {
        nals.reduce(into: Data()) { out, nal in
            withUnsafeBytes(of: UInt32(nal.count).bigEndian) { out.append(contentsOf: $0) }
            out.append(nal)
        }
    }

    static func splitAnnexB(_ data: Data) -> [Data] {
        let bytes = [UInt8](data)
        var nals: [Data] = []
        var start: Int?
        var index = 0
        while index + 2 < bytes.count {
            guard bytes[index] == 0, bytes[index + 1] == 0, bytes[index + 2] == 1 else {
                index += 1
                continue
            }
            if let start {
                // The zero of a four-byte start code belongs to the code, not to the unit before it.
                let end = index > start && bytes[index - 1] == 0 ? index - 1 : index
                nals.append(Data(bytes[start..<end]))
            }
            index += 3
            start = index
        }
        if let start {
            nals.append(Data(bytes[start...]))
        }
        return nals.filter { !$0.isEmpty }
    }

    static func splitLengthPrefixed(_ data: Data) -> [Data] {
        var nals: [Data] = []
        var rest = data[...]
        while rest.count > lengthSize {
            let length = rest.prefix(lengthSize).reduce(0) { $0 << 8 | Int($1) }
            rest = rest.dropFirst(lengthSize)
            guard length > 0, length <= rest.count else { break }
            nals.append(Data(rest.prefix(length)))
            rest = rest.dropFirst(length)
        }
        return nals
    }
}
