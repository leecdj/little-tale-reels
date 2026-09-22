import asyncio, sys, pathlib
from playwright.async_api import async_playwright
from PIL import Image
HERE = pathlib.Path(__file__).parent

# 🔴 폰트 판정은 document.fonts.check 로 하지 않는다 (2026-09-21).
#    한글 웹폰트는 서브셋이 100개 넘게 쪼개져 있어서, 텍스트를 줘도 «그 글자가 든
#    서브셋 하나»만 로드되면 check 는 false 를 돌려준다 — Gaegu 가 멀쩡히 붙었는데
#    「안 붙었다」고 굽기를 막았다. 자는 «폴백과 폭이 다른가»다.
PROBE = """() => {
  const meas = (fam, txt) => { const s=document.createElement('span');
    s.style.cssText='position:absolute;left:-9999px;font-size:100px;white-space:nowrap;font-family:'+fam;
    s.textContent=txt; document.body.appendChild(s); const w=s.offsetWidth; s.remove(); return w; };
  const t='많이 운 아이가';
  const base = meas('sans-serif', t);
  // 🔴 안 쓰는 폰트는 검사하지 않는다 — 2026-09-22 에 손글씨(.hand)를 안 쓰는 회차에서
  //    Gaegu 가 «안 붙었다»고 굽기를 막았다. 선언돼 있어도 쓰이지 않으면 브라우저가
  //    받지 않는다. 자는 「이 문서가 그 폰트를 쓰는가」여야 한다.
  const usesHand = !!document.querySelector('.hand');
  const r = { bhs: meas("'Black Han Sans',sans-serif", t) !== base,
              pre: meas("P,Pretendard,sans-serif", t) !== base };
  if (usesHand) r.gae = meas("Gaegu,sans-serif", t) !== base;
  return r;
}"""

# 🔴 locator.screenshot 으로 찍지 않는다 (2026-09-21 · 3화 3장 사고).
#    요소를 뷰포트로 «스크롤»한 뒤 찍는데, 카드 높이(1350)가 뷰포트와 같아 경계 타일의
#    합성이 안 끝난 채 찍혔다 — 카드 한복판에 body 배경(#555)이 띠로 들어갔다.
#    그래서 «그 장만 남기고 나머지를 숨긴 뒤» 스크롤 0 에서 페이지를 찍는다.
ONLY = """(n) => {
  document.querySelectorAll('section.card').forEach((s,j)=>{ s.style.display = (j===n-1)?'block':'none'; });
  window.scrollTo(0,0);
}"""

def bad_gray(path, tol=8, limit=0.005):
    """body 배경(#555)이 카드 안에 찍혔으면 그 장은 실패다."""
    im = Image.open(path).convert("RGB")
    px = im.load(); w, h = im.size; hit = 0
    for y in range(0, h, 7):
        for x in range(0, w, 7):
            r, g, b = px[x, y]
            if abs(r-85) <= tol and abs(g-85) <= tol and abs(b-85) <= tol: hit += 1
    return hit / ((h//7+1) * (w//7+1)) > limit

async def main():
    async with async_playwright() as p:
        try:    b = await p.chromium.launch()
        except Exception: b = await p.chromium.launch(channel="chrome")
        pg = await b.new_page(viewport={'width':1080,'height':1350}, device_scale_factor=1)
        await pg.goto((HERE/'cards.html').as_uri())
        await pg.evaluate("() => document.fonts.ready")     # 🔴 await 한다 — 원본은 프라미스를 안 기다렸다
        await pg.wait_for_timeout(2500)
        ok = await pg.evaluate(PROBE)
        print("폰트:", ok)
        if not all(ok.values()):
            print("🔴 폰트가 안 붙었습니다 — 굽지 않습니다"); await b.close(); sys.exit(1)
        (HERE/'out').mkdir(exist_ok=True)
        n_cards = await pg.evaluate("() => document.querySelectorAll('section.card').length")
        bad = []
        for i in range(1, n_cards + 1):
            dest = HERE/'out'/f'{i:02d}.png'
            for attempt in range(3):
                await pg.evaluate(ONLY, i)
                await pg.wait_for_timeout(180)
                await pg.screenshot(path=str(dest), clip={'x':0,'y':0,'width':1080,'height':1350})
                if not bad_gray(dest): break
                print(f"  ⟳ {i:02d} 다시 (합성 덜 됨)")
            else:
                bad.append(i)
        print(f"✓ {n_cards}장" if not bad else f"🔴 {bad} 장이 계속 깨집니다")
        await b.close()
        if bad: sys.exit(1)
asyncio.run(main())
