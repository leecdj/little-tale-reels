"""사용: python3 render_cards.py ep04   → ep04/out/01.png ~ 10.png"""
import asyncio, os, sys, re
from playwright.async_api import async_playwright
ep = sys.argv[1]; base = os.path.abspath(ep); html = os.path.join(base, 'cards.html')
n = len(re.findall(r'<section class="card', open(html, encoding='utf-8').read()))
os.makedirs(f'{base}/out', exist_ok=True)
async def main():
    async with async_playwright() as p:
        b = await p.chromium.launch(); pg = await b.new_page(viewport={'width': 1080, 'height': 1350})
        await pg.goto('file://' + html); await pg.evaluate('document.fonts.ready'); await pg.wait_for_timeout(800)
        for i in range(1, n + 1):
            await pg.locator(f'#c{i}').screenshot(path=f'{base}/out/{i:02d}.png')
        await b.close()
asyncio.run(main()); print(n, 'cards ->', base + '/out')
