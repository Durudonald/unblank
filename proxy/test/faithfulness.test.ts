import { describe, expect, it } from "vitest";
import { assemble, checkPlan, countWords, plainAssembly } from "../src/faithfulness.js";
import type { Answer } from "../src/types.js";

const answers: Answer[] = [
  {
    id: "a",
    question: "What should readers know first?",
    text: "BadBoy Timz came up in Lagos making songs for friends at parties, and for years that was the whole plan.",
  },
  {
    id: "b",
    question: "What is the main point?",
    text: "The new single is the first time his sound feels like it belongs to him and not to whatever was trending.",
  },
  {
    id: "c",
    question: "Tell a story.",
    text: "In 2024 I heard the demo in a car outside the studio and the drums sounded older, slower, almost patient.",
  },
];

const good = {
  order: ["a", "c", "b"],
  connectors: [
    { before_id: "c", text: "Then something shifted." },
    { before_id: "b", text: "That is why this matters." },
  ],
};

describe("checkPlan", () => {
  it("accepts a reorder with short connectors", () => {
    expect(checkPlan(answers, good)).toEqual({ ok: true });
  });

  it("accepts a plan with no connectors", () => {
    expect(checkPlan(answers, { order: ["b", "a", "c"], connectors: [] })).toEqual({ ok: true });
  });

  it("rejects a plan that drops or repeats an answer", () => {
    const result = checkPlan(answers, { order: ["a", "a", "b"], connectors: [] });
    expect(result.ok).toBe(false);
    if (!result.ok) {
      expect(result.reasons).toContain('order repeats answer "a"');
      expect(result.reasons).toContain('order leaves out answer "c"');
    }
  });

  it("rejects an unknown answer id", () => {
    const result = checkPlan(answers, { order: ["a", "b", "c", "z"], connectors: [] });
    expect(result.ok).toBe(false);
  });

  it("rejects a connector before the first answer", () => {
    const result = checkPlan(answers, {
      order: ["a", "b", "c"],
      connectors: [{ before_id: "a", text: "Let me tell you a story." }],
    });
    expect(result).toEqual({ ok: false, reasons: ["connector placed before the first answer"] });
  });

  it("rejects two connectors before the same answer", () => {
    const result = checkPlan(answers, {
      order: ["a", "b", "c"],
      connectors: [
        { before_id: "b", text: "Still." },
        { before_id: "b", text: "And yet." },
      ],
    });
    expect(result.ok).toBe(false);
  });

  it("rejects a connector over 12 words", () => {
    const result = checkPlan(answers, {
      order: ["a", "b", "c"],
      connectors: [{ before_id: "b", text: "And so after all of that it became clear what had really happened" }],
    });
    expect(result.ok).toBe(false);
    if (!result.ok) expect(result.reasons[0]).toMatch(/13 words/);
  });

  it("rejects connectors that make up more than 15% of the words", () => {
    const short: Answer[] = [
      { id: "x", question: "q", text: "I started making music at home." },
      { id: "y", question: "q", text: "Now it is my whole life." },
    ];
    const result = checkPlan(short, {
      order: ["x", "y"],
      connectors: [{ before_id: "y", text: "Years passed and things slowly changed for me." }],
    });
    expect(result.ok).toBe(false);
    if (!result.ok) expect(result.reasons.join()).toMatch(/limit is 15%/);
  });

  it("rejects a number the writer never used", () => {
    const result = checkPlan(answers, {
      order: ["a", "c", "b"],
      connectors: [{ before_id: "c", text: "That changed in 2019." }],
    });
    expect(result.ok).toBe(false);
    if (!result.ok) expect(result.reasons[0]).toMatch(/"2019"/);
  });

  it("allows a number the writer did use", () => {
    const result = checkPlan(answers, {
      order: ["a", "c", "b"],
      connectors: [{ before_id: "c", text: "Then came 2024." }],
    });
    expect(result).toEqual({ ok: true });
  });

  it("rejects a name the writer never used", () => {
    const result = checkPlan(answers, {
      order: ["a", "c", "b"],
      connectors: [{ before_id: "c", text: "Then he met Wizkid." }],
    });
    expect(result.ok).toBe(false);
    if (!result.ok) expect(result.reasons[0]).toMatch(/"Wizkid"/);
  });

  it("allows a name the writer did use", () => {
    const result = checkPlan(answers, {
      order: ["a", "c", "b"],
      connectors: [{ before_id: "c", text: "Then Lagos got smaller." }],
    });
    expect(result).toEqual({ ok: true });
  });

  it("does not treat the first word of a sentence as a name", () => {
    const result = checkPlan(answers, {
      order: ["a", "c", "b"],
      connectors: [{ before_id: "c", text: "Still, something shifted. Slowly." }],
    });
    expect(result).toEqual({ ok: true });
  });
});

describe("assemble", () => {
  it("keeps every answer word for word and marks connectors separately", () => {
    const draft = assemble(answers, good);
    expect(draft.source).toBe("ai");
    expect(draft.segments).toEqual([
      { kind: "answer", id: "a", text: answers[0]!.text },
      { kind: "connector", text: "Then something shifted." },
      { kind: "answer", id: "c", text: answers[2]!.text },
      { kind: "connector", text: "That is why this matters." },
      { kind: "answer", id: "b", text: answers[1]!.text },
    ]);
    for (const answer of answers) expect(draft.markdown).toContain(answer.text);
    expect(draft.markdown.split("\n\n")).toHaveLength(3);
  });

  it("falls back to the writer's order with no added words", () => {
    const draft = plainAssembly(answers);
    expect(draft.source).toBe("fallback");
    expect(draft.segments.every((s) => s.kind === "answer")).toBe(true);
    expect(draft.markdown).toBe(answers.map((a) => a.text).join("\n\n"));
  });
});

describe("countWords", () => {
  it("ignores punctuation on its own", () => {
    expect(countWords("Hello — world , again")).toBe(3);
  });
});
