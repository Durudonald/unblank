import { describe, expect, it } from "vitest";
import worker, { createHandler } from "../src/index.js";
import { fiveGoodQuestions, stubModel } from "./stub-model.js";

const base = "https://proxy.test";
const validQuestions = { title: "The turning point", brief: "Why his new single marks the moment his sound grew up." };
const validDraft = {
  ...validQuestions,
  answers: [
    { id: "q1", question: "Context?", text: "He started out making songs for friends at parties." },
    { id: "q2", question: "Story?", text: "The first time I heard the demo the drums sounded older." },
  ],
};

function post(path: string, body: unknown): Request {
  return new Request(base + path, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

describe("worker routes", () => {
  it("returns five questions", async () => {
    const { model } = stubModel({ questions: [fiveGoodQuestions] });
    const response = await createHandler(() => model).fetch(post("/v1/questions", validQuestions), {});
    expect(response.status).toBe(200);
    const body = (await response.json()) as { questions: unknown[] };
    expect(body.questions).toHaveLength(5);
  });

  it("trims inputs before sending them to the model", async () => {
    const { model, calls } = stubModel({ questions: [fiveGoodQuestions] });
    await createHandler(() => model).fetch(
      post("/v1/questions", { title: "  The turning point  ", brief: `  ${validQuestions.brief}  ` }),
      {},
    );
    expect(calls.questions[0]!.title).toBe("The turning point");
    expect(calls.questions[0]!.brief).toBe(validQuestions.brief);
  });

  it("returns 502 when questions are unusable twice", async () => {
    const { model } = stubModel({ questions: [[], []] });
    const response = await createHandler(() => model).fetch(post("/v1/questions", validQuestions), {});
    expect(response.status).toBe(502);
    expect(await response.json()).toEqual({ error: "questions_unavailable" });
  });

  it("returns a draft", async () => {
    const { model } = stubModel({ draft: [{ order: ["q2", "q1"], connectors: [] }] });
    const response = await createHandler(() => model).fetch(post("/v1/draft", validDraft), {});
    expect(response.status).toBe(200);
    const body = (await response.json()) as { source: string; markdown: string };
    expect(body.source).toBe("ai");
    expect(body.markdown.startsWith("The first time")).toBe(true);
  });

  it("rejects a brief under 20 characters", async () => {
    const { model, calls } = stubModel({});
    const response = await createHandler(() => model).fetch(
      post("/v1/questions", { title: "T", brief: "Too short" }),
      {},
    );
    expect(response.status).toBe(400);
    expect(calls.questions).toHaveLength(0);
  });

  it("rejects a draft with fewer than two answers (SF-6)", async () => {
    const { model } = stubModel({});
    const response = await createHandler(() => model).fetch(
      post("/v1/draft", { ...validDraft, answers: validDraft.answers.slice(0, 1) }),
      {},
    );
    expect(response.status).toBe(400);
  });

  it("rejects duplicate answer ids", async () => {
    const { model } = stubModel({});
    const dup = { ...validDraft, answers: [validDraft.answers[0], validDraft.answers[0]] };
    const response = await createHandler(() => model).fetch(post("/v1/draft", dup), {});
    expect(response.status).toBe(400);
  });

  it("rejects bad JSON, wrong methods, unknown paths and huge bodies", async () => {
    const handler = createHandler(() => stubModel({}).model);
    expect((await handler.fetch(post("/v1/questions", "{nope"), {})).status).toBe(400);
    expect((await handler.fetch(new Request(base + "/v1/questions"), {})).status).toBe(405);
    expect((await handler.fetch(post("/v1/other", {}), {})).status).toBe(404);
    const huge = { ...validQuestions, padding: "x".repeat(70_000) };
    expect((await handler.fetch(post("/v1/questions", huge), {})).status).toBe(413);
  });

  it("reports a missing API key without calling anything", async () => {
    const response = await worker.fetch(post("/v1/questions", validQuestions), {});
    expect(response.status).toBe(500);
    expect(await response.json()).toEqual({ error: "server_misconfigured" });
  });
});
