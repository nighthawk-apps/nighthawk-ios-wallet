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

    /// Loops a Kenney ring while a call is outgoing or incoming.
    public static func ring(video: Bool) {
        guard isEnabled else { return }
        let sound: NighthawkSound = video ? .ringVideo : .ringAudio
        SoundEffectPlayer.shared.playLooping(filename: sound.filename)
    }

    public static func stopRing() {
        SoundEffectPlayer.shared.stopRing()
    }
}

/// One-shot playback. Replaces the Subsonic package.
private final class SoundEffectPlayer {
    static let shared = SoundEffectPlayer()
    private var player: AVAudioPlayer?
    private var ringer: AVAudioPlayer?
    private var ringName: String?

    func play(filename: String) {
        let nsFilename = filename as NSString
        let name = nsFilename.deletingPathExtension
        let ext = nsFilename.pathExtension.isEmpty ? "mp3" : nsFilename.pathExtension
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else { return }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }

    func playLooping(filename: String) {
        if ringName == filename, ringer?.isPlaying == true { return }
        stopRing()
        let nsFilename = filename as NSString
        let name = nsFilename.deletingPathExtension
        let ext = nsFilename.pathExtension.isEmpty ? "mp3" : nsFilename.pathExtension
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else { return }
        ringer = try? AVAudioPlayer(contentsOf: url)
        ringer?.numberOfLoops = -1
        ringName = filename
        ringer?.play()
    }

    func stopRing() {
        ringer?.stop()
        ringer = nil
        ringName = nil
    }
}
