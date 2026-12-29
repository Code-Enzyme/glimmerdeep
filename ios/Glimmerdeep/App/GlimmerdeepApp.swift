import GlimmerCore
import GlimmerPlay
import SwiftUI

@main
struct GlimmerdeepApp: App {
  @StateObject private var home = Home()
  @Environment(\.scenePhase) private var phase

  var body: some Scene {
    WindowGroup {
      RootView(game: home.game)
        .statusBarHidden()
        .preferredColorScheme(.dark)
        .task { await home.shop.open() }
    }
    .onChange(of: phase) { phase in home.phaseChanged(phase) }
  }
}

/// Puts the game together with the phone it runs on and the App Store.
@MainActor
final class Home: ObservableObject {
  let game: Game
  let phone: Phone
  let shop: AppStoreFront

  init() {
    let options = LaunchOptions()
    let file = SaveFile(options.folder)
    phone = Phone(file: file)
    phone.today = options.today
    let info = Bundle.main.infoDictionary
    let version = AppVersion(
      version: info?["CFBundleShortVersionString"] as? String ?? "", build: info?["CFBundleVersion"] as? String ?? "")
    game = Game(save: options.save ?? file.read(), device: phone, version: version)
    shop = AppStoreFront(game: game)
    game.connect(shop)
    if let level = options.level.flatMap(game.content.level(id:)) {
      game.showMap()
      game.tapLevel(level)
    }
  }

  func phaseChanged(_ phase: ScenePhase) {
    game.setActive(phase == .active)
    switch phase {
    case .active:
      phone.wake()
      Task { await shop.lookAgain() }
    case .background: phone.sleep()
    default: break
    }
  }
}

/// How tests start the app: with a save of their own, on a day of their own. A release build knows none of it.
struct LaunchOptions {
  var folder: String?
  var save: Save?
  var today: Date?
  /// A cavern to open at once.
  var level: String?

  init() {
    #if DEBUG
    let environment = ProcessInfo.processInfo.environment
    if environment["GLIMMER_TEST"] != nil { folder = "Test-\(UUID().uuidString)" }
    save = environment["GLIMMER_SAVE"].map { Save(json: Data($0.utf8)) }
    today = environment["GLIMMER_NOW"].flatMap(Double.init).map(Date.init(timeIntervalSince1970:))
    level = environment["GLIMMER_LEVEL"]
    if environment["GLIMMER_TEST"] != nil { UIView.setAnimationsEnabled(false) }
    #endif
  }
}
