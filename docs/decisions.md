# Key decisions

A reader's digest of the decision records in [`docs/decisions/`](decisions/) (300+ ADRs, active and archived; numbers are permanent). Each entry is a real decision from this repo, with the date it was made and the record it comes from. Quotes from the owner are paraphrased in English; the records keep the Korean originals.

## Production

| Date | Decision | Why | Record |
|---|---|---|---|
| 2026-08-01 | One polite register (해요체) everywhere, never mixed in one paragraph. Kept as absolute rule #1 in `CLAUDE.md`. | Mixed registers were the most visible failure in early drafts. | [ADR-0001](decisions/0001-honorific-haeyo-only.md) |
| 2026-08-02 | Video clips come from a Kling subscription (via Higgsfield), not per-second Veo pricing. Monthly cap; over the cap, that week ships card news only. | Measured cost per reel dropped from about $X to about $X. Accepted cost: a fixed subscription and lower quality than Veo. | [ADR-0008](decisions/0008-video-kling-subscription-over-veo.md) |
| 2026-08-23 | Benchmarks may be fetched while logged out from public pages; no logged-in scraping, no fake accounts, no comment bodies. Structure is borrowed, output is never copied. | URLs were piling up waiting for a human to take screenshots. The boundary keeps the legally defensible part only. | [ADR-0045](decisions/0045-public-logged-out-fetch-allowed.md) |
| 2026-08-19 | Every face on screen acts, including the parents; the other person's expression is the opposite beat of the main emotion. | Without an instruction the image model drew smiling parents in a rushed-morning scene. | [ADR-0035](decisions/0035-every-face-on-screen-acts.md) |
| 2026-09-06 | The default reel format is "translating what the child really means" (속마음 번역). The sitcom track is kept but demoted, not deleted. | Laughs do not create follows; helping a parent read their own child does. | [ADR-0342](decisions/0342-the-axis-returns-to-mind-reading.md) |
| 2026-10-01 | An empty field must fail, not silently fall back to an old design. One source of defaults (`brand/reel-defaults.json`) and a lint rule (`S123`) watch it; `new-reel.sh` scaffolds a new episode with every field set. | The owner found six problems in one nearly finished episode; most came from blank fields the template filled with the old look. | [ADR-0575](decisions/0575-an-empty-field-must-not-mean-the-old-design.md) |
| 2026-10-06 | Dialogue cuts are one image + one audio → one clip, untouched. | Lip-sync kept failing. The cause was not the model: our pipeline adjusted timing in six places; working pipelines touch it in one. | [ADR-0662](decisions/0662-dialogue-cuts-are-one-image-one-audio-one-clip-untouched.md) (refined by ADR-0725, 2026-10-21) |
| 2026-09-19 | Three gates — reach, watch-through, follow — are measured separately. No combined score until there are 20 episodes. | In real results no episode won more than one gate; ranking on one axis hid what each episode lacked. | [ADR-0439](decisions/0439-three-gates-and-whose-side-the-title-takes.md) |

## Human gates

| Date | Decision | Why | Record |
|---|---|---|---|
| 2026-09-02 | Uploading to Buffer **is** the publish approval. After upload: archive the episode → push → PR → merge, as one step. | The owner said so directly; it removes a separate "approve" message and keeps the archive in step with what was posted. | [ADR-0186](decisions/0186-buffer-upload-is-the-approval.md) |
| 2026-09-20 | No paid clip generation before the owner has seen the scene images. `approve-scenes.sh` records a hash of those exact images; `gen-clips.sh` will not spend a credit without it. | Re-rendering "just one image" after approval was the most expensive mistake; a hash makes the approval apply to those images only. | `CLAUDE.md` (Automation boundary) |

## Running many Claude Code sessions in one repo

| Date | Decision | Why | Record |
|---|---|---|---|
| 2026-09-02 | "Done" means merged to `main`. `branch-finish.sh` pushes, opens a PR, runs the gate and merges. | Finished work sat in open PRs while other sessions branched from a stale base. | [ADR-0170](decisions/0170-finish-means-arrival-not-a-pull-request.md) |
| 2026-09-02 | Episode branches merge automatically too, and `ship-check` becomes a hard gate in exchange. | An extra condition one session added ("don't auto-merge episodes") silently blocked the owner's instruction. If a human won't look, a machine must. | [ADR-0177](decisions/0177-episodes-merge-automatically-and-ship-check-is-hard.md) |
| 2026-09-02 | ADR, rule and episode numbers are **claimed** from a shared ledger, never counted. | Parallel sessions counted the same "next number" and collided; the ledger existed but nothing made sessions use it mid-branch. | [ADR-0174](decisions/0174-adr-numbers-are-claimed-not-counted.md) |
| 2026-09-02 | "Clean" does not mean "unused": ask live sessions before deleting a worktree. | A cleanup deleted three worktrees that live sessions were using; their hooks vanished and their shells were blocked. | [ADR-0205](decisions/0205-a-clean-worktree-is-not-an-unused-one.md) |
| 2026-09-03 | Artifacts made in a worktree must be copied back to the main checkout. | Generated media existed only in worktrees and died when those were removed. | [ADR-0236](decisions/0236-artifacts-born-in-a-worktree-must-come-home.md) |
| 2026-10-30 | The owner talks to one manager chat only. The manager splits work into worker lanes (`kit-worker`) and has the result reviewed by a different model (`kit-reviewer-opus` / `-sonnet`). Workers never ask the owner directly. | 4–6 sessions were each asking the owner questions separately. | [ADR-0758](decisions/0758-the-owner-talks-only-to-the-manager-chat.md) |

## Keeping the harness light

| Date | Decision | Why | Record |
|---|---|---|---|
| 2026-09-22 | Retire lint rules instead of deleting them (`RETIRED_RULES` in `check-storyboard.py`). | Rules with no backing decision and zero failures cost reading time; deleting them would break citations. | [ADR-0483](decisions/0483-the-harness-is-heavy-not-fat.md) |
| 2026-10-05 | Document diet. The test for keeping a document: can a new session make one episode correctly without it? Archive, don't delete; ADR numbers stay valid. | `CLAUDE.md` had reached 511 lines loaded every session; 559 ADR links were found broken. | [ADR-0634](decisions/0634-document-diet-the-ruler-is-whether-a-new-session-can-make-an-episode-without-it.md) |
