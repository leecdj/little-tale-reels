# 보관 — 동화책 페이지 넘김 릴스 (2026-08-02 중단)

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
