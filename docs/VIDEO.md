# VIDEO — 영상 구현 함정 (안정 컨텍스트)

> **성격: 실측으로 알아낸 기술 함정 원장.** "무엇을 만드는가"는 여기가 아니다 —
> 문법은 [`REEL-GRAMMAR.md`](REEL-GRAMMAR.md), 대본 포맷은 [`REEL-SCRIPT.md`](REEL-SCRIPT.md),
> 제작 절차는 `.claude/skills/make-reel/SKILL.md` 가 정본이다.
>
> ⚠️ **2026-08-07 정리**: 이 문서에 있던 릴스 포맷·나레이션·컷 종류·`make-reel.sh` 사용법은
> 전부 폐기된 파이프라인(`scripts/_archive/`) 것이라 삭제했다. 아래 함정들은
> **파이프라인이 바뀌어도 그대로 유효한 ffmpeg·Chrome 지식**이라 남긴다.

## 지금 쓰는 것 (2026-09-01 현행화 — 체인 정본은 make-reel SKILL)

```
대본 → gen-voice-onetake.py → fit-to-voice.py → plan-clips.py → gen-scenes.sh
     → gate-clips.sh → gen-clips.sh → render-reel-frames.sh
     → compose-reel-v2.sh → prepend-cover.sh
```

| 단계 | 명령 | 산출 |
|---|---|---|
| 계약 검사 + 스토리보드 | `./scripts/make-storyboard.sh output/drafts/{슬러그}` | `storyboard.png` |
| 음성 (원테이크 · 화자별 통짜) | `python3 scripts/gen-voice-onetake.py <폴더>` (ADR-0039·0047·0129) | `voice/v-*.mp3` |
| 클립 계획 | `python3 scripts/plan-clips.py <폴더>` — 컷마다 `dur = clamp(ceil(need), 3, 15)` ([ADR-0132](decisions/0132-clip-duration-from-dialogue.md)) | `clips/.clip-plan.json` |
| 장면 이미지 | `./scripts/gen-scenes.sh <폴더>` (2중 앵커 · 화풍 사전 `meta.cast`) | `scenes/*.png` |
| 클립 | `./scripts/gen-clips.sh <폴더>` (**Higgsfield CLI** · Kling — 계획 없이는 굽지 않는다 · ADR-0132 ③) | `clips/cut{n}.raw.mp4` |
| 합성 | `./scripts/compose-reel-v2.sh <폴더>` → `./scripts/prepend-cover.sh <폴더>` — 🔴 **두 줄이 한 벌**, 재합성도 같다 ([ADR-0138](decisions/0138-one-compose-chain-for-make-and-fix.md) · v1 은 `scripts/_archive/`) | `reel.mp4` |

**규격**: 1080×1920 (9:16) · 30fps · yuv420p · **자막 + 편별 원테이크 음성**(ADR-0039·0047·0129 —
~~나레이션 없음·자막만~~ 은 ADR-0006 시절) · **BGM 없음, 전환음 1종만**
([ADR-0117](decisions/_archive/0117-no-bgm-one-transition-sound.md) · 기본 `sfx-tick` — ~~음악은 인스타 앱에서~~ 폐기).

### 🔴 Higgsfield는 MCP가 아니라 CLI다 (2026-08-07)

MCP 커넥터가 인증이 안 붙어 매 세션 "Needs authentication"으로 떴고, `.mcp.json`을 비웠다.
대체 경로는 `/opt/homebrew/bin/higgsfield` (v1.1.20).

```bash
higgsfield auth login          # 사람이 1회 · 브라우저 OAuth
higgsfield model list --video  # 모델 목록
higgsfield upload <파일>        # → upload_id
higgsfield generate cost ...   # 태우기 전 비용 미리보기
higgsfield generate create <model> --prompt "..." --image <upload_id>
higgsfield generate wait <job_id>
higgsfield account             # 크레딧 잔량
```

✅ **실측 확정** (~~확인 필요~~ · 2026-08-28 · [ADR-0132](decisions/0132-clip-duration-from-dialogue.md)):

- 모델 문자열: **`kling3_0`** (`higgsfield model get kling3_0`)
- duration: **3~15 정수초** — 1·2·20초는 요청 거부 · **초당 1.75크레딧 선형**
- 실물 검증: `--duration 3` → `ffprobe` 실측 **3.041667초 · 1076×1924**,
  잔액 차이로 잰 **실청구 4.50크레딧**(견적 5.25 × 0.857 과 일치)

> 비용 전제는 안 바뀐다 — [ADR-0008](decisions/0008-video-kling-subscription-over-veo.md)과
> `COST.md` 함정 1이 이미 *"'무제한'은 웹 UI에서만, 자동화는 크레딧을 태운다"*로 적어놨다.
> MCP든 CLI든 크레딧 소모는 같다.

---

## 함정 1 — 마지막 인자가 사라진다 (가장 오래 헤맨 버그)

`while IFS= read -r -d '' a` 는 **종결자 없는 마지막 필드를 버린다.**
합성 인자를 NUL로 넘길 때 마지막(출력 파일 경로)이 날아가
`Filter 'xfade' has output (xN) unconnected` 로 실패했다.

→ 생성 측에서 **끝에도 NUL을 붙인다**: `"\0".join(args) + "\0"`
(같은 인자를 `xargs -0`로 실행하면 정상 동작해서 원인 파악이 늦어졌다.)

## 함정 2 — zoompan 앞 스케일을 과하게 키우지 말 것

`scale=2160:3840`(2배)로 키우고 zoompan을 걸면 픽셀 작업이 4배가 되어 합성이 수 분씩 걸린다.
줌 최대가 1.12면 25%만 있으면 충분 → `scale=1350:2400`. **실측: 몇 분 → 7초.**

## 함정 3 — zoompan 프레임 폭증

처음 시도에서 **23초 목표가 309초·96MB**로 나왔다. 원인은 입력 프레임 수와 `d` 파라미터의 곱셈.

- ❌ `-loop 1 -t D -i` + `zoompan d=<D*30>` → 입력 프레임마다 D*30장을 뽑아 폭증
- ✅ `-loop 1 -framerate 30 -t D -i` + `zoompan d=1` → 입력 1프레임 = 출력 1프레임

`-framerate 30`을 입력에 붙이는 게 핵심이다(기본 25fps면 타이밍도 어긋난다).

## 함정 4 — headless Chrome 렌더

1. **Chrome을 장당 띄우면 멈춘다** — 프로파일 충돌. → 여러 장을 한 번에 찍고 ffmpeg로 자른다
2. **한 장으로 너무 크게 찍으면 창 한계를 넘는다** → 청크로 나눈다
3. **스크린샷을 쓴 뒤에도 종료하지 않는다** → `perl -e 'alarm N; exec @ARGV'`로 끊되,
   종료코드가 142(SIGALRM)라 `set -e`가 스크립트를 죽인다. **`|| true` 필수**,
   성공 판정은 **파일 존재**로
4. **좀비 Chrome이 쌓이면 새 인스턴스가 멈춘다** → 실행 전 `pkill` 정리
5. **뷰포트 밖은 안 찍힌다.** `--screenshot`은 전체 페이지가 아니라 창 크기만 찍는다 →
   콘텐츠 높이를 계산해 `--window-size`에 넣는다 (2026-08-07: 스토리보드 2행째가
   통째로 잘려 승인자가 못 봤다. `make-storyboard.sh`가 컷 수로 높이를 계산하고
   하단 24px 균일도로 잘림을 감지한다)

> 위 다섯은 전부 **실제로 겪고 고친 것**이다. 다른 프로젝트에 옮길 때 그대로 적용된다.

## 함정 5 — 투명 PNG

`--default-background-color=00000000`을 주지 않으면 `rgb`로 저장돼 오버레이가 불투명해진다.
확인: `ffprobe -show_entries stream=pix_fmt` 가 **`rgba`** 여야 한다.
누끼 이미지는 투명 픽셀의 RGB에 키잉 전 색(마젠타)이 남아 있어 뷰어에 따라 분홍으로 보이는데,
알파를 직접 재야 정확하다:
```bash
ffprobe -v error -f lavfi -i "movie=x.png,alphaextract,signalstats" \
  -show_entries frame_tags=lavfi.signalstats.YMIN,lavfi.signalstats.YMAX -of csv=p=0
```

---

## 게시 전략

| 채널 | 무엇을 |
|---|---|
| 인스타 피드 | 캐러셀 8장 (`slide-*.png` + `caption.txt`) |
| 인스타 릴스 | `reel.mp4` — 캡션은 릴스용으로 따로 |
| 틱톡 / 유튜브 쇼츠 | `reel.mp4` 그대로 |

**같은 날 캐러셀+릴스를 둘 다 올릴지**는 실험 대상이다. `COST.md`의 발행 계획은 격일이다.
성과는 `SWIPE-FILE.md`에 기록.

## 벤치마킹할 영상 (유튜브 자동 수집)

`scripts/collect-shorts.sh` · `scripts/collect-youtube.sh`가 육아·아동 키워드로 수집한다.
**영상 관점에서 볼 것**(카드뉴스와 다른 지점):
- 첫 1~2초에 무엇을 보여주는가 (얼굴? 텍스트? 상황?)
- 자막 스타일 — 한 번에 몇 글자를 띄우는가
- 컷 전환 속도
- 정지 화면을 얼마나 오래 버티는가 (우리 연구 카드 구간의 참고점)

수집된 실데이터에서 확인된 것: **정보성보다 공감·유머가 압도적**
(1위 148만회·댓글N이 조기교육 유머물, 2위와 5배 차이 — `data/trends/2026-08-01-trends.md`).

## 아직 안 한 것

- [x] ~~합성 스크립트~~ — `compose-reel-v2.sh` + `prepend-cover.sh` 로 굳었다 (ADR-0138)
- [ ] 자막 애니메이션 — 값싼 우회는 [MOTION-KIT §2](MOTION-KIT.md) 참고
- [ ] 틱톡·쇼츠 자동 게시 API
