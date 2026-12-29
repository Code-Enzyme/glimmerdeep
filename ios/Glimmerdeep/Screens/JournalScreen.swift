import GlimmerArt
import GlimmerCore
import GlimmerPlay
import SwiftUI

/// Creatures met, critters found, and the story so far.
struct JournalScreen: View {
  @ObservedObject var game: Game
  @Environment(\.look) private var look
  @Environment(\.room) private var room

  var body: some View {
    let journal = FieldJournal(save: game.save, content: game.content)
    let critters = CritterJournal(save: game.save, content: game.content)
    VStack(spacing: 6) {
      TopBar(back: "Back to map", kicker: "Wren's", title: "Field Journal", goBack: game.goBack) {
        CounterTag(text: count(journal, critters))
      }
      .padding(.top, 8)
      ScrollView {
        // two columns where there is room for them
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(maximum: 560), spacing: 16, alignment: .top), count: room.width >= 900 ? 2 : 1), spacing: 14) {
          switch game.journalTab {
          case .creatures: ForEach(Array(journal.creatures.enumerated()), id: \.element.id) { creature($1, $0) }
          case .critters: ForEach(Array(critters.entries.enumerated()), id: \.element.id) { critter($1, $0) }
          case .story: ForEach(Array(journal.pages.enumerated()), id: \.element.id) { page($1, $0) }
          }
        }
        .padding(.horizontal, 14).padding(.top, 4).padding(.bottom, 18)
        .frame(maxWidth: .infinity)
      }
      .id(game.journalTab)   // each opens at its top
      tabs
    }
    .caveBackground()
  }

  private func count(_ journal: FieldJournal, _ critters: CritterJournal) -> String {
    switch game.journalTab {
    case .creatures: "\(journal.met) of \(journal.creatures.count) met"
    case .critters: "\(critters.found) of \(critters.total) found"
    case .story: "\(journal.pages.filter(\.unlocked).count) of \(journal.pages.count) pages"
    }
  }

  private var tabs: some View {
    HStack(spacing: 8) {
      ForEach(Game.JournalTab.allCases, id: \.self) { tab in
        let isOn = game.journalTab == tab
        Button(tab.rawValue.capitalized) { game.showTab(tab) }
          .buttonStyle(TabStyle(isOn: isOn)).accessibilityAddTraits(isOn ? .isSelected : []).accessibilityIdentifier("tab-\(tab.rawValue)")
      }
    }
    .frame(maxWidth: 560).padding(.horizontal, 8).padding(.vertical, 9).frame(maxWidth: .infinity)
    .background { Color.plumBar.overlay(alignment: .top) { Color.ink.frame(height: 2) }.ignoresSafeArea(edges: [.bottom, .horizontal]) }
    .accessibilityElement(children: .contain).accessibilityLabel("Journal sections")
  }

  private struct TabStyle: ButtonStyle {
    @Environment(\.look) private var look
    var isOn: Bool
    func makeBody(configuration: Configuration) -> some View {
      configuration.label.font(look.sans(16, .bold)).lineLimit(1).minimumScaleFactor(0.7)
        .foregroundColor(isOn ? .ink : look.light(.paperText)).frame(maxWidth: .infinity, minHeight: 56)
        .background {
          Wobble.small.fill(Color(hex: 0x120C1C)).offset(y: 3)
          Wobble.small.fill(isOn ? Color.paper : .plumBar).offset(y: configuration.isPressed ? 2 : 0)
          Wobble.small.strokeBorder(isOn ? Color.ink : look.light(.plumLine), lineWidth: 2).offset(y: configuration.isPressed ? 2 : 0)
        }
        .contentShape(Rectangle())
    }
  }

  // MARK: Entries

  private func accent(_ place: String) -> String { game.content.chapters.first { $0.name == place }?.accent ?? Game.gardenAccent }

  private func chapterLine(_ place: String) -> String {
    game.content.chapters.first { $0.name == place }.map { "Chapter \($0.id)" } ?? "Deep puzzles"
  }

  private func entry<Content: View>(_ i: Int, picture: String?, @ViewBuilder content: () -> Content) -> some View {
    HStack(alignment: .top, spacing: 12) {
      Portrait(name: picture, size: 72)
      VStack(alignment: .leading, spacing: 4, content: content).frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.horizontal, 14).padding(.vertical, 12)
    .paper(i.isMultiple(of: 2) ? .sheet : .sheetToo).rotationEffect(.degrees(i.isMultiple(of: 2) ? -0.35 : 0.3))
    .accessibilityElement(children: .combine)
  }

  private func heading(_ text: String, isDark: Bool = false) -> some View {
    Text(text).font(look.serif(21, bold: true)).foregroundColor(isDark ? look.ink(.inkFaint) : .ink).fixedSize(horizontal: false, vertical: true)
      .accessibilityAddTraits(.isHeader)
  }

  private func line(_ text: String, isItalic: Bool = false, isSoft: Bool = false) -> some View {
    Text(text).font(look.serif(16, italic: isItalic, grows: true)).foregroundColor(isSoft ? look.ink(.inkSoft) : .ink)
      .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
  }

  private func creature(_ entry: FieldJournal.CreatureEntry, _ i: Int) -> some View {
    let kind = entry.species.rawValue
    let name = PictureName.portrait(kind, accent: accent(entry.place), lantern: game.save.lanternInUse)
    return self.entry(i, picture: entry.met ? name : nil) {
      if entry.met {
        Kicker("Met in \(entry.place)")
        heading(entry.species.name)
        line(game.content.cards[kind]?.text ?? "")
        line(game.content.creatureNotes[kind] ?? "", isItalic: true, isSoft: true).margin(.amberDeep).padding(.top, 4)
      } else {
        Kicker(chapterLine(entry.place))
        heading("Not met yet", isDark: true)
        line("Somewhere in \(entry.place).", isItalic: true, isSoft: true)
      }
    }
  }

  private func critter(_ entry: CritterJournal.Entry, _ i: Int) -> some View {
    let name = PictureName.portrait(entry.critter.kind, accent: accent(entry.place), lantern: game.save.lanternInUse)
    return self.entry(i, picture: entry.found > 0 ? name : nil) {
      if let note = entry.note {
        Kicker("Found \(entry.found) of \(entry.total) in \(entry.place)")
        heading(entry.critter.name)
        line(note, isItalic: true, isSoft: true).margin(.amberDeep).padding(.top, 4)
        if let lore = entry.lore { line(lore, isSoft: true).margin(Color(hex: 0x5FBFA8)).padding(.top, 4) }
      } else {
        Kicker(chapterLine(entry.place))
        heading("Not found yet", isDark: true)
        line("Hiding in the dark corners of \(entry.place).", isItalic: true, isSoft: true)
      }
    }
  }

  @ViewBuilder private func page(_ entry: FieldJournal.PageEntry, _ i: Int) -> some View {
    let shape = i.isMultiple(of: 2) ? Wobble.sheet : .sheetToo
    let words = VStack(alignment: .leading, spacing: 4) {
      Kicker(entry.kicker)
      heading(entry.unlocked ? entry.page.title : "Still dark", isDark: !entry.unlocked)
      line(
        entry.unlocked ? entry.page.lines.first ?? "" : "Light the last cavern of \(entry.place ?? "the chapter") to read it.",
        isItalic: !entry.unlocked, isSoft: true
      )
      .lineLimit(entry.unlocked ? 2 : nil)
    }
    .padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
    .paper(shape).rotationEffect(.degrees(i.isMultiple(of: 2) ? -0.35 : 0.3))
    if entry.unlocked {
      Button { game.read(entry.page) } label: { words.contentShape(Rectangle()) }
        .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel("Read: \(entry.page.title)").accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("page-\(entry.id)")
    } else {
      words.accessibilityElement(children: .combine)
    }
  }
}
