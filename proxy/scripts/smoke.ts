// Runs one questions + draft round trip through the Worker handler with a
// stubbed model: no network, no API key, no cost. `npm run smoke`.
import { createHandler } from "../src/index.js";
import type { StarterModel } from "../src/types.js";

const model: StarterModel = {
  async questions({ kinds }) {
    const text: Record<string, string> = {
      context: "Where was his career before this single came out?",
      mainPoint: "What makes this single sound like him and nobody else?",
      story: "When did you first hear it, and what did you notice first?",
      tension: "What would a long-time fan miss about the older records?",
      takeaway: "What should a reader listen for when they press play?",
    };
    return kinds.map((kind) => ({ kind, text: text[kind] ?? "What else matters here?" }));
  },
  async draftPlan({ answers }) {
    const ids = answers.map((a) => a.id);
    return {
      order: [ids[0]!, ids[2]!, ids[1]!],
      connectors: [{ before_id: ids[2]!, text: "Then I heard the demo." }],
    };
  },
};

const handler = createHandler(() => model);
const post = (path: string, body: unknown) =>
  handler.fetch(
    new Request(`https://local${path}`, { method: "POST", body: JSON.stringify(body) }),
    {},
  );

const title = "The turning point";
const brief = "Why his new single marks the moment his sound grew up.";

const questions = await post("/v1/questions", { title, brief });
console.log("POST /v1/questions ->", questions.status);
console.log(JSON.stringify(await questions.json(), null, 2));

const draft = await post("/v1/draft", {
  title,
  brief,
  answers: [
    { id: "q1", question: "Context?", text: "He started out making songs for friends at parties in Lagos." },
    { id: "q2", question: "Main point?", text: "This is the first single where the sound is fully his." },
    { id: "q3", question: "Story?", text: "The drums sounded older and slower, almost patient." },
  ],
});
console.log("\nPOST /v1/draft ->", draft.status);
console.log(JSON.stringify(await draft.json(), null, 2));
