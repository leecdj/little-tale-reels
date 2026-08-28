# 보관

여기 있는 것은 **부르면 안 되는 코드**다. 다시 알아내기 비싼 것이 들어 있어서 지우지 않는다.

---

## `compose-reel.sh` — 릴스 합성 v1 (2026-08-29 보관 · ADR-0138)

`compose-reel-v2.sh` 가 갈음했다. v2 에만 있는 것: 목소리 믹스 · 컷 전환음(ADR-0117) ·
연구 카드 입 모션 · 막대 차오름(ADR-0065) · 썸네일 띠 · `cuts[].clipTail`·`lineClip`·
`shiftY`·`push`.

### 왜 «안 쓰는 채로 두면» 안 됐나

`recompose-reel.sh` ⑦ 이 **넉 달째 v1 을 부르고 있었다.** 편은 전부 v2 로 굽는데
텍스트 수정 루프만 v1 로 돌아갔다. 또읽어줘 컷9 는 `cuts[].clipTail` 로 클립 꼬리만
쓰는데(시작 그림의 빨간 장화 구간을 피하려고) **v1 은 그 필드를 모른다** — 재합성을
돌리면 장화 구간이 다시 화면에 나왔고, **스크립트는 성공으로 끝났다**(CLAUDE.md §9).

죽은 코드가 아니라 **살아서 조용히 틀린 코드**였다. 그래서 «안 부르기»로는 부족하고
경로에서 치워야 했다. 다시 부르면 `python3 scripts/check-harness.py` ⑤ 가 잡는다.

### 여기 담긴, 다시 알아내기 비싼 것들
- BGM 더킹(`sidechaincompress`) 믹스 그래프 — ADR-0076 이 걷었고 ADR-0117 이 BGM 자체를 폐지했다
- 오버레이 `enable` 을 시간(`between(t,…)`)이 아니라 **프레임 번호**(`lt(n,1)`)로 끊는 법 (ADR-0032)
- 컷마다 개별 ffmpeg → concat 으로 잇는 구조 (필터 그래프가 짧아 디버깅이 쉽다)

---

# 동화책 페이지 넘김 릴스 (2026-08-02 중단)

정지 일러스트 + `zoompan` + `slideleft` 전환으로 만들던 릴스 파이프라인.

## 중단 이유

카드뉴스에서 **스와이프 통제권만 뺏은 물건**이 됐다.

- `output/drafts/그림칭찬/reel.json` — 10페이지가 일러스트 4장을 돌려썼다 (페이지 1·2·3이 전부 같은 그림)
- `_compose_reel.py` — 정지 이미지 + zoompan 1.06배. **움직임의 정보량이 0**이었다
- 카드뉴스는 사용자가 속도를 정하고 릴스는 우리가 정한다. 같은 정보를 더 나쁜 통제권으로 주면 열등한 카드뉴스다

## 지우지 않는 이유

**형식 자체가 실패한 게 아니라 이 콘텐츠에 안 맞았을 뿐이다.**
정적 슬라이드쇼 영상이 다시 필요해지면 여기서 시작한다.

여기 담긴, 다시 알아내기 비싼 것들:
- `make-reel.sh` — headless Chrome 청크 렌더(`perl alarm` + `|| true`, 파일 존재로 성공 판정)
- `_compose_reel.py` — zoompan 프레임 폭증 회피(`-framerate 30` 입력 + `d=1`, `scale=1350:2400`)
- `_compose_reel.py` — NUL 구분 인자는 **끝에도 NUL**이 필요하다(`read -r -d ''`가 마지막 필드를 버린다)
- `gen-narration.sh` — Typecast → Gemini(Aoede) → OpenAI 폴백 TTS

## 대체

`scripts/make-story-reel.sh`
스펙: `docs/specs/2026-08-02-reel-redesign-design.md`
계획: `docs/superpowers/plans/2026-08-02-story-reel.md`
