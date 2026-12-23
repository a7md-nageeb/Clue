import AVFoundation
import Foundation

/// Clue's few, quiet sounds. The originals and their license are in
/// `assets/sounds`. On iPhone they play in the ambient category, so the
/// silent switch mutes them and music keeps playing. The Settings switch
/// turns them off on this device.
@MainActor
enum Sounds {
    enum Effect: String, CaseIterable {
        case copy, delete
    }

    static let enabledKey = "clue.soundsEnabled"
    /// Low enough to sit under whatever else is playing.
    private static let volume: Float = 0.3

    static var enabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    private static var players: [Effect: AVAudioPlayer] = [:]
    private static var sessionReady = false

    static func play(_ effect: Effect) {
        guard enabled, let player = player(for: effect) else { return }
        #if os(iOS)
        if !sessionReady {
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            sessionReady = true
        }
        #endif
        player.currentTime = 0
        player.play()
    }

    /// Loads the players ahead of time so the first sound isn't late.
    static func preload() {
        guard enabled else { return }
        for effect in Effect.allCases { _ = player(for: effect) }
    }

    private static func player(for effect: Effect) -> AVAudioPlayer? {
        if let player = players[effect] { return player }
        guard let url = Bundle.main.url(forResource: effect.rawValue, withExtension: "caf"),
              let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
        player.volume = volume
        player.prepareToPlay()
        players[effect] = player
        return player
    }
}
