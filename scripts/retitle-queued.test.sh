#!/usr/bin/env bash
# 짝 시험 — scripts/retitle-queued.py
#
# 🔴 네트워크가 필요한 자리(버퍼 조회·업로드)는 여기서 안 돈다. 대신 **틀리면 조용히
#    엉뚱한 편을 갈아끼우는** 자리를 덮는다: ⓐ키 없이 실행 ⓑ슬러그↔post 매칭.
#    매칭이 틀리면 되돌릴 수 없다 — 그래서 여기가 이 스크립트의 제일 비싼 자리다.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); echo "  ✓ $1"; }
bad()  { FAIL=$((FAIL+1)); echo "  ✗ $1"; }

# 🔴 시험이 **워킹 트리를 더럽히면 안 된다.** 기본 로그 경로로 돌리면 실행 기록이
#    output/covers/ 에 남고, 다른 세션이 그걸 «남의 미커밋 변경»으로 읽는다
#    (CLAUDE.md §커밋 위생 2). `$$` 로 갈라 임시 경로에 쓴다 — 고정 이름은 두 세션이
#    동시에 시험을 돌리면 겹친다(§커밋 위생 4).
TMPLOG="${TMPDIR:-/tmp}/lt-retitle-test-$$.log"
trap 'rm -f "$TMPLOG"' EXIT

echo "── ① 키가 없으면 아무것도 안 하고 거절한다"
out="$(LT_IGNORE_ENV_FILE=1 BUFFER_API_KEY= python3 scripts/retitle-queued.py --yes --log "$TMPLOG" 2>&1 || true)"
code=$(LT_IGNORE_ENV_FILE=1 BUFFER_API_KEY= python3 scripts/retitle-queued.py --yes --log "$TMPLOG" >/dev/null 2>&1; echo $?)
case "$out" in
  *"BUFFER_API_KEY 가 없습니다"*) ok "키 없음을 이름 대고 거절한다" ;;
  *) bad "키 없음 안내가 안 나왔다: $out" ;;
esac
[ "$code" = "2" ] && ok "종료코드 2" || bad "종료코드가 2 가 아니라 $code"

echo "── ② 매칭: 캡션이 정확히 하나 맞을 때만 짝을 짓는다"
python3 - <<'PY'
import sys, pathlib
sys.path.insert(0, "scripts")
import importlib.util
spec = importlib.util.spec_from_file_location("rq", "scripts/retitle-queued.py")
rq = importlib.util.module_from_spec(spec); spec.loader.exec_module(rq)

slug = rq.TARGETS[0]
cap = (rq.ROOT / "output" / "drafts" / slug / "caption.txt").read_text(encoding="utf-8")
fails = []

# ⓐ 정확히 한 건 → 짝이 선다
pairs, un = rq.match_posts([{"id": "P1", "text": cap}])
if [s for s, _ in pairs] != [slug] or any(s == slug for s, _ in un):
    fails.append(f"ⓐ 한 건 매칭 실패: pairs={[s for s,_ in pairs]}")

# ⓑ 공백·개행이 갈려도 맞는다 (버퍼가 캡션을 다시 감싼다)
pairs, _ = rq.match_posts([{"id": "P1", "text": cap.replace("\n", "\n\n") + "  "}])
if [s for s, _ in pairs] != [slug]:
    fails.append("ⓑ 공백 차이에서 매칭이 깨졌다")

# ⓒ 없음 → 짝을 안 짓고 이유를 남긴다 (조용히 넘어가지 않는다)
pairs, un = rq.match_posts([{"id": "P1", "text": "전혀 다른 캡션입니다"}])
if any(s == slug for s, _ in pairs):
    fails.append("ⓒ 안 맞는데 짝을 지었다")
if not any(s == slug for s, _ in un):
    fails.append("ⓒ 못 맞춘 편을 보고하지 않았다")

# ⓓ 같은 캡션이 두 건이면 → 아무거나 고르지 않는다 (되돌릴 수 없는 사고 자리)
pairs, un = rq.match_posts([{"id": "P1", "text": cap}, {"id": "P2", "text": cap}])
if any(s == slug for s, _ in pairs):
    fails.append("ⓓ 중복인데 하나를 골랐다 — 되돌릴 수 없는 사고 자리다")
if not any(s == slug for s, _ in un):
    fails.append("ⓓ 중복을 보고하지 않았다")

# ⓔ 🔴 **머리말·꼬리말이 갈려도 본문 한 줄로 맞춘다** (2026-09-06 실측).
#    버퍼엔 새 캡션이 올라가 있는데 워크트리는 커밋된 옛 판을 읽어 6편 중 5편이
#    떨어졌다. 앞 60자만 보면 못 맞춘다 — 줄 단위 대조가 그걸 구한다.
body = [l for l in cap.splitlines() if len(rq.norm(l)) >= 12]
if not body:
    fails.append("ⓔ 대조에 쓸 12자 이상 본문 줄이 없다 — 픽스처를 바꿔야 한다")
else:
    drifted = "[완전히 다른 머리말입니다 🌙]\n\n" + "\n".join(body) + "\n\n#다른꼬리표"
    pairs, un = rq.match_posts([{"id": "P1", "text": drifted}])
    if [s for s, _ in pairs] != [slug]:
        fails.append("ⓔ 머리말이 갈렸다고 못 맞췄다 — 실측에서 5편이 여기서 떨어졌다")

# ⓕ 🔴 **전 편이 공유하는 줄(CTA·서명)로는 짝을 안 짓는다.** 이 시험이 실제로
#    결함을 잡았다 — 「예약분 중 한 건에만 걸리면 채택」으로 썼더니 예약분이 한 건일 때
#    공용 줄도 «유일»해 보여서 6편이 **전부 같은 post 에** 매칭됐다. 유일성은 버퍼
#    쪽만이 아니라 우리 편들 사이에서도 따져야 한다.
others = "\n".join(v for k, v in
                   ((s, (rq.ROOT / "output" / "drafts" / s / "caption.txt").read_text(encoding="utf-8"))
                    for s in rq.TARGETS) if k != slug)
shared_lines = [l for l in cap.splitlines()
                if len(rq.norm(l)) >= 12 and rq.norm(l) in rq.norm(others)]
if shared_lines:
    pairs, un = rq.match_posts([{"id": "P1", "text": "\n".join(shared_lines)}])
    if any(s == slug for s, _ in pairs):
        fails.append("ⓕ 공용 줄만 든 예약본에 짝을 지었다 — 공용 문구는 증거가 아니다")
else:
    print("  🔺 ⓕ 건너뜀 — 이 픽스처엔 편 사이 공용 줄이 없다")

# ⓖ 캡션 하나를 넣었을 때 **그 편 하나만** 걸린다 (여러 편이 걸리면 오매칭 사고다)
pairs, un = rq.match_posts([{"id": "P1", "text": cap}])
if len(pairs) != 1:
    fails.append(f"ⓖ 한 건에 {len(pairs)}편이 걸렸다 — 공용 문구가 지문으로 쓰이고 있다")

# ⓔ 대상 6편이 전부 커버 방과 캡션을 갖고 있다 (없으면 실행 때 조용히 0편이 된다)
for s in rq.TARGETS:
    if not (rq.ROOT / "output" / "covers" / s).is_dir():
        fails.append(f"ⓔ 커버 방 없음: {s}")
    if not (rq.ROOT / "output" / "drafts" / s / "caption.txt").exists():
        fails.append(f"ⓔ 캡션 없음: {s}")

print("\n".join("  ✗ " + f for f in fails) if fails else "  ✓ 매칭 7갈래 + 대상 6편 입력 확인")
sys.exit(1 if fails else 0)
PY
[ $? -eq 0 ] && PASS=$((PASS+5)) || FAIL=$((FAIL+1))

echo "── ③ --yes 없이는 드라이런이다"
grep -q 'dry=not args.yes' scripts/retitle-queued.py \
  && ok "기본이 드라이런" || bad "드라이런 기본이 아니다"

echo "── ④ 원장을 안 읽는다 (버퍼에 묻는다 · ADR-0197)"
# 🔴 **주석을 세면 안 된다.** 이 스크립트는 머리말에서 「원장이 아니라 버퍼에 묻는다」를
#    설명하며 queued.log 를 이름으로 부른다 — 그걸 「읽고 있다」로 읽으면 옳은 문서가
#    시험을 깨뜨린다. 같은 병이 2026-09-05 에 워드마크 검사에서 났다(커밋 029b408).
#    그래서 tokenize 로 **주석·문자열을 걷어낸 코드**에서만 찾는다.
if python3 - <<'PY'
import io, sys, tokenize
src = open("scripts/retitle-queued.py", encoding="utf-8").read()
code = []
for tok in tokenize.generate_tokens(io.StringIO(src).readline):
    if tok.type in (tokenize.COMMENT, tokenize.STRING):
        continue
    code.append(tok.string)
sys.exit(0 if "queued" not in "".join(code) else 1)
PY
then ok "원장 대신 버퍼에 묻는다 (코드에 queued.log 접근 없음)"
else bad "queued.log 를 실제로 읽고 있다 — 원장은 갈린다"; fi

echo "── ⑤ 교체 뒤 되읽어 확인한다"
grep -q '에셋 URL 이 그대로다' scripts/retitle-queued.py \
  && ok "「보냈다」가 아니라 「바뀌었다」를 본다" || bad "교체 검증이 없다"

echo "── ⑥ R2 다운로드가 User-Agent 를 준다 (Cloudflare 403)"
# 🔴 2026-09-08 실측: `urlretrieve` 의 기본 UA(`Python-urllib/x.y`)에 R2 가 403 을 줬고
#    예약 4편이 전부 여기서 떨어졌다 — 커버 렌더 넷(각 2분 30초)을 다 버린 뒤였다.
#    같은 병을 `upload-r2.py:verify()` 가 2026-08-19 에 이미 앓았다.
#    그래서 **UA 를 안 주면 403 을 주는 서버**를 세워 놓고 실제로 받아 본다 —
#    문자열 grep 은 헤더가 실제로 나가는지 못 본다(네트워크는 안 쓴다 · 127.0.0.1).
if python3 - <<'PY2'
import importlib.util, pathlib, sys, tempfile, threading
from http.server import BaseHTTPRequestHandler, HTTPServer

spec = importlib.util.spec_from_file_location("rq", "scripts/retitle-queued.py")
rq = importlib.util.module_from_spec(spec); spec.loader.exec_module(rq)

BODY = b"fake-mp4-bytes"
seen = []


class H(BaseHTTPRequestHandler):
    def do_GET(self):
        ua = self.headers.get("User-Agent", "")
        seen.append(ua)
        if not ua or ua.startswith("Python-urllib"):   # Cloudflare 가 하는 그대로
            self.send_response(403); self.end_headers(); return
        self.send_response(200)
        self.send_header("Content-Length", str(len(BODY)))
        self.end_headers()
        self.wfile.write(BODY)

    def log_message(self, *a):
        pass


srv = HTTPServer(("127.0.0.1", 0), H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
dest = pathlib.Path(tempfile.mkdtemp()) / "cur.mp4"
try:
    rq.download("http://127.0.0.1:%d/reel.mp4" % srv.server_address[1], dest)
except Exception as e:
    print("받다 실패: %s (UA=%r)" % (e, seen), file=sys.stderr); sys.exit(1)
finally:
    srv.shutdown()

if dest.read_bytes() != BODY:
    print("받은 내용이 다르다", file=sys.stderr); sys.exit(1)
if not seen or seen[0].startswith("Python-urllib"):
    print("기본 UA 로 나갔다: %r" % seen, file=sys.stderr); sys.exit(1)
PY2
then ok "UA 를 주고 받는다 (기본 UA 면 403 인 서버에서 성공)"
else bad "R2 다운로드가 User-Agent 없이 나간다 — Cloudflare 가 403 을 준다"; fi

echo "── ⑦ 이 파이프라인이 부르는 셸에 «$변수+한글» 이 없다"
# 🔴 2026-09-08 실측: `sync-buffer.sh` 의 `"미디어 $i번 교체"` 에서 bash 3.2 가 «번»의
#    첫 바이트(0xEB)를 변수 이름으로 삼켜 `set -u` 아래 죽었다 — 예약 4편이 전부 여기서
#    떨어졌다. 🔴 제일 나쁜 건 **로케일을 탄다**는 것이다: LC_CTYPE=C 인 셸에서 손으로
#    치면 멀쩡히 통과하고, **파이썬이 부를 때만** 터진다(PEP 538 이 자식에게
#    LC_CTYPE=UTF-8 을 물려준다). 그래서 「손으로는 되는데」가 성립한다.
#    `ship-check.sh:938` 이 같은 함정을 이미 겪고 주석으로 적어 뒀는데, 주석은
#    다음 스크립트를 막지 못했다. 이 파이프라인이 부르는 셸만 기계로 본다.
if python3 - <<'PY2'
import pathlib, re, sys
pat = re.compile(r'\$(?!\{|\()[A-Za-z_][A-Za-z0-9_]*(?=[^\x00-\x7f])')
bad = []
for name in ("sync-buffer.sh", "swap-head-cover.sh", "render-reel-frames.sh",
             "archive-reel.sh"):   # sync-buffer 가 교체 뒤에 부른다 — 여기가 세 번째 자리였다
    p = pathlib.Path("scripts") / name
    for i, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
        if line.lstrip().startswith("#"):
            continue
        if pat.search(line):
            bad.append("%s:%d: %s" % (name, i, line.strip()[:100]))
for b in bad:
    print("   " + b, file=sys.stderr)
sys.exit(1 if bad else 0)
PY2
then ok "변수 뒤 한글은 전부 \${...} 로 감쌌다"
else bad "\$변수 뒤에 한글이 붙어 있다 — 파이썬이 부르면 unbound variable 로 죽는다"; fi

echo
echo "합계: 통과 $PASS · 실패 $FAIL"
[ "$FAIL" -eq 0 ]
