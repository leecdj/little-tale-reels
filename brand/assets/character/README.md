> 🔴 **2026-09-06 이름 스왑 (사용자 확정)** — 일곱 살 친구가 «토리» → **«호두»**로 개명됐고,
> **«토리»는 이제 다섯 살 남동생**이다(새 배우 · 시트 없음). 그림 파일도 이름을 따라 옮겼다:
> `tori-cut.png`→`hodu-cut.png` · `tori.png`→`hodu.png` · `3d/tori.png`→`3d/hodu.png` ·
> `milli-tori-duo.png`→`milli-hodu-duo.png`.
> 🔴 **재고 편(2026-09-06 이전)의 «토리»는 옛 이름이라 «친구»를 뜻한다** — 그 편을 다시 구우면
> `gen-scenes.sh` 가 「동생 토리는 시트가 없다」로 멈춘다. 그때는 대본의 이름을 «호두»로 고친다.
> 조용히 다른 배우로 그려지는 것보다 멈추는 쪽을 골랐다.

> 🆕 🔴 **시트콤(SC) 트랙은 3D 고정이다** (2026-09-06 사용자 「3d 화풍으로 맞출 거야」 ·
> [ADR-0340](../../../docs/decisions/_archive/0340-dialogue-needs-room-and-the-series-needs-one-look.md) · `S70` 이 기계로 본다).
> 화풍 룰렛(ADR-0273)은 **단편**의 장치라 연재물에 걸면 1화가 3D, 2화가 2D 로 나온다 — 실측으로 그렇게 났다.
> 👉 **그래서 시트콤 배역의 새 시트는 `3d/` 한 장이면 된다**(2D 는 안 만들어도 된다).
> 속마음 릴스·브리프는 룰렛 그대로라 2D 시트가 계속 필요하다.

# 캐릭터 참조 시트 (고정 캐스팅)

> 카드뉴스·릴스의 **모든** 장면 이미지는 여기 있는 `*-cut.png`를 참조로 생성한다.
> 매번 다른 참조를 쓰면 편마다 외형이 흔들린다.

| 파일 | 배역 | 외형 | 원본 참조 | 나오는 곳 |
|---|---|---|---|---|
| `milli-cut.png` | **밀리** (아이) | 빨간 뽀글머리 · 노란 우비 · 빨간 장화 | `growth.celebrate.1.webp` | 카드뉴스 · 릴스 |
| `mom-cut.png` | **엄마** | 갈색 웨이브 단발 · 노란 가디건 · 민트 원피스 | `family.helper.0.webp` | 카드뉴스 · 릴스 |
| `dad-cut.png` | **아빠** | 갈색 짧은머리 · 둥근 안경 · 파란 니트 · 남색 청바지 | `family.helper.1.webp` | 카드뉴스 · 릴스 |
| `teacher-cut.png` | **연구 선생님** | 🔴 **2026-09-13 교체** — 은보라(silver-lavender) 볼륨 올림머리에 연필 꽂음 · 빨간 캣아이 안경 · 안경과 같은 빨강 테일러드 재킷 + 검정 터틀넥 · 진주 귀걸이 · **왼손 분필** · 40대 · 상반신(허리 위) | 참조 `milli-cut.png`(화풍만) · 프롬프트 `teacher.prompt.txt` · 사용자 4안→3번→옷 3안 B→재킷 안경색 | **릴스 해설 프레임 전용** |
| `hodu-cut.png` | **호두** (밀리 친구 · 일곱 살 · 반대쟁이) | 삐죽 진갈색 머리 · 굵은 일자 눈썹 · 초록 집업 후드 · 베이지 반바지 · 주황 운동화 | 2026-08-19 신규 생성 (ADR-0037) · 🔴 **2026-09-06 개명**(옛 이름 «토리») | **릴스 시트콤** |
| 🔴 **없음 — 만들어야 한다** | **토리** (밀리 **남동생** · 다섯 살 · 유치원) | 밀리보다 머리 하나 작다 · 같은 치비 비율 · **볼이 크고 눈이 둥글다**(«엄청 귀엽게») | 2026-09-06 신설 (사용자 확정) | **릴스 시트콤** — 🔴 시트가 없으면 `gen-scenes.sh` 가 멈춘다 |
| `onya-cut.png` | **오냐 할머니** (이웃) | 회색 낮은 쪽머리 · 둥근 안경 · 자주 가디건 · 겨자 블라우스 · 긴 회색 치마 | 2026-08-19 신규 생성 (ADR-0037) | **릴스 시트콤** (밀리네 동네) |

> `*-cut.png`는 배경을 뺀 누끼(RGBA)다. 투명 픽셀의 RGB에는 키잉 전 마젠타가 남아 있어
> 뷰어에 따라 분홍 배경처럼 보이지만 알파는 0이다 — 정상이다.

## 🔴 프롬프트에 쓰는 영문 서명 (2026-08-18 신설 — 여기가 정본)

위 표는 한국어 요약이고, **장면 생성 프롬프트에 실제로 넣는 문장은 이것이다.**
프롬프트를 옛 편에서 복사하지 말고 **여기서** 가져온다. and DARK RED LOW-HEEL SHOES

```
밀리  Milli, a 6-year-old girl with SHORT CURLY AUBURN hair (not long, not straight,
      hair must not pass her ears), wearing a yellow raincoat and red rain boots
      with BARE LEGS between the coat hem and the boots — never leggings, never tights,
      never trousers
엄마  Mom with SHOULDER-LENGTH WAVY BROWN hair (reaching her shoulders, not a short bob),
      ALWAYS wearing her signature RASPBERRY-PINK POLKA-DOT APRON — a full bib apron with
      CREAM dots, a gently ruffled hem, a wide sash tied in a big bow at her back and a
      stuffed front pocket. She wears it in EVERY episode, indoors and outdoors, in daylight
      and in the middle of the night, exactly the way Milli always wears her raincoat.
      Under it a plain long-sleeve tee and dark slim trousers in a quiet neutral, and dark
      flat shoes — an adult never wears Milli's red rain boots. NOTHING she wears is yellow.
아빠  Dad with SHORT DARK BROWN side-parted hair and a warm friendly face, wearing
      ROUND GLASSES with thin brown rims, a LIGHT BLUE KNIT SWEATER, NAVY trousers
      and GREY SLIPPERS at home / BROWN LOAFERS outdoors
호두  Hodu, a 7-year-old boy with SPIKY DARK-BROWN hair and THICK STRAIGHT eyebrows,
      the same chibi proportions as Milli (very big head), wearing a GREEN ZIP-UP HOODIE,
      BEIGE SHORTS and ORANGE SNEAKERS
오냐  Grandma Onya, a grandmother in her 70s with GRAY HAIR IN A LOW BUN and ROUND
      GLASSES, slightly hunched, wearing a PLUM-PURPLE CARDIGAN over a MUSTARD blouse
      and a LONG GRAY SKIRT with comfy slippers
큰밀리  Teen Milli, the same girl at 15, with the SAME SHORT CURLY AUBURN hair
      (still short, not passing her chin), wearing a NAVY school blazer over a white
      shirt, a GREY PLEATED SCHOOL SKIRT above the knee, BLACK KNEE SOCKS and BROWN
      LOAFERS, a TAN BACKPACK and white wireless earbuds — she is clearly Milli grown
      up: identical hair colour and curl size, but a teenager's long limbs and a
      visible jawline, NEVER a small child's round face
어린엄마  Little Mom, Mom as a 6-year-old girl in the 1990s, with WAVY BROWN hair in two
      low pigtails, wearing a MINT top-and-bottom set with a small YELLOW collar — she
      is clearly the MOTHER as a small child: same wavy brown hair colour and face
      shape, and she is NOT Milli (never auburn curls, never a yellow raincoat)
외할머니  Young Grandma, Mom's mother in her early 30s in the 1990s, with SHORT PERMED
      dark brown hair, wearing a WINE-RED knit vest over a cream blouse and a LONG BEIGE
      SKIRT with pale yellow flats — a different person from the MOTHER, though they
      share a warm face and eye shape
```

## 🔴 화풍 = 2D 기본 · 3D 는 3편에 1편 (2026-09-04 · [ADR-0273](../../../docs/decisions/_archive/0273-the-raincoat-is-the-signature-and-styles-narrow-to-two.md))

화풍은 **둘**이다 — `2d`(외곽선 플랫 · 새 편의 기본)와 `3d`(3편에 1편).
`flat`·`paint` 는 은퇴했고 재고 재렌더에만 쓴다. 편마다 `meta.cast` 가 정본이고
값은 `python3 scripts/pick-cast.py <슬러그>` 가 준다.

### 🔴 시트는 턴어라운드다 — `sheets/` 가 새 편의 정본

| | 2D | 3D |
|---|---|---|
| 밀리 | `sheets/2d/milli.png` | `sheets/3d/milli.png` |
| 엄마 | `sheets/2d/mom.png` | `sheets/3d/mom.png` |
| 아빠 | `sheets/2d/dad.png` | `sheets/3d/dad.png` |

한 판에 **정면 · 3/4 · 측면 · 후면 + 표정 4종**(기쁨·화남·슬픔·놀람)이 있다. 정면 1포즈
시트로는 모델이 뒷모습·측면을 그릴 근거가 없어 각도가 도는 컷마다 배우가 흔들렸다.
🔴 실측으로 확인했다 — 여러 뷰가 깔린 시트를 붙여도 모델이 «여러 명»으로 읽지 **않는다.**

🔴 **호두·오냐·선생님은 아직 턴어라운드가 없다** — 아래 표의 옛 시트로 떨어진다
(`gen-scenes.sh` `sheet_of()`). 새로 만들 때는 `sheets/_who-*.txt`(누구) ·
`sheets/_comp-adult.txt`(배치) · `sheets/_style-3d.txt`(3D 화풍) 조각을 갈아 끼운다.
🔴 3D 를 만들 때 `SCENE_STYLE` 을 **반드시 덮는다** — `gen-scene.sh` 기본 상용구가
「플랫 2D 카툰 · 굵은 외곽선」이라 3D 참조와 정면으로 싸운다.

🔴 **턴어라운드는 `2d`·`3d` 편에서만 쓴다.** 재고(`flat`·`paint`·cast 미기재)는 아래 옛
시트 그대로다 — 승인된 편의 참조를 갈면 재렌더에서 배우가 바뀐다.

### 옛 시트 (재고 재렌더 · 턴어라운드가 없는 배역)

위 표의 `*-cut.png`(2D)와 아래 `3d/` 가 그것이다.

| 3D 시트 | 배우 | 쓰는 자리 |
<!-- 🔴 밀리·엄마·아빠는 새 편에서 `sheets/3d/` 가 이긴다 (ADR-0273). 여기 ✅ 는
     «턴어라운드가 없는 배역» 과 «재고 재렌더» 를 뜻한다. -->
|---|---|---|
| `3d/milli.png` | 밀리 | ✅ |
| `3d/mom.png` | 엄마 | ✅ |
| `3d/teacher.png` | 연구 선생님 | ✅ |
| `3d/teacher-bust.png` | 연구 선생님 **흉상** | ✅ 연구 카드 전용 (`buildResearchCard`) |
| `3d/teacher-bust-m1.png` | 연구 선생님 흉상 · **입 반쯤** | ✅ 입 모션 (2026-08-25 · [ADR-0064](../../../docs/decisions/0064-teacher-3d-and-mouth-motion.md)) |
| `3d/teacher-bust-m2.png` | 연구 선생님 흉상 · **입 활짝** | ✅ 입 모션 · 🔴 만드는 법은 ADR-0064 §만드는 법 — **생성본을 그대로 쓰지 않는다** |
| `3d/hodu.png` | 호두 | ✅ |
| `3d/dad.png` | 아빠 | ✅ (2026-08-27 · 「충전 완료」 편에서 처음 필요해져 만들었다. ADR-0050 §만드는 법 3단계 — `3d/milli.png` 을 화풍 참조로 붙이고 «렌더 기법만 가져와라» 로 1/1 성공) |
| `3d/onya.png` | 오냐 할머니 | ✅ (2026-08-27 · 「엄마 앞에서」 편에서 처음 필요해져 만들었다. ADR-0050 §만드는 법 3단계 — `3d/mom.png` 을 화풍 참조로 붙여 1/1 성공) |

**정체(위 영문 서명)는 안 바뀌었다.** 화풍만 옮겼다.

🔴 **새 배우를 3D 로 만드는 법**: 프롬프트로 화풍을 지정하면 진다(실측 2D 참조 4/4 실패 ·
참조 없음 1/8). **기존 3D 시트를 참조로 붙이고** *"Render a DIFFERENT character in the
EXACT SAME 3D rendering style as the attached reference. From the reference take ONLY the
rendering technique … Do NOT copy the person. WHO TO DRAW: …"* 로 쓴다 (4/4 성공).
자세한 건 ADR-0050.

> 🔴 **왜 이 절이 생겼나** (2026-08-18): 재고 편들의 아빠 프롬프트가 「하늘색 **셔츠** ·
> **회색** 바지 · **안경 없음**」이었다 — 위 표(「둥근 안경 · 파란 니트 · 남색 청바지」)와
> 셋이 어긋난다. 새 편이 그걸 그대로 복사해 쓰다가, 구석 캐릭터컷(`dad-cut.png`, 시트를
> 따른다)만 안경을 써서 **한 편 안에서 배우가 갈렸다.**
> 더 나쁜 건 그때 내가 **거꾸로 판단한 것**이다 — 시트를 따라 안경을 그려온 4컷 만화를
> 「배우 드리프트」로 보고 안경을 지웠다. **표가 한국어로만 있으면 프롬프트는 표를 안 읽는다.**
> `check-slides.py` 규칙 **36** 이 `imgPrompt` 에 이 서명이 들어 있는지 기계로 본다.

## 캐스팅 규칙 — 시트콤 (밀리네 동네 · ADR-0037)

- 🔴 **두 아이가 같이 나오는 컷은 `milli-hodu-duo.png` 를 참조로 쓴다** (2026-08-19 실측 · 파일명은 2026-09-06 개명).
  참조 2장 상한에서 밀리·토리를 따로 넣으니 모델이 둘을 **섞었다** — 토리와 함께 있는
  컷마다 밀리 머리가 진한 적갈색으로 어두워졌고(1화 컷5~7), 사용자가 잡았다.
  듀오 시트는 한 장이라 남는 참조 자리에 배경·엄마를 넣을 수 있다.

- **토리의 고정 성격 = 반대쟁이.** 밀리 제안에 일단 반대하고 결국 제일 신나게 참여한다.
  이 «반대 → 결국 참여» 곡선이 반복 개그다 — 편마다 새 성격을 지어내지 않는다.
- **오냐 할머니의 고정 성격 = 애들 편.** 부모의 «안 돼» 뒤에 할머니의 «오냐~» 가 온다.
  훈육을 이기는 게 아니라 **부모를 웃음의 대상으로** 만드는 장치다.
- 오냐 할머니는 **2화부터** 연다 (하이킥식 순차 공개 — 관계를 한 번에 다 열지 않는다).

## 캐스팅 규칙

- 🔴 **밀리의 노란 우비 + 빨간 장화는 마스코트의 시그니처다.** 실내 장면이라도 갈아입히지 않는다.
  후드·청바지 같은 "평범한 옷"으로 바꾸면 그날부터 아무 아이나 된다 (2026-08-04 확정).
  장면 생성 프롬프트에 **매번 명시**한다 — 안 쓰면 모델이 평상복으로 바꾼다.
- **편마다 부모는 한 명만.** 엄마와 아빠를 한 편에 같이 넣지 않는다 — 초점이 흐려진다
- 주제로 나눈다: 잠·등원·분리불안 → **엄마** · 놀이·훈육·바깥활동 → **아빠**
- **최근 3편과 같은 부모를 연속으로 쓰지 않는다** (`docs/SWIPE-FILE.md` 제작 로그로 확인)
- 부모의 **얼굴을 클로즈업하지 않는다**. 손·뒷모습·전신 중심 — 보는 부모가 자기를 투영해야 한다

### 연구 선생님 (릴스 전용 · [ADR-0010](../../../docs/decisions/_archive/0010-reel-format-hybrid-storyboard.md))

- **해설 프레임에만 나온다.** 상황 컷(영상 생성분)에 넣지 않는다 — 밀리와 같은 세계에 있으면
  안 된다. 선생님은 이야기 밖에서 부모에게 말하는 화자다
- 🔴 **실존 인물을 닮게 만들지 않는다.** 특정 인물·직업인을 연상시키는 프롬프트 금지
- 🔴 **자막에서 자격을 주장하지 않는다** (2026-08-25 정밀화 · [ADR-0063](../../../docs/decisions/_archive/0063-research-teacher-label.md)).
  금지되는 것은 **확인해 줄 수 없는 주장**이다 — 학위·경력·소속·직역
  (`아동심리 전문가` · `상담사` · `현직 교사` · `○○센터 10년`). 고유명 + 직함 조합도 금지다
  (이름은 사람을 특정하고 직함은 자격을 붙인다).
  🔴 **`선생님` 이라는 존칭 자체는 금지가 아니다.** 한국어에서 «가르치는 사람»을 부르는
  일반 호칭이고, 그것만으로는 자격을 주장하지 않는다. 옛 문장은 "교사"를 통째로 막아
  라벨(`이야기 선생님`)과 **레포가 서로 어긋나 있었다** — 그 자리를 여기서 갠다.
  판정 기준 하나: **시청자가 사실인지 확인할 수 있는 말만 화면에 둔다.**
  권위의 출처는 캐릭터가 아니라 **카드에 실린 출처**다(`CLAUDE.md` 절대룰 7: 추측 금지)
- 라벨은 `연구 선생님` 하나로 고정한다. 편마다 호칭이 바뀌면 같은 인물로 안 읽힌다
  (2026-08-25 · `이야기 선생님` → `연구 선생님`, ADR-0063). 화면 문자열은
  `brand/reel-frame.js` **한 곳**이 그린다 — 여기 이름을 바꾸면 거기도 같이 바꾼다

## 생성 방법

```bash
./scripts/gen-scene.sh <출력.png> "<영문 장면>" brand/assets/character/milli-cut.png [비율] [scene|cutout]
```

⚠️ **`cutout` 모드 주의**: 모델이 배경을 `#FF00FF`가 아니라 근사값으로 낼 때가 있다
(아빠 실측 `#C5519A`). `gen-scene.sh`는 **모서리 4곳을 샘플링해 실제 배경색을 키**하므로
고정 색을 가정하지 않는다. ffmpeg `despill`은 쓰지 않는다 — 살구색이 분홍으로 틀어진다.

## 🔴 프레임용 파생 에셋 (2026-08-22 · 연구 구간 해설)

| 파일 | 무엇 | 만든 법 |
|---|---|---|
| `teacher-frame.png` | `teacher-cut.png` 를 알파 bbox 로 자른 것 (🔴 2026-09-13 부터 **619×986** · 옛 472×962) | 여백이 있으면 CSS 배치가 부정확해진다 |
| `teacher-bust.png` | 🔴 2026-09-13 부터 `teacher-frame.png` 와 **같다**(원본이 이미 허리 위 흉상) · 옛 판은 전신의 상단 60% | **전신은 안 쓴다**: 릴스에서 머리가 100px 이 안 돼 누가 말하는지 안 읽혔다 |
| `teacher-bust-m1.png` | 입 반쯤 벌림 | 🔴 2026-09-13 부터 **생성 + 입만 깃털 블렌딩**(`scripts/teacher-bust-2d.py` · ADR-0064 §만드는 법의 2D 판) — 입 밖은 원본과 픽셀이 같다. 옛 판은 손으로 그렸다 |
| `teacher-bust-m2.png` | 입 활짝 | 같은 기계 · m1 보다 크게 |

**입 모션**은 이 셋을 3단 순환(다문→반쯤→활짝→반쯤 · 0.3초 한 바퀴)으로 돌린다.
합성이 `frames/f-mouth-m1|m2.png`(입만 오려낸 투명 프레임)를 연구 컷 위에 얹는다 —
**자막이 있는 구간에만** 움직인다(말이 없는데 입이 움직이면 더 이상하다).

🔴 **입 자리를 코드에서 계산하지 않는다.** `clip-path` 로 이미지 자기 좌표의 %만 쓴다 —
좌표를 CSS 와 스크립트 두 곳에 두면 CSS 를 고친 날 입만 딴 데 찍힌다(조용히).

⚠️ 2026-09-13 교체로 표와 에셋이 다시 맞았다(빨간 재킷 · 은보라 머리). 🔴 **`3d/teacher*.png` 는 옛 얼굴 그대로다** —
`meta.teacher: "3d"` 편에서만 쓰이고 지금 편성(속마음극장 4편)은 2D 흉상이다. 3D 를 쓰려면 ADR-0050 §만드는 법으로 새 얼굴을 다시 굽는다.
