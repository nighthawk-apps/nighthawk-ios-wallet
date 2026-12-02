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
public enum NighthawkSound: String {
    case chat = "sound_chat"
    case connected = "sound_connected"
    case sent = "sound_sent"
    case receive = "sound_receive"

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
}

/// One-shot playback. Replaces the Subsonic package.
private final class SoundEffectPlayer {
    static let shared = SoundEffectPlayer()
    private var player: AVAudioPlayer?

    func play(filename: String) {
        let nsFilename = filename as NSString
        let name = nsFilename.deletingPathExtension
        let ext = nsFilename.pathExtension.isEmpty ? "mp3" : nsFilename.pathExtension
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else { return }
        player = try? AVAudioPlayer(contentsOf: url)
        player?.play()
    }
}
