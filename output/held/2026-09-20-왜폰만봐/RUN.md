# RUN — 「왜폰만봐」 맥에서 굽는 순서 (2026-09-15)

🔴 이 편은 **원격 세션**에서 대본·계약·연기 지시까지만 만들었다(컨테이너엔 `.env`·higgsfield CLI·Chrome 이 없다).
음성·그림·클립·합성은 전부 맥에서 돈다. 먼저 본 체크아웃으로 가서 최신을 받는다:

```bash
cd "$(dirname "$(git rev-parse --git-common-dir)")" && git pull origin main
git mv output/held/2026-09-20-왜폰만봐 output/drafts/2026-09-20-왜폰만봐   # 굽는 자리로 (held = 굽기 전 대기)
D=output/drafts/2026-09-20-왜폰만봐
```

## 0. 이 편이 다른 편과 다른 점 (읽고 시작)

| | 무엇 | 왜 |
|---|---|---|
| 선생님 없음 | `meta.noResearch` · `meta.waive.S101` | 사용자 지시(09-15 「연구없이」) |
| 대사 2줄 = **실제 입 · 한 샷** | 컷1 `lipsync: true` + `voWho: ["child","child"]` | 물먹고싶어와 같은 처리 — 두 마디를 한 클립에 |
| 속마음 3줄 = 입 닫힘 | 컷2 (K3 · ADR-0320) | 속마음 컷은 입이 붙는다 |
| 🔴 컷2 를 **한 번 줄였다** | 4.54초 → **3.59초** (−21%) | 사용자 「컷2 조금 더 길게 느껴지는데 줄여줘」(09-15). 첫 줄에서 「엄마 아빠가」를 뺐다 — 그 낱말이 0.95초였고 컷1 이 이미 둘 다 부른다 |
| 🔴 **컷이 둘뿐이다** | `S4` 하한을 3 → 2 로 내렸다(드라마 한정) | 사용자 지시(09-15 「클립 2개로 해서 짧게 대신 초는 길게」). 2컷을 막던 건 S4 하나뿐이었다 |
| 🔴 두 컷의 **이음매** | 컷1 끝 프레임 = 컷2 첫 프레임 (매치컷) | 컷1 끝에서 밀리가 고개를 제자리로 돌리며 **입을 닫고**, 컷2 가 그 얼굴·각도·빛에서 열린다. 카메라는 두 컷 내내 소파 앞 같은 쪽(180도 선 유지) |
| 부모가 편 내내 **고개를 안 든다** | `face`·`faceStart`·`faceTurn`·`faceShift` 네 칸 전부 「폰을 본 채」 | 물먹고싶어에서 파생 `face.other` 가 「고개가 돌아오며 눈이 커진다」를 물려 클립이 부모를 깨우려 했던 그 자리다. 이 편은 그 장치를 그대로 가져왔다 |
| 광원이 **둘**이다 | 스탠드(주황) + **폰 화면의 찬 흰빛이 부모 얼굴을 턱 밑에서** | 이 편의 시각적 훅이다 — 「표정이 사라진 얼굴」이 그림으로 보여야 마지막 줄이 산다 |

🔴 **벤치마크 원본을 아직 못 받았다** — `instagram.com/reel/RefPost0007` 는 원격 세션의
네트워크 정책이 막았다(CONNECT 403). 맥에서 **먼저 한 번** 돌리고 대조하면 좋다(0원):

```bash
./scripts/fetch-ref.sh https://www.instagram.com/reel/RefPost0007/
./scripts/analyze-reel.sh data/inbox/ref/RefPost0007/source.mp4 data/inbox/ref/RefPost0007
python3 scripts/reverse-ref.py data/inbox/ref/RefPost0007 --target reel
```
- 볼 것 셋: **컷 경계 수** · **인물이 선 공간(실내 어디·카메라 높이)** · **자막이 뜨는 리듬**.
  지금 대본은 그 셋을 `2026-09-18-물먹고싶어`에서 가져왔다 — 원본과 갈리면 여기서 고친다.

## 1. 음성 → 자리 → 계획 (그림보다 먼저 · 0원)

```bash
python3 scripts/gen-voice-onetake.py "$D"      # 화자 child(Zephyr) 원테이크 → voice/*.mp3
python3 scripts/fit-to-voice.py       "$D"     # voSec·sec 을 음성 길이로
python3 scripts/plan-clips.py         "$D"     # 컷별 클립 초 → S38
python3 scripts/check-storyboard.py   "$D"     # 🔴 여기서 처음 전부 초록이 된다
./scripts/preview-reel.sh             "$D"     # ①-P 애니매틱 — 여기서 듣고 고친다(ADR-0377)
```
- 🔴 **원격에서는 S38(클립 계획) 셋만 빨간 채로 남겨 뒀다** — 계획은 «실측 음성»에서만 나온다
  (`plan-clips.py` 가 `--predict` 로는 파일을 안 쓴다). 음성을 구우면 저절로 닫힌다.
  나머지 계약은 **전부 통과**했다(면제 둘은 화면에 찍힌다: S60·S78 · S101).
- 예측 견적(0원 · `plan-clips.py --predict`): **클립 2개** · 굽는 초 7 · 약 12크레딧 · 그림 2장.
  합계 $X. 컷 시간 합은 **8.2초** — 커버·CTA 를 얹어 **12초 안쪽**이다(물먹고싶어와 같은 자리).
- 🔴 **컷2 세 줄은 사장님 원고다 — 낱말을 줄이지 않는다.** 음성 자리가 늘어 S13(자막 폭)이
  풀리면 고치는 곳은 **줄 나눔**이지 문장이 아니다 — 낱말은 그대로 간다.
- 🔴 **초는 실측 모델값이다**(`speech-rate.py` · Zephyr@1.0 · n=25 · 평균오차 0.153초) — 손 추정이 아니다.
  컷1 2.64초 · 컷2 3.59초 · 본편 6.23초. 음성이 이 값에서 크게 벗어나면 모델을 `--measure` 로 다시 잰다.
- 🔴 **컷2 가 6.0초(S40)를 넘으면** 줄을 빼지 말고 **3컷으로 되돌린다** — 빠져 있는 약속 컷
  「폰 그만 보라는 줄 알았죠?」를 컷2 로 다시 세우고 원고 세 줄을 컷3 으로 민다.
  그 줄은 심판 둘이 「내가 틀렸구나」의 자리로 꼽은 줄이라, 되살릴 값이 있다(referee.md · follow.md).

## 2. 그림 → 관문

```bash
./scripts/gen-scenes.sh   "$D"                 # 컷당 1장 · 3d 시트 자동 부착 (밀리·엄마·아빠)
./scripts/use-cta.sh      "$D"                 # CTA 는 은행에서 (R3-3d) — 생성 0장
python3 scripts/check-scene.py "$D"
./scripts/preview-reel.sh "$D"                 # ①-B — 그림 진짜
./scripts/gate-clips.sh   "$D"                 # 🔴 크레딧 전 마지막 관문
```
- 층 2 에서 특히 볼 것:
  - **부모 눈이 폰에 내려가 있나** · 고개를 들지 않았나 · 웃고 있지 않나
  - **폰 화면에 글자·아이콘이 그려지지 않았나** (빛만이다)
  - 밀리가 소파에 올라가 있지 않나 (소파 **옆 바닥**이다)
  - 컷2 에 **부모 얼굴이 한 조각도 안 보이나** (소매와 손만)
  - 🔴 **컷2 의 첫 프레임이 컷1 의 끝 프레임과 같은 얼굴·각도·빛인가** — 이음매가 여기서 갈린다

## 3. 클립 → 🔴 립싱크 → 프레임 → 합성

```bash
python3 scripts/check-layer2.py "$D" --init
./scripts/gen-clips.sh          "$D"           # 컷2 (속마음 · 입 닫힘). 컷1 은 아래 3-1 로 따로
python3 scripts/trim-clips.py   "$D"
```

### 3-1. 컷1 — 「Kling 입 + 우리 목소리」

물먹고싶어 RUN.md §3-1 과 **같은 절차**다(그 편에서 확정한 값이 있으면 그걸 먼저 쓴다).

```bash
./scripts/_probe-kling-audio.sh "$D" 1          # ① 견적(0원) → clips/probe-audio-1.mp4
ffmpeg -i "$D/clips/probe-audio-1.mp4" -af silencedetect=n=-35dB:d=0.25 -f null - 2>&1 | grep silence_
ffmpeg -y -i "$D/clips/probe-audio-1.mp4" -an -c:v copy "$D/clips/cut1.raw.mp4"
```
- 두 마디(「엄마, 나 봐 봐.」 / 「아빠, 왜 폰만 봐?」) 사이에 **한 박자 쉼**을 프롬프트에 적는다.
- 빠르기 차이 10% 안이면 `atempo`(ADR-0376 상한), 밖이면 지시에 「천천히/빠르게」를 넣어 한 번 더.
  🔴 상한은 **2회**다(삽질방지 ②).
- 결과 한 줄을 `docs/EXTERNAL-FACTS.md` 2026-09-05 「립싱크」 행 아래에 더한다.

```bash
./scripts/render-reel-frames.sh "$D"
./scripts/compose-reel-v2.sh    "$D"
./scripts/prepend-cover.sh      "$D"
python3 scripts/check-render.py --reel "$D"
./scripts/ship-check.sh         "$D"
```

## 4. 캡션 → 게이트 ② → 큐

```bash
python3 scripts/make-srt.py       "$D"
python3 scripts/mine-questions.py "$D"                      # 후보 5 → 택1
python3 scripts/mine-questions.py "$D" --adopt <n> --line "<해요체 한 줄>"
python3 scripts/make-caption.py   "$D"
python3 scripts/edit-texts.py --export "$D"                 # 게이트 ② 텍스트 시트
```
- 슬롯은 **손으로 세지 말고** `python3 scripts/next-slot.py --kind reel --why` 로 받는다.
  폴더 이름의 `2026-09-20` 은 **원격에서 겹치지 않게 고른 임시값**이다 — 버퍼 적재 때 나오는
  값이 다르면 폴더를 그 날짜로 옮긴다(`git mv`).
