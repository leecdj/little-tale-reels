# USER-TASKS — 사용자만 할 수 있는 일 (쌓아두는 곳)

> 내가 대신 못 하는 것만 여기 모은다(계정 생성·비밀번호·권한 승인·결제·외부 서비스 가입).
> **막히면 이 목록만 보면 된다.** 새로 생길 때마다 여기에 추가한다.
> 나머지는 전부 자동이거나 내가 한다 — 이 목록에 없는 건 신경 안 써도 된다.

## 🔴 P3 하나만 하시면 폰에서도 클립이 열립니다 (2026-09-20 개정)

**사장님 지시로 Veo 를 걷었습니다** — 「veo 는 폰으로 할 때도 비싸니까 안 쓰고 항상 폰에서도
kling 을 쓰도록」. 그래서 원격(폰·웹)에서 클립을 구우려면 **higgsfield 토큰 한 줄**이 필요하고,
그게 지금 **유일하게 막힌 칸**입니다. 아래 「폰에서 굽기」 **P3** 가 그것입니다.

🔴 **붙여넣을 명령이 그동안 틀려 있었습니다** (2026-09-20 맥 실측). 문서가 시키던
`~/.higgsfield-cli/credentials.json` 은 **이 맥에 없는 폴더**입니다 — 치면 「그런 파일 없음」이
나오고 거기서 끝납니다. 진짜 자리는 이쪽입니다:

```bash
cat ~/.config/higgsfield/credentials.json
```

**Veo 로 구운 편은 셋입니다** — 오분만(09-21) · 밥먹다일어나(09-22) · 안아파(09-24).
🔴 처음에 «넷»이라고 적었는데 **엄마앞에서(09-29)는 8월 27일에 맥에서 Kling 으로 구운
편**이고 09-29 슬롯에 다시 올린 것뿐입니다 — Veo 를 탄 적이 없습니다.

🔴 **셋은 그대로 둡니다** (2026-09-20 사장님 판정). 다시 구울 수 있는지 실제로 재 봤는데
**«클립만 교체»가 안 됩니다** — 그날 새벽 원격 세션이 셋을 새 속도 음성 + 새 그림(밥먹다
일어나는 대본까지)으로 다시 만들었고, 그 **음성 테이크와 그림이 컨테이너와 함께 사라졌기**
때문입니다(R2 에 안 올렸습니다 · 저리가 편만 올렸습니다). `plan-clips` 의 `voiceHash` 가
그걸 잡아 클립 굽기를 막았습니다. 그래서 지금 «Kling 으로 다시 굽기»는 클립 교체가 아니라
**편 전체 재제작**(음성 새 테이크 + 그림 11컷 + 클립 57크레딧 $X)이고, 나가는 영상의
낭독과 그림이 지금 예약본과 달라집니다. Veo 를 막은 이유가 **비용**인데 되굽기는 **돈을 더
쓰는 쪽**이라 그대로 둡니다. 앞으로 나가는 편은 저리가부터 전부 Kling 입니다.

### 지금 그 토큰을 기다리는 일 하나
**② 오분만 컷1 을 다시 구워야 합니다** — 화면에 **엄마가 두 명** 나옵니다(앞쪽 오버숄더
어깨를 모델이 사람으로 한 번 더 그렸습니다). 그림은 이미 다시 구워 고쳤고 **클립만** 남았습니다.
`ship-check` 가 「클립이 그림보다 낡았다」로 정확히 막고 있어서 머지도 그 자리에 서 있습니다.
토큰이 오면 제가 굽습니다. 맥에서 직접 하시려면:

```bash
cd ~/dev/little-tale-marketing && git fetch origin && git pull
./scripts/gen-clips.sh output/drafts/2026-09-23-오분만 --cut 1
python3 scripts/upload-r2.py 2026-09-23-오분만 output/drafts/2026-09-23-오분만/clips/cut1*.mp4
```

---

## 🔴 P5 — 인스타 API 토큰 (2026-10-16 신설 · 캡처 손이 사라지는 자리)

인스타 공식 API 로 **계정 일별 순증 팔로워·프로필 방문·릴스 평균 시청**이 원장에 들어와요(`collect-ig-insights.py`).
Meta 앱 「LittleTale」엔 Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 가 권한 넷(basic · comments · messages · **manage_insights**)을 넣고 **@littletale.kids 에
테스터 초대**까지 보내 뒀어요(2026-10-16). 자기 계정 하나라 **앱 검수는 필요 없어요**(Standard Access).

| # | 할 일 | 어디 | 시간 |
|---|---|---|---|
| ① | **초대 수락** — @littletale.kids 로 로그인한 인스타 앱 → 프로필 → ≡ → 설정 및 활동 → **앱 및 웹사이트 → 「테스터 초대」 탭 → 수락**. 웹이면 https://www.instagram.com/accounts/manage_access/ 같은 탭 | 인스타 앱 | 1분 |
| ② | Aside 가 쓰는 브라우저도 **@littletale.kids 로 로그인**해 두기 (지금 개인 계정) | 브라우저 | 1분 |
| ③ | Aside 에게 「토큰 만들어서 `.env` 에 적어」 — Meta 대시보드 → Instagram 로그인 설정 → 2단계 「계정 추가/토큰 생성」 → 동의 → `.env` 에 `IG_ACCESS_TOKEN=` · `IG_USER_ID=` **두 줄만**(채팅에 안 찍는다) | Aside | 3분 |
| ④ | 그 뒤는 기계 — 세션이 `python3 scripts/collect-ig-insights.py --probe` 로 **릴스별 팔로우·프로필 방문이 오는지** 한 번 확인하고(`_account.json.api_capabilities`), 아침 07:00 작업이 매일 적재해요. 토큰 60일 갱신도 기계가 해요 | 🤖 | — |

🔴 ④ 의 답에 따라 캡처 손이 갈려요 — API 가 릴스별 팔로우를 주면 캡처는 0, 안 주면 **그날 순증 팔로워**를 대리로 쓰고 릴스별 캡처는 월 1회 표본만.

---

## 🔴 P6 — 조종간: 앱을 켜 두세요 (2026-10-16 신설 · 승인이 곧 시작인 자리)

조종간 — **https://littletale.co.kr/admin › 운영 › 마케팅 조종간** (2026-10-28 부터 · [ADR-0753](decisions/0753-the-cockpit-is-admin-and-the-artifact-retires.md)). 아티팩트 판은 은퇴했어요.
🆕 **첫마디부터 사장님이 골라요**(2026-10-29 · [ADR-0755](decisions/0755-the-owner-picks-the-first-line-and-the-request-box.md)): 월요일 07:30 에 첫마디 후보 6개가 「첫마디 고르기」에 서고, 고르신 것만 15분 안에 5컷 대본(`littletale-script` · 사장님 원문)으로 제안함에 와요. 「후보 더 받기」를 누르면 다음 아침 3개가 더 와요.
제안함에서 대본을 **승인**하면 러너가 그림을 굽고, 그림을 **승인**하면 클립·음성·합성·검사까지 돌아 완성본이 진행판에 와요.
고치고 싶은 컷은 그 카드의 **지시 칸**에 「cut2 를 ○○로」라고 적으면 15분 안에 그 컷만 고치고 답을 남겨요(다른 컷이 바뀌면 되돌리고 실패로 답해요 · 대사가 바뀐 컷에 클립이 있으면 「클립 다시 필요」).
완성본을 **승인**하면 Buffer 에 적재돼요(적재 = 승인 · ADR-0186). 러너는 Claude 앱의 예약 작업(`cockpit-runner` · 15분마다)이라
**앱이 켜져 있을 때만** 돌아요 — launchd 는 조종간 저장소를 못 읽어요([ADR-0713](decisions/0713-the-cockpit-lives-in-the-repo-and-aside-reads-episodes-json.md) 정정).

| # | 할 일 | 어디 | 시간 |
|---|---|---|---|
| ① | **Aside 에게 한 줄** — 「episodes.json 은 이제 `~/dev/little-tale-marketing/.claude/worktrees/cockpit-main/data/episodes.json` 을 읽어」. 2026-10-19 에 수집 시계 셋도 러너 워크트리로 옮겨서([ADR-0718](decisions/0718-the-runner-runs-in-its-own-worktree.md) · 설계서 §3-9) 본 체크아웃 브랜치 전환은 **이제 어디에도 필요 없어요** | Aside | 1분 |
| ② | **맥에서 Claude 앱을 켜 두기** — 꺼져 있던 시간은 러너가 안 돌고, 켜면 밀린 승인부터 처리해요. 조종간 머리의 「러너 N분 전」이 20분을 넘으면 🟡 로 알려요 | 맥 | — |
| ③ | 🆕 **월요일 07:30 뒤 「첫마디 고르기」** — 후보 6개 중 3~4개를 고르세요(`cockpit-propose` · ADR-0755). 더 보고 싶으면 「후보 더 받기」(다음 아침 +3). 고른 첫마디는 15분 안에 대본이 되어 제안함에 와요 — 거기서 승인·넘기기. ~~매일 대본 3편~~ 은 끝났어요 | /admin | 3분/주 |
| ④ | 🔴 **그림 승인은 그대로 사장님 자리예요**(2026-09-20 지시) — 진행판에 그림 격자가 뜨면 보고 승인해요. 한 컷만 다시 구우면 승인은 다시 받아요(해시) | 조종간 | 1분/편 |
| ⑤ | **월요일 08:00 앱 켜 두기** — 원장 주간 커밋(`cockpit-ledger-commit`)이 그때 돌아요. 꺼져 있으면 켤 때 돌아요 | 맥 | — |
| ⑥ | **유지 곡선 캡처** — 릴스 인사이트 → «시청 유지» 그래프에서 2초·5초·15초 값을 읽어 성과판 카드의 「캡처」 칸에 적어요(또는 Aside 가 `log-insight.py --ret2/5/15`). API 가 안 주는 유일한 곡선이에요 | 조종간 · Aside | 1분/편 |
| ⑨ | 🔴 **예약 작업 `cockpit-propose` 의 프롬프트를 한 번 갈아 주세요** — 자동 모드 분류기가 제 갱신을 두 번 거절했어요(러너·주간 커밋은 됐어요). 앱 → 예약 작업 → 「조종간 제안함 — 대본 3편」 페이지를 열어 제목·설명·프롬프트를 [`ops/scheduled-prompts/cockpit-propose.md`](../ops/scheduled-prompts/cockpit-propose.md) 내용으로 붙여 주세요. 안 갈아도 스킬 파일이 이기도록 적어 뒀지만, 월요일 전에 갈아 두는 게 안전해요 | 앱 | 2분 |
| ⑧ | 🆕 **지시 칸** — 대본·그림 카드의 칸에 「cut2 를 더 놀란 말로」처럼 적으면 러너가 15분 안에 **그 컷만** 고치고 답을 남겨요. 고치신 대사는 `data/script-feedback/` 에 쌓여 다음 대본이 읽어요(스킬 4·6번의 «추가»가 거기로 가요). 채팅은 막혔을 때만 | /admin | 1분/건 |
| ⑦ | ~~제품 쪽 마이그레이션~~ **됐어요**(2026-10-28 13:50 · [ADR-0746](decisions/0746-the-mirror-and-the-approvals-move-to-supabase.md) · wonder-words-ai PR #1951). 표 여덟이 생겼고 첫 거울(편 91 · 판정 27)이 들어갔어요. 앞으로 표를 바꿀 땐 그쪽에서 `db push` 가 아니라 파일 하나만 `db query -f` + `migration repair` 로(옛 마이그레이션 11개가 되돌아가는 함정). 2단계(`/admin` 마케팅 탭)는 그 세션에 넘겨 뒀어요 | — | — |

🔴 띠에 「러너 폴더 동기화 실패」 🔴 가 서면 그때만 사람이 봐요 — 그 밖엔 승인 버튼이 곧 시작이에요.

---

## 🔥 지금 할 것 — 4개

이것만 하면 됩니다. 나머지는 전부 제가 합니다.
(🔴 머리글이 「딱 3개」인데 표는 두 줄이었다 — 2026-09-01 실측에 맞췄다. 2026-09-21 E 추가.)

| # | 할 일 | 시간 |
|---|------|------|
| **A** | **다음 세션을 `dev/little-tale-marketing`에서 열기** — 그래야 스킬·에이전트가 붙는다 | 5초 |
| **C** | 🆕 🔴 **스레드 답글 10~15개/일** — 남의 육아 글에 **진짜** 답글을 답니다. 초안은 제가 뽑아 둡니다(`python3 scripts/threads-reply-drafts.py`) — 읽고 고쳐서 붙이시면 됩니다. **이게 신규 계정의 주 성장 엔진**인데 2026-09-11 까지 **아무한테도 할당된 적이 없었습니다**(`THREADS.md` §7 에 적혀만 있었음). 글만 올려서는 도달이 안 붙습니다 | 15분/일 |
| **D** | 🆕 **스레드 글 «조회수» 한 번 확인** — 발행된 7편의 조회수를 알려주세요. 조회 100+ 인데 ♡N 이면 **글 문제**, 조회 N 미만이면 **도달 문제**라 고치는 곳이 다릅니다 ([ADR-0358](decisions/_archive/0358-threads-voice-comes-from-a-real-corpus.md) 판별) | 2분 |
| **E** | 🆕 🔴 **버퍼 콘솔에서 `littletale.kids` 채널 권한 확인** — 한국 발행을 이 계정으로 옮기기로 하셨는데(2026-09-21), **API 키가 그 채널을 거부합니다**(`Actor can not access the specified channels` · 2회 재현). 채널 목록엔 뜨는데 글은 못 읽습니다. [publish.buffer.com](https://publish.buffer.com) → 그 채널이 **이 계정 소유인지 · 연결이 살아 있는지** 보고, 필요하면 **연결 해제 후 다시 연결**해 주세요. 되면 알려주세요 — 이사(채널·캡션 서명·프로필 원장)는 **제가 한 번에** 합니다. 🔴 그 전에 서명만 먼저 바꾸면 「서명은 .kids, 글은 _official」이 됩니다 | 5분 |
| **B** | **발행 시각(월~금 20:00)에 폰으로 오는 통2 처리** — 릴스는 Buffer 가 자동 발행하지만, **음원이 필요한 편은 알림 발행**이라 앱에서 마무리해야 한다 | 5분/편 |

> **A 방법**: Claude Code 앱에서 새 세션의 작업 폴더를 `dev/little-tale-marketing`로 지정.
> 앱에서 안 보이면 터미널에서 `cd ~/dev/little-tale-marketing && claude`
> **B 방법**: [`PHONE-APPROVAL.md`](PHONE-APPROVAL.md) — 번호(0️⃣~4️⃣)는 고정이다.

---

## 📱 폰에서 굽기 — 맥 없이 전부 돌리려면 (2026-09-13 신설 · 사장님 「폰으로 진행할 수 있도록」)

> 원격 세션(Claude Code on the web)은 컨테이너가 매번 새로 뜬다. 도구는 `.claude/hooks/session-start-remote.sh` 가
> 자동으로 깐다(ffmpeg·Pillow·yt-dlp · 크롬 경로 · 키 → `.env`). **사람이 할 것은 아래 셋뿐이고, 셋 다 설정 화면 일이다.**
> 설정 위치: claude.ai → Code → 환경(Environment) 설정 — https://code.claude.com/docs/en/claude-code-on-the-web

| 단계 | 할 일 | 여는 것 | 시간 |
|---|---|---|---|
| **P1** | **환경변수 7개 넣기** — `GEMINI_API_KEY` · `R2_ACCOUNT_ID` `R2_ACCESS_KEY_ID` `R2_SECRET_ACCESS_KEY` `R2_BUCKET` `R2_PUBLIC_BASE` · `BUFFER_API_KEY` (맥 `~/dev/little-tale-marketing/.env` 의 값 그대로 · 이름도 같다) | 음성 · 그림 · 정지판 영상 · 예약 게시 | 10분 |
| **P2** | **네트워크 허용 목록에 넣기** — Higgsfield API 호스트(**`api.higgsfield.ai` 로 확인됨** — 2026-09-16 실측 · 지금은 연결 자체가 안 선다) · `api.buffer.com` · `mcp.buffer.com` · `www.instagram.com` · `<R2_ACCOUNT_ID>.r2.cloudflarestorage.com` | 클립 · 게시 · 벤치마크 취득 · 산출물 보관 | 10분 |
| **P3** | ✅ **CLI 는 끝났다** (2026-09-16 · npm `@higgsfield/cli` · 훅이 자동으로 깐다). **남은 건 토큰 하나** — 맥에서 `cat ~/.config/higgsfield/credentials.json` 한 줄 (🔴 2026-09-20 정정 — 옛 문서의 `~/.higgsfield-cli/` 는 맥에 **없는 폴더**다), 나온 JSON 을 환경변수 `HIGGSFIELD_CREDENTIALS_JSON` 에 넣는다(아래 ③ · `auth token` 은 만료되는 access 토큰만 줘서 안 쓴다). 원격 컨테이너엔 브라우저가 없어 OAuth 로그인을 거기서 할 수 없다 | Kling 클립 · **오디오 구동 립싱크** | 3분 |
| **P4** | **교정 책상 빌더 레포로 옮기기** — 맥에서 `cp -r ~/.claude/skills/copydesk .claude/skills/copydesk` 하고 커밋 | 게이트 ①-A 교정 책상 | 2분 |

### 🔴 먼저 이걸 돌린다 — 「지금 어디까지 되나」 한 명령 (2026-09-16 신설)

```bash
./scripts/check-remote-ready.sh
```

어느 세션에서 열든 **키 7개 · 도구 3개 · 망 5곳**을 재서 막힌 구간을 이름으로 알려준다.
전부 초록이면 「대사부터 버퍼 적재까지 이 세션에서 다 된다」가 찍힌다.
🔴 이걸 만든 이유: 세션마다 사람이 「왜 안 되지」를 처음부터 다시 조사했고, 그 답이
다음 세션에 하나도 안 남았다.

### 📋 붙여넣기 시트 — 설정 화면에서 할 일은 이 둘뿐이다

**① 환경변수 7개** (claude.ai → Code → 환경 설정 → Environment variables)
이름은 **맥 `~/dev/little-tale-marketing/.env` 와 똑같이**, 값도 그대로:

```
GEMINI_API_KEY
BUFFER_API_KEY
R2_ACCOUNT_ID
R2_ACCESS_KEY_ID
R2_SECRET_ACCESS_KEY
R2_BUCKET
R2_PUBLIC_BASE
```

→ 넣으면 세션 시작 훅이 알아서 `.env` 로 옮겨 적는다(`session-start-remote.sh` ④).
→ 🔴 **새 세션을 열어야 잡힌다** (환경변수는 컨테이너가 뜰 때 읽는다).

**② 네트워크 허용 목록** (같은 화면)

```
api.higgsfield.ai
cloud.higgsfield.ai
api.buffer.com
mcp.buffer.com
www.instagram.com
```

→ R2(`<계정>.r2.cloudflarestorage.com`)와 Gemini 는 **이미 열려 있다**(2026-09-16 실측).

**③ 남은 것 하나 — higgsfield «로그인» 토큰**

🔴 **CLI 자체는 이제 자동이다.** 2026-09-16 에 원격 컨테이너에 깔아서 돌려 봤다 —
맥과 **같은 1.1.20** 이 뜬다. 출처는 brew 가 아니라 **npm 스코프 패키지 `@higgsfield/cli`** 였다
(그래서 `brew info higgsfield` 도 `npm view higgsfield` 도 「없다」고 답했던 것이다 · 아래 표).
셋업 훅 ③-b 가 없으면 깐다.

막힌 건 **로그인 한 칸**이다. 이 CLI 는 브라우저 OAuth(PKCE)로만 로그인하는데
원격 컨테이너엔 브라우저가 없다. 그래서 **맥에서 한 번 받은 토큰을 환경변수로 넘긴다.**

맥에서 (터미널이 있는 자리에서) 한 줄:

```bash
cat ~/.config/higgsfield/credentials.json   # 🔴 2026-09-20 정정 (옛 ~/.higgsfield-cli/ 는 없다)
```

나온 **JSON 통째로**를 환경 설정에 새 환경변수로 넣는다:

```
HIGGSFIELD_CREDENTIALS_JSON     ← 위 JSON 전체
HIGGSFIELD_WORKSPACE_ID         ← (선택) `higgsfield workspace list` 의 id
```

→ 넣으면 셋업 훅 ③-c 가 세션마다 그 파일을 되만든다(권한 600).
→ 🔴 **토큰도 비밀이다** — R2·Buffer 키와 같은 자리에 같은 조심으로 다룬다.
→ 🔴 워크스페이스를 안 넣으면 `account status` 가 「No workspace selected」로 죽는다.
   그건 **로그인 실패가 아니다** — 헷갈리지 말 것(검사기가 한 번 이걸 로그인 성공으로 오판했다).

---

### 🔴 2026-09-16 실측 — 원격 컨테이너에서 직접 재 봤다 (추측 아님)

| 호스트 | 무엇 | 결과 | 뜻 |
|---|---|---|---|
| `generativelanguage.googleapis.com` | 음성(TTS) · 장면 그림 | **404** (= 살아 있다 · 루트 경로라 404 일 뿐) | 🟢 **망은 이미 열려 있다.** `GEMINI_API_KEY` 하나면 그날부터 음성·그림이 원격에서 구워진다 — **P1 만으로 된다**가 실측으로 확인됐다 |
| `www.instagram.com` | 벤치마크 취득 | 처음 CONNECT **403** → 허용 목록 뒤 **200** | 🟢 **열렸다.** 🔴 막혀 있던 동안 **`fetch-ref.sh` 는 이걸 「비공개이거나 삭제된 게시물」로 오진했다** — 게시물 문제가 아니라 망 문제다. 다시 막히면 헷갈리지 말 것 |
| `api.higgsfield.ai` | 클립 · 립싱크 | 처음 **000** → 허용 목록 뒤 **405** | 🟢 **열렸다** (405 = 서버까지 닿았다는 뜻). `cloud.higgsfield.ai` 도 **200** |
| `higgsfield.ai` (맨 호스트) | OAuth 로그인 페이지 | **000** (거부) | 🔺 막혀 있지만 **상관없다** — 로그인은 원격에서 어차피 못 한다(브라우저가 없다). 토큰을 가져오는 길로 간다(③) |
| `npm view higgsfield` | CLI 설치 경로 | **404 Not Found** | 🔴 **이름이 틀렸던 것이다.** 스코프 패키지 **`@higgsfield/cli`** 가 정답이고, 거기 **1.1.20** 이 있다(맥과 같은 판). `brew info higgsfield` 가 「formula 없다」던 것도 같은 이유 — 맥의 `/opt/homebrew/bin/higgsfield` 는 **brew 로 깐 node 의 전역 bin** 이었다 |

🔴 **P2 는 안 닫혀 있었다** (2026-09-20 실측). 자격을 넣어 인증은 통과하는데
`higgsfield model list --video` 가 죽는다. 프록시 로그:

```
connect_rejected  fnf-api-gw.higgsfield.ai:443      ← CLI 가 실제로 부르는 API 호스트
connect_rejected  higgsfield.ai:443
```

열린 것은 `api.higgsfield.ai`(405) · `cloud.higgsfield.ai`(301) 뿐이라 **CLI 가 쓰는
호스트가 아니다.** 👉 환경 설정의 허용 목록에 **`fnf-api-gw.higgsfield.ai`** 와
**`higgsfield.ai`** 를 더해야 클립이 돈다 — 자격만으로는 안 된다.
🔴 설정은 **새 세션부터** 먹는다(창의 안내 그대로). 고치고 열려 있던 세션은 그대로 막혀 있다.

👉 그래서 **P1·P2 는 닫혔고**, P3 도 CLI 는 닫혔다 — 남은 건 **토큰 한 개**뿐이다.
👉 토큰이 들어오면 원격에서 **오디오 구동 립싱크**까지 된다. 그게 우리 TTS 를 입에 정확히 맞추는 **유일한** 길이다
   (🔴 Veo 는 2026-09-20 에 폐기됐다 — 사장님 지시 「항상 폰에서도 kling」 · ADR-0008 복원.
   `gen-veo.sh` 는 이제 거부한다. 원격에서 클립이 막히면 **다른 모델로 새지 말고** P3 토큰을 받는다).

P1 만 해도 그날부터 **음성 + 그림 + 켄번즈 정지판 영상**까지 원격에서 나온다. P2·P3 이 되면 클립·립싱크까지 맥이 필요 없다.
🔴 P1 뒤 **새 세션**을 열어야 잡힌다(환경변수는 컨테이너가 뜰 때 읽는다). 확인은 `./scripts/check-keys.sh`.
🔴 **완성본(`reel.mp4`)은 안 사라진다** — 버퍼에 올리면 R2 의 `marketing영상/` 칸에도 한 벌 들어간다
(2026-09-16). 맥에서 세션을 열면 「R2 에 있고 데스크탑 보관함엔 없는 것 N개」가 뜨고,
`./scripts/archive-reel.sh --pull` 이 데스크탑 `marketing영상` 폴더로 당겨 온다.
🔴 원격에서 구운 그림·클립·음성은 컨테이너와 함께 사라진다 — R2 동기화(스프린트 뒤 B 단계 · LESSONS)가 붙기 전엔 **한 세션 안에서 게이트 ②까지** 간다.

---

## 대기 중 (급하지 않음)

| # | 할 일 | 시간 | 왜 |
|---|------|------|----|
| U1 | **텔레그램 봇** → 토큰·챗ID 알려주기 | 5분 | 폰으로 승인 (`docs/PHONE-APPROVAL.md`) |
| ~~U2~~ | ~~인스타 신규 계정~~ | — | ✅ **2026-08-03 완료** |
| **U15** | **네이버 검색 API 키** — 발급처가 NAVER API HUB 로 바뀌었다 (아래 §절차) | 10분 | 🟡 **부활 (2026-08-17)** — 폐기 사유가 틀렸다. 유료화가 아니라 **이관**이고 HUB 는 현재 무료. `rank-questions.py`(F3 주제 공급기)가 `data/naver` 없이는 못 돈다 |
| **U16** | 🎬 **벤치마크 릴스 화면녹화** — 대상 URL 은 [`QUEUE.md`](QUEUE.md) **릴스 칸**에 있다 (옛 인용 「`QUEUE.md` §C2」는 죽은 참조였다 — QUEUE 가 접수대로 개편되며 §C2 가 없어졌다. 2026-09-01 정정) | 10분 | 릴스는 캡처로 안 된다(훅이 0.5초, 리듬이 컷 길이에 있다). **우리 컷 밀도 0.268이 높은지 낮은지 기준이 없다**<br>🔴 **몇 편인지는 「확인 필요」 (사용자 판정)** — 문서 세 곳이 3편·5편·8편으로 갈려 있었다. 어느 시점 요구가 살아 있는지 사용자가 정한다 |
| **U17** | 🔥 **게시 릴스 7편 인사이트 캡처 묶음** — 편마다 «참여» 탭(시청 유지율 그래프 포함)·«타겟» 탭, 그리고 계정 «프로필 활동»(프로필 방문 수·현재 팔로워 수) 각 1장. **한 번에 묶어서** 주시면 됩니다 | 10분 | 🆕 2026-08-25 — 개요 탭은 이미 받았고, **유지율 곡선이 C-9(첫 5초 이탈) 판정의 반증 실험**이다 ([ADR-0067](decisions/_archive/0067-reel-two-bottlenecks-follow-conversion.md) D6). 앞으로는 게시 후 72h 에 같은 묶음 1회<br>🆕 **2026-10-12 — 편 단위 «프로필 방문»도 같이 적습니다.** 릴스 1순위 행동이 **제품 유입**으로 바뀌었는데(설계서 2026-10-12) 지금 원장 63편 중 **0건**이 채워져 있습니다. 적는 길: `./scripts/log-insight.py <슬러그> --visits N --follows N` 🔴 **팔로우와 «같이»** 적습니다 — 한 칸만 떼어 적으면 분자와 분모의 시각이 달라져 팔/도달이 **6~26배** 부풀었던 적이 있습니다(2026-09-19 실측) |
| **U18** | 🔥 **프로필 간판 옮겨 적기** — 문안이 나왔습니다. [`brand/profile.json`](../brand/profile.json) 의 ①이름칸 `Little Tale 리틀테일 · 속마음 동화` ②소개글 4줄 ③핀 1칸(친구가안놀아준대)을 인스타 앱에 옮기고<br>🆕 **2026-10-12 — 문안이 바뀌었습니다.** 축이 «발견»에서 «발견 + 전달»로 넓어졌고 넷째 줄이 팔로우에서 **제품 유입**으로 갔습니다. 실물은 사장님이 먼저 바꾸셨고 이 파일이 안 따라가 있던 자리라, 비어 있던 «누구»와 «행동» 두 칸만 채웠습니다. **옮겨 적을 값은 늘 `brand/profile.json` 이 정본입니다** — 이 줄의 이름칸도 사본이니 어긋나면 그쪽이 맞습니다 알려주시면 `applied` 는 제가 채웁니다. 핀 2·3칸은 **일부러 비웁니다** | 5분 | 팔로우의 지배 경로가 프로필 방문(방문→팔로우 평균 13.5%)인데 조회 N 에 팔로우 N — 새는 자리가 착지면이다 ([ADR-0067](decisions/_archive/0067-reel-two-bottlenecks-follow-conversion.md) D4 · [ADR-0156](decisions/_archive/0156-positioning-canon-and-profile-shopfront.md) · [ADR-0157](decisions/_archive/0157-brand-axis-coach-milly-voice.md)) |
| **U19** | 📝 **이미 게시된 편의 캡션 둘째 줄 교체 (인스타 앱에서)** — 「해외 아동발달 연구를 기반으로, 아이 말을 **부모 말로 통역해요**.」 → 「해외 아동발달 연구를 기반으로, **아이의 속마음을 동화로 풀어내요**.」 게시물 → `⋯` → **수정** → 그 한 줄만 고칩니다. 🔴 **예약분은 하지 마세요 — 제가 합니다**(`sync-buffer.sh --fix-line`). Buffer 화면에서 캡션을 고치면 **영상이 사라집니다**(editPost 가 교체라서 · 2026-08-20 실측) | 게시 편당 15초 | 문구가 2026-09-02 에 바뀌었습니다 ([ADR-0206](decisions/0206-caption-what-we-do-line-is-one-source.md) · 사용자 확정). 새 편은 기계(A10)가 새 문구를 강제하므로, 게시분을 안 고치면 피드에서 두 문구가 섞여 보입니다 |
| **U20** | 🎙 **릴스 음성 녹음** — 편마다 화자 구간별로 읽고 파일 하나씩. ① `python3 scripts/gen-voice-onetake.py <편폴더> --print-script` 로 대본을 뽑고 ② 구간마다 읽어 `take-1parent.mp3` 처럼 저장(이름은 대본이 알려줍니다) ③ 폴더째 주시면 제가 `--takes` 로 붙입니다. 🔴 **첫 줄 「자, 시작할게요.」도 소리 내어 읽고**, **줄이 바뀔 때마다 짧게 쉬세요** — 그 쉼을 경계로 잘라요 | 편당 1~2분 | 목소리가 사장님 육성으로 바뀝니다 ([ADR-0158](decisions/_archive/0158-voice-is-the-owner-face-stays-milly.md)). 너무 작게 녹음되면(평균 −28dBFS 미만) 기계가 반려하고 다시 요청해요 — 후처리로 올리면 잡음도 같이 올라오거든요. TTS 로 되돌리려면 `--takes` 를 빼면 됩니다 |
| U3 | **페이스북 페이지** 생성 + 인스타 연결 | 10분 | 게시 API 필수 요건 |
| U4 | **Meta 앱 생성 + 검수 신청** | 30분 | **검수 2~4주 소요 — 가장 먼저 신청해야 함** |
| ~~U4-1~~ | ~~마케팅 전용 Typecast API 키~~ | — | ✅ **닫힘 (2026-09-01) — Gemini TTS 로 대체됨.** 현행 음성은 `gen-voice-onetake.py` 의 `gemini-2.5-flash-preview-tts` 이고([ADR-0039](decisions/_archive/0039-reel-voice-one-take.md) 원테이크 · [ADR-0033](decisions/_archive/0033-reel-speaker-axis-one-voice-per-episode.md) 한 편 한 목소리), 옛 `gen-voice.py`(Typecast 경로)는 **부르는 곳이 하나도 없다.** 키를 발급받아도 쓸 데가 없다 |
| ~~U13~~ | ~~**마케팅 전용 Gemini API 키 발급**~~ | — | ✅ **2026-08-06 완료** |

> **U13이 해결된 방식** (되돌리지 말 것): 키 발급에 더해 **폴백을 코드로 막았다.**
> `scripts/gen-scene.sh:20-26`은 제품 `.env`로 폴백하지 않고, 마케팅 키가 없으면 `exit 1`로 죽는다.
> 규율이 아니라 구조로 막은 것이라 사람이 기억할 필요가 없다(PRINCIPLES **P0**).
> 근거로 인용되던 `gen-illustration.sh`는 `scripts/_archive/`로 은퇴했다(`LESSONS.md` K12).

## 네이버 검색 API 키 발급 (1회, 약 10분) — 발급처가 바뀌었다

> 🔴 **2026-08-17 정정.** 아래 절차는 `developers.naver.com` 이 아니다. 개발자센터의
> 「사용 API」 목록에서 **검색이 사라졌다**(실측: 네이버 로그인·인증서·전자문서·네이버페이
> 배송지·카페·캘린더·캡차 2종만 남음). 검색·데이터랩은 2026-06-25 출범한
> **NAVER API HUB**(네이버 클라우드)로 이관됐고, 신규 발급은 거기서만 된다.
> 기존 개발자센터 키는 **2027-06-30** 까지만 산다. U15 폐기(2026-08-16)는 판단은 맞았고
> 사유가 틀렸다 — 「유료화」가 아니라 「이관」이다.

1. https://www.ncloud.com/ 에서 네이버 클라우드 계정 로그인·가입
2. **결제수단 등록** (건너뛸 수 없다 — 실측 2026-08-17: 미등록 상태로 콘솔에 들어가면
   `This account cannot use the service.` 로 전부 막힌다)
   → 콘솔 우상단 계정 메뉴 → **Manage billing information and expense** → **Manage payment information**
   → 개인 고객은 **자동 신용카드 결제만** 된다. 체크카드·계좌이체는 **23:00~09:00 등록 불가**
3. https://console.ncloud.com/ → 좌상단 **All Services** → **Application Services** → **NAVER API HUB**
4. **Subscription** → `[서비스 이용 신청]` → 약관 2개 동의 → `[확인]`
5. **Application** → `[Application 등록]`
   - 카테고리에서 **검색** 선택 → `블로그 검색` · `카페글 검색` 체크
   - Application 이름: `little-tale-mkt` — **최대 20자, 영문·숫자·하이픈만.** 한글 불가
   - `[완료]`
6. Application 목록의 `[인증 정보]` → **Client ID / Client Secret** 복사 → 루트 `.env` 에 두 줄:

   ```
   NAVER_CLIENT_ID=발급받은_Client_ID
   NAVER_CLIENT_SECRET=발급받은_Client_Secret
   ```

- 한도: **일 25,000회 · 월 775,000회 · 50 RPS.** 우리 사용량은 주 20~40회라 여유롭다
- 요금: **현재 한시 무료**, 유료 요금제 도입 시 별도 공지 예정 → 공지 나오면 이 줄을 고친다
- 🔴 **NCP 에서 NAVER API HUB 외의 서비스를 켜지 않는다.** 카드가 등록된 계정이라 다른 서비스
  (서버·스토리지·DB)는 켜는 순간 과금된다. HUB 검색은 한도 초과 시 429 로 **차단**되므로
  이 계정에서 HUB만 쓰는 한 청구가 0원이다 — 위험은 요금제가 아니라 «딴 걸 켜는 것»이다
- 쇼핑·책·전문자료 검색은 **2026-07-31 완전 종료**(대체 없음). 우리는 블로그·카페글만 쓰므로 무관
- ⚠️ **본문 크롤링이 아니다.** 공식 검색 API로 제목+요약 스니펫까지만 받는다 (ToS 안전 경로)

## ⏳ 검수 대기 중에 (급하지 않음)

| # | 할 일 | 시간 |
|---|------|------|
| ~~U5~~ | ~~Supabase Storage 공개 버킷 생성~~ | — ✅ **닫힘 (2026-09-01) — R2 로 대체됨** ([ADR-0025](decisions/_archive/0025-buffer-queue-via-r2.md) · 구현 `scripts/upload-r2.py`) |
| ~~U6~~ | ~~Supabase 업로드용 키 확보~~ | — ✅ **닫힘 (2026-09-01) — 같은 이유** |
| U7 | 프로필 링크 확정 (제품 무료체험 URL) → 알려주기 | 5분 |

## ✅ 검수 통과 후

| # | 할 일 | 시간 |
|---|------|------|
| U8 | 장기 액세스 토큰 발급 → 알려주기 | 10분 |
| U9 | 인스타 비즈니스 계정 ID 확인 → 알려주기 | 5분 |

## 🔁 반복

| # | 할 일 | 주기 |
|---|------|------|
| U10 | **확정은 챗에서** — 「승인할게」 한 마디 (폰의 [✅ 승인] 탭은 2026-08-18 에 없어졌다 · [ADR-0029](decisions/_archive/0029-confirm-in-chat-telegram-executes.md)). 폰은 **집행 알림만** 받는다 | 매일 |
| U11 | 액세스 토큰 갱신 | 60일마다 |
| U12 | 잘나가는 인스타 게시물 스샷 → 채팅에 붙여넣기 | 수시(선택) |

---

## 알려주는 방법
채팅에 그냥 값만 던지면 내가 `.env`에 안전하게 넣는다:
> "텔레그램 토큰 `xxx` 챗ID `yyy`"
> "인스타 핸들 `@littletale.kr`"
> "supabase 키 `xxx`"

## 완료 기록
- _(완료되면 여기로 옮긴다)_
