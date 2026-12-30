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
| `ios/AppStore` | The listing's text, the screenshots, the notes for App Review, the privacy policy and the support page |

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
tools/ios-upload.sh <team id>            # the App Store build, signed and uploaded (on a Mac)
```

After changing levels, words, art or sounds in `src/`, run the exporters and commit what they write. CI fails when the levels,
words or sounds here are older than the web game's (`--check`).

GitHub runs all of this for every push that touches it (`docs/CI.md`): the package's tests, then the app on an iPhone 17 Pro Max,
an iPhone SE and a 13-inch iPad, and on an iPhone 8 with iOS 16. The screenshots are among the run's artifacts.

## Different on purpose

- No reviewer code in the store. Apple does not allow unlocking with codes of our own (App Review Guideline 3.1.1); App Review
  buys in its sandbox, and App Store Connect makes promo codes.
- "Tester notes" are called "Play notes", because an app on the App Store must not look like a trial version (guideline 2.2).
- What's new starts empty, because there is no earlier iOS version to compare with.
- A refunded Full Expedition locks again. Progress stays.
- Text also follows the device's own text size, up to double.
- On an iPad on its side, the buttons stand beside the board.
- VoiceOver can act on the board itself (a step each way, the lantern, wait) and always gets the arrow buttons.

## Putting it on the App Store

### What only the account's owner can do

1. **Apple Developer Program** (99 USD a year): <https://developer.apple.com/programs/enroll/>. The membership is an Individual one,
   so the App Store shows its owner's legal name as the seller.
2. **Agreements:** App Store Connect, Business. Purchases do not work until the Paid Apps agreement and its tax and bank forms
   are done.
3. **Trader status**, for the European Union: App Store Connect asks once. Someone who sells purchases is usually a trader, and
   Apple then shows their address, phone number and email on the App Store there.
4. **Sign in to Xcode** on the Mac that uploads: Xcode, Settings, Apple Accounts.

### The app's page

App Store Connect, Apps, +, New App. Platform iOS, bundle ID `com.codeenzyme.glimmerdeep`, category Games, Puzzle. The texts and
pictures are in `ios/AppStore`; `test/ios-store-kit.test.js` checks that they fit and agree with the game.

| Field | Answer |
| --- | --- |
| Name, subtitle, keywords, promotional text, description | `ios/AppStore/en-US` |
| Screenshots | `ios/AppStore/en-US/screenshots`: iPhone 6.9-inch and iPad 13-inch, in the order of their numbers |
| Privacy policy URL | `https://github.com/Code-Enzyme/glimmerdeep/blob/main/ios/AppStore/privacy-policy.md` |
| Support URL | `https://github.com/Code-Enzyme/glimmerdeep/blob/main/ios/AppStore/support.md` |
| App Privacy | Data Not Collected |
| Age rating | None or No to everything: no violence, no chat, no web access, no advertising, no gambling or random items, no shared content inside the app (a Workshop code goes through the phone's own share sheet) |
| Made for Kids | No. It is for everyone, and that category has rules of its own for shops |
| Copyright | The year and the seller's legal name, as on the membership |
| Content rights | No third-party content |
| Encryption | Answered in the app: none beyond Apple's own |
| Availability | Every country but mainland China and Vietnam: both want a licence from the government for each game, and take a game down without one |
| Notes for App Review | `ios/AppStore/review_notes.txt`. No sign-in is needed |

Both addresses work once this is on `main`. Reviewers and players open them without signing in, so the repository has to stay
public, or the two pages have to move somewhere that is.

**The two purchases**, under In-App Purchases, with the texts of `ios/AppStore/en-US/in_app_purchases.txt`:

| Product ID | Type | Price |
| --- | --- | --- |
| `full_expedition` | Non-Consumable | 4.99 USD |
| `glimmer_10` | Consumable | 0.99 USD |

Family Sharing is off. The game supports it, but App Store Connect cannot turn it off again, so that is the owner's choice.

Each needs a screenshot of the store sheet: `ios/AppStore/en-US/in_app_purchase.jpg`, which is the photo `iphone-13-store` of an iOS
run (full size in the log of the iPhone 17 Pro Max). Send both for review together with the first version: Apple rejects an app whose
purchases are not there to try.

### Uploading

```sh
tools/ios-upload.sh ABCDE12345 --check     # your team's ID: builds and signs, and uploads nothing
tools/ios-upload.sh ABCDE12345             # the same, and uploads it
```

Run it with `--check` before the app's page exists: that registers the bundle ID, which the page asks for.

It builds, signs with the account that Xcode knows, gives the build a number higher than the last, and uploads. The build is under
TestFlight a few minutes later. Nothing reaches the App Store until somebody presses Submit for Review in App Store Connect.

### Dates to keep

- Uploads need Xcode 26 or later now, and Xcode 27 from April 2027.
- App Store Connect wants the new age-rating questions answered by 12 January 2027.
- Builds made with the iOS 27.1 SDK or later need screenshots of the folding iPhone from April 2027. The app already fits both of its
  screens. Its outer one keeps a strip on the right for the clock and the camera: backgrounds run under it, and nothing to read or
  touch does.
