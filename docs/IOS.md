# The iPhone and iPad version

`ios/` holds a native version of Glimmerdeep: Swift, SwiftUI, SpriteKit and StoreKit 2, for iOS 16 and later, on every
iPhone and iPad. It shares no code with the web game in `src/`, and no web view is involved, but it plays exactly the same:
the levels, words, drawings and sounds are exported from the web game, and tests compare the two turn by turn.

| Where | What |
| --- | --- |
| `ios/GlimmerKit` | A Swift package without screens: the rules and the save (`GlimmerCore`), the drawings and the board's animation (`GlimmerArt`), and what every button does (`GlimmerPlay`). It builds and tests on macOS and Linux. |
| `ios/Glimmerdeep` | The app: screens, the App Store, sound, haptics, VoiceOver, keyboard |
| `ios/GlimmerdeepTests` | Purchases against Xcode's own App Store, the save file, and a sheet of every picture |
| `ios/GlimmerdeepUITests` | Plays the app like a finger does and photographs every screen |
| `ios/AppStore` | The listing's text and the privacy policy |

`SPEC.md` is still the rules contract. Change the rules there and in `src/` first, then here.

## Working on it

Open `ios/Glimmerdeep.xcodeproj` in Xcode 26 or later and run the `Glimmerdeep` scheme. Purchases work in the simulator:
the scheme uses `ios/GlimmerdeepTests/Glimmerdeep.storekit` instead of the real App Store.

```sh
cd ios/GlimmerKit && swift test          # the rules, the drawings and every button; no simulator
node tools/ios-export.mjs                # levels, words and what the web engine does with them
node tools/ios-art.mjs                   # the drawings, recorded from the web game's own drawing code
node tools/ios-board.mjs                 # frames of the web game's board, which the Swift board must match
node tools/ios-sounds.mjs                # the sounds, rendered from the web game's own synthesiser
node tools/ios-icon.cjs                  # the app icon
node tools/ios-store-art.cjs <folder>    # the App Store's screenshots, from the photos an iOS run took
```

After changing levels, words, art or sounds in `src/`, run the exporters and commit what they write. CI fails when the levels,
words or sounds here are older than the web game's (`--check`).

`.github/workflows/ios.yml` runs all of this on a Mac for every push that touches it: the package's tests, then the app on an
iPhone 17 Pro Max, an iPhone SE and a 13-inch iPad. The screenshots are among the run's artifacts.

## Different on purpose

- No reviewer code in the store. Apple does not allow unlocking with codes of our own (App Review Guideline 3.1.1); App Review
  buys in its sandbox, and App Store Connect makes promo codes.
- What's new starts empty, because there is no earlier iOS version to compare with.
- A refunded Full Expedition locks again. Progress stays.
- Text also follows the device's own text size, up to double.
- On an iPad on its side, the buttons stand beside the board.
- VoiceOver can act on the board itself (a step each way, the lantern, wait) and always gets the arrow buttons.

## Putting it on the App Store

These steps need your Apple account, so they are yours.

1. **Apple Developer Program** (99 USD a year): <https://developer.apple.com/programs/enroll/>. Enrolling as a company needs a
   D-U-N-S number, and can take a few days.
2. **Paid Apps agreement:** App Store Connect, Business. Purchases do not work until the agreement, tax and bank forms are done.
3. **The app:** App Store Connect, Apps, +, New App. Platform iOS, bundle ID `com.codeenzyme.glimmerdeep`, name and subtitle from
   `ios/AppStore/en-US`, category Games, Puzzle.
4. **The two purchases**, under In-App Purchases:

   | Product ID | Type | Name | Price |
   | --- | --- | --- | --- |
   | `full_expedition` | Non-Consumable, Family Sharing on | Full Expedition | 4.99 USD |
   | `glimmer_10` | Consumable | Glimmer jar | 0.99 USD |

   Each needs a screenshot of the store sheet. Send both for review together with the first version.
5. **App Privacy:** "Data Not Collected". **Privacy policy URL:**
   `https://github.com/Code-Enzyme/glimmerdeep/blob/main/ios/AppStore/privacy-policy.md`.
   **Age rating:** answer None to everything. **Encryption:** already answered in the app (none beyond Apple's own).
6. **Upload:** in Xcode, choose your team under Signing & Capabilities, raise the build number, then Product, Archive, Distribute App.
   TestFlight has the build a few minutes later.
