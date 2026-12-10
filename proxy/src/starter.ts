import { checkPlan, plainAssembly, assemble } from "./faithfulness.js";
import { QUESTION_KINDS, type Answer, type Draft, type QuestionKind, type StarterModel, type StarterQuestion } from "./types.js";

export class QuestionsUnavailableError extends Error {
  constructor(readonly reasons: string[]) {
    super("Could not get usable starter questions");
  }
}

/** Openers that make a yes/no question (SF-3). */
const YES_NO_OPENERS =
  /^(is|are|was|were|do|does|did|can|could|will|would|should|shall|have|has|had|am|may|might|must)\b/i;

export function questionProblems(questions: StarterQuestion[], kinds: QuestionKind[], brief: string): string[] {
  const problems: string[] = [];
  if (questions.length !== kinds.length) {
    problems.push(`expected ${kinds.length} questions, got ${questions.length}`);
  }
  const wanted = new Set(kinds);
  const seen = new Set<QuestionKind>();
  const normalisedBrief = normalise(brief);
  for (const q of questions) {
    const text = q.text.trim();
    if (!wanted.has(q.kind)) problems.push(`unexpected question kind "${q.kind}"`);
    if (seen.has(q.kind)) problems.push(`two questions of kind "${q.kind}"`);
    seen.add(q.kind);
    if (text.length < 10) problems.push(`question too short: "${text}"`);
    if (text.length > 220) problems.push(`question too long: "${text.slice(0, 40)}…"`);
    if (!text.endsWith("?")) problems.push(`not a question: "${text}"`);
    if (YES_NO_OPENERS.test(text)) problems.push(`yes/no question: "${text}"`);
    if (normalise(text) === normalisedBrief) problems.push("question repeats the brief");
  }
  return problems;
}

function normalise(text: string): string {
  return text.toLowerCase().replace(/[^\p{L}\p{N}]+/gu, " ").trim();
}

/**
 * SF-2/SF-3: five open questions, one per kind. With `regenerate`, returns one
 * new question of that kind, different from `avoid` (SF-4). Tries twice.
 */
export async function starterQuestions(
  model: StarterModel,
  input: { title: string; brief: string; regenerate?: { kind: QuestionKind; avoid: string[] } },
): Promise<StarterQuestion[]> {
  const kinds = input.regenerate ? [input.regenerate.kind] : [...QUESTION_KINDS];
  const avoid = input.regenerate?.avoid ?? [];
  let reasons: string[] = [];

  for (let attempt = 0; attempt < 2; attempt++) {
    const result = await model.questions({ title: input.title, brief: input.brief, kinds, avoid });
    if (result === null) {
      reasons = ["the model declined the request"];
      continue;
    }
    const problems = questionProblems(result, kinds, input.brief);
    const avoided = new Set(avoid.map(normalise));
    for (const q of result) {
      if (avoided.has(normalise(q.text))) problems.push("regenerated question matches the old one");
    }
    if (problems.length === 0) {
      // Keep the canonical order so the app can show them as dealt.
      return kinds.map((kind) => {
        const q = result.find((item) => item.kind === kind);
        return { kind, text: (q?.text ?? "").trim() };
      });
    }
    reasons = problems;
  }
  throw new QuestionsUnavailableError(reasons);
}

/**
 * SF-7: ask for an order and connectors, check it, retry once with the reasons,
 * then fall back to the answers in the writer's order with nothing added.
 * Never throws: a failed model call also falls back.
 */
export async function buildDraft(
  model: StarterModel,
  input: { title: string; brief: string; answers: Answer[] },
  log: (event: string, detail: Record<string, unknown>) => void = () => {},
): Promise<Draft> {
  let feedback: string | undefined;

  for (let attempt = 0; attempt < 2; attempt++) {
    try {
      const plan = await model.draftPlan({ ...input, feedback });
      if (plan === null) {
        log("draft_refused", { attempt });
        break;
      }
      const result = checkPlan(input.answers, plan);
      if (result.ok) return assemble(input.answers, plan);
      log("draft_rejected", { attempt, reasons: result.reasons });
      feedback = result.reasons.join("; ");
    } catch (error) {
      log("draft_error", { attempt, error: error instanceof Error ? error.name : "unknown" });
      break;
    }
  }
  return plainAssembly(input.answers);
}
