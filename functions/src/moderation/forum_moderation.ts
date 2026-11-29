import {
  ENGLISH_SUFFIXES,
  FILIPINO_PREFIXES,
  FILIPINO_SUFFIXES,
  FORUM_DICTIONARY_VERSION,
  ModerationCategory,
  ModerationSeverity,
  PHRASE_ENTRIES,
  PhraseEntry,
  ADDRESSEE_WORDS,
  EMBEDDED_EDGE_STEMS,
  EMBEDDED_EXCEPTIONS,
  EMBEDDED_STEMS,
  SHORTCUT_EXCEPTIONS,
  SELF_REFERENCE_PREFIXES,
  SELF_REFERENCE_WINDOW,
  SELF_REFERENCE_WORDS,
  TERM_ENTRIES,
  TermEntry,
} from "./forum_dictionary";
import {canonicalText, collapseRepeats, lettersText, normalizeForModeration} from "./normalize";

export {FORUM_DICTIONARY_VERSION};

export interface ForumModerationResult {
  allowed: boolean;
  categories: ModerationCategory[];
  severity: "none" | ModerationSeverity;
}

interface IndexedTerm {
  entry: TermEntry;
  prefix: string;
}

function buildTermIndex(): Map<string, IndexedTerm> {
  const index = new Map<string, IndexedTerm>();
  const add = (variant: string, entry: TermEntry, prefix: string) => {
    if (!index.has(variant)) index.set(variant, {entry, prefix});
  };
  for (const entry of TERM_ENTRIES) {
    const prefixes = entry.affixes === "tl" ? FILIPINO_PREFIXES : [""];
    const suffixes = entry.affixes === "tl" ? FILIPINO_SUFFIXES :
      entry.affixes === "en" ? ENGLISH_SUFFIXES : [""];
    for (const stem of entry.stems) {
      add(collapseRepeats(stem), entry, "");
      for (const prefix of prefixes) {
        for (const suffix of suffixes) {
          const variant = collapseRepeats(`${prefix}${stem}${suffix}`);
          // "tanga" + "an" collapses to "tangan" (holding): skip boundary merges.
          const separate = collapseRepeats(prefix) + collapseRepeats(stem) + collapseRepeats(suffix);
          if (variant === separate) add(variant, entry, prefix);
        }
      }
    }
  }
  return index;
}

const TERMS = buildTermIndex();
const PHRASES_BY_FIRST = new Map<string, {words: string[]; entry: PhraseEntry}[]>();
for (const entry of PHRASE_ENTRIES) {
  const words = entry.words.map(collapseRepeats);
  const list = PHRASES_BY_FIRST.get(words[0]) ?? [];
  list.push({words, entry});
  PHRASES_BY_FIRST.set(words[0], list);
}

/** Phrases typed as one word ("hayopka", "shutup"); whole token only. */
const GLUED_PHRASES = new Map<string, PhraseEntry>();
for (const entry of PHRASE_ENTRIES) {
  const glued = collapseRepeats(entry.words.join(""));
  if (glued.length >= 5 && !TERMS.has(glued)) GLUED_PHRASES.set(glued, entry);
}

const EMBEDDED = EMBEDDED_STEMS.map((stem) => {
  const collapsed = collapseRepeats(stem);
  return {stem: collapsed, match: TERMS.get(collapsed)!};
});
const EMBEDDED_EDGE = EMBEDDED_EDGE_STEMS.map((stem) => ({stem, match: TERMS.get(stem)!}));
const EMBEDDED_SAFE = EMBEDDED_EXCEPTIONS.map(collapseRepeats);

/** A distinctive word inside a longer glued token ("tanginamogago"). */
function embedded(token: string): IndexedTerm | undefined {
  if (EMBEDDED_SAFE.some((safe) => token.includes(safe))) return undefined;
  for (const {stem, match} of EMBEDDED) {
    if (token.length > stem.length && token.includes(stem)) return match;
  }
  for (const {stem, match} of EMBEDDED_EDGE) {
    if (token.length > stem.length && (token.startsWith(stem) || token.endsWith(stem))) return match;
  }
  return undefined;
}

const isVowel = (char: string) => "aeiou".includes(char);
const skeleton = (word: string) => [...word].filter((char) => !isVowel(char)).join("");

/**
 * Shortcuts typed without vowels ("tngnmo", "pksht", "pssy"). English counts
 * only when every vowel is gone: dropping just some lands on everyday words
 * ("biatch" -> "batch"). English insults allowed about oneself stay out
 * ("psycho" -> "psych").
 */
const SHORTCUTS = new Map<string, {variant: string; match: IndexedTerm}[]>();
for (const [variant, match] of TERMS) {
  if (match.entry.exceptNext) continue;
  if (match.entry.language === "en" && match.entry.selfAllowed) continue;
  const key = skeleton(variant);
  if (key.length < 2) continue;
  const list = SHORTCUTS.get(key) ?? [];
  list.push({variant, match});
  SHORTCUTS.set(key, list);
}

/**
 * True when [token] is [variant] with only vowels removed, keeping the first
 * letter. At least half the vowels must be gone, so real words that drop one
 * ("potato" vs "pota" + "ito") do not count. The last letter may go only for
 * long words ("tngn" for "tangina"), so "bob" never reads as "bobo".
 */
export function isVowelShortcut(token: string, variant: string, anyEnding = false): boolean {
  if (token.length < 3 || token.length >= variant.length || token[0] !== variant[0]) return false;
  let j = 0;
  let dropped = 0;
  for (let i = 0; i < variant.length; i++) {
    if (j < token.length && variant[i] === token[j]) j++;
    else if (isVowel(variant[i])) dropped++;
    else return false;
  }
  if (j !== token.length) return false;
  const vowels = variant.length - skeleton(variant).length;
  if (dropped * 2 < vowels) return false;
  return anyEnding || token[token.length - 1] === variant[variant.length - 1] ||
    skeleton(variant).length >= 4;
}

function shortcut(token: string): IndexedTerm | undefined {
  if (SHORTCUT_EXCEPTIONS.includes(token)) return undefined;
  const vowelless = skeleton(token) === token;
  for (const {variant, match} of SHORTCUTS.get(skeleton(token)) ?? []) {
    const english = match.entry.language === "en";
    if (english && !vowelless) continue;
    // A vowel-less English token may drop a final vowel too ("whore" -> "whr").
    if (isVowelShortcut(token, variant, english)) return match;
  }
  return undefined;
}

/** True when this match is innocent in context ("leche flan", "ang tanga ko"). */
function excused(match: IndexedTerm, tokens: string[], at: number): boolean {
  if (match.entry.exceptNext?.includes(tokens[at + 1] ?? "")) return true;
  if (!match.entry.selfAllowed) return false;
  if (SELF_REFERENCE_PREFIXES.includes(match.prefix)) return true;
  const nearby = tokens.slice(Math.max(0, at - SELF_REFERENCE_WINDOW), at + SELF_REFERENCE_WINDOW + 1);
  return nearby.some((word) => SELF_REFERENCE_WORDS.includes(word)) &&
    !nearby.some((word) => ADDRESSEE_WORDS.includes(word));
}

/**
 * Decides whether Forum text may be published. Reports categories and a
 * severity only; never the matched words.
 */
export function moderateForumText(text: string): ForumModerationResult {
  const hits = new Map<ModerationCategory, ModerationSeverity>();
  const record = (category: ModerationCategory, severity: ModerationSeverity) => {
    if (hits.get(category) !== "high") hits.set(category, severity);
  };
  const normalized = normalizeForModeration(text);

  const check = (candidates: string[], tokens: string[], at: number) => {
    for (const candidate of candidates) {
      const match = TERMS.get(candidate) ?? shortcut(candidate) ?? embedded(candidate);
      if (match && !excused(match, tokens, at)) record(match.entry.category, match.entry.severity);
      const phrase = GLUED_PHRASES.get(candidate);
      if (phrase) record(phrase.category, phrase.severity);
    }
  };
  const {spaced, forms, split, joined} = normalized;
  for (let i = 0; i < spaced.length; i++) {
    check(forms[i], spaced, i);
    for (const phrase of PHRASES_BY_FIRST.get(spaced[i]) ?? []) {
      if (phrase.words.every((word, offset) => spaced[i + offset] === word)) {
        record(phrase.entry.category, phrase.entry.severity);
      }
    }
  }
  for (let i = 0; i < split.length; i++) check([split[i]], split, i);
  for (const token of joined) {
    const match = TERMS.get(token) ?? embedded(token);
    if (match) record(match.entry.category, match.entry.severity);
  }

  const categories = [...hits.keys()].sort();
  const severity = categories.length === 0 ? "none" :
    [...hits.values()].includes("high") ? "high" : "low";
  return {allowed: categories.length === 0, categories, severity};
}

// First-person disclosures of crisis; matched on canonical text, all bounded.
const CRISIS_PATTERNS = [
  /\bkill\s+myself\b/,
  /\bend\s+my\s+life\b/,
  /\bsuicid(?:e|al)\b/,
  /\bself[ -]?harm\b/,
  /\bhurt\s+myself\b/,
  /\bcut(?:ting)?\s+myself\b/,
  /\bwant\s+to\s+die\b/,
  /\b(?:do not|don't|dont|not)\s+want\s+to\s+live\b/,
  /\bkms\b/,
  /\bgusto\s+ko\s+(?:nang|na)\s+(?:lang\s+)?mamatay\b/,
  /\bgusto\s+kong\s+magpakamatay\b/,
  /\bmagpapakamatay\s+ako\b/,
  /\bayoko\s+(?:nang|na)\s+mabuhay\b/,
  /\bpatayin\s+ko\s+(?:ang\s+)?sarili\s+ko\b/,
];

/** True for language that needs the crisis redirect instead of a public post. */
export function isCrisisDisclosure(text: string): boolean {
  const variants = [canonicalText(text), lettersText(text)]
    .map((value) => value.replace(/\s+/g, " "));
  return variants.some((value) => CRISIS_PATTERNS.some((pattern) => pattern.test(value)));
}
