// O mesmo teste do YouTube, no Chrome: separa um bloqueio do YouTube a esta máquina de um problema da Apple TV.
import { chromium } from 'playwright-core'
import { readFileSync } from 'node:fs'
const js = readFileSync(process.argv[2], 'utf8')
const b = await chromium.launch({ channel: 'chrome', args: ['--autoplay-policy=no-user-gesture-required'] })
for (const v of ['M7lc1UVf-VE', 'tfhwXKd1W_o', 'd_sQIBh01GQ']) {
  const p = await b.newPage()
  await p.goto('https://kfesta.vercel.app/tv'); await p.waitForTimeout(4000)
  await p.evaluate(js.replaceAll('VIDEO', v)); await p.waitForTimeout(20000)
  const quadro = p.frames().find(f => f.url().includes('/embed/'))
  console.log('CHROME', v, await p.evaluate('st()'), (await quadro?.evaluate(() => document.body.innerText).catch(() => ''))?.replace(/\n/g, ' / ').slice(0, 250))
  await p.close()
}
await b.close()
