import asyncio, json, os, subprocess, sys
from playwright.async_api import async_playwright

# 🔴 이 맥에는 playwright 번들 브라우저가 깔려 있지 않다(`playwright install` 미실행).
#    시스템 크롬으로 떨어뜨린다 — 카드 렌더러(`output/why-mockup/ep*/render.py`)와 같은 처리다.
async def _launch(p):
    try:    return await p.chromium.launch()
    except Exception: return await p.chromium.launch(channel="chrome")
FPS = 30
SPEED = 0.9          # 0.9배속 (타임라인 1초 = 영상 1.11초)
HERE = os.path.dirname(os.path.abspath(__file__))

async def stills(ep, times):
    async with async_playwright() as p:
        b = await _launch(p); pg = await b.new_page(viewport={'width': 1080, 'height': 1920})
        await pg.goto(f'file://{HERE}/ep{ep}.html'); await pg.evaluate('() => document.fonts.ready'); await pg.wait_for_timeout(600)
        for t in times:
            await pg.evaluate(f'setTime({t})'); await pg.screenshot(path=f'{HERE}/out/ep{ep}_t{t:05.2f}.png')
        await b.close()

async def video(ep, T):
    n = int(T / SPEED * FPS); out = f'{HERE}/out/WHY{ep:02d}_silent.mp4'
    ff = subprocess.Popen(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'image2pipe', '-framerate', str(FPS), '-i', '-',
        '-c:v', 'libx264', '-preset', 'medium', '-crf', '18', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', out], stdin=subprocess.PIPE)
    async with async_playwright() as p:
        b = await _launch(p); pg = await b.new_page(viewport={'width': 1080, 'height': 1920})
        await pg.goto(f'file://{HERE}/ep{ep}.html'); await pg.evaluate('() => document.fonts.ready'); await pg.wait_for_timeout(600)
        for i in range(n):
            await pg.evaluate(f'setTime({i / FPS * SPEED:.4f})'); ff.stdin.write(await pg.screenshot(type='jpeg', quality=92))
        await b.close()
    ff.stdin.close(); ff.wait(); print('done', out)

if __name__ == '__main__':
    os.makedirs(f'{HERE}/out', exist_ok=True)
    mode, ep = sys.argv[1], int(sys.argv[2])
    if mode == 'stills': asyncio.run(stills(ep, [float(x) for x in sys.argv[3:]]))
    else: asyncio.run(video(ep, json.load(open(f'{HERE}/meta.json'))[str(ep)]))
