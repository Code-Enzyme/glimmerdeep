/// Every sound the game makes (SOUND_NAMES in src/audio.js). There is no music.
public enum Sound: String, CaseIterable, Sendable {
  case step, blocked, plant, pickup, wait, moth, settle, whelkMove, whelkHide
  case whelkEmerge, stumpStep, stumpBump, stumpWake, newtStep, newtTurn, newtDoze, newtWake
  case emberWarm, emberCool, emberIgnite, emberStep, gloamDrift, gloamSnuff, aim, beetleCrawl, beetleGlint
  case gateOpen, gateClose, budOn, budOff
  case solve, undo, restart, ui, hint, page, creep, caught, spot
}
