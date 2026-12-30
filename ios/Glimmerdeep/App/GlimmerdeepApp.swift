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
        .frame(width: home.size?.width, height: home.size?.height)
        .statusBarHidden()
        .preferredColorScheme(.dark)
        .task { if home.opensShop { await home.shop.open() } }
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
  /// The whole window, unless a test asks for the size of another device.
  let size: CGSize?
  let opensShop: Bool

  init() {
    let options = LaunchOptions()
    opensShop = options.opensShop
    let file = SaveFile(options.folder)
    phone = Phone(file: file)
    phone.today = options.today
    size = options.size
    DrawingSKView.mostFrames = options.mostFrames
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
@MainActor
struct LaunchOptions {
  var folder: String?
  var save: Save?
  var today: Date?
  /// A cavern to open at once.
  var level: String?
  /// Width and height in points, such as 466x678.
  var size: CGSize?
  /// The unit tests run inside the app and buy with a shop of their own: a second one would take purchases away from it.
  var opensShop = true
  /// A Mac without a graphics chip can't draw a large iPad sixty times a second and still listen to the test.
  var mostFrames = 60

  init() {
    #if DEBUG
    let environment = ProcessInfo.processInfo.environment
    opensShop = environment["XCTestBundlePath"] == nil && environment["XCTestConfigurationFilePath"] == nil
    if environment["GLIMMER_TEST"] != nil { folder = "Test-\(UUID().uuidString)" }
    save = environment["GLIMMER_SAVE"].map { Save(json: Data($0.utf8)) }
    today = environment["GLIMMER_NOW"].flatMap(Double.init).map(Date.init(timeIntervalSince1970:))
    level = environment["GLIMMER_LEVEL"]
    mostFrames = environment["GLIMMER_FRAMES"].flatMap(Int.init) ?? 60
    let edges = (environment["GLIMMER_SIZE"] ?? "").split(separator: "x").compactMap { Double($0) }
    if edges.count == 2 { size = CGSize(width: edges[0], height: edges[1]) }
    if environment["GLIMMER_TEST"] != nil { UIView.setAnimationsEnabled(false) }
    #endif
  }
}
