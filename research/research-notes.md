# Research notes: writer complaints and design references

10 December 2026 · Phase 1 research (plan: "Design and interaction › Research first")

## How this was gathered

- **Reddit was not reachable.** Reddit blocks automated search, fetching and browsing, so the r/Substack, r/writing, r/blogging and r/iOSProgramming pass still needs doing by hand. Budget 30 minutes and use it to confirm or reorder the top 10 below.
- **What was used instead: App Store reviews.** These are the most recent US reviews of seven apps, and only the 1 to 3 star ones were kept: **487 reviews** in total. By app: Ulysses 106, Day One 91, Bear 82, iA Writer 62, Craft 60, Drafts 51 and Substack 35.
- **How the themes were counted.** Reviews were tagged by keyword, and one review can carry several themes. Treat the counts as a rough ranking, not exact figures. The full log is in [complaints-log.csv](complaints-log.csv), with one row per review: app, stars, themes, title and text.
- **Design references:** Mobbin (iOS). iA Writer, Ulysses and Day One have no screens on Mobbin, so the references come from apps with the same patterns.

## Complaint counts

| Theme | Total | iA Writer | Ulysses | Bear | Craft | Day One | Drafts | Substack |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Subscription or pricing | 123 | 5 | 40 | 13 | 18 | 30 | 13 | 4 |
| Crashes, bugs, lag | 86 | 17 | 10 | 13 | 8 | 23 | 9 | 6 |
| Lost text | 81 | 8 | 13 | 18 | 10 | 21 | 8 | 3 |
| UI clutter or unwanted redesign | 64 | 5 | 12 | 15 | 13 | 8 | 6 | 5 |
| Formatting and visible markup | 60 | 11 | 12 | 12 | 11 | 7 | 6 | 1 |
| Search and organisation | 55 | 9 | 6 | 14 | 14 | 8 | 3 | 1 |
| Export, paste, publishing | 54 | 7 | 8 | 13 | 10 | 6 | 7 | 3 |
| Unwanted or pushy AI | 50 | 5 | 1 | 1 | 12 | 29 | 1 | 1 |
| Sync | 44 | 11 | 8 | 16 | 1 | 6 | 2 | 0 |
| Typing, cursor, keyboard, undo | 42 | 8 | 5 | 8 | 5 | 9 | 3 | 4 |
| Nagging (review prompts, popups, emails) | 24 | 5 | 2 | 2 | 3 | 2 | 6 | 4 |

Most Substack app reviews are about reading (the feed, notifications and paywalls), not writing. The Substack paste problem shows up more on forums: one ProseMirror forum post reports that line breaks and formatting behave unpredictably in Substack's editor, and Google Docs is a known source of broken bold and italic markup when pasting.

## Top 10 complaints as design inputs

1. **Lost text.** Reviewers describe notes that vanished after an update, chunks of text that disappeared, and resets that wiped everything. This confirms ED-2, LB-3, LB-4 and the 100-kill test as the top priorities. *Design input:* the user should be able to see that their work is safe. Add a quiet "Saved" state, make History easy to find, and show Recently Deleted in the library.
2. **Subscriptions and paywalls.** This is the biggest theme overall, and Ulysses and Day One get the most of it. Reviewers are angry about having to pay to write anything at all, prices doubling, and having to enter a card for a trial. *Design input:* decide the open pricing question with this in mind. Writing, the editor and export should never sit behind a paywall; any cap should apply only to the AI starter sessions. Avoid a card-up-front trial.
3. **Unwanted or pushy AI.** This is Day One's second biggest complaint (29). Typical reactions are "AI in a journaling app?" and "shoving AI features in your face". It's the strongest evidence for the core promise. *Design input:* AI shows up only inside the starter flow, behind consent, and never in the editor. Use the "your words, not ours" message in the App Store listing.
4. **Crashes, freezes and typing lag.** Reviewers report lag above about 400 words in Ulysses on an iPad, slow typing in Craft, and iA bugs since 8.1. *Design input:* test typing speed on the iPhone XR with a 5,000-word piece in week 1, not in the polish phase.
5. **Visible Markdown symbols.** "Always-visible Markdown markup" in Ulysses, and "a bunch of asterisks to delete" in Bear. *Design input:* store the text as Markdown but show it as rich text. Hide the symbols, and when someone types `#` or `>` as a shortcut, convert it to formatting (ED-6).
6. **Clutter and redesigns that move things around.** Examples: Bear 2.0 moved the toolbar, Ulysses "drifted from its philosophy", and Drafts buried the undo button. *Design input:* keep the toolbar small and in the same place, and keep undo and redo always one tap away. That means Undo stays visible even though the toolbar otherwise shows only on selection.
7. **Export that doesn't match what's on screen.** Reviewers mention Bear exporting at a different font size than shown, Craft's PDF export silently doing nothing, and iA's print templates having text that's too small. *Design input:* show a preview before the PDF export, confirm every export with a haptic or toast, and set PDF body text at 11 to 12 pt.
8. **Sync breaks without the user knowing.** Examples: Bear's sync broke after an iOS update, and laptop and phone "disconnect" for months without anyone noticing. *Design input:* show iCloud sync status in Settings with a last-synced time, and save a conflict copy rather than overwriting.
9. **Search and organisation.** Reviewers dislike Bear's tag-only model, can't find their writing in iA, and find organisation in Craft "horrid". *Design input:* for v1, a single list sorted by last edited plus full-text search is enough, as long as search is fast and covers the body text.
10. **Nagging.** Reviewers complain about review prompts that ignore the system setting, upgrade pop-ups, and emails. *Design input:* use only `SKStoreReviewController`, and only after a successful export. No pop-ups while writing.

Also mentioned, but too rarely to rank: no OLED black theme, low-contrast grey text, no way to start a numbered list at a number other than 1, and external keyboard bugs on iPad.

## Design references (Mobbin)

**Editor, empty state and while typing**
- [stoic. editor](https://mobbin.com/screens/158f9f05-a346-462d-9929-7ddc368d3614): a large placeholder, nothing but the keyboard, and a single pill-shaped AI action ("Go deeper") floating above it. This is the right level of quiet for our editor.
- [Notion new page](https://mobbin.com/screens/e1f4852b-5b5c-4f70-858d-bb024afd4dc2): a blank page with template chips above the keyboard. This is a useful model for offering "Start with questions" versus "Blank page" (SF-9) without a dialog.
- [Brainly new note](https://mobbin.com/screens/e037e2f0-32b1-4fa5-a514-1dde7d694034): a large title placeholder, a lighter body placeholder, and floating Cancel and Save buttons. This is a good layout for the title and brief screen.
- [Obsidian editor](https://mobbin.com/screens/2994b4b9-84f2-43d4-9ef7-8680b675c718): what to avoid. The Markdown symbols are visible (`**Midtown**`) and the toolbar has nine icons.

**Formatting toolbar**
- [Luma description editor](https://mobbin.com/screens/28a12c18-ca17-4ac5-8a63-55bb6128844d): a single pill holding H1, H2, B, I, link, the two list types and quote, which is exactly the ED-1 set, plus a keyboard-dismiss button. This is the closest match to what we need.
- [Linear Mobile](https://mobbin.com/screens/8025f5e1-9089-4a89-b09f-bde5445d4d4f): a smaller floating pill with only B, I, strikethrough and link.
- [Spotify for Creators](https://mobbin.com/screens/d236a4f7-d9a5-4079-88fc-d055575448eb): a plain icon row with a character count on the right. This is a good spot for the live word count (ED-4).

**Answering one question at a time (starter flow)**
- [Liven reflection](https://mobbin.com/screens/649f920a-6755-4d42-9222-edac86f65a92): a progress bar, a "1/3" counter, a bold question, a large writing area and Continue at the bottom. This is the closest model for screen 3.
- [stoic. guided question](https://mobbin.com/screens/13a24357-4507-40ac-b83a-772321354bd1): the question sits as a heading inside the editor and the answer continues below it, with a single "next" arrow. This makes answers feel like writing, not form-filling.
- [Calm Sleep prompt](https://mobbin.com/screens/7728b55a-7a1d-410a-aa78-331664107a3e): the question sits on a dark header and the answer goes on a white card sheet. This would work well for the "cards being dealt" motion.
- [Ahead exercise](https://mobbin.com/screens/aef7519a-2891-4779-a70b-ca9663bcc0ae): segmented progress ("1 out of 6") at the top.

**Onboarding**
- [5 Minute Journal onboarding](https://mobbin.com/flows/d1314d72-f008-43e0-8cac-19bef9ae1dd6): a warm serif headline, and a "setting things up" checklist at the end. Borrow the type and tone, not the length (8 screens).
- [ABY Journal onboarding](https://mobbin.com/flows/93f83efc-50a0-448f-8a82-a548476b7d0c): a gradient background with one question per screen. At 12 screens it's too long; our plan says 2.

**Export**
- [Raycast export menu](https://mobbin.com/screens/c87188d1-b228-4cd2-94a8-822d10bb8de6): a plain "Export As" menu (Plain Text, Markdown, HTML) with the character count at the bottom.
- [Crouton PDF export](https://mobbin.com/screens/33d23869-c4f4-4e7e-854b-06f26f489d9f): a live PDF preview with toggles for what to include and an Export button. This fixes complaint 7.
- [Unfold export sheet](https://mobbin.com/screens/d1c0043f-18aa-452b-9b0e-a627216a8bb8): a bottom sheet with three large round actions (To device, PDF, Other apps). This is a simple layout for our export sheet.

## What changes in the plan

- Move a typing-performance test on the iPhone XR into Phase 1. Complaint 4 shows that typing speed is the thing reviewers punish fastest.
- Keep Undo visible while the toolbar is hidden (complaint 6). This refines the motion principle "the toolbar appears only on selection".
- Add a PDF preview step to EX-1 (complaint 7).
- Add a sync status row to Settings (complaint 8).
- Pricing: whatever is decided, the editor and export stay free; only AI starter sessions are capped (complaint 2).

## Sources

- App Store customer reviews RSS, US store, most recent reviews, pulled 10 Dec 2026 (log: [complaints-log.csv](complaints-log.csv))
- [Baffling text formatting issue, ProseMirror in Substack](https://discuss.prosemirror.net/t/baffling-text-formatting-issue-prosemirror-in-substack/3138)
- [Copy-pasting from Google Docs loses formatting (Obsidian forum)](https://forum.obsidian.md/t/copy-pasting-from-google-docs-looses-formatting-and-wraps-text-in/105199)
- [Prompts, "a writing app that doesn't write for you" (Product Hunt)](https://www.producthunt.com/p/prompts-3/prompts-4): the closest competitor to the core promise; worth a look
- Mobbin screens and flows linked above
