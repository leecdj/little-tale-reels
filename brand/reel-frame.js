/* 🔴 화면에 그리는 글에서 **따옴표를 뺀다** (2026-08-27). 표시 폰트(Jua)의 따옴표는
   얇고 곧은 막대라 둥근 한글 옆에서 «서체가 바뀐 것»으로 읽힌다. 대본에는 남는다 —
   계약(S61)이 «실제로 한 말인가»를 따옴표로 보기 때문이다. 표시할 때만 뺀다. */
function noQuotes(t) { return String(t == null ? "" : t)
  .replace(/[\u201c\u201d\u2018\u2019"'\u00ab\u00bb]/g, ""); }

/* 🔴 프레임 템플릿 **공용** 스크립트 — brand/templates/reel-frame.html(실물)과
   storyboard.html(미리보기)이 **같은 파일**을 읽는다.

   왜 파일로 갈랐나: 두 템플릿이 «같은 함수여야 한다»는 주석만 달고 각자 복사본을
   들고 있었고, 2026-08-21 에 실물에만 세 줄이 추가되면서 미리보기가 통째로 빈
   화면(`ReferenceError: fillsDown`)으로 나갔다. 주석은 규칙을 강제하지 못한다 —
   한 파일이면 갈라질 자리가 없다. 새 공용 함수는 전부 여기에 쓴다.
   경로는 양쪽 다 `../reel-frame.js` 다 (실물은 brand/$RUN/ 로 복사돼 깊이가 같다). */

/* 🔴 리스트 판 — F3 정보성 전용. 아래에서부터(또는 위에서부터) 채워지는 진행 바다.
     rank == cur → 지금(.now) · 이미 나온 항목 → .on · 아직 → 빈 칸
   채워지는 «방향»은 골격이 정한다(ADR-0021): rank 는 N→1(마지막에 1위가 페이오프),
   그 외는 1→N. 방향이 계약 S22 와 어긋나면 대본 순서와 화면이 갈린다.
   `full` = 마지막 rank 컷 뒤 — 항목 셋을 다 본 시청자에게 빈 판은 거짓말이다.

   🔴 판 글귀는 **두 줄까지** 받는다 (2026-08-22 사용자 대본).
   한 줄 15폭에 맞추려면 「앞에 시킨 것만 들렸어요」 같은 **요약**밖에 못 쓴다 —
   그런데 판이 실어야 하는 건 요약이 아니라 «무슨 일이 있었나»다
   (「"장화 신고 우산 가져와" → 장화만 기억했어요」). 그래서 조건과 결과를 갈라
   둘째 줄을 작고 흐리게 놓는다. `label` 에 `\n` 이 있으면 자동으로 두 줄이다. */
function buildListPanel(ranked, meta, cur, full, esc) {
  if (meta.format !== "F3" || !ranked.length) return "";
  var fillsDown = (meta.listKind || "list") !== "rank";
  return '<ul class="lst">' + ranked.map(function (it) {
    var cls = full ? ((fillsDown ? it.rank === ranked.length : it.rank === 1) ? "now" : "on")
                   : (it.rank === cur ? "now"
                      : (cur && (fillsDown ? it.rank < cur : it.rank > cur) ? "on" : ""));
    var body = "";
    if (cls) {
      var ln = String(it.label || "").split("\n");
      body = "<b>" + esc(ln[0]) + "</b>" +
             (ln[1] ? '<span class="l2">' + esc(ln[1]) + "</span>" : "");
    }
    return '<li class="' + cls + '"><span class="r">' + it.rank + ".</span>" +
           '<span class="tx">' + body + "</span></li>";
  }).join("") + "</ul>";
}

/* 🔴 고정 제목 — **두 템플릿의 유일한 원본** (2026-08-24 · ADR-0049).
   `meta.title` 을 `//` 로 가른다: 앞줄 = 상황(작고 금색) · 뒷줄 = 약속(크고 흰색).
   `//` 가 없으면 통째로 뒷줄이 된다 — 재고 편이 안 깨진다.

   🔴 왜 여기로 옮겼나: 영상 템플릿(`reel-frame.html`)만 두 줄로 고치고 승인 템플릿
   (`storyboard.html`)을 안 고쳐서, **승인 화면에 `//` 가 글자 그대로 찍혔다.**
   이 저장소가 아는 사고다 — 「미리보기가 실물에 없는 걸 보여줘서 1호가 잘못 통과했다」
   (storyboard.html 주석). 조립을 두 곳에 두면 반드시 갈린다. 한 곳만 둔다.

   🔴 `esc()` 를 **먼저** 걸고 나서 나눈다. 순서를 바꾸면 주입이 열린다. */
function buildTitle(m, esc) {
  if (!m || !m.title) return "";
  /* 🔴 `==강조==` 를 연다 (2026-08-24 사용자 «3가지는 강조되도록 주황색으로»).
     자막의 부분 개방(ADR-0034 ④)과 같은 표시·같은 색이고 바뀌는 건 **색 하나**다.
     `esc()` 를 **먼저** 걸고 나서 치환한다 — 순서를 바꾸면 주입이 열린다. */
  var t = esc(m.title).replace(/==([^=]+)==/g, "<em>$1</em>");
  /* 🔴 제목 속 따옴표는 **둥근 폰트로 갈아 끼운다** (2026-08-28 · ADR-0129).
     사용자 확정 제목(「"유치원 가기 싫어!"」)에 따옴표가 들어왔는데, Jua 의 따옴표는
     폭 17~48px 얇은 막대라 큰 글자 옆에서 «폰트가 깨진 것»으로 읽힌다(S68 실측).
     글자를 빼는 게 아니라 **그 글자만** Gowun Dodum(본문 폰트)으로 그린다 —
     짝은 “ ” 로 바꿔 여닫이가 보이게 한다. esc() 뒤라 주입은 안 열린다. */
  t = t.replace(/"([^"]*)"/g, "“$1”")
       .replace(/[“”]/g, '<span class="qg">$&</span>');
  var parts = t.split("//").map(function (x) { return x.trim(); })
               .filter(function (x) { return x; });
  var main = parts.pop();
  /* 🔴 앞줄이 **두 줄일 수 있다** (2026-08-27 · 배터리 커버). `//` 조각이 셋이면
     앞의 둘이 앞줄 두 줄이 된다. 본문 띠에서는 이런 일이 없다 — `S20` 이 «제목은
     두 줄»을 기계로 강제하므로 조각이 항상 둘이고, 그때 이 join 은 아무것도 안 한다.
     🔴 즉 **재고 편은 1픽셀도 안 움직인다.** 셋으로 쓸 수 있는 자리는 계약이 없는
     `meta.coverTitle`(커버 전용)뿐이다 — 커버는 피드에서 «정지 한 장»이라 본문 띠의
     높이 계약(399/481px)을 안 진다. */
  var lead = parts.length ? '<span class="lead">' + parts.join("<br>") + "</span>" : "";
  return '<div class="ttl">' + lead + '<span class="main">' + main + "</span></div>";
}

/* 🔴 연구 카드 조립기 — F3 정보성 전용 (ADR-0043). `meta.research` 하나에서 나온다.
   드라마(F1·F2·SC)에는 없다. 카드 컷은 리스트 판·보드를 그리지 않는다 — 판은
   «항목이 몇 개 남았나»를 세는 장치인데 연구 구간은 항목이 아니다.
   실물·미리보기가 **이 함수 하나**를 부른다(양쪽에 복사본을 두지 않는다). */

/* 🔴 연구 «티저» — 답이 들어갈 **빈 칸**을 첫 프레임부터 걸어둔다
   (2026-08-24 · ADR-0048 §3).

   왜 생겼나: ADR-0046 은 연구 카드를 **마지막 컷 1회**로 뒀다. 그래서 카드는
   끝까지 본 사람에게만 보인다 — 리텐션 장치가 아니라 상장이었다.
   표본에서 이걸 정확히 반대로 쓰는 편을 봤다(`DbJ_R50unyn` @benchmark_d ♡4,906):
   빈 슬롯 「1. / 2. / 3.」을 **첫 프레임부터** 걸어두고 3번을 39.9초 중 **36.0초
   (90.2%)** 에 준다. 컷 0개로 40초를 끄는 장치가 그것 하나다.
   근거: data/trends/2026-08-24-benchmark-4axis.md

   🔴 **스토리보드에 새 필드를 만들지 않는다.** `meta.research` 와 `rcard` 컷은 이미
   S60 이 요구한다 — 티저는 그 둘에서 **파생**한다. 새 필드를 두면 «적는 걸 잊어서
   조용히 빠지는» 자리가 하나 더 생긴다.

   🔴 값을 «?» 로 가린다. 이름과 트랙은 보이고 숫자만 없다 — 빈 화면은 궁금하지
   않지만 **답이 들어갈 칸이 보이는 화면**은 궁금하다. */
function buildResearchTeaser(R, esc) {
  if (!R) return "";
  /* 🔴 **질문 줄을 넣지 않는다** (2026-08-24 · ADR-0049). 제목 띠가 훅 크기로 커지면서
     질문은 거기서 걸린다 — 티저까지 물으면 같은 말이 두 번이고 화면을 두 번 뺏는다.
     레퍼런스(`DbJ_R50unyn`)도 판에는 **빈 슬롯만** 있고 질문은 제목이 한다.
     막대가 없으면(rows 형) 걸 빈 칸이 없으므로 티저 자체를 안 낸다 — 지어내지 않는다. */
  var bars = (R.bars || []).map(function (b) {
    return '<div class="tb"><span>' + esc(b.name) + "</span>" +
           '<em class="tk"></em><b>?</b></div>';
  }).join("");
  if (!bars) return "";
  return '<div class="tease">' + bars + "</div>";
}

/* 🔴 **인자 넷째·다섯째는 서로 다른 세션이 같은 날 같은 문제에 붙인 답이다** (2026-08-25).
   둘 다 「연구 카드가 정지 화면이다」를 풀지만 **다루는 데이터가 다르다**:
     `step` (ADR-0059 계열 · 먼저 심음) — `R.rows` 를 컷마다 한 행씩 켠다
     `fill` (ADR-0065)                  — `R.bars` 를 0.36초에 차오르게 한다
   카드는 `rows` 형이거나 `bars` 형이라 한 편에서 둘이 같이 도는 일이 없다.
   🔴 순서를 바꾸지 않는다 — `step` 이 먼저 머지됐고 부르는 쪽이 이미 넷째로 넘긴다
   (CLAUDE.md §커밋 위생 5 「먼저 심은 쪽을 살린다」). */
function buildResearchCard(R, esc, first, step, fill, teacher) {
  if (!R) return "";
  /* 🔴 라벨 키가 **둘로 갈려 있었다** (2026-08-27 사용자 「뭐가 168명이고 뭘 5년 했는지
     보드에 정보가 더 보여야 해」). 읽는 쪽은 `t.l` 인데 최근 세 편이 `t.k` 로 썼고,
     그래서 **숫자만 뜨고 라벨이 통째로 비어 있었다** — 「168명」이 무엇의 168명인지
     화면에 없었다. 터지지도 않고 게이트도 통과했다(CLAUDE.md §9 그 자리다).
     리더가 둘 다 받게 한다. 계약(check-storyboard S60-t)이 «라벨이 아예 없는» 칸을 막는다. */
  var tiles = (R.tiles || []).map(function (t) {
    var lab = (t.l != null && t.l !== "") ? t.l : (t.k != null ? t.k : "");
    return '<div class="tile"><b>' + esc(t.v) + "</b><i>" + esc(lab) + "</i></div>";
  }).join("");
  var task = R.task
    ? '<div class="task"><div class="chips"><div class="chip">' + esc(R.task.a || "") +
      '</div><div class="chip">' + esc(R.task.b || "") + '</div></div><div class="ar">→</div>' +
      "<p>" + esc(R.task.text || "").replace(/\*(.+?)\*/g, "<b>$1</b>").replace(/\n/g, "<br>") +
      "</p></div>"
    : "";
  /* 🔴 **막대가 차오른다** (2026-08-25 · ADR-0065). `fill` 은 0~1 이고 기본은 1 이다.
     왜: 연구 컷은 4~5초를 **한 장의 정지 화면**으로 버틴다 — 편에서 제일 안 움직이는
     자리다. 레퍼런스(@benchmark_v)는 그 시간을 사람의 미세한 움직임으로 메우는데
     우리에겐 그게 없다. 그래서 «답이 도착하는 순간»을 그림으로 만든다.
     🔴 장식이 아니라 **의미**다 — 막대가 차는 동안 숫자도 같이 올라간다. 숫자만 있고
     막대가 멈춰 있으면 둘이 다른 말을 한다.
     🔴 `val` 이 숫자로 안 읽히면 **건드리지 않는다**(「현장 관찰」 같은 값이 있다). */
  var _f = (typeof fill === "number" && fill >= 0 && fill < 1) ? fill : 1;
  var _scale = function (s) {
    var m = String(s == null ? "" : s).match(/^\s*(\d+(?:\.(\d+))?)/);
    if (!m || _f === 1) return s;
    var dec = m[2] ? m[2].length : 0;
    return String(s).replace(m[1], (parseFloat(m[1]) * _f).toFixed(dec));
  };
  var bars = (R.bars || []).map(function (b) {
    return '<div class="bar' + (b.tone === "mute" ? " mute" : "") + '"><div class="hd">' +
      '<span class="nm">' + esc(b.name) + " <i>" + esc(b.note || "") + "</i></span>" +
      '<span class="vl">' + esc(_scale(b.val)) + "</span></div>" +
      '<div class="track"><em style="width:' + ((Number(b.pct) || 0) * _f) + '%"></em></div></div>';
  }).join("");
  /* 🔴 연구 카드가 **컷마다 한 행씩 켜진다** (2026-08-25 · 울컥하는순간 편 사용자 반려
     「보드가 비워져 있잖아」 → 채운 뒤엔 「8.9초 동안 화면이 안 바뀐다」). 행을 한 번에 다
     그리면 연구 구간 내내 화면이 정지다 — 자막만 바뀐다. `step` 이 오면 그 수만큼만 켠다.
     🔴 `step` 이 없으면(undefined) **전부 켠다** — 기존 편은 동작이 안 바뀐다. */
  var _rows = R.rows || [];
  var _shown = (typeof step === "number" && step >= 0)
    ? Math.min(step + 1, _rows.length) : _rows.length;
  var rws = _rows.map(function (r, ri) {
    var _off = ri >= _shown;
    var _hi = _off ? false : (typeof step === "number" ? ri === _shown - 1 : r.hi);
    return '<div class="rw' + (_hi ? " hi" : "") + (_off ? " off" : "") + '"><div class="n">' + esc(noQuotes(r.n)) + '</div><div class="m">' +
      (r.items || []).map(function (it) {
        return "<i><span class=\"mk" + (it.ok ? "" : " no") + "\">" + (it.ok ? "O" : "X") +
               "</span>" + esc(noQuotes(it.t)) + "</i>";
      }).join("") + "</div></div>";
  }).join("");
  /* 🔴 **사다리(`steps`)** — 「단계가 순서대로 있다」를 보여주는 카드 (2026-08-26 사용자
     「연구 보드 사이징이 이상해 … 직관적으로 개선해」).
     `rows`(조건 → 결과 두 칸)로 사다리를 그렸더니 같은 세 항목이 행마다 반복돼
     4행 × 3줄 = **12줄**이 되고 카드 밖으로 넘쳤다. 표가 아니라 **계단**인 자료다.
     🔴 `rows`·`bars` 는 손대지 않는다 — 이미 나간 편 셋이 그 모양으로 서 있다.
     행 하나씩 켜기(`step`)는 `rows` 와 같은 규칙을 쓴다. */
  var _steps = R.steps || [];
  var _sshown = (typeof step === "number" && step >= 0)
    ? Math.min(step + 1, _steps.length) : _steps.length;
  var stp = _steps.map(function (s, si) {
    var _off = si >= _sshown;
    var _hi = _off ? false : (typeof step === "number" ? si === _sshown - 1 : s.hi);
    return '<div class="st' + (_hi ? " hi" : "") + (_off ? " off" : "") + '">' +
      '<span class="sn">' + (si + 1) + "</span>" +
      /* 🔴 **긴 칸은 글자를 한 단 줄인다** (2026-09-17 사용자 「연구 보드는 **글자를 더
         넣더라도** 가독성 좋게 이해 잘 되게 만들어」). 사다리 칸이 3.95cqw 고정이라
         22자쯤에서 카드가 넘쳤고(`check-card-fit` FITFAIL), 그래서 문장을 토막으로
         줄여 왔다 — 「더 긴 쪽은 75%」처럼 **무엇의 75%인지 없는 말**이 그렇게 나왔다.
         이제 길면 3.3cqw 로 내려 **한 줄을 더 받는다.** 짧은 칸은 그대로 크다. */
      '<span class="sl' + (String(s.t || "").length > 22 ? " lg" : "") + '">' + esc(s.t) + "</span>" +
      (s.tag ? '<span class="sg">' + esc(s.tag) + "</span>" : "") + "</div>";
  }).join("");
  if (stp) stp = '<div class="steps">' + stp + "</div>";

  /* 🔴 선생님은 카드와 **한 몸**으로 나간다 — 연구 컷에만 있고 다른 컷엔 없다.
     라벨(「연구 선생님」)은 **첫 연구 컷에만** 붙인다. 여섯 컷 내내 떠 있으면
     소개가 아니라 잡음이다. 호칭은 이 한 줄로 고정한다(brand/assets/character/README.md)
     — 편마다 바뀌면 같은 인물로 안 읽힌다.
     🔴 「이야기」가 아니라 「연구」다 (2026-08-25 · ADR-0063). 이 사람이 하는 일은
     이야기가 아니라 **남이 쓴 연구를 대신 읽어주는 것**이고, 바로 위 카드에 저널명과
     인용이 떠 있는데 라벨만 「이야기」라고 말하고 있었다.
     🔴 자격·경력·기관은 여전히 안 쓴다(「전문가·상담사·10년 경력」). 「선생님」은
     한국어의 존칭 호칭으로 남기고, 권위는 라벨이 아니라 **카드의 출처**가 든다. */
  /* 🔴 학술 지면의 문법 (2026-08-28 사용자 «지어내진 않더라도 더 연구처럼 보이게» ·
     ADR-0120): FIGURE 라벨과 REF. 표기는 «우리 지면의 번호 매김»이라 지어내는 값이
     아니다 — 수치·표본은 여전히 meta.research(EXTERNAL-FACTS 적재분)만 쓴다. */
  var fig = (bars || rws || stp) ? '<div class="fig"><span>FIGURE 1</span></div>' : "";
  return '<div class="rcard"><div class="rcin">' +
    /* 🔴 **연구 배지 — 전 편 고정** (2026-09-16 사용자 지시 「저게 실제 연구 결과라는 게
       보드상 보이게 연구 결과 마크도 달거나 해서 진짜 리서치 기반으로 말하는 것처럼 …
       연구 보드 자체는 규격에서 항상 보여야 해」).
       옛 판은 점 하나 + 저널명뿐이라 «카테고리 라벨»로 읽혔다 — 처음 보는 사람에게는
       그게 학술지 이름인지 우리가 붙인 말머리인지 구분이 안 된다. 그래서 **무엇인지를
       말로** 붙인다: 체크 마크 + 「동료심사 논문」 + 저널명·연도.
       🔴 지어내는 값이 아니다 — 다섯 편 전부 동료심사 학술지다(EXTERNAL-FACTS 적재분).
       `meta.research` 가 있는 편에만 카드가 서므로 배지도 그 편에만 선다. */
    '<div class="jr"><i class="bdg">' +
      '<svg viewBox="0 0 16 16" aria-hidden="true"><circle cx="8" cy="8" r="7"/>' +
      '<path d="M4.6 8.2l2.2 2.2 4.6-4.6"/></svg>동료심사 논문</i>' +
      '<b></b><span>' + esc(R.journal || "") + "</span></div>" +
    '<div class="q">' + esc(R.q || "").replace(/\n/g, "<br>") + "</div>" +
    /* 🔴 **타일에 «어디서 나온 숫자인지»를 붙인다** (2026-09-16 사용자 지시
       「참여 아이 뭐 저렇게 적힌 것도 다 연구에서 발췌한 건데 그게 장점인데, 우리는
       연구 기반으로 연구 선생님이 대사를 한다는 것, 그게 연구 보드에는 안 보여」).
       옛 판은 타일이 «우리가 적은 정보 카드»처럼 보였다 — 100명·5~10세가 논문에서
       뽑은 값인지 우리가 지어낸 값인지 화면이 말해 주지 않았다. 그게 우리 강점인데
       화면에서 사라져 있었다. 한 줄로 못박는다. */
    (tiles ? '<div class="tsrc">이 논문이 본 것</div><div class="tiles">' + tiles + "</div>" : "")
      + task + fig +
    '<div class="body">' + bars + rws + stp + "</div>" +
    '<div class="src"><span class="rl">REF.</span>' + esc(R.src || "").replace(/\n/g, "<br>") + "</div></div></div>" +
        /* 🔴 **3D 흉상으로 간다** (2026-08-25 사용자 확정 · ADR-0064).
       오전에 3D 를 끼웠다가 2D 로 되돌린 적이 있다. 되돌린 이유는 «화풍»이 아니라
       **그 3D 가 마음에 안 들어서**였다(사용자 정정). 다시 구우면서 세 가지를 고쳤다:
       ① 안경을 되살렸다 — 2D 원본엔 검은 뿔테가 있는데 3D 판에서 빠져 **인물이 갈려
          있었다**(3D 를 만들 때 규격 «글자»를 따랐고 실제 에셋은 안경을 쓰고 있었다)
       ② 표정을 데웠다 — 다문 입·각진 어깨 → 눈웃음·이가 살짝 보이는 미소·내린 어깨
       ③ 입 모션 2장을 3D 로 새로 만들었다(`3d/teacher-bust-m1|m2.png`)
       🔴 입 모션은 **오프라인에서 갈아끼운다** — 생성본 두 장을 그대로 쓰면 피부 톤이
          미세하게 달라 오려 붙인 사각형이 그대로 보인다(실측: 테두리 색차 45~67/765).
          그래서 «원본 + 입 부분만 깃털 블렌딩»으로 구워, **상자 밖 픽셀이 원본과 완전히
          같다.** 그러면 CSS 가 어떤 사각형을 오려도 이음매가 없다. 만드는 법은 ADR-0064. */
    /* 🔴 기본은 **원래(2D) 선생님**이다 (2026-08-25 사용자 «3d 말고 원래 선생님을 쓰자»).
   3D(ADR-0064)는 편이 meta.teacher:"3d" 로 고를 때만 쓴다 — 같은 날 승인된 두 결정이
   부딪혀서, 나중 지시를 기본으로 두고 앞 결정을 옵트인으로 남긴다. */
    /* 🔴 **«연구 선생님» 배지를 없앴다** (2026-09-11 사용자 「연구선생님이라는 배지는
       없애자」 · ADR-0362). 배지는 «이 사람이 누구인가»를 글자로 설명하는 장치인데,
       선생님이 **항상 나오면** 설명이 필요 없다 — 얼굴이 곧 배역이다. 오히려 라벨이
       매 편 같은 자리에 떠서 «우리가 붙인 딱지»로 읽혔다.
       🔴 `first` 인자는 남긴다 — 부르는 쪽 셋(템플릿·미리보기·입 모션)이 넘기고 있고,
       되살릴 때 세 자리를 다시 찾아야 하는 게 더 비싸다. */
    `<img class="tchr" src="../assets/character/${teacher === "3d" ? "3d/" : ""}teacher-bust.png" alt="">`;
}

/* 🔴 **판 없는 흉상 갈래** (2026-09-07 · ADR-0343 D5).
   되감기 포맷은 연구 «보드»를 안 쓴다(사용자 「재미없다」). 그런데 위 buildResearchCard 는
   `meta.research` 가 없으면 "" 을 돌려주므로, rcard 컷에 선생님이 통째로 안 붙고
   **정리 컷이 자막만 뜬 채** 나갔다(「그말이안나와」 첫 실물에서 작가가 잡았다).
   이 함수는 판 없이 **흉상 + 라벨**만 낸다 — 타일·과제·막대·출처는 하나도 없다.
   🔴 buildResearchCard 의 `if (!R) return ""` 는 **그대로 둔다.** 부르는 쪽(템플릿·미리보기)이
   R 유무로 가른다. 한 함수에 두 갈래를 넣으면 «판이 비어서 빈 것»과 «판 없는 갈래»가
   겉으로 같아져서, 연구 편에서 research 를 잃어버려도 조용히 흉상만 나간다(CLAUDE.md §9).
   🔴 흉상 자리는 CSS `.frame.rc.bust .tchr` 가 정한다 — 판이 없으니 연구 컷보다 크고
   자막에서 더 떨어져 선다. 입 모션 조각(`?tchr=`)도 같은 `bust` 클래스를 받아 같은 CSS 로
   그려지므로 자리가 어긋날 수 없다(입 모션 주석의 그 원칙 그대로). */
function buildBustCard(first, teacher) {
  return '<img class="tchr" src="../assets/character/' + (teacher === "3d" ? "3d/" : "") +
    'teacher-bust.png" alt="">';   /* 배지 없음 — 위 buildResearchCard 주석 */
}

/* 연구 카드가 상자를 넘으면 «잘리는 게 아니라 줄어든다» (2026-08-22 · ADR-0043).
   카드 아래는 자막 자리라 상자를 못 늘린다. 그래서 안쪽(.rcin)을 상자보다 크게
   눕히고 그만큼 scale 로 되돌린다 = 글자·여백·막대가 **같은 비율로** 작아진다.
   안 넘치면 k=1 이라 손대지 않는다 — 이미 통과한 판의 그림이 바뀌지 않는다. */
function fitCards(root) {
  (root || document).querySelectorAll(".rcard").forEach(function (card) {
    var inner = card.querySelector(".rcin");
    if (!inner) return;
    var k = 1;
    /* 🔴 **글자를 줄이기 «전»에 여백부터 조인다** (2026-09-21). 사장님이 판을 직접 쓰신
       뒤 사다리 가운데 칸이 «방법 설명»이 되어 글이 길어졌고(실측 62자), 축소만으로는
       0.60 하한에 부딪혀 **FITFAIL 8/8** 이 났다. 그런데 이 카드에는 아직 줄일 여백이
       남아 있었다 — 2026-08-26 에 5칸용으로 재 둔 밀도 표가 그것이다.
       순서가 중요하다: 여백을 먼저 조이면 **글자 크기를 지킨 채** 들어간다.
       글자부터 줄이면 사장님이 요구한 «가독성»을 먼저 깎는 셈이다.
       안 넘치는 편에는 안 붙는다 — 재고 편은 1픽셀도 안 움직인다. */
    if (inner.scrollHeight > inner.clientHeight + 1) {
      card.classList.add("dense");
      inner = card.querySelector(".rcin") || inner;
    }
    /* 넘치는 동안 2%씩 줄인다. .rcin 을 (100/k)% 로 눕히므로 clientHeight 도 같이
       늘어나고, 넘침 판정은 «내용 > 눕힌 높이» 하나로 계속 유효하다.
       하한 0.6 — 여기까지 줄여도 안 들어가면 축소가 아니라 대본이 문제다(S61). */
    for (var i = 0; i < 20 && inner.scrollHeight > inner.clientHeight + 1; i++) {
      k -= 0.02;
      inner.style.width = (100 / k) + "%";
      inner.style.height = (100 / k) + "%";
      inner.style.transform = "scale(" + k + ")";
    }
    if (k < 1) card.setAttribute("data-fit", k.toFixed(2));
    /* 🔴 하한까지 줄였는데도 안 들어가면 **말한다** (2026-09-02 · K84). 전에는
       조용히 나갔고, 넘친 출처가 자막에 덮인 채 픽셀 게이트까지 통과했다.
       render-reel-frames.sh 가 렌더 뒤 DOM 을 한 번 읽어 이 표시에서 죽는다. */
    if (inner.scrollHeight > inner.clientHeight + 1) card.setAttribute("data-fit-fail", "1");
  });
}

/* 🔴 제목 줄이 띠를 넘으면 «잘리는 게 아니라 줄어든다» (2026-08-28 · ADR-0129).
   사용자 확정 제목이 뒷줄 14~16자로 들어왔다 — 고정 11.05cqw 는 10자 상한의 값이라
   그대로 두면 줄바꿈·잘림이 난다. fitCards 와 같은 사상: 넘치는 동안만 줄이고,
   안 넘치면 1픽셀도 안 움직인다(재고 편 불변). 줄 단위로 재므로 앞줄·뒷줄이
   따로 줄어든다. 하한 50% — 그 밑은 «크고 흰 훅»이 아니다(S20 이 그 앞에서 막는다). */
function fitTitle(root) {
  /* 🔴 커버 인용(`.ql`)도 같은 저울로 준다 (2026-09-11 · ADR-0362). 인용은 «아이가 한
     말 그대로»라 길이를 우리가 못 줄인다 — 17.6cqw 는 5자 줄의 값이고, 「엄마는 동생만」
     같은 7자 줄은 그대로 두면 넘친다. 사용자 지시가 「길이 그대로 유지 · 무조건 2줄」이므로
     **글을 줄이는 대신 글자를 줄인다.** `.ql` 이 nowrap 이라 넘침이 줄바꿈으로 안 샌다. */
  (root || document).querySelectorAll(
    /* 🔴 `.ql`(커버 인용)은 **여기서 빠졌다** (2026-09-12) — 템플릿이 글자 수로 크기를
       계산한다. 측정으로 줄이려던 세 판이 전부 넘쳤고, 원인이 «재는 것 ≠ 찍히는 것»
       이라 같은 자로 한 번 더 재봐야 같은 답이 나온다(reel-frame.html `_qsz`). */
    ".ttl .lead, .ttl .main, .frame.c.series .promise").forEach(function (el) {
    var base = parseFloat(getComputedStyle(el).fontSize);
    if (!base) return;
    /* 🔴 인용 줄(`.ql`)은 `width:max-content` 라 자기 rect 가 곧 내용 폭이다 — 그래서
       **부모 상자**와 견준다. 앞줄·뒷줄(.lead/.main)은 상자 폭을 그대로 가지므로
       옛 `scrollWidth > clientWidth` 가 맞다. 한 자로 재려다 한쪽이 늘 0 으로 읽힌다. */
    /* `.ql`·시리즈 CTA 한 줄은 `width:max-content` 라 자기 rect 가 곧 내용 폭이다 */
    var qt = el.classList.contains("ql") || el.classList.contains("promise");
    var box = qt && el.parentElement ? el.parentElement.clientWidth : 0;
    var over = qt
      /* 🔴 여유 8px — 글꼴 힌팅·서브픽셀로 rect 가 실제보다 1~2px 작게 나오는 자리가
         있다. 커버는 한 번 잘리면 그리드에 그대로 나가므로 안쪽으로 민다. */
      ? function () { return el.getBoundingClientRect().width > box - 8; }
      : function () { return el.scrollWidth > el.clientWidth + 1; };
    var k = 1;
    for (var i = 0; i < 24 && over() && k > 0.50; i++) {
      k -= 0.03;
      el.style.fontSize = (base * k) + "px";
    }
    if (k < 1) el.setAttribute("data-fit", k.toFixed(2));
    /* 🔴 하한까지 줄였는데도 넘치면 **말한다** — fitCards 가 이미 배운 처방이다.
       조용히 넘치면 커버 글자가 잘린 채 그리드에 나간다(R11-21 이 뒤에서 잡지만,
       거기서 잡히면 렌더를 한 번 더 돌려야 한다). */
    if (over()) el.setAttribute("data-fit-fail", "1");
  });
}


/* 🔴 **자막 줄바꿈 — 결정은 여기 하나다** (2026-09-03 · ADR-0221).
   옮겨 온 이유가 이 파일 머리에 적힌 그 사고와 **같은 모양**이다: `brCap` 이
   `reel-frame.html`(실물)에만 있었고 `storyboard.html`(미리보기)은 `esc()` 만 쓰고
   줄바꿈을 브라우저에 맡겼다. 그래서 **사용자가 승인 화면에서 본 줄바꿈이 최종 영상과
   달랐다.** 실측(2026-09-03): 미리보기는 「엄마가 보면 내 놀이가 아니게 // 돼」로 한
   어절을 흘렸고, 같은 대사가 실물에서는 「엄마가 보면 // 내 놀이가 아니게 돼」였다.
   사용자가 잡은 것도 미리보기 쪽이다 — 「「돼」가 혼자 2번째 줄에 있잖아」.
   🔴 승인 화면이 산출물과 다르면 승인이 승인이 아니다 (make-reel 삽질방지 ⑦).

   🔴 CSS 로는 못 푼다. `text-wrap:balance` 는 길이만 맞추고 «어디서 끊는 게 말이 되나»를
   모른다 — 균형만 보면 「엄마가 보면 내 // 놀이가 아니게 돼」가 최적(6.7 대 7.7)인데
   관형사 「내」가 꾸밀 말을 잃는다. 한 번 넣었다 뺐다 — 그러면 한 결정에 기계가 둘이 된다. */

/* 가중 폭 — `check-storyboard.py` 의 `cap_width` 와 **같은 저울**이다(한글 1.0 · 공백 .35
   · 그 밖 .55). 저울이 갈리면 «한 줄/두 줄» 판정이 두 곳에서 어긋난다. */
function capW(str) {
  return Array.from(String(str)).reduce(function (w, ch) {
    return w + (/\s/.test(ch) ? .35 : /[가-힣]/.test(ch) ? 1 : .55);
  }, 0);
}

// 🔴 **13.5 → 11.6** (2026-10-01 · 속마음 6.0 → 7.0cqw · 사장님 「속마음을 더 키우자」).
//    글자가 커지면 한 줄에 들어가는 폭이 그만큼 좁아진다: 13.5 × (6.0 ÷ 7.0) = 11.57.
//    🔴 이 값을 안 옮기면 **두 줄로 꺾여야 할 문장이 한 줄로 서서 가로로 넘친다** —
//    픽셀 게이트 R11-2 가 뒤에서 잡지만, 그때는 렌더를 이미 한 번 돌린 뒤다.
var CAP_ONE_LINE_DEFAULT = 11.6;   /* 실측 — 13.5 는 한 줄, 14.7 은 두 줄 (reel-frame.css 머리) */
/* 🔴 대사 자막은 **27% 크다**(`.cap.said` 7.6cqw) → 한 줄 문턱도 그만큼 좁다.
   13.5 × 6.0/7.6 = **10.66** (2026-09-22 · 6.6cqw·12.27 에서 옮겼다).
   이 값과 CSS 의 7.6 은 **같이 움직인다** — 한쪽만 고치면 자막이 CSS 에게 꺾이거나
   (문턱이 높으면) 멀쩡한 한 줄이 두 줄이 된다(낮으면). */
var CAP_ONE_LINE_SAID = 9.64;
var CAP_ONE_LINE = CAP_ONE_LINE_DEFAULT;   /* 옛 이름 — 바깥에서 읽던 자리를 살려 둔다 */

/* 🔴 **의존명사 앞에서는 끊지 않는다** (2026-08-28 사용자 「"가르친 적" 이렇게 띄어쓰기가
   있긴 하지만 한 단어로 쓰이잖아」 · ADR-0129). 앞말 없이는 뜻이 없어 「가르친 // 적 없는」
   처럼 한 낱말이 찢어져 읽힌다. 축약형(게·걸·건)과 단위 의존명사까지 넣는다. */
var CAP_BOUND = /^(적|것|게|걸|건|거|수|때|줄|데|바|지|만큼|뿐|채|척|듯|리|법|터|나름|따름|권|개|명|살|번|장|마리|잔|병|칸|벌|켤레|가지|배|시간|분|초|년|달|주|일)(이|가|은|는|을|를|도|만|과|와|에|의|로|으로|에게|한테|께|까지|부터|보다|처럼|이나|나|라도|든|든지|씩)?[.,!?"”]*$/;

/* 🔴 **관형사 뒤에서도 끊지 않는다** (2026-09-03 · ADR-0221). 위 BOUND 의 **거울상**이
   빠져 있었다: BOUND 는 «뒷말이 앞말 없이는 못 선다»를 막고, 이건 «앞말이 뒷말 없이는
   못 선다»를 막는다. 관형사는 혼자 못 쓰고 반드시 체언을 꾸민다.
   🔴 한국어 관형사는 **닫힌 부류**라 목록이 안 늘어난다 — S73 이 데인 «어미 목록»(열린
   부류)과 다르다. 조사가 붙으면 관형사가 아니므로(「내가」·「그건」) 낱말 전체가 일치할
   때만 본다. */
var CAP_DET = /^(이|그|저|내|네|제|우리|저희|한|두|세|네|다섯|여섯|일곱|여덟|아홉|열|스무|몇|새|헌|첫|옛|온|온갖|모든|여러|각|별|딴|뭇|맨|갖은|오랜|무슨|어떤|웬|그런|이런|저런|아무|다른)$/;

/* 한 줄에 들어가면 그대로, 넘으면 **어절 경계 한 곳**에서만 끊는다. 계약이 폭 27 을
   막으므로 두 줄이 상한이다. TTS 는 `vo` 원문을 읽으니 무관하다.
   입력은 **이스케이프가 끝난 HTML** 이다(`<em>` 이 들어 있을 수 있다). */
/* 🔴 `one` — 한 줄 문턱을 **부르는 쪽이 줄 수 있다** (2026-09-21).
   대사 자막이 속마음보다 10% 커졌으므로(`reel-frame.css` `.cap.said`) 한 줄에
   들어가는 폭도 그만큼 좁다 — 문턱을 안 낮추면 대사 줄이 CSS 에게 제멋대로 꺾인다.
   그게 이 함수가 처음 생긴 이유다(「줄바꿈을 브라우저에서 뺏어온다」).
   안 주면 예전 값(13.5 · 속마음)이라 **재고 편은 1픽셀도 안 움직인다.** */
function brCap(str, one) {
  var CAP_ONE_LINE = (typeof one === "number" && one > 0) ? one : CAP_ONE_LINE_DEFAULT;
  /* 🔴 **글쓴이가 «//» 로 지정하면 그게 이긴다** (2026-09-03 · ADR-0246).
     제목은 예전부터 `//` 로 줄을 갈랐는데(`buildTitle`) **자막에는 그 손잡이가
     없었다.** 그래서 사용자가 「그래서 물 마시고//싶다고 했고」로 갈라 달라 해도
     둘 자리가 없었다.
     🔴 그리고 아래 자동 분기는 **폭이 13.5 를 넘을 때만** 돈다. 실측(컷2):
     「그래서 물 마시고 싶다고 했고」는 폭 13.40 이라 «한 줄에 들어간다»고 보고
     손을 뗐는데, 실제로는 넘쳐서 **CSS 가 제멋대로** 「…싶다고 / 했고」로 꺾었다.
     즉 문턱 아래에서는 아무도 안 고르는 자리가 있다 — `//` 가 그 자리를 메운다. */
  if (String(str).indexOf("//") >= 0) {
    var p = String(str).split("//").map(function (x) { return x.trim(); })
              .filter(function (x) { return x; });
    if (p.length > 1) return p.join("<br>");
  }
  if (capW(str) <= CAP_ONE_LINE || String(str).indexOf("<br>") >= 0) return str;
  var words = String(str).split(" "), best = null, i;
  for (i = 1; i < words.length; i++) {
    var a = words.slice(0, i).join(" "), b = words.slice(i).join(" ");
    var bonus = /["\u201d?!]$/.test(words[i - 1]) ? -1.2 : 0;   /* 구가 닫힌 자리 우대 */
    if (CAP_BOUND.test(words[i])) bonus += 100;                  /* 사실상 금지 */
    if (CAP_DET.test(words[i - 1])) bonus += 100;                /* 사실상 금지 */
    /* 🔴 반쪽이 한 줄 폭을 넘으면 CSS 가 그 반쪽을 또 꺾어 **3줄**이 된다
       (2026-08-25 실측 f-10-0 · 사용자 「3줄 나오는 구간 2줄로」). */
    var over = (capW(a) > CAP_ONE_LINE || capW(b) > CAP_ONE_LINE) ? 100 : 0;
    var score = Math.abs(capW(a) - capW(b)) + bonus + over;
    if (!best || score < best.score) best = { score: score, html: a + "<br>" + b };
  }
  return best ? best.html : str;
}
