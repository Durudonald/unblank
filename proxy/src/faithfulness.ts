import type { Answer, Draft, DraftPlan, DraftSegment } from "./types.js";

/** Limits from the plan's "Faithfulness check" section. */
export const MAX_CONNECTOR_WORDS = 12;
export const MAX_CONNECTOR_SHARE = 0.15;

export type FaithfulnessResult = { ok: true } | { ok: false; reasons: string[] };

export function countWords(text: string): number {
  return text.split(/\s+/).filter((word) => /[\p{L}\p{N}]/u.test(word)).length;
}

/**
 * Checks a draft plan against the writer's answers. The plan can only reorder
 * answers and add connectors, so the answer text itself can never change; this
 * check guards everything the model does control.
 */
export function checkPlan(answers: Answer[], plan: DraftPlan): FaithfulnessResult {
  const reasons: string[] = [];
  const ids = new Set(answers.map((a) => a.id));

  // 1. The order uses every answer exactly once.
  const seen = new Set<string>();
  for (const id of plan.order) {
    if (!ids.has(id)) reasons.push(`order names an unknown answer "${id}"`);
    else if (seen.has(id)) reasons.push(`order repeats answer "${id}"`);
    seen.add(id);
  }
  for (const id of ids) {
    if (!seen.has(id)) reasons.push(`order leaves out answer "${id}"`);
  }

  // 2. Connectors sit between answers: one at most before each, never before the first.
  const first = plan.order[0];
  const connectorTargets = new Set<string>();
  for (const connector of plan.connectors) {
    const text = connector.text.trim();
    if (!plan.order.includes(connector.before_id)) {
      reasons.push(`connector points at unknown answer "${connector.before_id}"`);
    } else if (connector.before_id === first) {
      reasons.push("connector placed before the first answer");
    }
    if (connectorTargets.has(connector.before_id)) {
      reasons.push(`more than one connector before answer "${connector.before_id}"`);
    }
    connectorTargets.add(connector.before_id);

    // 3. Each connector is short.
    const words = countWords(text);
    if (words === 0) reasons.push("empty connector");
    if (words > MAX_CONNECTOR_WORDS) {
      reasons.push(`connector "${text}" has ${words} words; the limit is ${MAX_CONNECTOR_WORDS}`);
    }

    // 4. Connectors add no names or numbers the writer did not use.
    for (const token of introducedNamesAndNumbers(text, answers)) {
      reasons.push(`connector "${text}" introduces "${token}", which is not in the answers`);
    }
  }

  // 5. Connectors stay a small share of the draft.
  const answerWords = answers.reduce((sum, a) => sum + countWords(a.text), 0);
  const connectorWords = plan.connectors.reduce((sum, c) => sum + countWords(c.text), 0);
  const total = answerWords + connectorWords;
  if (total > 0 && connectorWords / total > MAX_CONNECTOR_SHARE) {
    const share = Math.round((connectorWords / total) * 100);
    reasons.push(`connectors are ${share}% of the words; the limit is ${MAX_CONNECTOR_SHARE * 100}%`);
  }

  return reasons.length === 0 ? { ok: true } : { ok: false, reasons };
}

/**
 * Numbers, and capitalised words that are not the first word of a sentence,
 * that do not appear anywhere in the writer's answers.
 */
export function introducedNamesAndNumbers(connector: string, answers: Answer[]): string[] {
  const answerText = answers.map((a) => a.text).join(" ");
  const answerWords = new Set(wordsOf(answerText).map((w) => w.toLowerCase()));
  const answerNumbers = new Set(answerText.match(/\d[\d.,:]*/g)?.map(normaliseNumber) ?? []);

  const introduced: string[] = [];
  for (const number of connector.match(/\d[\d.,:]*/g) ?? []) {
    const value = normaliseNumber(number);
    if (!answerNumbers.has(value)) introduced.push(value);
  }

  let sentenceStart = true;
  for (const raw of connector.split(/\s+/)) {
    const word = raw.replace(/^[^\p{L}]+|[^\p{L}'’-]+$/gu, "");
    if (word && /^\p{Lu}/u.test(word) && !sentenceStart && word !== "I" && !answerWords.has(word.toLowerCase())) {
      introduced.push(word);
    }
    if (word) sentenceStart = /[.!?:]["'”’)]*$/.test(raw);
  }
  return introduced;
}

function wordsOf(text: string): string[] {
  return text.match(/[\p{L}][\p{L}'’-]*/gu) ?? [];
}

function normaliseNumber(n: string): string {
  return n.replace(/[.,:]+$/, "");
}

/** Builds the draft from the writer's original answers plus the plan's connectors. */
export function assemble(answers: Answer[], plan: DraftPlan): Draft {
  const byId = new Map(answers.map((a) => [a.id, a]));
  const connectorFor = new Map(plan.connectors.map((c) => [c.before_id, c.text.trim()]));
  const segments: DraftSegment[] = [];
  const paragraphs: string[] = [];

  for (const id of plan.order) {
    const answer = byId.get(id);
    if (!answer) continue;
    const connector = connectorFor.get(id);
    const text = answer.text.trim();
    if (connector) segments.push({ kind: "connector", text: connector });
    segments.push({ kind: "answer", id, text });
    paragraphs.push(connector ? `${connector} ${text}` : text);
  }

  return { segments, markdown: paragraphs.join("\n\n"), source: "ai" };
}

/** SF-7 fallback: the answers in the writer's order, with no added words. */
export function plainAssembly(answers: Answer[]): Draft {
  const draft = assemble(answers, { order: answers.map((a) => a.id), connectors: [] });
  return { ...draft, source: "fallback" };
}
