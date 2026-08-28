#!/usr/bin/env bash
# 「여권 사진」 — 벤치마크 RefPost0014 1:1 이식본 · 장면 생성
#
# 🔴 무자막 편이다 (자막 0줄 · 대사 0줄 · CTA 0장). 표준 파이프라인을 안 탄다.
#    컷 자리는 cuts.json — 원본 실측값이다.
#
# 🔴 프롬프트는 전부 **따옴표 없는 heredoc**(<<'EOF')으로 쓴다. 큰따옴표 문자열 안에서
#    아포스트로피를 '"'"' 로 이스케이프하는 관용구는 **작은따옴표 문자열에서만** 통한다 —
#    2026-08-27 에 그걸 큰따옴표 안에 써서 인자가 쪼개졌고 참조 경로 자리에 "left" 가 갔다.
#
# 쓰는 법:
#   bash gen.sh            # 전부
#   bash gen.sh 1          # 컷 1 (끝 그림 + 시작 그림)
#   bash gen.sh 1 --end    # 컷 1 끝 그림만 (먼저 한 장 확인용)
#   bash gen.sh 1 --start  # 컷 1 시작 그림만 (끝 그림이 이미 통과했을 때)
set -euo pipefail
cd "$(dirname "$0")"
ROOT=../../..
GEN="$ROOT/scripts/gen-scene.sh"
S=scenes
MOM="$ROOT/brand/assets/character/3d/mom.png"
MILLI="$ROOT/brand/assets/character/3d/milli.png"

ONLY="${1:-}"; MODE="${2:-}"
want () { [ -z "$ONLY" ] || [ "$ONLY" = "$1" ]; }
endonly ()   { [ "$MODE" = "--end" ]; }
startonly () { [ "$MODE" = "--start" ]; }   # 끝 그림은 건너뛰고 시작 그림만

# ── 화풍 앵커 (ADR-0050 · 통째 교체) ─────────────────────────────
IFS='' read -r -d '' SCENE_STYLE <<'EOF' || true
🔴 MATCH THE RENDERING STYLE OF THE ATTACHED REFERENCE IMAGES EXACTLY. From those references take
BOTH the identity AND the rendering technique — the volumetric 3D geometry, the skin shading, the
fabric thickness, the lighting and the floor shadow. Render the room and every prop in that same 3D
technique, never as a flat drawing behind a 3D figure.
STYLE LOCK (identical in every cut of this episode): Pixar-quality 3D animation render — real
volumetric geometry, soft subsurface-scattering skin, fabric with visible weave and thickness,
individually shaded hair, cinematic soft key light with a cool rim light, gentle contact shadows.
NO outlines and NO cel-shading — this is a 3D render, never a flat vector illustration, never a sticker.

🔴 ABSOLUTELY NO TEXT ANYWHERE. No letters, no words, no numbers, no signage copy, no watermark.
Where a real airport sign or document would carry writing, draw only soft unreadable blurred marks.

🔴 NO PANELS, NO SPLIT SCREEN, NO FRAMES, NO BORDERS, NO COLLAGE. One single continuous photograph
of one moment.
🔴 NEVER slice a person at the LEFT or RIGHT edge of the frame. Every person who appears is whole,
kept well inside the edges. No spare arms, no duplicated bodies, exactly two arms and two legs each.
🔴 The people must FILL the frame. Empty floor and empty ceiling must not take up half the picture.
EOF
export SCENE_STYLE

# ── 편 전체 연속성 (매 컷 동일 · 절대 흔들지 않는다) ──────────────
IFS='' read -r -d '' CONT <<'EOF' || true
🔴 CONTINUITY (identical in every cut of this episode — never drift):
· MOM — a Korean woman in her early 30s, normal adult proportions. Her hair is BROWN and WAVY and
  reaches her shoulders. In THIS episode she is EXHAUSTED and travelling: her brown wavy hair is
  scraped up into a MESSY HIGH BUN with loose strands falling around her face, DARK SHADOWS under
  her eyes, no make-up at all, pale lips. She wears her BUTTER-YELLOW KNIT CARDIGAN but WRINKLED and
  slipping off one shoulder, over a creased MINT-GREEN dress, and PALE YELLOW FLAT SHOES.
  🔴 That yellow cardigan and mint dress are the SAME garments in every cut — only how neat they
  are changes.
· BABY MILLI — a 10-month-old baby girl carried on Mom's left hip, chubby cheeks, big round eyes.
  SHORT CURLY LIGHT-AUBURN hair, pale orange-apricot #E07850, never dark brown. She wears a
  BUTTER-YELLOW hooded RAINCOAT sized for a baby and small RED RAIN BOOTS. 🔴 The yellow raincoat
  and red boots never change and are never swapped for a onesie.
· OFFICER — a Korean immigration officer, a man in his 30s, SHORT BLACK hair combed flat, clean
  shaven, NO glasses, square jaw. He wears a LIGHT BLUE uniform shirt with dark epaulettes and a
  NAVY tie. 🔴 He is a stranger, not part of the family — do not give him round glasses.
· PLACE — an airport immigration hall, daytime. Bright cool white ceiling light, pale grey terrazzo
  floor, a white stone counter, blue-and-yellow overhead signs (writing unreadable), glass partitions,
  blurred travellers far behind. A NAVY CABIN SUITCASE stands beside Mom in every wide shot.
· PROP — the passport is a DARK NAVY booklet. When open, its right page shows ONE portrait photo and
  soft unreadable blurred lines. Never draw readable letters or numbers on it.
· LIGHT SOURCE (same in every cut — never move it): flat cool daylight from the tall windows on the
  LEFT, plus even white ceiling light. No warm lamps.

🔴 STORY CLOCK — Mom has TWO states and they must never appear out of order:
  · BEFORE (cuts 1-6): messy high bun, no make-up, wrinkled cardigan slipping off one shoulder.
  · AFTER  (cuts 7-9): brown wavy hair DOWN and glossy, polished make-up, cardigan neat and buttoned.
  🔴 This applies to EVERY appearance of her in the frame, including small, distant and
  OUT-OF-FOCUS ones in the background. A blurred shape in the background is still her.
  If a shot after cut 7 cannot show her in the AFTER state clearly, she must NOT be in that shot
  at all — leave anonymous strangers there instead. Never show the BEFORE state after cut 7.
EOF

gen () { # gen <출력> <참조> <프롬프트본문(stdin)>
  local out="$1" ref="$2" body
  echo "▶ $out"
  IFS='' read -r -d '' body || true      # stdin(heredoc) 전체를 그대로 받는다
  "$GEN" "$out" "$CONT

$body" "$ref" 9:16 scene
}

# ══════════════════════════════════════════════════════════════════
# 컷 1 — 훅 · 하품 (0.000–1.430)
# ══════════════════════════════════════════════════════════════════
if want 1; then
startonly || gen $S/cut1.png "$MOM,$MILLI" <<'EOF'
SCENE (END FRAME — the moment after the event):
A WIDE shot of the immigration counter, camera at chest height, slightly to the left.
MOM stands in the middle of the picture on the near side of the white stone counter, seen from
her front-left, her whole body inside the frame with room to spare on both sides. BABY MILLI in the
butter-yellow raincoat and red rain boots is carried on Mom's left hip, facing out toward us.
The navy cabin suitcase stands at Mom's right, its handle up.
Behind the counter, on the far side, the OFFICER sits at his desk in his light blue uniform, turned
three-quarters toward Mom, one hand resting on his desk. He is whole and well inside the right side
of the frame, never touched by the edge.

FACE (this is the acting — Mom is mid-YAWN, the biggest yawn of her life):
Mom's MOUTH IS WIDE OPEN in a huge round yawn, jaw dropped, the corners of her mouth pulled down
not up. Her EYES ARE SQUEEZED SHUT into two tight curved lines, the INNER ENDS OF HER EYEBROWS
PUSHED UP and together. Her free right hand is halfway up toward her mouth, too late and too slow.
Her shoulders are collapsed forward, her head tipped back a little. She is NOT smiling — no grin.
BABY MILLI is wide awake and cheerful: eyes round and open, tiny mouth in a small oh, one fist up.
The OFFICER's face is flat and bored, mouth a straight line, eyelids level — he has not looked up
properly yet.
EOF

endonly || gen $S/cut1-a.png "$S/cut1.png" <<'EOF'
🔴 THIS IS THE SAME SHOT AS THE ATTACHED REFERENCE IMAGE, ONE MOMENT EARLIER — the START frame of a
short film clip whose LAST frame is that reference. Keep the camera, the framing, the counter, the
signs, the suitcase, the light, the colours and the people IDENTICAL to the reference.

THE ONLY DIFFERENCE IS: Mom has not yawned yet and she is one full pace FURTHER BACK from the
counter, mid-step, her weight on her back foot, walking toward it. Her MOUTH IS CLOSED in a flat
tired line, her EYELIDS DROOP HALF-CLOSED, the inner ends of her eyebrows still pushed up. Her free
right hand hangs down at her side, not raised. Her head is level, not tipped back.
BABY MILLI is in exactly the same place on her hip, same yellow raincoat, same red boots, looking
out at us. The OFFICER is in the same place doing the same thing. Everything else is unchanged.
EOF
fi

# ══════════════════════════════════════════════════════════════════
# 컷 2 — 장치 공개 · 여권이 펼쳐진다 (1.430–3.130)
# ══════════════════════════════════════════════════════════════════
if want 2; then
startonly || gen $S/cut2.png "$MOM" <<'EOF'
🔴 NO FACES AND NO FULL PEOPLE IN THIS SHOT. Only two pairs of hands and forearms.

SCENE (END FRAME — the moment after the event):
An EXTREME CLOSE-UP looking almost straight down at the white stone counter top, filling the whole
frame with counter and hands — no ceiling, no room, no faces.
The dark navy passport lies OPEN in the middle of the picture, tilted slightly, taking up more than
a third of the frame. The OFFICER's hand, in the light blue uniform cuff, holds its left page flat.
On the OPEN RIGHT PAGE there is ONE portrait photograph, printed small but perfectly sharp and
clearly readable as a face: it is MOM as she looks on her very best day — the SAME woman, the same
face, but her BROWN WAVY SHOULDER-LENGTH HAIR is down, brushed and glossy, she wears soft polished
make-up with rosy lips, her BUTTER-YELLOW CARDIGAN is neat and buttoned over the MINT-GREEN dress,
and she is smiling a bright confident closed-lip smile straight at the camera. She looks radiant,
rested and immaculate.
Around that photo, where a real passport would carry writing, there are only soft unreadable blurred
grey marks — no letters, no numbers.
The counter around the passport is bare pale stone with a soft cool highlight from the left.
EOF

endonly || gen $S/cut2-a.png "$S/cut2.png" <<'EOF'
🔴 THIS IS THE SAME SHOT AS THE ATTACHED REFERENCE IMAGE, ONE MOMENT EARLIER — the START frame of a
short film clip whose LAST frame is that reference. Keep the camera angle, the height, the counter,
the light and the colours IDENTICAL to the reference. Still NO faces and NO full people, only hands.

THE ONLY DIFFERENCE IS: the passport is still CLOSED. It lies shut on the counter in the same spot,
a plain dark navy booklet with its front cover facing up and only soft unreadable blurred emboss
marks on it. A woman's bare hand — no uniform cuff — has just set it down and her fingertips are
still resting on its corner. The officer's blue-cuffed hand is reaching in from the right side of
the frame but has not touched the booklet yet. No photograph is visible anywhere.
EOF
fi

# ══════════════════════════════════════════════════════════════════
# 컷 3 — 의심 · 심사관이 사진과 사람을 번갈아 본다 (3.130–6.170)
# ══════════════════════════════════════════════════════════════════
if want 3; then
startonly || gen $S/cut3.png "$S/cut1.png" <<'EOF'
🔴 The attached reference fixes WHO THE OFFICER IS — his face, hair, uniform and the hall behind him.
Keep him the same man. The framing is new.

SCENE (END FRAME — the moment after the event):
A CLOSE shot of the OFFICER from the chest up, filling most of the frame, camera at his eye level
from slightly below. He is whole and well inside the frame, never cut by the left or right edge.
He holds the OPEN passport up in his left hand at the bottom-left of the picture, its photo page
turned away from us so we cannot read it.
Far behind him, thrown badly out of focus, we can just make out MOM's pale shape holding the baby
— soft blurred colour only, no readable face.

FACE (this is the acting — he has just looked UP from the photo to the real woman and does not
believe what he sees):
His HEAD IS STILL TURNED DOWN toward the passport but his EYES HAVE ROLLED UP to look straight
forward at her, whites showing under the irises. His RIGHT EYEBROW IS PUSHED HIGH and his LEFT
EYEBROW IS PULLED DOWN — clearly uneven. His MOUTH IS PRESSED INTO A SMALL TIGHT LINE pushed to
one side, the lower lip slightly out. His chin is tucked in. He is NOT smiling, NOT angry — he is
suspicious and unimpressed.
EOF

endonly || gen $S/cut3-a.png "$S/cut3.png" <<'EOF'
🔴 THIS IS THE SAME SHOT AS THE ATTACHED REFERENCE IMAGE, ONE MOMENT EARLIER — the START frame of a
short film clip whose LAST frame is that reference. Keep the camera, the framing, the background,
the light and the man IDENTICAL to the reference.

THE ONLY DIFFERENCE IS: he is still looking DOWN at the passport and has not looked up yet. His
EYES ARE LOWERED and aimed at the page in his hand, both EYEBROWS LEVEL and relaxed, his MOUTH a
plain neutral line. His head is bent a little further forward and the passport is held a little
higher, closer to his face. Nothing else changes.
EOF
fi

# ══════════════════════════════════════════════════════════════════
# 컷 4 — 들켰다 (6.170–7.670)
# ══════════════════════════════════════════════════════════════════
if want 4; then
startonly || gen $S/cut4.png "$MOM,$MILLI" <<'EOF'
SCENE (END FRAME — the moment after the event):
A CLOSE shot of MOM from the chest up with BABY MILLI on her hip, the two of them filling the frame,
camera at her eye level. Both are whole and well inside the frame, never cut by the left or right
edge. Behind them the immigration hall is soft and out of focus.

FACE (this is the acting — she knows exactly how far she is from that photograph):
Mom's EYES ARE STRETCHED WIDE OPEN, as round as they go, whites showing all around the irises,
and they are SLID SIDEWAYS toward the officer without her head turning. Her LIPS ARE PUSHED FORWARD
AND SQUEEZED INTO A SMALL TIGHT POUT. Her EYEBROWS ARE BOTH RAISED HIGH, and her shoulders are
lifted up toward her ears. She is NOT smiling, NO grin, no teeth.
BABY MILLI is the opposite of her, one beat behind and pointed the other way: she looks STRAIGHT AT
US, her EYES WIDE AND DELIGHTED, her tiny MOUTH OPEN IN A HUGE GUMMY GRIN, both fists up by her
chin, thoroughly enjoying herself. Her yellow raincoat hood is pushed back off her auburn curls.
EOF

endonly || gen $S/cut4-a.png "$S/cut4.png" <<'EOF'
🔴 THIS IS THE SAME SHOT AS THE ATTACHED REFERENCE IMAGE, ONE MOMENT EARLIER — the START frame of a
short film clip whose LAST frame is that reference. Keep the camera, the framing, the background,
the light, the clothes and the two people IDENTICAL to the reference.

THE ONLY DIFFERENCE IS: Mom has not reacted yet. Her EYES ARE HALF-CLOSED and aimed straight ahead,
not sideways. Her MOUTH IS A FLAT TIRED LINE, not pouted. Her EYEBROWS ARE LEVEL and her shoulders
are dropped and slack. Her face is empty and tired.
BABY MILLI is not grinning yet either — her mouth is a small closed oh and her fists are down,
resting on Mom's shoulder. Nothing else changes.
EOF
fi

# ══════════════════════════════════════════════════════════════════
# 컷 5 — 정적 · 대치 (7.670–9.370)
# ══════════════════════════════════════════════════════════════════
if want 5; then
startonly || gen $S/cut5.png "$S/cut1.png" <<'EOF'
🔴 The attached reference fixes WHO THESE PEOPLE ARE and what the hall looks like. Keep them the
same. The framing is new.

SCENE (END FRAME — the moment after the event):
A WIDE shot of the whole counter from the side, camera at chest height, so that MOM on the near side
and the OFFICER on the far side are both in the picture at once, facing each other across the white
stone. Both are whole and well inside the frame, neither touched by the left or right edge. Baby
Milli is on Mom's hip in her yellow raincoat and red boots. The navy suitcase stands beside Mom.
The space between the two adults is the middle of the picture and it is empty and still.

FACE (this is the acting — nobody has moved for two seconds):
MOM has TURNED HER FACE AWAY from him and is looking down and off to the side at the floor, her
CHIN TUCKED, her MOUTH PRESSED FLAT and pulled slightly to one side, EYELIDS LOWERED. One of her
hands has come up to fiddle with the loose strand of hair at her temple.
The OFFICER has not moved at all: he holds the open passport in one hand, his EYES LEVEL AND FIXED
straight on her, his MOUTH a straight unimpressed line, both EYEBROWS slightly lowered. He is
waiting. BABY MILLI has fallen quiet, her cheek against Mom's shoulder, eyes half-closed and heavy.
EOF

endonly || gen $S/cut5-a.png "$S/cut5.png" <<'EOF'
🔴 THIS IS THE SAME SHOT AS THE ATTACHED REFERENCE IMAGE, ONE MOMENT EARLIER — the START frame of a
short film clip whose LAST frame is that reference. Keep the camera, the framing, the counter, the
suitcase, the light and the people IDENTICAL to the reference.

THE ONLY DIFFERENCE IS: Mom is still FACING HIM, her head turned toward the officer and her chin up,
her MOUTH OPEN in a small helpless oh as if she were about to explain something, one hand lifted a
little off her side. Her hand is not in her hair. The officer's posture is the same but the
passport is held slightly lower. Baby Milli's eyes are still open. Nothing else changes.
EOF
fi

# ══════════════════════════════════════════════════════════════════
# 컷 6 — 반격 · 현장 화장 (9.370–14.430 · 5.06초 = 클립 한 개 통째)
# ══════════════════════════════════════════════════════════════════
if want 6; then
startonly || gen $S/cut6.png "$MOM,$MILLI" <<'EOF'
SCENE (END FRAME — the moment after the event · this is the END of a five-second transformation):
A MEDIUM shot of MOM from the waist up, standing at the counter, filling the frame, camera at her
eye level. She is whole and well inside the frame. Behind her the hall is soft and out of focus, and
the OFFICER's blurred blue shape can be seen far behind her right shoulder.
Her big handbag is open and hooked over her forearm at the bottom of the picture. A LIPSTICK and a
MASCARA WAND are in her hands, held up near her face, both just finished with.

🔴 She has just fixed her whole face and hair without putting the baby down.
Her BROWN WAVY HAIR IS NOW DOWN AND BRUSHED, falling to her shoulders, the messy bun gone, one hand
still up where she has just shaken it loose. Her LIPS ARE NOW ROSY AND GLOSSY, her LASHES DARK AND
LIFTED, the shadows under her eyes covered. Her BUTTER-YELLOW CARDIGAN has been pulled straight and
buttoned over the MINT-GREEN dress.
FACE (this is the acting): her EYES ARE WIDE AND BRIGHT and aimed up and off to one side into an
invisible mirror, her MOUTH IS PRESSED INTO A SMALL DETERMINED LINE with the corners pushed up just
a little, her EYEBROWS DRAWN LEVEL AND SET. She looks focused and defiant, not happy — no big smile,
no teeth yet.
BABY MILLI IS FAST ASLEEP through all of it, slumped on Mom's shoulder, her EYES CLOSED into two
soft curved lines, her tiny MOUTH slightly open, one arm dangling. Yellow raincoat, red boots, hood
pushed back off her auburn curls.
EOF

endonly || gen $S/cut6-a.png "$S/cut6.png" <<'EOF'
🔴 THIS IS THE SAME SHOT AS THE ATTACHED REFERENCE IMAGE, FIVE SECONDS EARLIER — the START frame of
a short film clip whose LAST frame is that reference. Keep the camera, the framing, the background,
the counter, the light and the two people IDENTICAL to the reference.

🔴 THE DIFFERENCE IS BIG AND MUST BE OBVIOUS AT A GLANCE:
Mom has NOT fixed herself yet. Her BROWN HAIR IS STILL SCRAPED UP IN THE MESSY HIGH BUN with loose
strands round her face, her LIPS ARE PALE AND BARE, there are DARK SHADOWS UNDER HER EYES, no
make-up at all, and her BUTTER-YELLOW CARDIGAN is still WRINKLED and slipping off one shoulder.
Instead of holding a lipstick up to her face, she is DIGGING DEEP INTO THE OPEN HANDBAG hooked on
her forearm — her whole right arm is plunged into the bag down to the wrist, her body twisted toward
it, her head bent down and turned to watch what she is doing.
FACE: her EYES ARE NARROWED and aimed down into the bag, her EYEBROWS PULLED DOWN AND TOGETHER, her
MOUTH SET IN A HARD FLAT LINE. Grim, not defeated.
BABY MILLI is already asleep on her shoulder exactly as in the reference. Nothing else changes.
EOF
fi

# ══════════════════════════════════════════════════════════════════
# 컷 7 — 변신 완료 리빌 (14.430–15.170)
# ══════════════════════════════════════════════════════════════════
if want 7; then
startonly || gen $S/cut7.png "$MOM,$MILLI" <<'EOF'
SCENE (END FRAME — the moment after the event):
A CLOSE portrait of MOM from the shoulders up with BABY MILLI's sleeping head against her, the
two of them filling the frame, camera straight on at her eye level. Both whole and well inside the
frame. The hall behind is thrown far out of focus into soft pale bokeh.

🔴 SHE NOW LOOKS EXACTLY LIKE THE PORTRAIT IN HER PASSPORT: BROWN WAVY SHOULDER-LENGTH HAIR down,
brushed and glossy; soft polished make-up with rosy lips and dark lifted lashes; the BUTTER-YELLOW
CARDIGAN neat and buttoned over the MINT-GREEN dress. Immaculate.
FACE (this is the acting): her CHIN IS LIFTED and slightly tilted, her EYES ARE LOOKING STRAIGHT
FORWARD AND LEVEL with a small confident glint, her EYEBROWS ARE CALM AND EVEN, and her MOUTH IS A
BRIGHT CLOSED-LIP SMILE with both corners pushed up evenly — the exact same smile as the passport
photo, no teeth showing.
BABY MILLI is still fast asleep against her, eyes closed into two curved lines, mouth slightly open,
auburn curls squashed against Mom's neck, still in the butter-yellow raincoat and red boots.
EOF

endonly || gen $S/cut7-a.png "$S/cut7.png" <<'EOF'
🔴 THIS IS THE SAME SHOT AS THE ATTACHED REFERENCE IMAGE, ONE MOMENT EARLIER — the START frame of a
short film clip whose LAST frame is that reference. Keep the camera, the framing, the background,
the light, the hair, the make-up and the clothes IDENTICAL to the reference. She is already
transformed in both frames.

THE ONLY DIFFERENCE IS: her chin is still DOWN and turned slightly away, her EYES ARE LOWERED, and
her MOUTH IS STILL A FLAT NEUTRAL LINE — the smile has not arrived yet. She is a fraction of a
second from lifting her chin. Baby Milli is asleep exactly as in the reference. Nothing else changes.
EOF
fi

# ══════════════════════════════════════════════════════════════════
# 컷 8 — 인정 (15.170–18.030)
# ══════════════════════════════════════════════════════════════════
if want 8; then
startonly || gen $S/cut8.png "$S/cut3.png" <<'EOF'
🔴 THIS IS THE SAME MAN AND THE SAME FRAMING AS THE ATTACHED REFERENCE — keep his face, hair,
uniform, the camera height and the hall IDENTICAL. Only his pose, his expression and WHO IS BEHIND
HIM change.

🔴 NOBODY FROM THE FAMILY IS IN THIS SHOT. The woman with the baby who stands behind him in the
reference is GONE. Do not draw a mother, do not draw a child, do not draw a yellow cardigan, a mint
dress or a yellow raincoat anywhere in this picture — not even small, distant or out of focus.
Behind him there are only ANONYMOUS STRANGERS: two or three unremarkable adult travellers in grey,
navy and brown coats, thrown far out of focus, none of them facing the camera, none of them holding
a child. The officer is the only person we can see clearly.

SCENE (END FRAME — the moment after the event):
He is holding the dark navy passport OUT toward us, arm extended, offering it back — the booklet is
closed now and comes toward the camera at the bottom-right of the picture.

FACE (this is the acting — he has been beaten and he knows it):
His EYES ARE OPEN WIDE for a beat, EYEBROWS BOTH LIFTED HIGH, and his MOUTH HAS BROKEN INTO A
SMALL SIDEWAYS SMILE with one corner pushed up much higher than the other and the lips still
closed. A single small huff of a laugh. His head is tipped back a little and slightly to one side.
He is amused and impressed, not suspicious any more.
EOF

endonly || gen $S/cut8-a.png "$S/cut8.png" <<'EOF'
🔴 THIS IS THE SAME SHOT AS THE ATTACHED REFERENCE IMAGE, ONE MOMENT EARLIER — the START frame of a
short film clip whose LAST frame is that reference. Keep the camera, the framing, the background,
the light and the man IDENTICAL to the reference.

🔴 The background stays as in the reference: ANONYMOUS STRANGERS only. No mother, no child, no
yellow cardigan, no mint dress, no yellow raincoat anywhere in the picture.

THE ONLY DIFFERENCE IS: his arm has NOT reached out yet — the passport is still held back near his
own chest, open, and he is looking DOWN at its photo page. His EYES ARE NARROWED, his RIGHT EYEBROW
IS PUSHED HIGH and the left one pulled down, and his MOUTH IS PRESSED INTO A TIGHT LINE to one side
— still suspicious, no smile at all, no teeth. His head is bent forward, not tipped back.
Nothing else changes.
EOF
fi

# ══════════════════════════════════════════════════════════════════
# 컷 9 — 퇴장 (18.030–21.600)
# ══════════════════════════════════════════════════════════════════
if want 9; then
startonly || gen $S/cut9.png "$MOM,$MILLI" <<'EOF'
SCENE (END FRAME — the moment after the event):
A WIDE shot from behind and to the side, camera at chest height, as MOM walks AWAY from the counter
deeper into the hall. She is in the middle-left of the picture, seen three-quarters from behind, her
whole body inside the frame, wheeling the navy cabin suitcase with her right hand. BABY MILLI is
still fast asleep on her left shoulder facing back toward us in the butter-yellow raincoat and red
rain boots. The counter and the small blurred blue shape of the officer are behind her to the right.

🔴 She is still transformed: BROWN WAVY HAIR DOWN and glossy, neat buttoned BUTTER-YELLOW CARDIGAN
over the MINT-GREEN dress.
FACE (this is the acting — she has GLANCED BACK over her shoulder on her way out):
Her head is TURNED BACK over her left shoulder toward the counter so we see her face in three-
quarter profile. Her EYES ARE LOOKING BACK AND SLIGHTLY DOWN with one EYEBROW RAISED, and her MOUTH
IS A SMALL SMUG CLOSED-LIP SMILE pushed up on one side only. Her chin is high. She is walking, one
foot lifted mid-stride. Triumphant, not gloating — no teeth, no laughing.
EOF

endonly || gen $S/cut9-a.png "$S/cut9.png" <<'EOF'
🔴 THIS IS THE SAME SHOT AS THE ATTACHED REFERENCE IMAGE, ONE MOMENT EARLIER — the START frame of a
short film clip whose LAST frame is that reference. Keep the camera, the framing, the hall, the
counter, the light, the hair and the clothes IDENTICAL to the reference.

THE ONLY DIFFERENCE IS: she is still CLOSE TO THE COUNTER and has only just turned to go — she is
much nearer to the counter, still side-on rather than walking away, and her hand is only now closing
around the suitcase handle. Her head FACES FORWARD, not turned back over her shoulder, and her MOUTH
IS A CALM CLOSED LINE with no smirk yet. Both her feet are on the floor. The officer's blurred
blue shape is bigger and closer behind her. Baby Milli is asleep exactly as in the reference.
EOF
fi

echo "✅ 완료"
