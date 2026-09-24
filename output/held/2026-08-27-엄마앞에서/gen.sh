#!/usr/bin/env bash
# 「엄마 앞에서」 — 벤치마크 RefPost0023 1:1 이식본 · 장면 생성
#
# 🔴 무자막 편이다 (자막 0줄 · 대사 0줄 · CTA 0장). 표준 파이프라인을 안 탄다.
#    컷 자리는 cuts.json — 원본 실측값이다.
#
# 🔴 bash 3.2 는 $( ... <<'EOF' ... ) 안의 아포스트로피를 따옴표로 오독한다.
#    그래서 명령치환을 안 쓰고 read -r -d '' 로 받는다 (2026-08-27 실측).
#
# 쓰는 법:
#   bash gen.sh            # 전부
#   bash gen.sh 3          # 컷 3 (끝 그림 + 시작 그림)
#   bash gen.sh 3 --end    # 끝 그림만 · --start 시작 그림만
set -euo pipefail
cd "$(dirname "$0")"
ROOT=../../..
GEN="$ROOT/scripts/gen-scene.sh"
S=scenes
MOM="$ROOT/brand/assets/character/3d/mom.png"
MILLI="$ROOT/brand/assets/character/3d/milli.png"
ONYA="$ROOT/brand/assets/character/3d/onya.png"

ONLY="${1:-}"; MODE="${2:-}"
want ()      { [ -z "$ONLY" ] || [ "$ONLY" = "$1" ]; }
endonly ()   { [ "$MODE" = "--end" ]; }
startonly () { [ "$MODE" = "--start" ]; }

# ── 화풍 앵커 (ADR-0050 · 통째 교체) ─────────────────────────────
IFS='' read -r -d '' SCENE_STYLE <<'EOF' || true
🔴 MATCH THE RENDERING STYLE OF THE ATTACHED REFERENCE IMAGES EXACTLY. From those references take
BOTH the identity AND the rendering technique — the volumetric 3D geometry, the skin shading, the
fabric thickness, the lighting and the floor shadow. Render the room and every prop in that same 3D
technique, never as a flat drawing behind a 3D figure.
STYLE LOCK (identical in every cut of this episode): Pixar-quality 3D animation render — real
volumetric geometry, soft subsurface-scattering skin, fabric with visible weave and thickness,
individually shaded hair, cinematic warm key light with a soft rim light, gentle contact shadows.
NO outlines and NO cel-shading — this is a 3D render, never a flat vector illustration, never a sticker.

🔴 ABSOLUTELY NO TEXT ANYWHERE. No letters, no words, no numbers, no signage, no watermark.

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
· MOM (the grown woman) — a Korean woman in her early 30s, normal adult proportions, BROWN WAVY
  hair reaching her shoulders, worn loose. She wears a BUTTER-YELLOW KNIT CARDIGAN over a
  MINT-GREEN dress. She is barefoot at home. She looks tired but soft: faint shadows under her eyes.
· LITTLE MOM (the same woman as a 5-year-old child, after the transformation) — the SAME face,
  younger and rounder: BROWN STRAIGHT hair tied in TWO LOW PIGTAILS with small mint ribbons, big
  round dark eyes, chubby cheeks. She wears a simple MINT-GREEN dress with short puffed sleeves and
  she is BAREFOOT. 🔴 She is NOT Milli — never give her curly auburn hair, never a yellow raincoat,
  never red boots. Her hair is straight, brown and in pigtails.
· MILLI — a 6-year-old girl, SHORT CURLY LIGHT-AUBURN hair, pale orange-apricot #E07850, a small
  tidy bob that does not pass her ears. She wears a BUTTER-YELLOW hooded RAINCOAT and RED RAIN BOOTS
  with bare legs between them. 🔴 Milli only appears in the first cut.
· GRANDMA ONYA — a Korean grandmother in her early 70s, small and slightly hunched, GRAY HAIR in a
  NEAT LOW BUN, ROUND GLASSES with thin gold rims, a PLUM-PURPLE KNIT CARDIGAN over a MUSTARD-YELLOW
  blouse, and a LONG GRAY SKIRT.
· PLACE — a warm suburban home at NIGHT. Honey-coloured wood floor, sage-green walls, framed photos
  along a long hallway, a kitchen with a deep sink at one end and a dark wooden front door at the
  other. Outside every window it is DEEP NAVY NIGHT.
· LIGHT SOURCE (same in every cut — never move it): warm amber lamplight from inside the house,
  low and golden, pooling on the wood floor. Cool navy night pressing in from the windows.
· MAGIC — when the transformation happens it is made of small GOLDEN SPARKLES that rise from the
  floor around her feet. Warm gold only, never blue, never smoke.

🔴 SCREEN DIRECTION — the whole film moves ONE WAY: away from the kitchen, down the hallway,
  toward the front door and the warm light behind it. She never runs back.
  🔴 A cut whose job is HER FACE is the exception, and it is handled by DELETING the geography,
  not by turning her around: in a face cut the hallway is gone — no walls, no framed photos, no
  floor perspective, nothing that tells the eye which way is which. Only her, a dark ground and
  floating sparkles. A background that can be read as a direction WILL be read as one, and then
  it argues with the cut before it.
  🔴 And the LIGHT carries the direction instead: in every shot the warm golden light lives
  AHEAD of her (at the door). If we see her face, that light falls on her face FROM THE CAMERA
  SIDE and the space behind her is dark. Warm light behind her would read as running away from
  the door.
EOF

gen () { # gen <출력> <참조> <프롬프트본문(stdin)>
  local out="$1" ref="$2" body
  echo "▶ $out"
  IFS='' read -r -d '' body || true
  "$GEN" "$out" "$CONT

$body" "$ref" 9:16 scene
}

# ══════════════════════════════════════════════════════════════════
# 컷 1 — 지금의 자리 (0.000–1.790)
# ══════════════════════════════════════════════════════════════════
if want 1; then
startonly || gen $S/cut1.png "$MOM,$MILLI" <<'EOF'
SCENE (END FRAME — the moment after the event):
A WIDE shot of the living room at night, camera low, at a sitting child's eye level, looking from
the living room THROUGH a wide doorway into the kitchen beyond.
In the NEAR half of the picture, on a soft rug on the honey wood floor, MILLI sits playing with
wooden blocks, seen from behind and to the side, in her butter-yellow raincoat and red rain boots.
She is small in the frame and whole, well inside the left edge.
In the FAR half, framed by the doorway and lit warm gold, MOM stands at the kitchen sink with her
back three-quarters to us, washing dishes, her brown wavy hair loose, her yellow cardigan over the
mint dress. She is the brightest thing in the picture.
The room is warm, low-lit and lived-in. Outside the kitchen window it is deep navy night.
The camera has DRIFTED to the right so that Mom is now near the centre of the frame.
EOF

endonly || gen $S/cut1-a.png "$S/cut1.png" <<'EOF'
🔴 THIS IS THE SAME SHOT AS THE ATTACHED REFERENCE IMAGE, ONE MOMENT EARLIER — the START frame of a
short film clip whose LAST frame is that reference. Keep the room, the furniture, the light, the
colours and the people IDENTICAL to the reference.

THE ONLY DIFFERENCE IS: the camera has NOT drifted right yet — it sits further to the LEFT, so
MILLI and her blocks are closer to the centre of the picture and larger, and the kitchen doorway
with Mom in it is pushed further to the RIGHT and is smaller and more distant. Milli's hands are
down on the blocks instead of raised. Mom is at the sink in exactly the same pose. Nothing else
changes.
EOF
fi

# ══════════════════════════════════════════════════════════════════
# 컷 2 — 문득 (1.790–4.330)
# ══════════════════════════════════════════════════════════════════
if want 2; then
startonly || gen $S/cut2.png "$MOM" <<'EOF'
SCENE (END FRAME — the moment after the event):
A CLOSE shot of MOM from the chest up at the kitchen sink, filling the frame, camera at her eye
level and slightly to one side. She is whole and well inside the frame. Her hands are lifted in
front of her, still covered in white dish soap, held completely still in mid-air. Behind her the
dark kitchen window and warm amber lamplight, thrown soft and out of focus.

FACE (this is the acting — a memory has just arrived and stopped her hands):
Her EYES ARE OPEN WIDE and lifted, looking up and slightly off past the camera at nothing, GLISTENING
along the lower lids. Her EYEBROWS ARE BOTH RAISED and the inner ends pushed gently up. Her MOUTH
HAS CURVED INTO A SMALL SOFT CLOSED-LIP SMILE, both corners lifted evenly but only a little, the
kind of smile that arrives without permission. Her head is tipped a few degrees to one side.
She is not laughing and not crying — she is remembering. No teeth showing.
EOF

endonly || gen $S/cut2-a.png "$S/cut2.png" <<'EOF'
🔴 THIS IS THE SAME SHOT AS THE ATTACHED REFERENCE IMAGE, TWO SECONDS EARLIER — the START frame of
a short film clip whose LAST frame is that reference. Keep the camera, the framing, the kitchen, the
light, the hair and the clothes IDENTICAL to the reference.

THE ONLY DIFFERENCE IS: she is still WASHING. Her soapy hands are DOWN and busy, scrubbing a white
bowl, and her head is BENT FORWARD looking down into the sink. Her EYELIDS DROOP HALF-CLOSED, her
EYEBROWS ARE LEVEL and slack, and her MOUTH IS A FLAT TIRED LINE with no smile at all. Her shoulders
are rounded forward. She looks like she has done this every night for years. Nothing else changes.
EOF
fi

# ══════════════════════════════════════════════════════════════════
# 컷 3 — 변신 (4.330–7.040)
# ══════════════════════════════════════════════════════════════════
if want 3; then
startonly || gen $S/cut3.png "$MOM" <<'EOF'
🔴 Use the attached reference ONLY for the face and the rendering style. The person in THIS picture
is that same woman as a FIVE-YEAR-OLD CHILD.

SCENE (END FRAME — the moment after the event · this is the END of a transformation):
A long shot straight down a warm suburban HALLWAY at night, camera at adult chest height, looking at
the RUNNER FROM BEHIND. Framed photos line the sage-green walls on both sides and the honey wood
floor runs away from us toward a dark door at the far end.
Running away from us down the middle of that hallway is LITTLE MOM — the woman transformed into a
five-year-old child. We see her from behind: BROWN STRAIGHT HAIR IN TWO LOW PIGTAILS bouncing, a
MINT-GREEN dress with short puffed sleeves, BARE FEET, both arms swung out with the run, one foot
lifted off the floor mid-stride. She is small in the frame but whole and well inside the edges.
GOLDEN SPARKLES rise from the floor all around her feet and trail behind her down the hall, warm
gold, catching the lamplight. The transformation is complete — she is entirely a child now.
🔴 She has straight brown pigtails, NOT curly auburn hair. She wears a mint dress, NOT a raincoat.
EOF

endonly || gen $S/cut3-a.png "$S/cut3.png" <<'EOF'
🔴 THIS IS THE SAME SHOT AS THE ATTACHED REFERENCE IMAGE, THREE SECONDS EARLIER — the START frame of
a short film clip whose LAST frame is that reference. Keep the hallway, the framed photos, the wood
floor, the door at the far end, the camera and the warm light IDENTICAL to the reference.

🔴 THE DIFFERENCE IS BIG AND MUST BE OBVIOUS AT A GLANCE:
The runner is NOT a child yet — she is the GROWN WOMAN. Seen from behind, she is an adult of full
adult height, her BROWN WAVY HAIR loose to her shoulders, wearing the BUTTER-YELLOW KNIT CARDIGAN
over the MINT-GREEN dress, BAREFOOT, running away from us down the hall with one foot lifted
mid-stride. Because she is an adult she is much TALLER and fills far more of the hallway than the
child does in the reference, and she is CLOSER to the camera, near the start of the hall.
The golden sparkles are only just beginning — a few small motes right at her heels, not a trail.
Nothing else changes.
EOF
fi

# ══════════════════════════════════════════════════════════════════
# 컷 4 — 어린아이 (7.040–9.710)
# ══════════════════════════════════════════════════════════════════
if want 4; then
startonly || gen $S/cut4.png "$S/cut3.png,$MOM" <<'EOF'
🔴 The attached references fix WHO SHE IS: the child from the hallway, who is the grown woman made
young again. Same face, same hair, same dress. 🔴 Take ONLY the character from them — the
FRAMING AND THE BACKGROUND ARE COMPLETELY NEW.

🔴 THERE IS NO HALLWAY IN THIS PICTURE. No walls, no framed photos, no doorframes, no ceiling,
no floor, no perspective lines, nothing straight and nothing receding. Anything that would tell a
viewer which way she is heading must be gone. The camera is so close and the lens so open that the
world behind her has collapsed into a soft DARK NAVY-BLACK haze with warm golden STAR-SPARKLES
floating in it, like fireflies at night. That is the entire background.

SCENE (END FRAME — the moment after the event):
An EXTREME CLOSE-UP. Her head alone fills nearly HALF the height of the picture — we see her from
the middle of her chest up and nothing more, and the camera is at her eye level, right in front of
her as she runs at it.
BROWN STRAIGHT HAIR IN TWO LOW PIGTAILS with small mint ribbons, both flying outward and upward
with the run. A MINT-GREEN dress with short puffed sleeves. Both small fists are up by her chest.
🔴 She has straight brown pigtails, NOT curly auburn hair.

🔴 LIGHT (this is what tells the story here): the WARM GOLDEN LIGHT COMES FROM THE CAMERA SIDE,
low and in front of her — it is the open doorway she is running toward, just past us. It lands
bright and warm on her forehead, her cheeks and the front of her dress, and it puts a warm rim
along her pigtails. The space BEHIND her is DARK. There is no glow behind her at all.

FACE (this is the acting — pure uncomplicated joy, the kind only a child has):
Her EYES ARE STRETCHED WIDE OPEN and shining, aimed straight past the camera at something ahead of
her. Her EYEBROWS ARE BOTH LIFTED HIGH. Her MOUTH IS OPEN IN A HUGE OPEN-MOUTHED LAUGHING SMILE
with the top teeth showing and the cheeks bunched up round and high. Her chin is up.
EOF

endonly || gen $S/cut4-a.png "$S/cut4.png" <<'EOF'
🔴 THIS IS THE SAME SHOT AS THE ATTACHED REFERENCE IMAGE, ONE MOMENT EARLIER — the START frame of a
short film clip whose LAST frame is that reference. Keep the camera, the framing, the bokeh
background, the sparkles, the hair, the ribbons, the dress and the light IDENTICAL to the reference.

🔴 Still NO hallway, NO walls, NO floor, NO perspective — the same dark navy haze with floating
golden sparkles. The warm light still comes from the camera side and the space behind her is dark.

THE ONLY DIFFERENCE IS: she is FURTHER AWAY and therefore SMALLER in the frame — we see her from
the waist up instead of the chest up, with more dark space around her — and the warm light on her
is DIMMER because she has not reached it yet. She is a fraction of a second earlier in her stride,
the other foot forward, her fists lower. Her MOUTH IS ONLY HALF-OPEN in a smaller grin, her cheeks
not yet fully bunched, her eyes a little less wide. The laugh is arriving, not arrived.
EOF
fi

# ══════════════════════════════════════════════════════════════════
# 컷 5 — 문 (9.710–12.540)
# ══════════════════════════════════════════════════════════════════
if want 5; then
startonly || gen $S/cut5.png "$ONYA,$S/cut4.png" <<'EOF'
🔴 The attached references fix WHO THESE TWO ARE: Grandma Onya, and the little girl with brown
pigtails and the mint dress.

SCENE (END FRAME — the moment after the event):
A shot of the FRONT DOOR of the house from inside the dark hallway, camera at adult chest height.
The dark wooden front door stands in the middle of the picture and it is NOW OPEN, swung inward,
and through it pours WARM GOLDEN LIGHT that floods across the wood floor toward us.
Standing in that lit doorway is GRANDMA ONYA — gray hair in a low bun, round gold-rimmed glasses,
plum-purple cardigan over a mustard blouse, long gray skirt. She has BENT DOWN, knees folded, and
OPENED BOTH ARMS WIDE toward the child. She is whole and well inside the frame.
In front of her, seen from BEHIND and small against the light, LITTLE MOM stands on the threshold in
her mint dress and brown pigtails, bare feet, both arms starting to lift. A few golden sparkles
still hang in the air around her ankles.

FACE (Grandma Onya): her EYES ARE CRINKLED ALMOST SHUT into two warm curves behind her glasses, the
outer corners folded deep, and her MOUTH IS OPEN IN A WIDE DELIGHTED SMILE. Her eyebrows are lifted
high. She has been waiting for this and she is not surprised at all.
EOF

endonly || gen $S/cut5-a.png "$S/cut5.png" <<'EOF'
🔴 THIS IS THE SAME SHOT AS THE ATTACHED REFERENCE IMAGE, TWO SECONDS EARLIER — the START frame of a
short film clip whose LAST frame is that reference. Keep the camera, the hallway, the wood floor and
the door IDENTICAL to the reference.

🔴 THE DIFFERENCE IS BIG AND MUST BE OBVIOUS AT A GLANCE:
The front door is still CLOSED. It is a flat dark wooden door filling the middle of the picture, and
the hallway around it is dim and navy-blue with only a thin seam of warm golden light glowing along
the bottom edge of the door and around its frame. GRANDMA ONYA IS NOT VISIBLE AT ALL — nobody is
behind the door yet.
LITTLE MOM stands in front of the closed door with her BACK to us, small and dark against it, her
mint dress and brown pigtails lit only by that thin seam of light, both arms down at her sides, both
bare feet flat on the floor, perfectly still. Golden sparkles hang in the air around her ankles.
EOF
fi

# ══════════════════════════════════════════════════════════════════
# 컷 6 — 품 (12.540–14.050)
# ══════════════════════════════════════════════════════════════════
if want 6; then
startonly || gen $S/cut6.png "$ONYA,$S/cut4.png" <<'EOF'
🔴 The attached references fix WHO THESE TWO ARE: Grandma Onya, and the little girl with brown
pigtails and the mint dress.

SCENE (END FRAME — the moment after the event):
A CLOSE shot of the two of them mid-embrace, filling the whole frame, camera at their level, warm
golden doorway light from behind and to one side. Both are whole and well inside the frame.
GRANDMA ONYA is kneeling and has folded the child completely into her chest, both arms wrapped
around her, one hand cradling the back of the child's head. Her cheek rests on the top of the
child's head.
LITTLE MOM's face is pressed sideways into Grandma's cardigan, only her profile showing, her brown
pigtails squashed, both small arms wrapped tight around Grandma's neck and shoulder. Her mint dress
is bunched where the arms hold her.

FACE (this is the acting — the whole point of the film is on these two faces):
GRANDMA's EYES ARE FULLY CLOSED into two soft curved lines, the deep laugh lines folded, and her
MOUTH IS A SMALL CLOSED-LIP SMILE with both corners lifted gently and evenly. Her eyebrows are
relaxed and slightly raised in the middle. Utterly at peace.
THE CHILD's visible EYE IS ALSO CLOSED into a soft curve and her MOUTH IS A SMALL CLOSED SMILE, her
cheek squashed against the knit. She has arrived.
EOF

endonly || gen $S/cut6-a.png "$S/cut6.png" <<'EOF'
🔴 THIS IS THE SAME SHOT AS THE ATTACHED REFERENCE IMAGE, ONE MOMENT EARLIER — the START frame of a
short film clip whose LAST frame is that reference. Keep the camera, the framing, the doorway light,
the clothes and the two people IDENTICAL to the reference.

THE ONLY DIFFERENCE IS: the hug has not closed yet. Grandma's arms are still OPEN and coming around,
not yet wrapped, and there is still a small gap between them — the child is leaning in but their
bodies have not met. Grandma's EYES ARE STILL OPEN wide behind her glasses and her MOUTH IS OPEN in
a delighted smile, not the quiet closed one. The child's face is turning toward the chest but not
pressed into it yet, her EYES STILL OPEN. Nothing else changes.
EOF
fi

echo "✅ 완료"
