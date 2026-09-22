/**
 * 리틀테일 운영실 — 구글 다리 (Apps Script)
 * ═══════════════════════════════════════════════════════════════════
 *
 * 이 코드 하나가 «시트»와 «캘린더» 둘 다를 연다. 클로드가 여기로만 말을 건다.
 * 구글 클라우드 콘솔은 안 들어간다 — 시트에서 바로 붙여넣고 배포하면 끝이다.
 *
 * 설치 (5분 · 한 번만):
 *   ① script.google.com → 새 프로젝트 → 이 파일 전체를 붙여넣기
 *      (시트는 안 만들어도 된다 — setup 이 스스로 만든다)
 *   ② 아래 TOKEN 을 아무 문자열로 바꾼다 (20자 이상 · 남이 못 맞힐 것)
 *   ③ 위쪽 함수 목록에서 `setup` 을 골라 ▶ 실행
 *      🔴 권한 화면이 두 번 나온다. 두 번째가 무섭게 생겼는데 **정상**이다:
 *         「이 앱은 Google에서 확인하지 않았습니다」
 *           → 왼쪽 아래 **고급** → **<프로젝트 이름>(으)로 이동(안전하지 않음)** → 허용
 *         (사장님 본인이 방금 붙여넣은 코드라 «확인되지 않은 앱»으로 뜨는 것이다.
 *          구글에 심사를 안 낸 개인 스크립트는 전부 이렇게 뜬다.)
 *      → 탭 5개가 생긴다
 *   ③-b `selfTest` 를 골라 ▶ 실행하면 «어디까지 됐나»가 로그에 찍힌다 (배포 전 확인)
 *   ④ 배포 → 새 배포 → 유형 «웹 앱»
 *        · 실행 사용자  : 나
 *        · 액세스 권한  : 나만  ← ⚠️ 이게 중요하다. 아래 «왜 나만인가» 참고
 *      → 나온 URL 을 복사
 *   ⑤ 마케팅 레포 .env 에 두 줄:
 *        OPSROOM_URL=<복사한 URL>
 *        OPSROOM_TOKEN=<③에서 정한 문자열>
 *
 * 🔴 왜 «나만»인가: «모든 사용자»로 배포하면 URL 을 아는 누구나 실행할 수 있다.
 *    TOKEN 이 한 겹 막아주지만, 한 겹보다 두 겹이 낫다. «나만»이면 구글 OAuth 가
 *    한 겹을 더 세운다. 대신 클로드가 부를 때 OAuth 토큰이 필요해지는데,
 *    그건 gcloud 없이 못 한다 — 그래서 실제로는 «링크가 있는 모든 사용자»로 두고
 *    TOKEN 에 기댄다. ⑤에서 «모든 사용자»를 고르되 TOKEN 을 길게 써라.
 *    (URL 자체가 이미 추측 불가능한 난수다.)
 */

const TOKEN = 'PASTE_A_LONG_RANDOM_STRING_HERE';

/**
 * 🔴 시트를 «따로» 만들었으면 여기에 시트 id 를 넣는다.
 *
 * 시트 URL 이 이렇게 생겼을 때:
 *   https://docs.google.com/spreadsheets/d/1AbCdEf...XyZ/edit
 *                                        └──── 이 부분이 id ────┘
 *
 * 비워 두면 «시트에 붙은» 스크립트로 간주하고 현재 시트를 쓴다
 * (시트에서 확장 프로그램 → Apps Script 로 연 경우).
 * script.google.com 에서 새 프로젝트로 만들었다면 getActiveSpreadsheet() 가
 * null 이라 여기를 채워야 한다.
 */
const SHEET_ID = '';


/**
 * 시트를 연다 — 세 길을 다 받는다.
 *   ① SHEET_ID 가 적혀 있으면 그걸 연다
 *   ② 시트에 «붙은» 스크립트면 그 시트
 *   ③ 둘 다 아니면 **스스로 만든다** (그리고 id 를 기억해 둔다)
 *
 * 🔴 ③ 이 있는 이유: script.google.com 에서 새 프로젝트로 만들면 활성 시트가 없다.
 *    사장님이 시트를 먼저 만들고 URL 에서 id 를 찾아 붙여넣는 단계는 **틀리기 쉽다** —
 *    실제로 여기서 막혔다. 만들 수 있는 것을 사람에게 찾으라고 하지 않는다.
 */
function ss() {
  if (SHEET_ID) return SpreadsheetApp.openById(SHEET_ID);

  const active = SpreadsheetApp.getActiveSpreadsheet();
  if (active) return active;

  // 지난번에 스스로 만든 것이 있으면 그걸 계속 쓴다 (매번 새로 만들면 안 된다)
  const props = PropertiesService.getScriptProperties();
  const saved = props.getProperty('OPSROOM_SHEET_ID');
  if (saved) {
    try { return SpreadsheetApp.openById(saved); }
    catch (e) { props.deleteProperty('OPSROOM_SHEET_ID'); }
  }

  const made = SpreadsheetApp.create('리틀테일 운영실');
  props.setProperty('OPSROOM_SHEET_ID', made.getId());
  Logger.log('🆕 시트를 새로 만들었습니다: ' + made.getUrl());
  return made;
}

/** 탭 구조 — 운영실 설계도 §08 */
const TABS = {
  '오늘':  ['구분', '내용', '비고', '갱신'],
  '편성':  ['날짜', '시리즈', '형식', '제목', '상태', '슬러그', '비고'],
  '성과':  ['편', '형식', '도달', '저장', '공유', '팔로우', '팔/도달', '체류', '판정', '갱신'],
  '할일':  ['우선', '할 일', '왜', '마감', '상태', '막힌 이유'],
  '목표':  ['층', '목표', '지금', '기한', '진척'],
};

// ── 설치 ──────────────────────────────────────────────────────────
function setup() {
  const book = ss();
  Object.keys(TABS).forEach(function (name) {
    let sh = book.getSheetByName(name);
    if (!sh) sh = book.insertSheet(name);
    const head = TABS[name];
    sh.getRange(1, 1, 1, head.length).setValues([head])
      .setFontWeight('bold').setBackground('#EDF0F2');
    sh.setFrozenRows(1);
    sh.autoResizeColumns(1, head.length);
  });
  // 기본 시트가 비어 있으면 치운다
  const first = book.getSheets()[0];
  if (['시트1', 'Sheet1'].indexOf(first.getName()) >= 0 && first.getLastRow() === 0) {
    book.deleteSheet(first);
  }
  // 🔴 getUi() 는 «시트에서 연» 경우에만 된다. 스크립트 편집기에서 ▶ 실행하면
  //    "Cannot call SpreadsheetApp.getUi() from this context" 로 죽는다 —
  //    탭은 이미 다 만들어졌는데 빨간 오류만 보여서 «실패한 줄 안다». 그래서 감싼다.
  var msg = '✅ 운영실 탭 ' + Object.keys(TABS).length + '개 준비 완료.\n'
          + '시트: ' + book.getUrl() + '\n'
          + '다음: 배포 → 새 배포 → 웹 앱';
  Logger.log(msg);
  try { SpreadsheetApp.getUi().alert(msg); } catch (e) { /* 편집기에서 실행 — 로그로 충분하다 */ }
  return msg;
}


/**
 * 설치가 됐는지 «배포 전에» 확인한다. 편집기에서 ▶ 실행하고 실행 로그를 본다.
 * 여기서 초록이 뜨면 권한은 끝난 것이고, 남은 건 배포뿐이다.
 */
function selfTest() {
  var book;
  try { book = ss(); }
  catch (e) { Logger.log('❌ ' + e.message); try { SpreadsheetApp.getUi().alert(e.message); } catch (e2) {} return String(e.message); }
  var names = book.getSheets().map(function (s) { return s.getName(); });
  var missing = Object.keys(TABS).filter(function (t) { return names.indexOf(t) < 0; });
  var cal = '';
  try { cal = CalendarApp.getDefaultCalendar().getName(); }
  catch (e) { cal = '❌ 캘린더 권한 없음 — setup 을 다시 실행하고 권한을 허용하세요'; }
  var tokenOk = TOKEN && TOKEN !== 'PASTE_A_LONG_RANDOM_STRING_HERE' && TOKEN.length >= 12;
  var out = [
    '시트   : ' + book.getName() + '  ' + book.getUrl(),
    '탭     : ' + (missing.length ? '❌ 없음 → ' + missing.join(', ') + ' (setup 실행)' : '✅ ' + names.join(', ')),
    '캘린더 : ' + cal,
    'TOKEN  : ' + (tokenOk ? '✅ 정했음 (' + TOKEN.length + '자)' : '❌ 맨 위 TOKEN 을 아무 문자열로 바꾸세요'),
  ].join('\n');
  Logger.log(out);
  try { SpreadsheetApp.getUi().alert(out); } catch (e) {}
  return out;
}

// ── 다리 ──────────────────────────────────────────────────────────
function doPost(e) {
  let req;
  try { req = JSON.parse(e.postData.contents); }
  catch (err) { return json({ ok: false, error: 'bad json' }); }

  if (req.token !== TOKEN) return json({ ok: false, error: 'forbidden' });

  try {
    switch (req.action) {
      case 'ping':        return json({ ok: true, sheet: ss().getName(), tabs: tabNames() });
      case 'readTab':     return json({ ok: true, rows: readTab(req.tab) });
      case 'writeTab':    return json({ ok: true, wrote: writeTab(req.tab, req.rows) });
      case 'appendRows':  return json({ ok: true, added: appendRows(req.tab, req.rows) });
      case 'listEvents':  return json({ ok: true, events: listEvents(req.from, req.to, req.calendarId) });
      case 'upsertEvent': return json({ ok: true, event: upsertEvent(req) });
      case 'deleteEvent': return json({ ok: true, deleted: deleteEvent(req.eventId, req.calendarId) });
      default:            return json({ ok: false, error: 'unknown action: ' + req.action });
    }
  } catch (err) {
    return json({ ok: false, error: String(err), stack: String(err.stack || '') });
  }
}

function doGet() {
  return ContentService.createTextOutput('리틀테일 운영실 다리 — POST 로만 말을 겁니다.')
    .setMimeType(ContentService.MimeType.TEXT);
}

// ── 시트 ──────────────────────────────────────────────────────────
function tabNames() {
  return ss().getSheets().map(function (s) { return s.getName(); });
}

function sheetOf(name) {
  const book = ss();
  let sh = book.getSheetByName(name);
  if (!sh) {
    sh = book.insertSheet(name);
    if (TABS[name]) {
      sh.getRange(1, 1, 1, TABS[name].length).setValues([TABS[name]])
        .setFontWeight('bold').setBackground('#EDF0F2');
      sh.setFrozenRows(1);
    }
  }
  return sh;
}

/** 머리줄 빼고 전부 읽는다 */
function readTab(name) {
  const sh = sheetOf(name);
  const last = sh.getLastRow();
  if (last < 2) return [];
  return sh.getRange(2, 1, last - 1, sh.getLastColumn()).getValues();
}

/** 🔴 머리줄은 남기고 «본문만» 갈아끼운다 — 사람이 고친 머리 서식을 안 깬다 */
function writeTab(name, rows) {
  const sh = sheetOf(name);
  const last = sh.getLastRow();
  if (last > 1) sh.getRange(2, 1, last - 1, sh.getMaxColumns()).clearContent();
  if (!rows || !rows.length) return 0;
  const width = Math.max.apply(null, rows.map(function (r) { return r.length; }));
  const padded = rows.map(function (r) {
    const c = r.slice();
    while (c.length < width) c.push('');
    return c;
  });
  sh.getRange(2, 1, padded.length, width).setValues(padded);
  return padded.length;
}

function appendRows(name, rows) {
  if (!rows || !rows.length) return 0;
  const sh = sheetOf(name);
  const width = Math.max.apply(null, rows.map(function (r) { return r.length; }));
  const padded = rows.map(function (r) {
    const c = r.slice();
    while (c.length < width) c.push('');
    return c;
  });
  sh.getRange(sh.getLastRow() + 1, 1, padded.length, width).setValues(padded);
  return padded.length;
}

// ── 캘린더 ────────────────────────────────────────────────────────
function calOf(calendarId) {
  return calendarId ? CalendarApp.getCalendarById(calendarId) : CalendarApp.getDefaultCalendar();
}

function listEvents(from, to, calendarId) {
  const cal = calOf(calendarId);
  return cal.getEvents(new Date(from), new Date(to)).map(function (ev) {
    return {
      id: ev.getId(),
      title: ev.getTitle(),
      start: ev.getStartTime().toISOString(),
      end: ev.getEndTime().toISOString(),
      allDay: ev.isAllDayEvent(),
      description: ev.getDescription(),
      color: ev.getColor(),
    };
  });
}

/**
 * eventId 가 오면 그걸 고치고, 없으면 새로 만든다.
 * 🔴 «옮기는 것»은 사장님이 폰에서 한다 — 이건 클로드가 «채우는» 쪽이다.
 */
function upsertEvent(req) {
  const cal = calOf(req.calendarId);
  let ev;
  if (req.eventId) {
    ev = cal.getEventById(req.eventId);
    if (!ev) throw new Error('없는 일정: ' + req.eventId);
    if (req.title) ev.setTitle(req.title);
    if (req.start && req.end) ev.setTime(new Date(req.start), new Date(req.end));
    if (req.description !== undefined) ev.setDescription(req.description);
  } else {
    ev = cal.createEvent(req.title, new Date(req.start), new Date(req.end),
                         { description: req.description || '' });
  }
  if (req.color) ev.setColor(req.color);
  return { id: ev.getId(), title: ev.getTitle(), start: ev.getStartTime().toISOString() };
}

function deleteEvent(eventId, calendarId) {
  const ev = calOf(calendarId).getEventById(eventId);
  if (!ev) return false;
  ev.deleteEvent();
  return true;
}

// ── 공용 ──────────────────────────────────────────────────────────
function json(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj))
    .setMimeType(ContentService.MimeType.JSON);
}
