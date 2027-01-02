import GlimmerPlay
import SwiftUI

/// Puts the update screen in the game's place while an update is needed (SPEC section 35). It looks each time the app
/// comes to the front.
struct UpdateGate: ViewModifier {
  @Environment(\.scenePhase) private var phase
  @State private var required = RequiredUpdate.forThisApp()
  @State private var page: URL?

  func body(content: Content) -> some View {
    ZStack {
      if let page { UpdateScreen(page: page) } else { content }
    }
    .task(id: phase) {
      if phase == .active { page = await required?.look() }
    }
  }
}

/// All an old version shows once the App Store has a newer one. The button opens the game's own page there.
struct UpdateScreen: View {
  let page: URL
  @Environment(\.look) private var look
  @Environment(\.openURL) private var openURL

  var body: some View {
    GeometryReader { space in
      ScrollView {
        VStack(spacing: 12) {
          Text("Update to keep playing").font(look.serif(26, bold: true, grows: true)).accessibilityAddTraits(.isHeader)
          Text("There is a newer Glimmerdeep, and this version has stopped working. The update is free, and your progress and purchases stay as they are.")
            .font(look.sans(17, grows: true))
          Button("Update now") { openURL(page) }
            .buttonStyle(PaperButton(kind: .primary, minHeight: 56)).frame(maxWidth: 320).padding(.top, 16)
        }
        .multilineTextAlignment(.center).foregroundColor(.paperText)
        .frame(maxWidth: 560).padding(32)
        .frame(maxWidth: .infinity, minHeight: space.size.height)
      }
    }
    .caveBackground()
  }
}
