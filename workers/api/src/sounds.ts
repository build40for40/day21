/**
 * Sound effects a handler can play on the line. The handler writes a cue such
 * as `[[click]]` between sentences, and whatever speaks the line plays the
 * clip there instead: the app's voice loop, or the voice agent's pipeline.
 * The clips are made by `scripts/render-sounds.mjs`.
 */
export const SOUND_IDS = ["click", "scrambler", "static", "chime"] as const;
export type SoundId = (typeof SOUND_IDS)[number];

const CUE = /\[\[([a-z]+)\]\]/g;

export const cue = (id: SoundId) => `[[${id}]]`;

export function cuesIn(text: string): string[] {
  return [...text.matchAll(CUE)].map((match) => match[1]);
}

/** [text] with its cues taken out, for anything shown rather than spoken. */
export function stripCues(text: string): string {
  return text.replace(CUE, " ").replace(/\s{2,}/g, " ").trim();
}

/** Only the cues, for a voice that can play sounds but can't say our words. */
export function onlyCues(text: string): string {
  return cuesIn(text)
    .map((id) => `[[${id}]]`)
    .join(" ");
}
