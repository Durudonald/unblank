import { describe, expect, it } from "vitest";
import { buildDraft, QuestionsUnavailableError, questionProblems, starterQuestions } from "../src/starter.js";
import { QUESTION_KINDS, type Answer } from "../src/types.js";
import { fiveGoodQuestions, stubModel } from "./stub-model.js";

const brief = "Why his new single marks the moment his sound grew up.";
const input = { title: "The turning point", brief };

describe("starterQuestions", () => {
  it("returns five questions in the canonical order", async () => {
    const shuffled = [...fiveGoodQuestions].reverse();
    const { model, calls } = stubModel({ questions: [shuffled] });
    const questions = await starterQuestions(model, input);
    expect(questions.map((q) => q.kind)).toEqual([...QUESTION_KINDS]);
    expect(calls.questions).toHaveLength(1);
    expect(calls.questions[0]!.kinds).toEqual([...QUESTION_KINDS]);
  });

  it("retries once when a question is yes/no", async () => {
    const withYesNo = fiveGoodQuestions.map((q) =>
      q.kind === "tension" ? { ...q, text: "Do you think fans will like it?" } : q,
    );
    const { model, calls } = stubModel({ questions: [withYesNo, fiveGoodQuestions] });
    await expect(starterQuestions(model, input)).resolves.toHaveLength(5);
    expect(calls.questions).toHaveLength(2);
  });

  it("gives up after two bad attempts", async () => {
    const four = fiveGoodQuestions.slice(0, 4);
    const { model } = stubModel({ questions: [four, null] });
    await expect(starterQuestions(model, input)).rejects.toBeInstanceOf(QuestionsUnavailableError);
  });

  it("regenerates a single question and avoids the old one", async () => {
    const old = fiveGoodQuestions[3]!.text;
    const fresh = { kind: "tension" as const, text: "Who might push back on calling this growth, and why?" };
    const { model, calls } = stubModel({
      questions: [[{ kind: "tension", text: old }], [fresh]],
    });
    const questions = await starterQuestions(model, { ...input, regenerate: { kind: "tension", avoid: [old] } });
    expect(questions).toEqual([fresh]);
    expect(calls.questions[0]!.kinds).toEqual(["tension"]);
    expect(calls.questions[0]!.avoid).toEqual([old]);
    expect(calls.questions).toHaveLength(2);
  });
});

describe("questionProblems", () => {
  it("flags statements, repeats of the brief and duplicate kinds", () => {
    const problems = questionProblems(
      [
        { kind: "context", text: "Tell me about the background." },
        { kind: "context", text: brief.replace(".", "?") },
      ],
      ["context", "mainPoint"],
      brief,
    );
    expect(problems.join("\n")).toMatch(/not a question/);
    expect(problems.join("\n")).toMatch(/two questions of kind "context"/);
    expect(problems.join("\n")).toMatch(/repeats the brief/);
  });
});

const answers: Answer[] = [
  { id: "q1", question: "Context?", text: "He started out making songs for friends at parties in Lagos." },
  { id: "q2", question: "Story?", text: "The first time I heard the demo the drums sounded older and slower than anything before." },
  { id: "q3", question: "Takeaway?", text: "Listen to the space between the drums, because that is where he finally sounds like himself." },
];
const draftInput = { ...input, answers };

describe("buildDraft", () => {
  it("uses the AI plan when it passes the check", async () => {
    const { model } = stubModel({
      draft: [{ order: ["q1", "q2", "q3"], connectors: [{ before_id: "q3", text: "So here is my advice." }] }],
    });
    const draft = await buildDraft(model, draftInput);
    expect(draft.source).toBe("ai");
    expect(draft.segments.filter((s) => s.kind === "connector")).toEqual([
      { kind: "connector", text: "So here is my advice." },
    ]);
  });

  it("retries once with the rejection reasons, then succeeds", async () => {
    const { model, calls } = stubModel({
      draft: [
        { order: ["q1", "q2"], connectors: [] },
        { order: ["q1", "q2", "q3"], connectors: [] },
      ],
    });
    const draft = await buildDraft(model, draftInput);
    expect(draft.source).toBe("ai");
    expect(calls.draft).toHaveLength(2);
    expect(calls.draft[1]!.feedback).toMatch(/leaves out answer "q3"/);
  });

  it("falls back to plain assembly after two failed checks", async () => {
    const bad = { order: ["q1", "q2", "q3"], connectors: [{ before_id: "q2", text: "Back in 1999." }] };
    const { model } = stubModel({ draft: [bad, bad] });
    const events: string[] = [];
    const draft = await buildDraft(model, draftInput, (event) => events.push(event));
    expect(draft.source).toBe("fallback");
    expect(draft.markdown).toBe(answers.map((a) => a.text).join("\n\n"));
    expect(events).toEqual(["draft_rejected", "draft_rejected"]);
  });

  it("falls back when the model declines", async () => {
    const { model, calls } = stubModel({ draft: [null] });
    const draft = await buildDraft(model, draftInput);
    expect(draft.source).toBe("fallback");
    expect(calls.draft).toHaveLength(1);
  });

  it("falls back when the model call fails", async () => {
    const { model } = stubModel({ draft: [new Error("timeout")] });
    await expect(buildDraft(model, draftInput)).resolves.toMatchObject({ source: "fallback" });
  });
});
