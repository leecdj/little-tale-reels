# RUN — 「그말이안나와」 맥에서 굽는 순서 (2026-09-07)

🔴 **어느 폴더에서 도나** — `writers-room.py` 처럼 오늘 만든 것은 **main 에만** 있다. 워크트리(`제목교체` 등)에서
돌리면 「No such file or directory」가 난다. 먼저 본 체크아웃으로 가서 최신을 받는다:

```bash
cd "$(dirname "$(git rev-parse --git-common-dir)")" && pwd   # 본 체크아웃 (워크트리면 여기서 빠져나온다)
git pull origin main
```

## 0. 편을 굽는 자리로 옮긴다

```bash
git mv output/held/2026-09-15-그말이안나와 output/drafts/2026-09-15-그말이안나와
D=output/drafts/2026-09-15-그말이안나와
```

## 1. 음성 → 자리 → 계획  (순서 고정 · 그림보다 **먼저** · 0원)

🔴 이 편은 **TTS 가 기본**이다. 사장님 녹음(`--takes`)은 «작가 소개» 편에서만 쓴다(ADR-0176).

```bash
python3 scripts/gen-voice-onetake.py "$D"      # 화자별 원테이크 → voice/*.mp3
python3 scripts/fit-to-voice.py       "$D"     # 음성 길이로 cuts[].voSec·sec 을 다시 쓴다
python3 scripts/plan-clips.py         "$D"     # 컷마다 몇 초를 굽나 → S38 이 요구하는 계약
python3 scripts/check-storyboard.py   "$D"     # 여기서 S38 이 사라져야 정상
```
- `plan-clips.py --predict` 로 크레딧 예측만 먼저 볼 수 있다.
- 🔴 **컷3 은 `still: true`** — 정지 그림으로 굽는다(줌 0 · 크레딧 0). 되감기의 «정지»가 그 자리다.

## 2. 그림 → 관문  (여기서부터 돈이 든다)

```bash
./scripts/gen-scenes.sh   "$D"                 # 컷마다 장면 그림 (캐릭터 참조 고정)
./scripts/use-cta.sh      "$D"                 # 엔드카드 그림을 은행에서 복사
python3 scripts/check-scene.py "$D"
./scripts/gate-clips.sh   "$D"                 # 🔴 크레딧 태우기 전 마지막 관문
```

## 3. 클립 → 프레임 → 합성

```bash
python3 scripts/check-layer2.py "$D" --init
./scripts/gen-clips.sh          "$D"           # Kling — 여기가 제일 비싸다
./scripts/render-reel-frames.sh "$D"           # 자막·흉상 카드 프레임 (컷8~10 = 판 없는 흉상 갈래)
./scripts/compose-reel-v2.sh    "$D"           # 합성 — 흉상 컷은 컷7 그림을 밑에 깐다
./scripts/prepend-cover.sh      "$D"           # 🔴 필수 — 훅 썸네일 0.4초
python3 scripts/check-render.py --reel "$D"    # 픽셀 게이트
./scripts/ship-check.sh         "$D"           # 마지막 관문
```

## 4. 게이트 ② → 발행

`reel.mp4` + 텍스트 시트를 사장님이 보고, **버퍼에 올리면 그게 승인**이다(ADR-0186).
슬롯은 손으로 세지 말고 `python3 scripts/next-slot.py`.

## 막히면

| 증상 | 자리 |
|---|---|
| `GEMINI_API_KEY 없음` | 본 체크아웃의 `.env` — 워크트리엔 안 따라온다(`_link-worktree.sh`) |
| `S38 클립 계획이 없다` | 1번의 `plan-clips.py` 를 안 돌렸다 |
| 컷8~10 이 자막만 뜬다 | 흉상 갈래는 2026-09-07 에 섰다 — `git pull origin main` 을 안 했다 |
| 흉상 컷 배경이 검다 | `scenes/cut7.png` 이 없다 — 합성이 직전 장면 그림을 깐다 |
