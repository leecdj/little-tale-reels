#!/usr/bin/env bash
# fetch-quote-clip.sh — 인용편(ADR-0265)의 «남의 말» 한 토막을 컷 하나로 만든다
#
# 왜 있나:
#   ADR-0265 가 「인용편」을 열면서 조건 넷을 걸었다(발췌 길이 · 출처 표기 · 원본 취득 ·
#   비중). 그 넷을 **사람이 매번 기억하는 자리**로 두면 언젠가 하나가 빠진다.
#   그래서 취득·자르기·출처 기록을 여기 한 칸에 묶고, 상한을 스크립트가 거절한다.
#
# 경계 (ADR-0265 · ADR-0045 §2 그대로):
#   · 공개·로그아웃만. 쿠키·로그인·가짜 계정은 이 스크립트에 없다.
#   · 발췌 한 토막 8초 · 한 편 합계 15초 — 넘으면 **거절한다**(경고가 아니다).
#   · 원본에서 받는다. 재편집본 URL 은 사람이 고르는 것이라 막을 수 없지만,
#     받은 채널·게시일을 quote.json 에 박아 두어 «누구 것인가»가 편에 남게 한다.
#
# 사용법:
#   ./scripts/fetch-quote-clip.sh <url> --list
#       사람들이 «가장 많이 돌려 본» 구간 Top 5 를 뽑는다 (다운로드 안 함).
#   ./scripts/fetch-quote-clip.sh <url> --episode <편폴더> --cut 3 [--at 초] [--dur 초]
#       구간을 잘라 <편폴더>/clips/cut3.mp4 (1080x1920) + quote.json 을 만든다.
#       --at 을 안 주면 heatmap 1위 구간의 시작점을 쓴다.
#
# 산출:
#   <편폴더>/clips/cut<N>.mp4   1080x1920 · 원본은 가운데 패널 · 배경 0x14161B
#   <편폴더>/quote.json         출처 원장 — 제목·채널·게시일·URL·구간·길이
#
# 🔴 출처 «표기»는 이 스크립트가 못 굽는다 — 브랜드 서체가 woff2 라 drawtext 가 못 읽는다.
#    표기는 템플릿이 렌더하고 check-storyboard 가 강제한다. quote.json 이 그 입력이다.
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"

die() { echo "❌ $*" >&2; exit 1; }
note() { echo "   $*"; }

# 🔴 2026-09-04 개정 (ADR-0265 §개정). 값은 `check-storyboard.py` 의 QUOTE_ONE_MAX ·
#    QUOTE_TOTAL_MAX 와 **같아야 한다** — 두 곳에 있는 건 의도지만(여기는 «받을 때»,
#    거기는 «나갈 때») 값이 갈리면 한쪽을 통과한 것이 다른 쪽에서 죽는다.
MAX_ONE=20      # ADR-0265 D1 ① — 연속 발췌 상한
MAX_TOTAL=40    # ADR-0265 D1 ① — 한 편 합계 상한

URL=""; LIST=0; EP=""; CUT=""; AT=""; DUR=6; FROMFILE=""; CREDIT=""; TITLE_IN=""
while [ $# -gt 0 ]; do
  case "$1" in
    --list) LIST=1; shift ;;
    --episode) EP="${2:-}"; shift 2 ;;
    --cut) CUT="${2:-}"; shift 2 ;;
    --at) AT="${2:-}"; shift 2 ;;
    --from-file) FROMFILE="${2:-}"; shift 2 ;;
    --credit) CREDIT="${2:-}"; shift 2 ;;
    --title) TITLE_IN="${2:-}"; shift 2 ;;
    --dur) DUR="${2:-}"; shift 2 ;;
    -h|--help) sed -n '1,30p' "$0"; exit 0 ;;
    -*) die "모르는 인자: $1" ;;
    *) [ -z "$URL" ] && URL="$1" || die "URL 이 둘이다"; shift ;;
  esac
done

[ -n "$URL" ] || die "사용법: $0 <url> --list | --episode <폴더> --cut <n> [--from-file <mp4>]"
case "$URL" in
  https://www.youtube.com/*|https://youtu.be/*|https://youtube.com/*) ;;
  *) die "유튜브 공개 영상 URL 만 받는다 (받은 것: $URL)" ;;
esac
command -v yt-dlp >/dev/null 2>&1 || die "yt-dlp 가 없다 (pip install yt-dlp)"

# 🔴 인자는 **네트워크 앞에서** 본다. 2026-09-03 테스트가 잡았다 — 상한 검사가 다운로드
#    뒤에 있어서 `--dur 20` 같은 명백한 오입력도 왕복을 한 번 태우고서야 걸렸고,
#    유튜브가 막힌 자리에서는 「못 받았다」가 먼저 떠서 **진짜 원인이 가려졌다.**
#    싼 판정을 먼저 한다.
case "$DUR" in ''|*[!0-9.]*) die "--dur 은 숫자다: $DUR" ;; esac
awk -v d="$DUR" -v m="$MAX_ONE" 'BEGIN{exit !(d>m)}' \
  && die "발췌 한 토막은 ${MAX_ONE}초를 넘을 수 없다 (ADR-0265 D1 ①) — 받은 값: ${DUR}초"
if [ -n "$AT" ]; then
  case "$AT" in ''|*[!0-9.]*) die "--at 은 숫자다: $AT" ;; esac
fi
if [ "$LIST" = "0" ]; then
  [ -n "$EP" ]  || die "--episode <편폴더> 가 필요하다 (또는 --list 로 구간만 본다)"
  [ -n "$CUT" ] || die "--cut <n> 이 필요하다"
  case "$CUT" in ''|*[!0-9]*) die "--cut 은 정수다: $CUT" ;; esac
  [ -d "$EP" ]  || die "편 폴더가 없다: $EP"
  command -v ffmpeg >/dev/null 2>&1 || die "ffmpeg 이 없다"
fi

# 🔴 고정 이름을 쓰지 않는다 — 두 세션이 동시에 돌면 서로의 임시 파일을 덮는다 (CLAUDE.md §4).
WORK="$(mktemp -d "${TMPDIR:-/tmp}/lt-quote-$$-XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

# 🔴 **왜 «이미 받아 둔 파일» 입구가 있나** (2026-09-03 실측):
#    유튜브는 메타데이터·heatmap·자막은 주면서 **미디어 URL 은 데이터센터 IP 에 403** 을 낸다.
#    yt-dlp 가 제시하는 해법은 쿠키뿐인데 그건 ADR-0045 §2 가 막은 자리다(로그인·위장 금지).
#    그래서 «구간을 고르는 일»(heatmap — 여기서 된다)과 «파일을 받는 일»(사람 자리에서 된다)을
#    가른다. 사람은 한 줄 돌려 mp4 를 주고, 패널·상한·출처 원장은 여전히 이 스크립트가 진다.
#    🔴 이 입구는 «어디서 왔는지»를 안 묻는다 — 그래서 URL 인자를 계속 요구한다. 출처 없는
#    클립이 편에 들어가는 자리를 만들지 않는다 (ADR-0265 D1 ②).
if [ -n "$FROMFILE" ]; then
  [ -f "$FROMFILE" ] || die "그런 파일이 없다: $FROMFILE"
  [ "$LIST" = "0" ] || die "--list 와 --from-file 은 같이 못 쓴다"
fi

echo "▶ 메타 + heatmap 받는 중 …"
META_OK=1
yt-dlp --no-warnings --skip-download --dump-json "$URL" > "$WORK/meta.json" 2>"$WORK/err.txt" || META_OK=0

if [ "$META_OK" = "0" ]; then
  sed -n '1,2p' "$WORK/err.txt" >&2
  # 🔴 파일을 이미 들고 있으면 메타 실패는 **치명이 아니다.** 유튜브는 미디어를 막을 때
  #    메타까지 같이 막는 일이 있는데(2026-09-03 실측), 그때가 바로 --from-file 을 쓰는
  #    상황이다. 여기서 죽으면 탈출구가 자기가 열려던 문에 막힌다.
  #    🔴 다만 **출처 없이는 못 지나간다** (ADR-0265 D1 ②) — --credit 을 손으로 받는다.
  if [ -n "$FROMFILE" ]; then
    [ -n "$CREDIT" ] || die "메타를 못 받았다. 파일은 있으니 출처를 손으로 준다: --credit \"채널 · 연.월\""
    echo '{}' > "$WORK/meta.json"
    note "메타 취득 실패 — --credit 으로 진행한다"
  else
    die "메타를 못 받았다. 유튜브에 닿나? 파일을 이미 받아 뒀으면 --from-file 과 --credit 을 쓴다"
  fi
fi

# ── 가장 많이 돌려 본 구간 ────────────────────────────────────────────
# 🔴 heatmap 은 **항상 있지 않다.** 조회수가 낮거나 최근 업로드면 유튜브가 안 준다.
#    없을 때 조용히 0위를 고르면 «아무 데나 자른 것»이 «사람들이 본 데»로 둔갑한다.
#    그래서 없으면 말하고 멈춘다 — 사람이 --at 으로 고른다.
python3 - "$WORK/meta.json" "$LIST" <<'PY' > "$WORK/heat.txt"
import json, sys
m = json.load(open(sys.argv[1]))
hm = m.get("heatmap") or []
print("TITLE\t"   + (m.get("title") or ""))
print("CHANNEL\t" + (m.get("channel") or m.get("uploader") or ""))
print("DATE\t"    + (m.get("upload_date") or ""))
print("DUR\t"     + str(m.get("duration") or 0))
print("WEBURL\t"  + (m.get("webpage_url") or ""))
if not hm:
    print("NOHEAT\t1")
else:
    top = sorted(hm, key=lambda h: -(h.get("value") or 0))[:5]
    for h in top:
        print("HEAT\t%.1f\t%.1f\t%.4f" % (h.get("start_time") or 0,
                                          h.get("end_time") or 0,
                                          h.get("value") or 0))
PY

get() { sed -n "s/^$1\t//p" "$WORK/heat.txt" | head -1; }
TITLE="$(get TITLE)"; CHANNEL="$(get CHANNEL)"; DATE="$(get DATE)"
VDUR="$(get DUR)"; WEBURL="$(get WEBURL)"
# 🔴 메타를 못 받으면 webpage_url 이 빈다. 그때 **인자로 받은 URL** 이 유일한 출처다 —
#    비워 두면 「어디서 온 클립인가」가 원장에서 사라진다 (2026-09-03 시험이 잡았다).
[ -n "$WEBURL" ] || WEBURL="$URL"
NOHEAT="$(get NOHEAT)"

echo
echo "   제목  : $TITLE"
echo "   채널  : $CHANNEL"
echo "   게시  : $DATE   (길이 ${VDUR}초)"
echo

if [ -n "$NOHEAT" ]; then
  echo "   🔺 이 영상에는 heatmap(가장 많이 본 구간)이 없다 — 유튜브가 안 준다."
  echo "      «사람들이 본 데»를 모른 채 자르지 않는다. --at <초> 로 직접 고른다."
else
  echo "   ▶ 사람들이 가장 많이 돌려 본 구간 (Top 5)"
  n=0
  while IFS="$(printf '\t')" read -r tag s e v; do
    [ "$tag" = "HEAT" ] || continue
    n=$((n + 1))
    printf '      %d위  %6.1fs ~ %6.1fs   강도 %.3f\n' "$n" "$s" "$e" "$v"
  done < "$WORK/heat.txt"
fi
echo

[ "$LIST" = "1" ] && exit 0

# ── 자르기 ────────────────────────────────────────────────────────────
if [ -n "$FROMFILE" ] && [ -z "$AT" ]; then
  AT=0        # 이미 잘린 파일이라 «원본 어디였나»는 사람이 --at 으로 적을 때만 남는다
fi
if [ -z "$AT" ]; then
  [ -n "$NOHEAT" ] && die "heatmap 이 없어서 시작점을 정할 수 없다 — --at <초> 를 준다"
  :
  AT="$(sed -n 's/^HEAT\t\([0-9.]*\)\t.*/\1/p' "$WORK/heat.txt" | head -1)"
  note "시작점을 heatmap 1위에서 잡았다: ${AT}초"
fi

# 한 편 합계 상한 — 이미 있는 quote.json 의 발췌를 더한다
QJSON="$EP/quote.json"
PREV=0
[ -f "$QJSON" ] && PREV="$(jq -r '[.excerpts[]?.dur] | add // 0' "$QJSON" 2>/dev/null || echo 0)"
awk -v p="$PREV" -v d="$DUR" -v m="$MAX_TOTAL" 'BEGIN{exit !(p+d>m)}' \
  && die "한 편 합계가 ${MAX_TOTAL}초를 넘는다 (ADR-0265 D1 ①) — 기존 ${PREV}초 + 새 ${DUR}초"

END="$(awk -v a="$AT" -v d="$DUR" 'BEGIN{printf "%.2f", a+d}')"
if [ -n "$FROMFILE" ]; then
  echo "▶ 받아 둔 파일을 쓴다: $FROMFILE"
  SRC="$FROMFILE"
  # 🔴 **긴 파일도 받는다.** 사람이 유튜브에서 받을 수 있는 건 대개 «전체»다 —
  #    구간만 받는 길(--download-sections)이 ffmpeg 403 으로 막히기 때문이다(위 주석).
  #    그때 사람에게 «직접 잘라서 다시 와라»라고 하면 ffmpeg 한 줄을 사람 머릿속에
  #    맡기는 셈이고, -ss 를 -i 뒤에 두면 75분짜리에서 한참 걸린다. 여기서 자른다.
  if command -v ffprobe >/dev/null 2>&1 && [ -n "$AT" ]; then
    _flen="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$FROMFILE" 2>/dev/null \
             | awk 'NR==1{printf "%.2f", $1}')"
    case "$_flen" in ''|*[!0-9.]*|.*|*.*.*) _flen="" ;; esac
    if [ -n "$_flen" ] && awk -v l="$_flen" -v m="$MAX_ONE" 'BEGIN{exit !(l>m)}'; then
      note "받은 파일이 ${_flen}초다 — ${AT}s 부터 ${DUR}초를 잘라 쓴다"
      ffmpeg -y -loglevel error -ss "$AT" -i "$FROMFILE" -t "$DUR" \
             -c:v libx264 -crf 18 -c:a aac "$WORK/cutfrom.mp4" \
        || die "받은 파일에서 자르기가 실패했다"
      SRC="$WORK/cutfrom.mp4"
    fi
  fi
else
# 🔴 **`--download-sections` 는 구간 받기를 ffmpeg 에 넘긴다** — 그리고 유튜브는 그 요청을
#    403 으로 막는다 (2026-09-03 실측: 원격 세션과 사용자 맥에서 **똑같이** 났다).
#    까닭은 IP 가 아니다. yt-dlp 가 받아 온 재생 URL 은 자기가 고른 클라이언트
#    (ANDROID_VR·VISIONOS 등)용이라, 그 URL 을 **ffmpeg 이 자기 헤더로** 다시 요청하면
#    유튜브가 거절한다. 사용자 맥에서는 메타(player API JSON)가 멀쩡히 받아졌는데도
#    ffmpeg 단계에서만 죽었다 — 그게 IP 문제가 아니라는 증거다.
#    👉 빠른 길을 먼저 시도하고, 실패하면 **전체를 yt-dlp 자체 다운로더로 받아 로컬에서
#       자른다.** 느리지만 네트워크를 ffmpeg 에 시키지 않으므로 이 실패가 구조적으로 없다.
echo "▶ ${AT}s ~ ${END}s 만 받아 본다 (빠른 길)"
if yt-dlp --no-warnings --force-keyframes-at-cuts \
          --download-sections "*${AT}-${END}" \
          -f "bv*[height<=1080]+ba/b" --merge-output-format mp4 \
          -o "$WORK/src.%(ext)s" "$URL" >/dev/null 2>"$WORK/dlerr.txt"; then
  :
else
  note "구간 받기가 실패했다 (ffmpeg 이 재생 URL 을 거절당하는 자리다) — 전체를 받아 자른다"
  yt-dlp --no-warnings --downloader native --no-progress \
         -f "bv*[height<=720][protocol=https]+ba[protocol=https]/b[protocol=https]" \
         --merge-output-format mp4 -o "$WORK/full.%(ext)s" "$URL" \
         >/dev/null 2>"$WORK/dlerr2.txt" \
    || { sed -n '1,4p' "$WORK/dlerr2.txt" >&2
         die "전체도 못 받았다. 유튜브가 이 IP 를 막았을 수 있다 — 받아 둔 파일이 있으면 --from-file 을 쓴다"; }
  FULL="$(ls "$WORK"/full.* 2>/dev/null | head -1)"
  [ -n "$FULL" ] || die "받은 전체 파일이 없다"
  # 🔴 `-ss` 를 `-i` **앞**에 둔다. 뒤에 두면 처음부터 디코딩해서 75분짜리에 한참 걸린다.
  #    다시 인코딩하므로 앞에 둬도 자르는 지점은 정확하다.
  ffmpeg -y -loglevel error -ss "$AT" -i "$FULL" -t "$DUR" \
         -c:v libx264 -crf 18 -c:a aac "$WORK/src.mp4" \
    || die "로컬에서 자르기가 실패했다"
fi

SRC="$(ls "$WORK"/src.* 2>/dev/null | head -1)"
[ -n "$SRC" ] || die "받은 파일이 없다"
fi

# 🔴 길이를 **실물에서** 잰다. --dur 은 «주문»이고 이건 «받은 것»이다 — 둘이 갈리면
#    합계 상한(D1 ①)이 장부상으로만 맞고 화면에는 더 긴 게 나간다.
if command -v ffprobe >/dev/null 2>&1; then
  # 🔴 소수를 버리지 않는다. `cut -d. -f1` 로 깎았더니 6.5초가 **6.0 으로 기록**됐고,
  #    합계 상한(D1 ①)이 실제보다 느슨해졌다 (2026-09-03 시험이 잡았다).
  REAL="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$SRC" 2>/dev/null \
          | awk 'NR==1{printf "%.2f", $1}')"
  case "$REAL" in ''|*[!0-9.]*|.*|*.*.*) REAL="" ;; esac
  if [ -n "$REAL" ]; then
    awk -v r="$REAL" -v m="$MAX_ONE" 'BEGIN{exit !(r>m)}' \
      && die "받은 클립이 ${REAL}초다 — 한 토막 상한 ${MAX_ONE}초를 넘는다 (ADR-0265 D1 ①). 잘라서 다시 준다"
    note "실측 길이 ${REAL}초 (주문 ${DUR}초)"
    DUR="$REAL"
  fi
fi

mkdir -p "$EP/clips"
OUT="$EP/clips/cut${CUT}.mp4"

# 🔴 «패널»로 만든다 — 화면을 꽉 채우지 않는다.
#    ⓐ 16:9 를 9:16 으로 꽉 채우려면 좌우를 크게 잘라 말하는 사람이 프레임을 벗어난다.
#    ⓑ 꽉 채우면 «우리가 찍은 화면»처럼 보인다. 인용은 인용으로 보여야 한다(ADR-0265 D1 ④).
#    배경색은 합성기(compose-reel-v2.sh)의 pad 색과 같은 값이라 이어 붙어도 안 튄다.
ffmpeg -y -loglevel error -i "$SRC" \
  -vf "scale=1080:-2,pad=1080:1920:(ow-iw)/2:(oh-ih)/2:color=0x14161B,setsar=1,fps=30" \
  -c:v libx264 -pix_fmt yuv420p -crf 18 -c:a aac -b:a 128k "$OUT" \
  || die "ffmpeg 이 실패했다"

# ── 출처 원장 (ADR-0265 D1 ②의 입력) ─────────────────────────────────
# 🔴 임시 파일에 쓰고 **옮긴다.** 제자리에 쓰면 ⓐ 파이썬이 죽는 순간 원장이 반쪽으로
#    남고 ⓑ 쓰는 증거가 heredoc 안에 숨어 check-harness C1 이 «안 쓴다»로 읽는다
#    (2026-09-03 에 실제로 그렇게 걸렸다 — 계약 표가 자기 일을 했다).
[ -n "$TITLE_IN" ] && TITLE="$TITLE_IN"
python3 - "$QJSON" "$WORK/quote.new.json" "$TITLE" "$CHANNEL" "$DATE" "$WEBURL" "$AT" "$DUR" "$CUT" "$CREDIT" <<'PY'
import json, os, sys
p, out, title, channel, date, url, at, dur, cut, credit_in = sys.argv[1:11]
d = {"source": {}, "excerpts": []}
if os.path.exists(p):
    try: d = json.load(open(p))
    except Exception: pass
d["source"] = {"title": title, "channel": channel, "upload_date": date, "url": url}
d.setdefault("excerpts", [])
d["excerpts"] = [e for e in d["excerpts"] if str(e.get("cut")) != str(cut)]
d["excerpts"].append({"cut": int(cut), "at": float(at), "dur": float(dur)})
d["excerpts"].sort(key=lambda e: e["cut"])
d["credit"] = credit_in or (f"{channel} · {date[:4]}.{date[4:6]}" if len(date) >= 6 else channel)
if not d["credit"].strip():
    raise SystemExit("출처 표기 문안이 비었다 — --credit 을 준다 (ADR-0265 D1 ②)")
json.dump(d, open(out, "w"), ensure_ascii=False, indent=2)
print("   출처 표기 문안:", d["credit"])
PY
mv "$WORK/quote.new.json" "$QJSON"

echo "✅ $OUT"
echo "   🔴 출처는 아직 «화면에» 없다 — storyboard 의 그 컷에 quoteSource 를 넣어야"
echo "      템플릿이 렌더하고 check-storyboard 가 통과시킨다 (ADR-0265 D1 ②)."
