import type { DraftPlan, StarterModel, StarterQuestion } from "../src/types.js";

type QuestionsStep = StarterQuestion[] | null | Error;
type DraftStep = DraftPlan | null | Error;

/** A scripted model: each call takes the next step; records what it was asked. */
export function stubModel(steps: { questions?: QuestionsStep[]; draft?: DraftStep[] }) {
  const questionSteps = [...(steps.questions ?? [])];
  const draftSteps = [...(steps.draft ?? [])];
  const calls = { questions: [] as Parameters<StarterModel["questions"]>[0][], draft: [] as Parameters<StarterModel["draftPlan"]>[0][] };

  const model: StarterModel = {
    async questions(input) {
      calls.questions.push(input);
      const step = questionSteps.shift();
      if (step === undefined) throw new Error("no scripted questions step left");
      if (step instanceof Error) throw step;
      return step;
    },
    async draftPlan(input) {
      calls.draft.push(input);
      const step = draftSteps.shift();
      if (step === undefined) throw new Error("no scripted draft step left");
      if (step instanceof Error) throw step;
      return step;
    },
  };
  return { model, calls };
}

export const fiveGoodQuestions: StarterQuestion[] = [
  { kind: "context", text: "Where was BadBoy Timz in his career before this single came out?" },
  { kind: "mainPoint", text: "What exactly makes this single feel like his own sound to you?" },
  { kind: "story", text: "When did you first hear the song, and what did you notice first?" },
  { kind: "tension", text: "What would a long-time fan miss about his older records?" },
  { kind: "takeaway", text: "What do you want a reader to listen for when they play it?" },
];
