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

/* 🔴 연구 카드 조립기 — F3 정보성 전용 (ADR-0043). `meta.research` 하나에서 나온다.
   드라마(F1·F2·SC)에는 없다. 카드 컷은 리스트 판·보드를 그리지 않는다 — 판은
   «항목이 몇 개 남았나»를 세는 장치인데 연구 구간은 항목이 아니다.
   실물·미리보기가 **이 함수 하나**를 부른다(양쪽에 복사본을 두지 않는다). */
function buildResearchCard(R, esc, first, step) {
  if (!R) return "";
  var tiles = (R.tiles || []).map(function (t) {
    return '<div class="tile"><b>' + esc(t.v) + "</b><i>" + esc(t.l) + "</i></div>";
  }).join("");
  var task = R.task
    ? '<div class="task"><div class="chips"><div class="chip">' + esc(R.task.a || "") +
      '</div><div class="chip">' + esc(R.task.b || "") + '</div></div><div class="ar">→</div>' +
      "<p>" + esc(R.task.text || "").replace(/\*(.+?)\*/g, "<b>$1</b>").replace(/\n/g, "<br>") +
      "</p></div>"
    : "";
  var bars = (R.bars || []).map(function (b) {
    return '<div class="bar' + (b.tone === "mute" ? " mute" : "") + '"><div class="hd">' +
      '<span class="nm">' + esc(b.name) + " <i>" + esc(b.note || "") + "</i></span>" +
      '<span class="vl">' + esc(b.val) + "</span></div>" +
      '<div class="track"><em style="width:' + (Number(b.pct) || 0) + '%"></em></div></div>';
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
    return '<div class="rw' + (_hi ? " hi" : "") + (_off ? " off" : "") + '"><div class="n">' + esc(r.n) + '</div><div class="m">' +
      (r.items || []).map(function (it) {
        return "<i><span class=\"mk" + (it.ok ? "" : " no") + "\">" + (it.ok ? "O" : "X") +
               "</span>" + esc(it.t) + "</i>";
      }).join("") + "</div></div>";
  }).join("");
  /* 🔴 선생님은 카드와 **한 몸**으로 나간다 — 연구 컷에만 있고 다른 컷엔 없다.
     라벨(「이야기 선생님」)은 **첫 연구 컷에만** 붙인다. 여섯 컷 내내 떠 있으면
     소개가 아니라 잡음이다. 호칭은 이 한 줄로 고정한다(brand/assets/character/README.md)
     — 편마다 바뀌면 같은 인물로 안 읽히고, 자격(전문가·상담사)은 쓰지 않는다. */
  return '<div class="rcard"><div class="rcin">' +
    '<div class="jr"><b></b><span>' + esc(R.journal || "") + "</span></div>" +
    '<div class="q">' + esc(R.q || "").replace(/\n/g, "<br>") + "</div>" +
    (tiles ? '<div class="tiles">' + tiles + "</div>" : "") + task +
    '<div class="body">' + bars + rws + "</div>" +
    '<div class="src">' + esc(R.src || "").replace(/\n/g, "<br>") + "</div></div></div>" +
    '<img class="tchr" src="../assets/character/teacher-bust.png" alt="">' +
    (first ? '<div class="tlab">이야기 선생님</div>' : "");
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
  });
}
