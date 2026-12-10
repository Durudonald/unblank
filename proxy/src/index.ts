import { z } from "zod";
import { anthropicStarterModel } from "./anthropic.js";
import { buildDraft, QuestionsUnavailableError, starterQuestions } from "./starter.js";
import { QUESTION_KINDS, type StarterModel } from "./types.js";

export interface Env {
  ANTHROPIC_API_KEY?: string;
  QUESTIONS_MODEL?: string;
  DRAFT_MODEL?: string;
}

/** Same limits as the app (SF-1, SF-6), so a modified client can't send more. */
const MAX_BODY_BYTES = 64 * 1024;
const MAX_ANSWER_CHARS = 6000;

const trimmed = (min: number, max: number) =>
  z.string().transform((s) => s.trim()).pipe(z.string().min(min).max(max));

const QuestionsRequest = z.object({
  title: trimmed(1, 120),
  brief: trimmed(20, 500),
  regenerate: z
    .object({ kind: z.enum(QUESTION_KINDS), avoid: z.array(z.string().max(300)).max(5) })
    .optional(),
});

const DraftRequest = z.object({
  title: trimmed(1, 120),
  brief: trimmed(20, 500),
  answers: z
    .array(
      z.object({
        id: z.string().min(1).max(64),
        question: z.string().max(300),
        text: trimmed(1, MAX_ANSWER_CHARS),
      }),
    )
    .min(2)
    .max(5)
    .refine((answers) => new Set(answers.map((a) => a.id)).size === answers.length, "answer ids must be unique"),
});

export function createHandler(makeModel: (env: Env) => StarterModel) {
  return {
    async fetch(request: Request, env: Env): Promise<Response> {
      const url = new URL(request.url);
      const route = url.pathname;
      if (route !== "/v1/questions" && route !== "/v1/draft") {
        return json(404, { error: "not_found" });
      }
      if (request.method !== "POST") {
        return json(405, { error: "method_not_allowed" }, { allow: "POST" });
      }

      const body = await readJson(request);
      if (!body.ok) return json(body.status, { error: body.error });

      let model: StarterModel;
      try {
        model = makeModel(env);
      } catch {
        return json(500, { error: "server_misconfigured" });
      }

      const started = Date.now();
      if (route === "/v1/questions") {
        const parsed = QuestionsRequest.safeParse(body.value);
        if (!parsed.success) return invalid(parsed.error);
        try {
          const questions = await starterQuestions(model, parsed.data);
          logEvent("questions", { ms: Date.now() - started, count: questions.length });
          return json(200, { questions });
        } catch (error) {
          if (error instanceof QuestionsUnavailableError) {
            logEvent("questions_unavailable", { ms: Date.now() - started, reasons: error.reasons.length });
            return json(502, { error: "questions_unavailable" });
          }
          logEvent("questions_error", { ms: Date.now() - started, error: error instanceof Error ? error.name : "unknown" });
          return json(502, { error: "upstream_error" });
        }
      }

      const parsed = DraftRequest.safeParse(body.value);
      if (!parsed.success) return invalid(parsed.error);
      const draft = await buildDraft(model, parsed.data, logEvent);
      logEvent("draft", { ms: Date.now() - started, source: draft.source, answers: parsed.data.answers.length });
      return json(200, draft);
    },
  };
}

async function readJson(
  request: Request,
): Promise<{ ok: true; value: unknown } | { ok: false; status: number; error: string }> {
  const length = Number(request.headers.get("content-length") ?? "0");
  if (length > MAX_BODY_BYTES) return { ok: false, status: 413, error: "body_too_large" };
  const text = await request.text();
  if (new TextEncoder().encode(text).length > MAX_BODY_BYTES) {
    return { ok: false, status: 413, error: "body_too_large" };
  }
  try {
    return { ok: true, value: JSON.parse(text) };
  } catch {
    return { ok: false, status: 400, error: "invalid_json" };
  }
}

function invalid(error: z.ZodError): Response {
  return json(400, {
    error: "invalid_request",
    issues: error.issues.map((issue) => ({ path: issue.path.join("."), message: issue.message })),
  });
}

function json(status: number, body: unknown, headers: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8", ...headers },
  });
}

/** Logs timings and counts only: never titles, briefs or answers (privacy NFR). */
function logEvent(event: string, detail: Record<string, unknown>): void {
  console.log(JSON.stringify({ event, ...detail }));
}

export default createHandler((env) => {
  if (!env.ANTHROPIC_API_KEY) throw new Error("ANTHROPIC_API_KEY is not set");
  return anthropicStarterModel({
    apiKey: env.ANTHROPIC_API_KEY,
    questionsModel: env.QUESTIONS_MODEL,
    draftModel: env.DRAFT_MODEL,
  });
});
