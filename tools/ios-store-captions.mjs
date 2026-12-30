// The caption over each App Store screenshot, by the name of its photo (ios/GlimmerdeepUITests/StoreShots.swift). The App Store
// shows them in this order. They show the game being played, not its title (App Review Guideline 2.3.3).
export const CAPTIONS = {
  '1-cavern': 'Move the light. They move themselves.',
  '2-field-journal': '7 creatures, 7 simple rules',
  '3-hint': 'No lives. No energy. No ads.',
  '4-mirror-beam': 'Turn the beam round corners',
  '5-gloam': 'Hold back the creeping Hush',
  '6-night-garden': '30 deep puzzles in the Night Garden',
};

/** These show caverns that are not free, and say so (guideline 2.3.2). */
export const inFullExpedition = new Set(['3-hint', '4-mirror-beam', '5-gloam', '6-night-garden']);
export const PAID_NOTE = 'This cavern is in the Full Expedition';

export const CAPTION_SHARE = 0.17;   // of the image's height
