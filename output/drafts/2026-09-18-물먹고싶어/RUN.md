# RUN — 「물먹고싶어」 맥에서 굽는 순서 (2026-09-13)

🔴 이 편은 **원격 세션**에서 대본·계약·프롬프트까지만 만들었다(컨테이너엔 `.env`·higgsfield CLI·Chrome 이 없다).
음성·그림·클립·합성은 전부 맥에서 돈다. 먼저 본 체크아웃으로 가서 최신을 받는다:

```bash
cd "$(dirname "$(git rev-parse --git-common-dir)")" && git pull origin main
git mv output/held/2026-09-18-물먹고싶어 output/drafts/2026-09-18-물먹고싶어   # 굽는 자리로 (held = 굽기 전 대기)
D=output/drafts/2026-09-18-물먹고싶어
```

## 0. 이 편이 다른 편과 다른 점 (읽고 시작)

| | 무엇 | 왜 |
|---|---|---|
| 선생님 없음 | `meta.noResearch` · `meta.waive.S101` | 사장님 지시(09-13 「연구선생님은 이번편에서 빼고」) |
| 대사 2줄 = **실제 입 · 한 샷** | 컷1 `lipsync: true` + `voWho: ["child","child"]` — 두 마디를 한 클립(4초)에 | 「입모양이 대사랑 100% 매핑」 · 「1·2컷을 한 영상으로」(09-13) |
| 속마음 3줄 = 입 닫힘 | 컷2~4 (K3 · ADR-0320) | 「뒷부분은 속마음이라 입모양 없어도 돼」 |
| 엄마·아빠 편 내내 잠듦 | `faceStart`·`faceTurn`·`faceShift` 로 네 칸 전부 «잠든 얼굴» | 파생 `face.other` 가 「고개가 돌아오며 눈이 커진다」를 물려 클립이 엄마를 깨우려 했다 → 이 편에서 두 칸을 덮는 손잡이를 새로 냈다 |

## 1. 음성 → 자리 → 계획 (그림보다 먼저 · 0원)

```bash
python3 scripts/gen-voice-onetake.py "$D"      # 화자 child(Zephyr) 원테이크 → voice/*.mp3
python3 scripts/fit-to-voice.py       "$D"     # voSec·sec 을 음성 길이로
python3 scripts/plan-clips.py         "$D"     # 컷별 클립 초 → S38
python3 scripts/check-storyboard.py   "$D"
./scripts/preview-reel.sh             "$D"     # 🔴 ①-P 애니매틱 — 여기서 듣고 고친다(ADR-0377)
```
- 컷3 둘째 줄(「눈을 감고 잠에 빠져드는 느낌이」 · 폭 14.4)은 음성 자리가 늘면 S13 이 풀린다. 안 풀리면 여기서 알린다 — **대사는 사장님 원문이라 고치지 않는다.**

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
./scripts/gen-clips.sh          "$D"           # 컷2~4 (속마음 · 입 닫힘). 컷1 은 아래 3-1 로 따로 굽는다
python3 scripts/trim-clips.py   "$D"
```

### 🔴 3-1. 컷1 — «Kling 입 + 우리 목소리» (사장님 제안 · 09-13 · 승인 페이지 ⓑ D안)

지금 파이프라인의 입은 **프롬프트 흉내**다(EXTERNAL-FACTS 2026-09-05: 우리 TTS 와 동기되지 않는다).
사장님 제안: **Kling 이 대사를 말하게 굽고(네이티브 오디오), 그 소리는 버리고 우리 Zephyr 줄을 같은 자리에 얹는다.**
문장이 같으니 입의 음절 순서는 맞고, 남는 변수는 **빠르기**뿐이다 — 재서 맞춘다.

```bash
# ① 견적 (0원) — off 대비 on 이 얼마나 더 받나. 상한(12cr) 안이면 컷1 을 sound on 으로 굽는다 → clips/probe-audio-1.mp4
./scripts/_probe-kling-audio.sh "$D" 1
#    🔴 이 스크립트의 프롬프트 꼴(«밀리: "대사"»)은 요약에서 본 것이라 실측으로 확정할 자리 — 두 마디 사이에 «한 박자 쉼»을 적는다
# ② 들어 본다 — 한국어로 그 음절대로 말하나 · 두 마디 사이가 쉬나 · 얼굴이 우리 그림으로 남나(3d 화풍 · 엄마 눈 감김)
# ③ 소리에서 말의 시작·끝을 잰다 (0원)
ffmpeg -i "$D/clips/probe-audio-1.mp4" -af silencedetect=n=-35dB:d=0.25 -f null - 2>&1 | grep silence_
#    → 마디 1·2 의 구간 둘. 우리 voice/ 줄 파일 길이(ffprobe)와 비교: 차이 10% 안 → atempo 로 맞춘다(ADR-0376 상한)
#      10% 밖 → Kling 대사 지시에 «천천히/빠르게»를 적어 한 번 더 (상한 2회 · 삽질방지 ②)
# ④ 소리를 빼고 컷1 자리에 둔다 — 합성은 «클립에 소리 없음»을 전제한다
ffmpeg -y -i "$D/clips/probe-audio-1.mp4" -an -c:v copy "$D/clips/cut1.raw.mp4"
# ⑤ 마디 시작이 ③의 구간과 어긋나면 cuts[0].voSec 을 ③ 값으로 손봐 preview-reel 로 듣는다
```
- 🔴 `voice/` 줄 파일 이름은 `gen-voice-onetake.py` 가 정한다 — `ls "$D/voice"` 로 확인한다.
- 🔴 결과(견적 off→on · 한국어 되나 · 빠르기 차이 · 판정)를 `docs/EXTERNAL-FACTS.md` 2026-09-05 «립싱크» 행 아래에 한 줄 더한다. 되면 앞으로 대사 컷의 기본이 된다(ADR 은 스프린트 뒤 B 단계 · ADR-0348).
- 차선은 후처리 립싱크(A안: `higgsfield model list --video | grep -i -E "lip|sync|talk"` 로 모델부터) · 그다음이 Kling 목소리 그대로(B안).
- 원본은 `clips/cut1.raw.mp4`·`probe-audio-1.mp4` 로 남긴다(잘못되면 0원 복귀). 🔴 상한은 **2회**다.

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
