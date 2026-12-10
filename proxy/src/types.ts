/** The five angles the starter questions cover, one question each. Matches the app's QuestionKind. */
export const QUESTION_KINDS = ["context", "mainPoint", "story", "tension", "takeaway"] as const;
export type QuestionKind = (typeof QUESTION_KINDS)[number];

export interface StarterQuestion {
  kind: QuestionKind;
  text: string;
}

/** One answered question, in the order the writer arranged them. */
export interface Answer {
  id: string;
  question: string;
  text: string;
}

/** What the draft model returns: an order and short connectors. Never answer text. */
export interface DraftPlan {
  order: string[];
  connectors: { before_id: string; text: string }[];
}

export type DraftSegment =
  | { kind: "answer"; id: string; text: string }
  | { kind: "connector"; text: string };

export interface Draft {
  /** Paragraph by paragraph, so the app can highlight connector words (SF-8). */
  segments: DraftSegment[];
  markdown: string;
  /** "ai" when the plan passed the faithfulness check; "fallback" when answers were placed in order with nothing added (SF-7). */
  source: "ai" | "fallback";
}

/**
 * The model calls, behind an interface so tests and the smoke run can stub them.
 * Each returns null when the model declines (stop_reason "refusal").
 */
export interface StarterModel {
  questions(input: { title: string; brief: string; kinds: QuestionKind[]; avoid: string[] }): Promise<StarterQuestion[] | null>;
  draftPlan(input: { title: string; brief: string; answers: Answer[]; feedback?: string }): Promise<DraftPlan | null>;
}
