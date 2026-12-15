# Little Tale Reels — an agent pipeline that makes Instagram reels

**What it is.** A Claude Code project that plans, writes, illustrates, animates and schedules short Instagram reels for *Little Tale*, a picture-book app for 4–8 year olds. Claude Code agents do the production. One person approves the draft and approves publishing. That is the whole human job.

**Why it is here.** It is a working example of how I use Claude Code on a real, running workload: a written contract (`CLAUDE.md`), specialist agents, skills, hooks that block unsafe git moves, 29 `check-*` lint gates, 133 shell tests, and 300+ decision records written as the system changed. The history below is the real one (2,875 commits, 2026-08-02 → 2026-10-30); it was filtered only to remove third-party material and large media (see [What was removed](#what-was-removed-from-this-public-copy)).

> Content is in Korean (the audience is Korean parents). Code, file names and this README are readable without Korean.

---

## The pipeline in one picture

```mermaid
flowchart LR
    L[(Performance ledger<br/>data/insights · not in this copy)] --> PP[performance-planner<br/>next 3 topics from real results]
    TS[trend-scout<br/>public trends, YouTube API] --> PP
    PP --> RW[reel-writer<br/>storyboard.json script]
    RW --> TV[teacher-voice<br/>rewrites the 'teacher' lines]
    TV --> REF{{script gates<br/>check-storyboard.py · check-brief.py}}
    REF --> G1([👤 Gate 1 · draft approval<br/>script, then scene images])
    G1 --> RD[reel-designer<br/>scene images + clips]
    RD --> CI[cinematographer<br/>camera · light per cut]
    CI --> SS[script-supervisor<br/>who speaks vs. whose mouth moves]
    SS --> GATES{{render gates<br/>check-render.py · ship-check.sh}}
    GATES --> G2([👤 Gate 2 · publish<br/>upload to Buffer = approval])
    G2 --> PUB[publish-buffer.sh<br/>scheduled post · archive · merge]
    PUB --> PA[performance-analyst<br/>what moved, one thing to change]
    PA --> L

    classDef human fill:#ffe9a8,stroke:#b58900,color:#000;
    class G1,G2 human;
```

- **Gate 1 — draft approval.** The person reads the script, then looks at the scene images. Paid video generation will not start without a recorded approval: `scripts/approve-scenes.sh` stores a hash of the exact images, and `gen-clips.sh` refuses to spend a credit without it. Re-render one image and the approval breaks. ([CLAUDE.md](CLAUDE.md), "Automation boundary")
- **Gate 2 — publish.** Uploading the finished reel to Buffer *is* the approval ([ADR-0186](docs/decisions/0186-buffer-upload-is-the-approval.md)). `publish-buffer.sh` checks the caption format before upload and rejects wrong time slots; after upload it archives the episode, pushes, opens a PR and merges.
- Everything between the gates runs without a human: topic choice, script, lint, images, clips, voice (TTS), subtitles, composition, caption.

## How I built this with Claude Code

Everything below is in the repo. Paths are clickable.

| Piece | What it does | Where |
|---|---|---|
| **Contract** | Always-loaded rules: brand voice, "no product ads in the body", "facts are never guessed", "done = merged to main". | [`CLAUDE.md`](CLAUDE.md) |
| **Agents (11)** | 8 production roles (trend-scout, performance-planner, reel-writer, teacher-voice, reel-designer, cinematographer, script-supervisor, performance-analyst) + 3 orchestration roles: `kit-worker` builds one assigned slice in its own worktree, `kit-reviewer-opus` / `kit-reviewer-sonnet` review it read-only **with a different model from the one that built it**. | [`.claude/agents/`](.claude/agents/) |
| **Skills (9)** | `make-reel` (the end-to-end reel procedure), `littletale-script`, `make-cardnews`, `collect-trends`, `parallel-work` (manager splits work into worker lanes), `finish-session`, and three `cockpit-*` skills that turn approvals from an admin screen into pipeline steps on a schedule. | [`.claude/skills/`](.claude/skills/) |
| **Hooks (7)** | Run on every tool call. `guard-git-staging.py` blocks `git add -A` (several sessions share one tree). `guard-worktree-add.py` forces worktrees inside the repo so hooks still apply there. `warn-lane-overlap.py` and `warn-stale-file.py` warn when another session is editing the same file or the file is behind `origin/main`. `warn-merge-owner.py` warns when someone else owns the merge. | [`.claude/hooks/`](.claude/hooks/), [`.claude/settings.json`](.claude/settings.json) |
| **Lint gates (29)** | Scripts that read an artifact and fail loudly: `check-storyboard.py` (script contract), `check-render.py` (frames), `check-comment.py` (caption format), `check-harness.py` (cross-file contracts and "silently wrong" spots), `check-adr-citations`, … | [`scripts/check-*`](scripts/) |
| **Tests (133)** | One `X.test.sh` per script, run by `run-tests.sh`, which fails on "0 tests found" and kills hung tests. | [`scripts/*.test.sh`](scripts/), [`scripts/run-tests.sh`](scripts/run-tests.sh) |
| **Merge gate** | No CI and no human reviewer existed, so `premerge-check.sh` is the only judge. It runs on the *merged* state with `origin/main`, because two green branches can merge into a red main (this happened; see the script header). | [`scripts/premerge-check.sh`](scripts/premerge-check.sh), [`scripts/branch-finish.sh`](scripts/branch-finish.sh) |
| **Audits (6)** | Slash commands that review hooks/retention, brand consistency, copy, feed cohesion, funnel, backlog. They write a report and a patch proposal; they never edit files. | [`.claude/commands/audit/`](.claude/commands/audit/) |
| **Decisions** | Every hard-to-reverse choice is an ADR with context, decision and consequences. Numbers are *claimed* from a shared ledger (`adr-claim.sh`), not counted, because parallel sessions kept colliding. | [`docs/decisions/`](docs/decisions/), summary in [`docs/decisions.md`](docs/decisions.md) |
| **Evaluation** | Scorecard with pass lines, sample sizes and expiry per rule; `score-rules.py` judges rules against the performance ledger. Three gates (reach, watch time, follows) are judged separately. | [`docs/SCORECARD.md`](docs/SCORECARD.md), [`scripts/score-rules.py`](scripts/score-rules.py) |

Patterns worth looking at:

1. **Rules that matter are enforced by code, not prose.** When a rule lived only in a doc, another session read an older doc and undid it. Retired features are blocked by a guard script, not by a note (`scripts/_threads_retired.py`).
2. **Money is behind a human checkpoint.** The only steps that cost money (image-to-video credits) sit behind a hashed approval.
3. **Parallel sessions are the normal case.** Branch scripts, claimed numbers, lane warnings and the merge-owner lock all exist because 4–6 Claude Code sessions worked in this repo at once.
4. **Cross-model review.** Work built by one model is reviewed by another (`kit-reviewer-*`).
5. **Lessons are written down where the next session will read them** — [`docs/LESSONS.md`](docs/LESSONS.md) (what not to retry) and [`docs/EXTERNAL-FACTS.md`](docs/EXTERNAL-FACTS.md) (platform facts with a checked date and an expiry date).

## Repository map

```
CLAUDE.md                 contract loaded every session
.claude/agents|skills|hooks|commands   the Claude Code harness
scripts/                  pipeline steps, check-* gates, *.test.sh tests
brand/                    design tokens, templates, cast, acting map, image prompts
docs/                     specs (REEL-MASTER, SUBSTANCE, CAPTION-COMMENT, …), LESSONS, decisions/
data/                     performance ledger, judgments, keyword lists
output/drafts|held|…      per-episode JSON/text (images and video removed)
tests/fixtures/           test inputs
ops/                      scheduled prompts, admin cockpit
```

Start with [`docs/REEL-MASTER.md`](docs/REEL-MASTER.md) (one page: the current reel format end to end) and [`.claude/skills/make-reel/SKILL.md`](.claude/skills/make-reel/SKILL.md).

## How to run

Requirements: macOS or Linux, bash, Python 3, `git`, `ffmpeg`, Google Chrome (for HTML → frame rendering), [Claude Code](https://claude.com/claude-code).

```bash
# 1. tests and lint (no API keys needed)
./scripts/run-tests.sh
python3 scripts/check-harness.py

# 2. make a reel (needs keys in .env, see below)
claude            # open Claude Code in this folder, then say: "릴스 만들어줘" (make a reel)
./scripts/new-reel.sh 2026-12-01-my-topic "Title line one//line two"   # scaffold one episode
```

**Tests.** Local full run (`./scripts/run-tests.sh --jobs 6`, about 12 minutes): 93 of 111 test files pass. The 18 that fail are listed with reasons in [`.github/ci/known-failing.txt`](.github/ci/known-failing.txt): 13 already failed on the private repo, 5 need data or a branch setup this public copy does not have. The slow pipeline tests (rendering, ffmpeg composition, voice, publishing) are local-only. CI (`.github/workflows/ci.yml`) runs `check-harness.py` and the 70 fast tests in [`.github/ci/fast-tests.txt`](.github/ci/fast-tests.txt) on a macOS runner.

Keys read from `.env` (never committed): `GEMINI_API_KEY` (scene images), `BUFFER_API_KEY` (scheduling), `TYPECAST_API_KEY` / `ELEVENLABS_API_KEY` (TTS), `YOUTUBE_API_KEY` (trend data), plus a Higgsfield login for video clips. The character reference sheets and brand art were removed from this copy, so image generation will not match the real show without your own reference images in `brand/assets/`.

## What was removed from this public copy

The history was rewritten with `git filter-repo` from the private working repo:

- Screenshots of other creators' Instagram posts used as benchmarks (`data/inbox/`) — not mine to publish.
- Scraped YouTube/trend/research data (`data/youtube/`, `data/research/`, `data/trends/`, `data/shorts/`) — contains other people's text and contact details.
- All generated images, video and audio (episode renders, brand art, music, sound effects), outside a few small test fixtures.
- A startup-program application (`docs/pitch/`), session memory files, hand-over notes.
- Personal email replaced with a GitHub noreply address in commits and files; local paths replaced with `~/`.
- Business figures: the performance ledger (`data/insights/`), the cost sheet (`docs/COST.md`) and the business-direction doc (`docs/DIRECTION.md`) are gone from every commit. Elsewhere, our own view, reach, follower, like and save counts read `N`, dollar costs read `$X`, won amounts read `N원`, and the matching numeric fields in `data/episodes.json` are `null`. Ratios and test fixtures were kept.
- Other creators' accounts: every third-party handle reads `@benchmark_a`, `@benchmark_b`, … (one name per account, the same everywhere), links to their posts use placeholder post IDs (`RefPost0001` …), and named channels read "유튜브 채널 A" and so on.
- Buffer channel and organization IDs read `BUFFER_CHANNEL_IG_KR`, `BUFFER_CHANNEL_THREADS`, `BUFFER_ORG_ID` and similar; set your own to publish.

**Aside** appears in many files. It is the name of another AI development environment the owner uses (a tool, not a person); it handled card news and Threads while this repo made reels.

Commits that only touched removed files disappeared (2,943 → 2,875). Nothing was added to the old history.

---

## 한국어 요약

**Little Tale Reels**는 어린이 동화책 앱 *Little Tale*의 인스타그램 릴스를 만드는 Claude Code 프로젝트입니다. 주제 선정, 대본, 그림, 영상, 자막, 캡션, 예약 발행까지 에이전트가 하고, 사람은 **초안 승인**과 **발행 승인** 두 곳에서만 판단합니다. 돈이 드는 영상 생성은 그림 승인 기록(해시)이 없으면 시작되지 않습니다.

이 저장소에서 볼 것은 Claude Code로 실제 운영 시스템을 만든 방식입니다: 작업 계약(`CLAUDE.md`), 에이전트 11개(제작 8 + 관리자·일꾼·교차 모델 검수 3), 스킬 9개, 훅 7개, `check-*` 검사기 29개, 테스트 133개, 머지 게이트(`premerge-check.sh`), 결정 기록(ADR) 300여 건. 커밋 이력 2,875개는 실제 이력이고, 다른 사람의 콘텐츠·스크랩 자료·대용량 미디어, 사업 숫자(성과 원장·비용·사업 방향 문서), 다른 크리에이터 계정 이름, Buffer 채널 ID를 `git filter-repo`로 걷어 냈습니다. 문서에 나오는 「Aside」는 사람이 아니라 다른 AI 개발 환경(도구)의 이름입니다.
