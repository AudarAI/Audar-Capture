import AVFoundation
import FlutterMacOS

/// `audar/player`: plays part of a recording (a transcript line).
///
/// `play {path, startMs, endMs}` starts (stopping anything playing);
/// `stop`. Calls `finished` back on the channel when playback ends.
final class AudioPlayerChannel: NSObject, AVAudioPlayerDelegate {
  private let channel: FlutterMethodChannel
  private var player: AVAudioPlayer?
  private var stopTimer: Timer?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "audar/player", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      switch call.method {
      case "play":
        let a = call.arguments as? [String: Any] ?? [:]
        guard let path = a["path"] as? String else { return result(false) }
        result(self.play(path: path, startMs: (a["startMs"] as? NSNumber)?.intValue ?? 0,
                         endMs: (a["endMs"] as? NSNumber)?.intValue))
      case "stop":
        self.stop(notify: false)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func play(path: String, startMs: Int, endMs: Int?) -> Bool {
    stop(notify: false)
    do {
      let p = try AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
      p.delegate = self
      p.currentTime = Double(startMs) / 1000
      guard p.play() else { return false }
      player = p
      if let end = endMs, end > startMs {
        stopTimer = Timer.scheduledTimer(withTimeInterval: Double(end - startMs) / 1000, repeats: false) { [weak self] _ in
          self?.stop(notify: true)
        }
      }
      return true
    } catch {
      NSLog("[Player] cannot play %@: %@", path, "\(error)")
      return false
    }
  }

  private func stop(notify: Bool) {
    stopTimer?.invalidate()
    stopTimer = nil
    let wasPlaying = player != nil
    player?.stop()
    player = nil
    if notify && wasPlaying { channel.invokeMethod("finished", arguments: nil) }
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    if player === self.player { stop(notify: true) }
  }
}
