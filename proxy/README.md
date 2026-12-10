# Unblank proxy

A Cloudflare Worker that keeps the Anthropic API key off the phone and runs the two starter-flow AI calls.

| Endpoint | Body | Returns |
| --- | --- | --- |
| `POST /v1/questions` | `{ title, brief, regenerate?: { kind, avoid[] } }` | `{ questions: [{ kind, text }] }`: five questions, or one when regenerating |
| `POST /v1/draft` | `{ title, brief, answers: [{ id, question, text }] }` (2 to 5 answers) | `{ segments, markdown, source }` |

- **Questions** use `claude-haiku-5-5` at low effort. Each set is checked for exactly one question per kind, no yes/no openers and no repeat of the brief. A bad set is retried once; if it fails again, the proxy returns `502 questions_unavailable`.
- **Draft** uses `claude-sonnet-5-5`, which returns only an order and connector phrases, never answer text. The faithfulness check in `src/faithfulness.ts` then rejects any plan that:
  - leaves out or repeats an answer;
  - places a connector before the first answer, or two before one answer;
  - has a connector longer than 12 words;
  - has connectors making up more than 15% of the words;
  - has a connector that adds a name or number the writer didn't use.

  A rejected plan is retried once with the reasons. A second failure, a refusal or an API error falls back to the answers in the writer's order with nothing added (`source: "fallback"`).
- **Refusals:** server-side refusal fallback is on for the draft call (`fallbacks: "default"`). Haiku has no server-side fallback, so a declined questions call counts as a failed attempt.
- **Logs** record timings and counts only, never the writing.

## Commands

```bash
npm test          # unit + route tests, stubbed model
npm run typecheck
npm run smoke     # full round trip through the handler, stubbed model, no network
```

## Deploying (not done yet)

```bash
npx wrangler login
npx wrangler secret put ANTHROPIC_API_KEY   # paste the key at the prompt, never in chat or code
npx wrangler deploy
```

Not built yet (Phase 6): App Attest, per-device daily caps and a spend alert.
