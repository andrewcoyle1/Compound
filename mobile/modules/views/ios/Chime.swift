import AVFoundation

/// The sound at the end of a rest. It plays over the user's music and keeps to the ring switch.
@MainActor
enum Chime {
  private static var player: AVAudioPlayer?

  static func play() throws {
    guard let bundle = [Bundle(for: CompoundViewsModule.self), .main].lazy
      .compactMap({ $0.url(forResource: "CompoundViewsSounds", withExtension: "bundle") }).compactMap(Bundle.init(url:)).first,
      let sound = bundle.url(forResource: "rest-chime", withExtension: "wav")
    else { return }
    try AVAudioSession.sharedInstance().setCategory(.ambient)
    let player = try AVAudioPlayer(contentsOf: sound)
    // Kept, or it would stop at once.
    self.player = player
    player.play()
  }
}
