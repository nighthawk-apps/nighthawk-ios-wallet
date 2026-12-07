import AVFoundation
import ComposableArchitecture
import Foundation

extension SubsonicClient: DependencyKey {
    public static let liveValue = Self(
        play: { filename in
            SoundEffectPlayer.shared.play(filename: filename)
        }
    )
}

/// Kenney Interface Sounds, CC0. Chat is glass, connect and send are confirmations, receive is switch 003.
/// Audio rings use question 002; video rings use glass 004.
public enum NighthawkSound: String {
    case chat = "sound_chat"
    case connected = "sound_connected"
    case sent = "sound_sent"
    case receive = "sound_receive"
    case ringAudio = "sound_ring_audio"
    case ringVideo = "sound_ring_video"

    public var filename: String { rawValue + ".wav" }
}

public enum NighthawkSounds {
    public static let enabledKey = "nighthawk.soundsEnabled"

    /// Missing key means on.
    public static var isEnabled: Bool {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: enabledKey) != nil else { return true }
        return defaults.bool(forKey: enabledKey)
    }

    public static func play(_ sound: NighthawkSound) {
        guard isEnabled else { return }
        SoundEffectPlayer.shared.play(filename: sound.filename)
    }

    public static var isRinging: Bool {
        SoundEffectPlayer.shared.isRinging
    }

    public static var ringingVideo: Bool? {
        SoundEffectPlayer.shared.ringingVideo
    }

    /// Loops a Kenney ring while a call is outgoing or incoming.
    public static func ring(video: Bool) {
        guard isEnabled else {
            SoundEffectPlayer.shared.stopRing()
            return
        }
        let sound: NighthawkSound = video ? .ringVideo : .ringAudio
        SoundEffectPlayer.shared.playLooping(filename: sound.filename, video: video)
    }

    public static func stopRing() {
        SoundEffectPlayer.shared.stopRing()
    }
}

/// One-shot and looping playback. Replaces the Subsonic package.
private final class SoundEffectPlayer: @unchecked Sendable {
    static let shared = SoundEffectPlayer()
    private let lock = NSLock()
    private var player: AVAudioPlayer?
    private var ringer: AVAudioPlayer?
    private var ringName: String?
    private var activeRingVideo: Bool?

    var isRinging: Bool {
        lock.lock()
        defer { lock.unlock() }
        return activeRingVideo != nil
    }

    var ringingVideo: Bool? {
        lock.lock()
        defer { lock.unlock() }
        return activeRingVideo
    }

    func play(filename: String) {
        let nsFilename = filename as NSString
        let name = nsFilename.deletingPathExtension
        let ext = nsFilename.pathExtension.isEmpty ? "mp3" : nsFilename.pathExtension
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else { return }
        lock.lock()
        defer { lock.unlock() }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }

    func playLooping(filename: String, video: Bool) {
        lock.lock()
        if ringName == filename, activeRingVideo == video, ringer?.isPlaying == true {
            lock.unlock()
            return
        }
        ringer?.stop()
        ringer = nil
        ringName = filename
        activeRingVideo = video

        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        if session.category != .playAndRecord {
            // Incoming ring uses playback so it keeps sounding with the screen locked,
            // same as a working call app. Lock-screen text stays generic (no peer name).
            try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try? session.setActive(true)
        }
        #endif

        let nsFilename = filename as NSString
        let name = nsFilename.deletingPathExtension
        let ext = nsFilename.pathExtension.isEmpty ? "mp3" : nsFilename.pathExtension
        if let url = Bundle.main.url(forResource: name, withExtension: ext),
           let nextRinger = try? AVAudioPlayer(contentsOf: url) {
            nextRinger.numberOfLoops = -1
            nextRinger.play()
            ringer = nextRinger
        }
        lock.unlock()
    }

    func stopRing() {
        lock.lock()
        ringer?.stop()
        ringer = nil
        ringName = nil
        activeRingVideo = nil
        lock.unlock()
    }
}
