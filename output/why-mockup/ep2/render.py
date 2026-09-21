import asyncio, sys, pathlib
from playwright.async_api import async_playwright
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
  return { bhs: meas("'Black Han Sans',sans-serif", t) !== base,
           pre: meas("Pretendard,sans-serif", t) !== base,
           gae: meas("Gaegu,sans-serif", t) !== base };
}"""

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
        for i in range(1,10):
            await pg.locator(f'#c{i}').screenshot(path=str(HERE/'out'/f'{i:02d}.png'))
        print("✓ 9장")
        await b.close()
asyncio.run(main())
