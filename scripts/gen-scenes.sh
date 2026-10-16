#!/usr/bin/env bash
# 릴스 장면 전수 생성 — **캐릭터 참조를 자동으로 붙인다**
#
# 🔴 왜 생겼나 (2026-08-20 사고):
#   `gen-scene.sh` 는 참조를 **3번째 인자**로 받는데, 그걸 부르는 쪽이 매번 손으로 넣고 있었다.
#   그래서 재고 4편 58장 중 **40장(69%)이 참조 없이** 그려졌고, 마트편은 16장 중 10장이
#   참조 0이라 밀리와 엄마가 **다른 배우로 바뀌었다** — 선 굵기·머리색·복장이 전부 갈렸다.
#   프롬프트에는 CAST 가 «글로» 적혀 있었지만, 모델에게 설명을 주는 것과 그림을 주는 것은
#   결과가 다르다(같은 프롬프트에 참조만 붙여 실측 확인).
#
#   👉 참조를 «부르는 사람의 기억»에 두지 않는다. 컷에 등장하는 배우를 대본에서 읽어
#      시트를 자동으로 붙인다. 잊을 자리를 없앤다.
#
# 🔴 **컷 하나에 그림 하나**가 기본이다 (2026-09-02 사용자 확정 · ADR-0199):
#      ① cutN.png   (끝 = 사건 후) ← 캐릭터 시트를 참조          ← 늘 굽는다
#      ② cutN-a.png (시작 = 사건 전) ← **끝 그림**을 참조        ← `cuts[].startImg` 일 때만
#    전엔 컷마다 둘을 굽고 Kling 에 짝으로 넣었다. 재 보니 짝이 버는 게 값보다 적었다 —
#    근거는 ADR-0199. `scene-prompt.py` 가 `-a` 프롬프트를 안 쓰면 여기서 조용히 건너뛴다.
#
# 사용법:
#   ./scripts/gen-scenes.sh output/drafts/{슬러그}              # 전 컷
#   ./scripts/gen-scenes.sh output/drafts/{슬러그} --cut 4      # 한 컷만 (되돌릴 수 있는 순서)
#   ./scripts/gen-scenes.sh output/drafts/{슬러그} --end-only   # 끝 그림만
set -euo pipefail

DIR="${1:?릴스 폴더가 필요합니다}"; shift || true
ONLY=""; ENDONLY=0; STARTONLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --cut) ONLY="${2:?}"; shift 2 ;;
    --end-only) ENDONLY=1; shift ;;
    --start-only) STARTONLY=1; shift ;;   # -a(시작)만 다시 — 통과한 끝 그림을 보존한다 (2026-08-21)
    *) echo "모르는 옵션: $1"; exit 2 ;;
  esac
done
[ -f "$DIR/storyboard.json" ] || { echo "❌ storyboard.json 없음: $DIR"; exit 1; }

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# ── 🔴 프롬프트 관문 — 굽기 전에 «읽어서 찾을 것»을 기계가 찾는다 (2026-08-27) ──
#   왜 여기냐: 위험한물건 편이 최종 7장에 15장을 구웠고(배수 2.1 · $X) 그중 **4장이
#   프롬프트를 읽었으면 0원에 막혔을 것**이었다 — 비 없는 장면의 우비·장화(프롬프트가
#   자기와 싸웠다), 고정 안 된 의상(컷마다 세 벌).
#   🔴 «읽어라»를 지시로 두면 안 읽는다. 이 레포가 규칙 ⑨·⑯에서 두 번 배웠다.
#   그래서 **굽는 명령 안에 묶는다** — 한 명령으로 안 묶이면 건너뛴다(삽질방지 ④ 각주).
#   빠져나갈 문은 하나만 둔다: `LT_SKIP_PROMPT_GATE=1`. 쓸 이유를 말할 수 있을 때만 쓴다.
if [ "${LT_SKIP_PROMPT_GATE:-0}" != "1" ]; then
  if ! python3 "$ROOT/scripts/check-prompts.py" "$DIR" ${ONLY:+--cut "$ONLY"}; then
    echo "   🔴 그림을 굽지 않았습니다 — 위를 고치고 다시 부르세요."
    echo "      (정말 넘겨야 하면 LT_SKIP_PROMPT_GATE=1 ./scripts/gen-scenes.sh …)"
    exit 1
  fi
fi
cd "$ROOT"
PY="${LT_PY:-python3}"
command -v "$PY" >/dev/null || PY=python3

# 🔴 자식(`gen-scene.sh`)의 말을 받아 둘 곳. 실행마다 `$$` 로 가르고 `trap` 으로 치운다 —
#    고정 이름을 쓰면 두 세션이 동시에 구울 때 서로의 실패 이유를 덮는다
#    (CLAUDE.md §「세션이 여럿이다」 4).
LOG="$(mktemp "${TMPDIR:-/tmp}/gen-scenes.$$.XXXXXX")"
trap 'rm -f "$LOG"' EXIT

# 컷마다 «누가 나오나»를 대본에서 읽어 시트 경로로 바꾼다.
# 배우→시트는 brand/assets/character/README.md 가 정본이다.
MAP="$($PY - "$DIR" <<'PYEOF'
import importlib.util, json, os, sys
ROOT = os.getcwd()
spec = importlib.util.spec_from_file_location("ad", os.path.join(ROOT, "scripts", "acting-direction.py"))
ad = importlib.util.module_from_spec(spec); spec.loader.exec_module(ad)
d = json.load(open(os.path.join(sys.argv[1], "storyboard.json"), encoding="utf-8"))
vmap = ad.load_map_for(d)  # 🔴 대본의 언어로 고른다 (T11)
# 🔴 화풍이 2D → 3D 로 옮겨졌다 (2026-08-24 · ADR-0050). **참조가 화풍을 지배하므로**
#    여기서 2D 시트를 붙이면 3D 캐스팅을 만들어 놓고도 장면이 2D 로 나온다.
#    3D 시트가 있는 배우는 3D 를 쓰고, 아직 없는 배우(아빠·오냐)는 2D 로 폴백한다.
#    🔴 폴백은 «안전»이 아니라 **화풍이 섞이는 자리**다 — 한 편에 3D 밀리와 2D 아빠가
#    같이 나오면 합성으로 보인다. 아래 MIXED 경고가 그걸 알린다.
# 🔴 `paint` 도 **2D 시트**를 쓴다 (2026-08-26). 화풍은 프롬프트 앵커가 정하고
#    시트는 «누구인가»를 정한다 — `못하면어떡해` 가 정확히 그 조합이었다:
#    플랫 2D 컷시트를 붙였는데 산출물은 외곽선 없는 그림책 채색으로 나왔다.
#    3D 시트를 붙이면 앵커의 「never 3D-rendered」와 참조가 정면으로 싸운다.
CAST = str((d.get("meta") or {}).get("cast") or "")
CAST2D = CAST in ("2d", "paint")
# 🔴 **2026-09-06 이름 스왑** (사용자 확정) — 일곱 살 친구가 «토리»에서 **«호두»**가 됐고,
#    «토리»는 이제 **다섯 살 남동생**이다. 그림은 그대로라 파일만 이름을 따라 옮겼다
#    (tori-cut.png → hodu-cut.png · 3d/tori.png → 3d/hodu.png · milli-tori-duo.png → milli-hodu-duo.png).
#    ✅ **동생 토리의 시트가 2026-10-16 에 생겼다** — `3d/tori.png`([ADR-0702] · 두 살).
#    그 전까지는 아래 NO_SHEET_BY_CAST 가 시끄럽게 멈췄다. 조용히 None 으로 떨어지면 참조 없이
#    구워져 배우가 편마다 달라진다(실측: 재고 58장 중 40장이 그랬다).
#    🔴 **2D 시트는 아직 없다** — 토리가 서는 2D·flat 편은 여전히 멈춘다. 그게 맞다.
SHEET_3D = {"밀리": "3d/milli.png", "엄마": "3d/mom.png", "아빠": "3d/dad.png",
            "호두": "3d/hodu.png", "오냐": "3d/onya.png", "선생님": "3d/teacher.png",
            "토리": "3d/tori.png",
            # 🔴 엄마 편 배우 셋 (2026-09-23 · 사장님 승인). 3D 시트만 있다 —
            #    2D·flat 편에는 안 선다(그 화풍의 시트를 안 만들었다).
            "큰밀리": "3d/teen_milli.png", "어린엄마": "3d/little_mom.png",
            "외할머니": "3d/young_grandma.png"}
SHEET_2D = {"밀리": "milli-cut.png", "엄마": "mom-cut.png", "아빠": "dad-cut.png",
            "호두": "hodu-cut.png", "오냐": "onya-cut.png", "선생님": "teacher-cut.png"}
# 🔴 **가드를 «화풍별»로 좁혔다** (2026-10-16 · ADR-0702). 토리의 **3D 시트는 생겼고**
#    (`3d/tori.png` · 두 살) 2D 시트는 아직 없다. 전에는 화풍과 무관하게 멈춰서,
#    3D 시트를 만들어 놓고도 3D 편이 안 구워졌다 — 가드가 자기 이유보다 넓었다.
NO_SHEET_BY_CAST = {"토리": {"2d": "동생 토리의 **2D 시트**가 아직 없다 — 3D 시트는 "
                             "`brand/assets/character/3d/tori.png` 에 있다(ADR-0702 · 두 살). "
                             "2D·flat 편에 토리를 세우려면 그 화풍의 시트를 먼저 만들어라. "
                             "🔴 옛 편의 «토리»(일곱 살 친구)는 이제 이름이 **호두**다"}}
# 🔴 **턴어라운드 시트** (2026-09-04 · ADR-0273). 정면 1포즈 시트로는 모델이 뒷모습·
#    측면을 그릴 근거가 없어 각도가 도는 컷마다 배우가 흔들렸다. 4뷰 + 표정 4종이다.
#    🔴 여기 없는 배우(토리·오냐·선생님)는 아직 턴어라운드가 없어 **한 포즈 시트**로 떨어진다 —
#    다 넣으면 없는 파일을 집어 그 배우가 **시트 없이** 구워진다.
SHEET_TURN = {"밀리": "milli.png", "엄마": "mom.png", "아빠": "dad.png",
              # 🔴 엄마 편 셋도 턴어라운드(4뷰 + 표정 4종)로 구웠다
              "큰밀리": "teen_milli.png", "어린엄마": "little_mom.png",
              "외할머니": "young_grandma.png"}
def sheet_of(w):
    """턴어라운드 > 3D > 2D. 없는 배우는 None — 단 그 화풍의 시트가 없는 배역은 멈춘다."""
    _miss = (NO_SHEET_BY_CAST.get(w) or {}).get(CAST)
    if _miss:
        sys.exit("❌ %s: %s" % (w, _miss))
    # 🔴 턴어라운드는 **명시된 새 사전(2d·3d)에서만** 쓴다. `flat`·`paint` 재고와
    #    cast 미기재 재고는 옛 시트 그대로다 — 승인된 편의 참조를 갈면 재렌더에서
    #    배우가 흔들린다(ADR-0118 이 앵커를 고치는 대신 은퇴시킨 그 이유).
    _turn = CAST if CAST in ("2d", "3d") else None
    if _turn and w in SHEET_TURN:
        _rel = "sheets/%s/%s" % (_turn, SHEET_TURN[w])
        if os.path.exists(os.path.join(ROOT, "brand/assets/character", _rel)):
            return _rel, ("2D" if _turn == "2d" else "3D")
    # 🔴 편이 meta.cast:"2d" 를 들면 2D 시트를 쓴다 (2026-08-25 · 잘크는신호 — 2D 로
    #    승인된 편의 부분 재생성이 3D 배우를 데려왔다). 기본은 3D(ADR-0050).
    if CAST2D:
        pass
    elif w in SHEET_3D and os.path.exists(os.path.join(ROOT, "brand/assets/character", SHEET_3D[w])):
        return SHEET_3D[w], "3D"
    if w in SHEET_2D and os.path.exists(os.path.join(ROOT, "brand/assets/character", SHEET_2D[w])):
        return SHEET_2D[w], "2D"
    return None, None
SHEET = SHEET_3D
_styles = set()
for c in d.get("cuts", []):
    if c.get("kind") != "scene":
        continue
    # 🔴 **`cuts[].who` 가 있으면 그게 명단이다** (2026-09-22 · ADR-0188 의 나머지 반쪽).
    #    `scene-prompt.py` 는 이미 `who` 로 프레임 주인공을 정하는데 **여기는 안 읽고 있었다** —
    #    그래서 엄마가 주인공인 컷(오버숄더 리버스)에 **엄마 시트가 안 붙었고**, 모델이
    #    엄마를 제가 아는 기본 옷(시트의 노란 가디건)으로 그렸다. 아래 주석이 「판정을
    #    옮길 땐 그 판정을 쓰는 곳을 전부 센다」고 적어 둔 그 자리를 또 밟았다.
    _wc = c.get("who")
    if isinstance(_wc, list) and _wc:
        who = [str(x).strip() for x in _wc if str(x).strip()]
    else:
        try:
            who = list((ad.faces(vmap, d, c) or {}).keys())
        except Exception:
            who = ["밀리"]
    # 🔴 **장면에 안 적힌 배우는 참조도 안 붙인다** (2026-08-24 · scene-prompt.py `cast_block` 과
    #    같은 판정). `faces()` 는 `speaker=parent` 편에서 엄마를 **항상** 넣는다 — 그래서
    #    「어린이집 놀이 매트, 아이 셋이…」처럼 어른이 없는 컷에도 엄마 시트가 붙었고
    #    모델은 붙은 시트를 그린다. 실측: 컷2·8 에 엄마가 서 있었다.
    #    🔴 서명(cast_block)만 고치고 여기를 안 고쳐서 **한 번 더 났다** — 같은 병의 반쪽이
    #    두 파일에 나뉘어 있었다. 판정을 옮길 땐 «그 판정을 쓰는 곳»을 전부 센다.
    _txt = str(c.get("scene", "")) + str(c.get("motion", ""))
    who = [w for w in who if w == "밀리" or w in _txt] or ["밀리"]
    refs = []
    for w in who:
        # 🔴 **편별 의상 시트는 안 쓴다** (2026-09-22 사장님 확정 — 「엄마 옷도 밀리처럼
        #    항상 동일하게」). 한때 편마다 엄마 옷을 갈려고 `ep-wardrobe.sh` 로 시트를
        #    한 장씩 구웠는데, 사장님 판단은 **옷을 캐릭터로 고정하는 것**이었다 —
        #    엄마의 물방울 앞치마가 밀리의 노란 우비와 같은 자리다. 그래서 캐스팅 시트
        #    하나면 되고, 편당 $X 도 안 든다. 스크립트는 남겨 둔다(나중에 배역이
        #    늘거나 특별편이 생기면 그 자리가 있다) — **부르는 곳만 없앴다.**
        _sh, _st = sheet_of(w)
        if _sh:
            refs.append(f"brand/assets/character/{_sh}"); _styles.add(_st)
    # 🔴 참조가 하나도 없으면 밀리라도 붙인다 — «참조 없음»이 이 스크립트가 막는 사고다
    if not refs:
        _sh, _st = sheet_of("밀리")
        refs = [f"brand/assets/character/{_sh}"]; _styles.add(_st)
    # 🔴 `cuts[].refExtra` — **표류한 컷의 구제책**. 캐릭터 시트는 «인물»만 잡는데,
    #    와이드 컷은 시트를 붙여도 눈 스타일·색이 갈린다(마트편 컷7 실측). 그럴 때
    #    **같은 편에서 잘 나온 컷**을 참조에 더하면 그 편의 확정된 화풍이 앵커가 된다.
    extra = str(c.get("refExtra") or "").strip()
    if extra and os.path.exists(os.path.join(ROOT, extra)):
        refs.append(extra)
    print(f"{c['n']}\t{','.join(refs)}\t{'·'.join(who)}")
# 🔴 화풍이 섞였나 (2026-08-24 · ADR-0050). 3D 배우와 2D 배우가 한 편에 같이 나오면
#    «합성»으로 보인다. 참조가 화풍을 지배하므로 이건 프롬프트로 못 덮는다 —
#    그 배우의 3D 시트를 먼저 만들어야 한다. stderr 로 낸다(stdout 은 컷 표다).
if len(_styles - {None}) > 1:
    print("⚠️  화풍이 섞였다 — 이 편에 3D 배우와 2D 배우가 같이 나온다. "
          "3D 시트가 없는 배우: " + ", ".join(sorted(
              w for w in {w for c in d.get("cuts", []) if c.get("kind") == "scene"
                          for w in ((ad.faces(vmap, d, c) or {}).keys())}
              if sheet_of(w)[1] == "2D")) +
          " → brand/assets/character/3d/ 에 만들어라 (ADR-0050 §만드는 법)", file=sys.stderr)
PYEOF
)"

# 🔴 **2중 앵커** (2026-08-28 사용자 «프롬프트만이 아니라 앵커 이미지든 뭐든 구조적으로
#    항상 일관되게» · ADR-0120). 시트는 «누구»를 잡지만 화풍·마감은 컷마다 표류했다
#    (실측: 안가면안돼 컷10 이 같은 편 안에서 다른 화풍으로 나왔다). 그래서 끝 그림마다
#    ①화풍 정본(brand/assets/style-anchors/{cast}.png — 승인된 통과본에서 채택)과
#    ②같은 편 첫 통과본(scenes/.anchor.png — 첫 성공 컷을 자동 채택, 사람이 더 좋은
#    컷으로 갈아끼울 수 있다)을 참조로 **자동 부착**한다. 잊을 자리를 없앤다 — 이
#    스크립트가 시트에서 이미 배운 그 처방이다.
CAST="$(python3 -c "
import json
try: print((json.load(open('$DIR/storyboard.json',encoding='utf-8')).get('meta') or {}).get('cast') or '')
except Exception: print('')")"
STYLE_ANCHOR="$ROOT/brand/assets/style-anchors/${CAST}.png"
EP_ANCHOR="$DIR/scenes/.anchor.png"
EP_ANCHOR_SRC="$DIR/scenes/.anchor.src"
# 🔴 **앵커는 화석이 된다** (2026-09-03 · ADR-0246). 위 ②는 «첫 통과본»을 박제하는데,
#    첫 통과본이 **틀려서 그 컷을 다시 굽는** 경우를 아무도 안 봤다. 그러면 앵커는
#    버려진 판의 사본으로 남고, 그 뒤 모든 컷이 **틀린 얼굴을 베낀다.**
#    🔴 그리고 프롬프트가 「The anchor IMAGE **outranks** any written style description」
#    이라고 못박고 있어서, 앵커가 색 자물쇠·얼굴 자물쇠를 **이긴다.**
#    실측(자라고하면): 02:30 의 금발 판이 앵커로 박제됐고, 그 뒤 컷0 을 붉은 밤색으로
#    다시 구웠는데도 앵커는 그대로였다. 컷1 을 **세 번** 구웠고 세 번 다 앵커를 닮았다 —
#    사용자가 세 번 반려했다. 모델은 성실했고 틀린 건 참조였다.
#    → 앵커가 «어느 컷에서 왔는지»를 적어 두고, **그 컷을 다시 구우면 앵커도 따라간다.**
[ -n "$CAST" ] && [ ! -f "$STYLE_ANCHOR" ] && \
  echo "⚠️  화풍 정본이 없다: brand/assets/style-anchors/${CAST}.png — 이 화풍의 첫 승인 컷을 넣어라 (ADR-0120)" >&2

# 🔴 **무대 판** (2026-09-24 · ADR-0514). 위 앵커 셋은 전부 «사람»을 잡는다 — 방을 잡는
#    참조가 한 장도 없어서 컷마다 모델이 방을 새로 지었다(사장님 「배경이 잘 연결이 안 돼」).
#    `meta.stage` 를 쓴 편은 그 방을 사람 없이 한 장 구워 **모든 끝 그림의 참조**로 쓴다.
#    🔴 판을 못 구우면 **여기서 멈춘다.** 판 없이 컷을 구우면 돈은 다 나가고 배경은
#    컷마다 갈리는데 **아무것도 안 터진다** — 사람이 완성본을 봐야 아는 자리다(CLAUDE.md §9).
#    🔴 무대를 안 쓴 편은 gen-stage.sh 가 0 으로 끝나고 판이 없다 — 전과 한 글자도 안 바뀐다.
./scripts/gen-stage.sh "$DIR"
STAGE_PLATE="$DIR/scenes/.stage.png"
[ -s "$STAGE_PLATE" ] || STAGE_PLATE=""

echo "▶ 장면 생성 · $(basename "$DIR")"
N=0; FAILED=0
while IFS=$'\t' read -r n refs who; do
  [ -z "$n" ] && continue
  [ -n "$ONLY" ] && [ "$n" != "$ONLY" ] && continue
  for kind in "" "-a"; do
    [ "$ENDONLY" = "1" ] && [ "$kind" = "-a" ] && continue
    [ "$STARTONLY" = "1" ] && [ "$kind" != "-a" ] && continue
    out="$DIR/scenes/cut${n}${kind}.png"
    pf="$DIR/scenes/cut${n}${kind}.prompt.txt"
    # 🔴 **시작 그림은 부를 때만 나온다** (2026-09-02 · ADR-0199). 컷 하나에 그림 하나가
    #    기본이고, `cuts[].startImg` 를 켠 컷만 `scene-prompt.py` 가 `-a` 프롬프트를 쓴다.
    #    그러니 `-a` 프롬프트가 없는 건 **사고가 아니라 설계**다 — 조용히 넘어간다.
    #    (끝 그림 프롬프트가 없으면 그건 여전히 경고다. 그건 안 나올 수가 없다.)
    if [ ! -f "$pf" ]; then
      [ "$kind" = "-a" ] || echo "  ⚠️ 프롬프트 없음: $(basename "$pf") — scene-prompt.py 를 먼저 돌리세요"
      continue
    fi
    # 🔴 시작 그림은 **끝 그림**을 참조한다 (배경·조명 연결 · Phase 4)
    # 🔴 무대 판은 **끝 그림에만** 붙는다 — 시작 그림의 참조는 그 컷의 끝 그림이고,
    #    그 끝 그림이 이미 이 방에서 그려졌다. 둘 다 붙이면 방을 두 번 말하는 셈이고
    #    끝 그림의 «같은 방, 한 순간 전» 계약이 판과 경쟁한다.
    PLACE=""
    if [ "$kind" = "-a" ]; then
      use="$DIR/scenes/cut${n}.png"
      [ -f "$use" ] || { echo "  ⚠️ 컷$n 끝 그림이 없어 시작을 건너뜁니다"; continue; }
    else
      PLACE="$STAGE_PLATE"
      use="$refs"
      # 2중 앵커 부착 (끝 그림에만 — 시작 그림은 끝 그림 자체가 앵커다)
      [ -n "$CAST" ] && [ -f "$STYLE_ANCHOR" ] && use="$use,$STYLE_ANCHOR"
      # 🔴 **자기 자신을 다시 구울 때는 옛 앵커를 안 붙인다** — 붙이면 «틀려서
      #    다시 굽는 그 판»을 참조로 주는 셈이라 표류가 영원히 재생산된다.
      # 🔴 **정체성 앵커는 «편»이 아니라 «배우»마다 둔다** (2026-09-20 · 사용자 지적
      #    「왜 엄마 외모 실수를 이렇게 자주 하는 거지? 2명 이상 나올 때도 있고」).
      #
      #    옛 판은 편 앵커(첫 통과 컷) **한 장**의 가로 전체를 띠로 잘라 모든 컷에 붙였다.
      #    앵커는 늘 **컷1** 이고, 컷1 에는 **밀리만** 있는 편이 대부분이다. 그래서:
      #      · 엄마가 없는 띠가 «엄마 컷»의 정체성 참조로 붙는다 → 모델이 얼굴을 **지어낸다**
      #      · 띠가 가로 전체라 **다른 몸이 같이 딸려 들어간다** → 엄마가 둘이 된다
      #    그리고 프롬프트 규약이 「앵커 이미지가 글로 쓴 지시를 **이긴다**」라, 틀린 띠가
      #    맞는 CAST 서명을 이겼다. 실측(2026-09-20 세 편):
      #      한번만더 앵커 = 밀리 + 티브이 (**엄마 0명**) · 다해야돼 = 밀리 + 엄마 **뒤통수**
      #      왜다글자야 = 엄마 얼굴 + 밀리 머리 → 셋 중 엄마가 안 흔들린 편은 **왜다글자야뿐**이다.
      #
      #    👉 배우마다 `.anchor.face.{배우}.png` 를 두고, **그 컷에 서는 배우의 것만** 붙인다.
      #    🔴 채택은 **혼자 나온 컷에서만** 한다 — 둘이 든 띠는 «누구 얼굴인지»를 못 정한다.
      #       그게 이 사고의 뿌리라, 여기서 관대해지면 같은 병이 그대로 돌아온다.
      _AFS=""
      _IFS_OLD="$IFS"; IFS='·'
      for _w in $who; do
        IFS="$_IFS_OLD"
        [ -n "$_w" ] || continue
        _af="$DIR/scenes/.anchor.face.$_w.png"
        # 자기 자신을 다시 구울 때는 옛 판을 안 붙인다 — 표류가 영원히 재생산된다
        [ "$(cat "$DIR/scenes/.anchor.face.$_w.src" 2>/dev/null)" = "$n" ] && { IFS='·'; continue; }
        [ -s "$_af" ] && _AFS="$_AFS,$_af"
        IFS='·'
      done
      IFS="$_IFS_OLD"
      [ -n "$_AFS" ] && use="$use$_AFS"
    fi
    printf "  컷%s%s  ← %s  " "$n" "$kind" "$([ "$kind" = "-a" ] && echo "끝 그림" || echo "$who")"
    prompt="$(sed '/^--- 참조/,$d' "$pf")"
    # 🔴 자식의 실패 이유를 삼키지 않는다 (2026-08-26 실측).
    #    여기가 `>/dev/null 2>&1` 이라 **«키가 없다»와 «모델이 거부했다»가 같은 `❌` 로 보였다.**
    #    워크트리에 `.env` 가 없어 `gen-scene.sh` 가 27줄(`❌ 마케팅 GEMINI_API_KEY 없음`)에서
    #    멈춘 것이었는데, 컷 표만 보고는 알 방법이 없어 추적으로 찾았다.
    #    → stdout 은 컷 표니 그대로 조용히 두고, **이유는 stderr 로** 낸다.
    #    🔴 `gen-scene.sh` 는 오류도 stdout 에 쓴다(27·188·232줄) — 두 스트림을 같이 받는 이유다.
    if SCENE_PLACE_REF="$PLACE" ./scripts/gen-scene.sh "$out" "$prompt" "$use" 9:16 scene >"$LOG" 2>&1; then
      echo "✓"; N=$((N+1))
      # 편 앵커 자동 채택 — 첫 성공 끝 그림. 더 좋은 컷이 나오면 사람이 갈아끼운다.
      if [ -z "$kind" ]; then
        # 🔴 **배우 얼굴 앵커 채택 — «혼자 나온 컷»에서만** (2026-09-20 · 위 문단 참고).
        #    둘 이상이 든 컷은 띠에서 얼굴을 누구 것으로 떼야 할지 정할 수 없다.
        #    띠 규격(FACE_BAND)은 `check-cast.py` 한 곳에서 읽는다 — 두 곳에 적으면 갈린다.
        case "$who" in
          *·*) : ;;                       # 여럿 — 채택하지 않는다
          "")  : ;;
          *)
            _fb="$(sed -n 's/^FACE_BAND *= *(\([0-9.]*\), *\([0-9.]*\)).*/\1 \2/p' \
                     "$ROOT/scripts/check-cast.py" | head -1)"
            [ -n "$_fb" ] || _fb="0.15 0.58"
            _y0="${_fb%% *}"; _y1="${_fb##* }"
            _af="$DIR/scenes/.anchor.face.$who.png"
            _asrc_w="$(cat "$DIR/scenes/.anchor.face.$who.src" 2>/dev/null || echo "")"
            if [ ! -s "$_af" ] || [ "$_asrc_w" = "$n" ]; then
              if ffmpeg -v error -y -i "$out" -vf "crop=iw:ih*($_y1-$_y0):0:ih*$_y0" "$_af" 2>/dev/null \
                 && [ -s "$_af" ]; then
                printf '%s' "$n" > "$DIR/scenes/.anchor.face.$who.src"
                [ -n "$_asrc_w" ] && echo "   🔴 «$who» 얼굴 앵커 갱신 — 컷$n 을 다시 구웠다"
              fi
            fi ;;
        esac
        _asrc="$(cat "$EP_ANCHOR_SRC" 2>/dev/null || echo "")"
        if [ ! -f "$EP_ANCHOR" ] || [ "$_asrc" = "$n" ]; then
          cp "$out" "$EP_ANCHOR"; printf '%s' "$n" > "$EP_ANCHOR_SRC"
          [ -n "$_asrc" ] && echo "   🔴 편 앵커 갱신 — 컷$n 을 다시 구웠으므로 앵커도 새 판으로 (ADR-0246)"
        fi
      fi
    else
      echo "❌"; FAILED=$((FAILED+1))
      { grep -v '^▶ 생성' "$LOG" | head -12 | sed 's/^/      /' >&2; } || true
    fi
  done
done <<< "$MAP"

# 🔴 실패하고도 `✅ 0 장` 이라고 말하지 않는다 — exit 0 ≠ 성공이다.
if [ "$FAILED" -gt 0 ]; then
  echo "❌ $FAILED 장 실패 · $N 장 성공 — 이유는 위 stderr 에 있습니다"
  exit 1
fi
echo "✅ $N 장 · $DIR/scenes/"
echo "   👤 다음: python3 scripts/check-scene.py $DIR  →  눈으로 층2 검수  →  gate-clips.sh"
