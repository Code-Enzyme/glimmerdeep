import Foundation
import GlimmerCore

/// The one file the game keeps, in Application Support. Each write replaces it whole, so it is never half written, and
/// it goes along in the phone's own backup.
struct SaveFile {
  private let url: URL

  /// `folder`: a place apart, for tests.
  init(_ folder: String? = nil) {
    let base = folder == nil ? URL.applicationSupportDirectory : URL.temporaryDirectory
    url = base.appending(path: folder ?? "Glimmerdeep", directoryHint: .isDirectory).appending(path: "save.json")
  }

  func read() -> Save {
    guard let data = try? Data(contentsOf: url) else { return Save() }
    // a file that is not a save any more is set aside, not written over
    if (try? JSONSerialization.jsonObject(with: data)) == nil {
      let aside = url.deletingLastPathComponent().appending(path: "save-unreadable.json")
      try? FileManager.default.removeItem(at: aside)
      try? FileManager.default.copyItem(at: url, to: aside)
    }
    return Save(json: data)
  }

  func write(_ save: Save) {
    do {
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try save.json().write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    } catch {
      // the disk is full or locked: the game goes on, and the next change tries again
    }
  }
}
