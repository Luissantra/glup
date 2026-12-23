// Dibuja scene.html fotograma a fotograma y lo guarda en docs/v3/como-se-usa.mp4.
// Uso, desde la raíz del repo: node scripts/landing-video/render.mjs [segundos sueltos para ver, p. ej. 3 7.5]
// Necesita Google Chrome y ffmpeg. La escena se puede ver en vivo sirviendo la raíz y abriendo /scripts/landing-video/scene.html.
import { spawn, execFileSync } from 'node:child_process'
import { createServer } from 'node:http'
import { mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { extname, join, normalize } from 'node:path'

const stills = process.argv.slice(2).map(Number), root = process.cwd(), tmp = mkdtempSync(join(tmpdir(), 'landing-video-')), WORKERS = 4
const types = { '.html': 'text/html', '.png': 'image/png' }
const server = createServer((req, res) => {
  try {
    const file = join(root, normalize(new URL(req.url, 'http://x').pathname))
    const body = readFileSync(file)
    res.writeHead(200, { 'content-type': types[extname(file)] ?? 'application/octet-stream' }).end(body)
  } catch { res.writeHead(404).end() }
}).listen(0, '127.0.0.1')
await new Promise(r => server.once('listening', r))

// Un Chrome por trabajador: las pestañas en segundo plano no se dibujan.
const chromes = []
async function open() {
  const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${join(tmp, `profile${chromes.length}`)}`, '--hide-scrollbars', '--no-first-run'], { stdio: ['ignore', 'ignore', 'pipe'] })
  chromes.push(chrome)
  const port = await new Promise(r => chrome.stderr.on('data', d => { const m = /ws:\/\/127\.0\.0\.1:(\d+)/.exec(d); if (m) r(m[1]) }))
  const { webSocketDebuggerUrl } = await (await fetch(`http://127.0.0.1:${port}/json/new?about:blank`, { method: 'PUT' })).json()
  const ws = new WebSocket(webSocketDebuggerUrl), waiting = new Map(); let id = 0
  await new Promise(r => { ws.onopen = r })
  ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id) { waiting.get(m.id)(m); waiting.delete(m.id) } }
  const send = (method, params = {}) => new Promise((ok, fail) => { waiting.set(++id, m => m.error || m.result.exceptionDetails ? fail(new Error(JSON.stringify(m.error ?? m.result.exceptionDetails))) : ok(m.result)); ws.send(JSON.stringify({ id, method, params })) })
  const run = expression => send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true }).then(r => r.result.value)
  await send('Emulation.setDeviceMetricsOverride', { width: 1920, height: 1080, deviceScaleFactor: 1, mobile: false })
  await send('Page.navigate', { url: `http://127.0.0.1:${server.address().port}/scripts/landing-video/scene.html#render` })
  for (let i = 0; !(await run('!!window.frameCount').catch(() => false)); i++) { if (i > 150) throw new Error('La escena no carga'); await new Promise(r => setTimeout(r, 100)) }
  return { run, shot: async (n, file) => { await run(`seek(${n})`); writeFileSync(file, Buffer.from((await send('Page.captureScreenshot', { format: 'jpeg', quality: 95 })).data, 'base64')) } }
}

try {
  if (stills.length) {
    const page = await open(), out = join(root, 'build/landing-video'); mkdirSync(out, { recursive: true })
    for (const s of stills.sort((a, b) => a - b)) await page.shot(Math.round(s * 60), join(out, `${s}.jpg`))
    console.log(out)
  } else {
    const pages = await Promise.all(Array.from({ length: WORKERS }, open)), total = await pages[0].run('window.frameCount'), part = Math.ceil(total / WORKERS)
    await Promise.all(pages.map(async (page, w) => { for (let n = w * part; n < Math.min((w + 1) * part, total); n++) await page.shot(n, join(tmp, `${String(n).padStart(5, '0')}.jpg`)) }))
    const ffmpeg = (...args) => execFileSync('ffmpeg', ['-y', '-loglevel', 'error', ...args])
    ffmpeg('-framerate', '60', '-i', join(tmp, '%05d.jpg'), '-c:v', 'libx264', '-preset', 'slow', '-crf', '22', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', 'docs/v3/como-se-usa.mp4')
    ffmpeg('-i', join(tmp, `${String(Math.round(2.9 * 60)).padStart(5, '0')}.jpg`), '-q:v', '4', 'docs/v3/como-se-usa.jpg')
  }
} finally {
  server.close(); await Promise.all(chromes.map(c => new Promise(r => { c.once('exit', r); c.kill() }))); rmSync(tmp, { recursive: true, force: true, maxRetries: 5 })
}
process.exit()
