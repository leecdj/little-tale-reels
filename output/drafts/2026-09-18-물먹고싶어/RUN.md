# RUN — 「물먹고싶어」 맥에서 굽는 순서 (2026-09-13)

🔴 이 편은 **원격 세션**에서 대본·계약·프롬프트까지만 만들었다(컨테이너엔 `.env`·higgsfield CLI·Chrome 이 없다).
음성·그림·클립·합성은 전부 맥에서 돈다. 먼저 본 체크아웃으로 가서 최신을 받는다:

```bash
cd "$(dirname "$(git rev-parse --git-common-dir)")" && git pull origin main
D=output/drafts/2026-09-18-물먹고싶어
```

## 0. 이 편이 다른 편과 다른 점 (읽고 시작)

| | 무엇 | 왜 |
|---|---|---|
| 선생님 없음 | `meta.noResearch` · `meta.waive.S101` | 사장님 지시(09-13 「연구선생님은 이번편에서 빼고」) |
| 대사 2줄 = **실제 입** | 컷1·2 `lipsync: true` + `voWho: ["child"]` | 「입모양이 대사랑 100% 매핑」 |
| 속마음 3줄 = 입 닫힘 | 컷3~5 (K3 · ADR-0320) | 「뒷부분은 속마음이라 입모양 없어도 돼」 |
| 엄마·아빠 편 내내 잠듦 | `faceStart`·`faceTurn`·`faceShift` 로 네 칸 전부 «잠든 얼굴» | 파생 `face.other` 가 「고개가 돌아오며 눈이 커진다」를 물려 클립이 엄마를 깨우려 했다 → 이 편에서 두 칸을 덮는 손잡이를 새로 냈다 |

## 1. 음성 → 자리 → 계획 (그림보다 먼저 · 0원)

```bash
python3 scripts/gen-voice-onetake.py "$D"      # 화자 child(Zephyr) 원테이크 → voice/*.mp3
python3 scripts/fit-to-voice.py       "$D"     # voSec·sec 을 음성 길이로
python3 scripts/plan-clips.py         "$D"     # 컷별 클립 초 → S38
python3 scripts/check-storyboard.py   "$D"
./scripts/preview-reel.sh             "$D"     # 🔴 ①-P 애니매틱 — 여기서 듣고 고친다(ADR-0377)
```
- 컷4 둘째 줄(「눈을 감고 잠에 빠져드는 느낌이」 · 폭 14.4)은 음성 자리가 늘면 S13 이 풀린다. 안 풀리면 여기서 알린다 — **대사는 사장님 원문이라 고치지 않는다.**

## 2. 그림 → 관문

```bash
./scripts/gen-scenes.sh   "$D"                 # 컷당 1장 · 3d 시트 자동 부착 (밀리·엄마·아빠)
./scripts/use-cta.sh      "$D"
python3 scripts/check-scene.py "$D"
./scripts/preview-reel.sh "$D"                 # ①-B — 그림 진짜
./scripts/gate-clips.sh   "$D"                 # 🔴 크레딧 전 마지막 관문
```
- 층 2 에서 특히 볼 것: **엄마·아빠 눈이 감겨 있나** · 밀리가 침대 위에 올라가 있지 않나 · 물컵·문이 그려지지 않았나.

## 3. 클립 → 🔴 립싱크 → 프레임 → 합성

```bash
python3 scripts/check-layer2.py "$D" --init
./scripts/gen-clips.sh          "$D"           # 컷1·2 는 음절 프롬프트(«말하는 입 모양»)로 굽힌다
python3 scripts/trim-clips.py   "$D"
```

### 🔴 3-1. 컷1·2 — 오디오 기반 립싱크 (사장님 「완전 100프로 매핑」)

지금 파이프라인의 입은 **프롬프트 흉내**다(EXTERNAL-FACTS 2026-09-05: «말하는 입 모양»은 나오지만
**우리 TTS 와 동기되지 않는다**). 100% 매핑은 클립을 구운 뒤 **우리 음성 줄 파일로 입을 다시 맞추는
후처리**가 있어야 한다. 배선이 아직 없으므로 첫 편은 손으로 한 컷 먼저 재고 결과를 적는다:

```bash
higgsfield model list --video | grep -i -E "lip|sync|talk|avatar"      # ① 어떤 립싱크 모델이 CLI 에 있나 (0원)
higgsfield model get <그 모델>                                        # ② 입력 꼴(video + audio?) · 가격
higgsfield generate cost <그 모델> --video "$D/clips/cut1.mp4" --audio "$D/voice/line-1-0.mp3" ...   # ③ 견적 (0원)
# ④ 컷1 만 굽고 본다 — 입이 「엄마, 물 먹고 싶어」 여섯 음절대로 움직이나 · 얼굴이 바뀌지 않나 · 화풍이 남나
# ⑤ 통과면 컷2. 결과(모델·크레딧·판정)를 docs/EXTERNAL-FACTS.md 2026-09-05 «립싱크» 행 아래에 한 줄 더한다
```
- 🔴 `voice/` 줄 파일 이름은 `gen-voice-onetake.py` 가 정한다 — `ls "$D/voice"` 로 확인하고 위 경로를 바꾼다.
- 🔴 «후처리 립싱크»가 얼굴을 재해석하거나 3d 화풍을 깨면 **끝** — 그때 차선은 ADR-0344 D3 탐침(`_probe-kling-audio.sh "$D" 1`,
  Kling 네이티브 오디오 = Kling 목소리)이고, 그 경우 컷1·2 의 목소리가 속마음 컷의 Zephyr 와 다른 사람이 된다. 사장님 판정 자리다.
- 립싱크 결과 클립은 `clips/cut1.mp4` 자리에 두고 원본은 `clips/cut1.raw.mp4` 그대로 남긴다(잘못되면 0원 복귀).
- 🔴 상한은 컷당 **2회**다(삽질방지 ②). 두 번 안 되면 멈추고 사장님께 «동작 교체 · 정지 · 그대로» 셋을 낸다.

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
python3 scripts/mine-questions.py "$D"                      # 후보 5 → 사장님 택1
python3 scripts/mine-questions.py "$D" --adopt <n> --line "<해요체 한 줄>"
python3 scripts/make-caption.py   "$D"
python3 scripts/edit-texts.py --export "$D"                 # 게이트 ② 텍스트 시트
```
- 슬롯: `python3 scripts/next-slot.py --kind reel --why` → 2026-09-18(금) 20:00 (09-13 기준 · 폴더 이름이 그 날짜다).
