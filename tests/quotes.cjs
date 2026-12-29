// T005 · 独立 Chrome 上下文，只操作临时配置。
const { chromium } = require('playwright')
const assert = require('node:assert/strict')
const { pathToFileURL } = require('node:url')
const path = require('node:path')

async function main() {
  const browser = await chromium.launch({channel:'chrome'})
  try {
    const page = await browser.newPage({timezoneId:'Asia/Shanghai',viewport:{width:320,height:720}})
    const errors = []
    page.on('pageerror', e=>errors.push(e.message))
    page.setDefaultTimeout(4000)
    const url = pathToFileURL(path.join(__dirname,'../desktop-sidebar.html')).href
    const clock = day => page.clock.setFixedTime(new Date('2026-12-'+String(day).padStart(2,'0')+'T12:00:00+08:00'))
    const quote = () => page.locator('#quoteText').textContent()
    const next = page.locator('#quoteRefresh')
    const prev = page.locator('#quotePrev')
    await clock(1)
    await page.goto(url)
    await page.evaluate(()=>{
      localStorage.setItem('quoteIdx_2026-12-01','42')
      localStorage.setItem('quoteChoice_v1_2026-12-01','99999')
    })
    await page.reload()
    const first = await quote()
    await next.click()
    const second = await quote()
    assert.notEqual(first,second)
    await page.reload()
    assert.equal(await quote(),second)
    await prev.press('Enter')
    assert.equal(await quote(),first)
    assert.equal(await page.evaluate(()=>localStorage.getItem('quoteIdx_2026-12-01')),'42')
    const cycle = await page.evaluate(()=>{
      const seen = []
      for(let i=0;i<QUOTES.length;i++){
        seen.push($('quoteText').textContent)
        if(document.documentElement.scrollWidth>innerWidth) throw Error('horizontal overflow')
        $('quoteRefresh').click()
      }
      return {seen,progress:$('quoteProgress').textContent}
    })
    assert.equal(new Set(cycle.seen).size,157)
    assert.equal(await quote(),first)
    assert.match(cycle.progress,/已看完一轮/)
    await prev.click()
    assert.equal(await quote(),cycle.seen.at(-1))
    await next.click()
    assert.equal(await quote(),first)
    const daily = new Set([first])
    for(let i=2;i<=31;i++){
      await clock(i)
      await page.evaluate(()=>window.dispatchEvent(new Event('focus')))
      daily.add(await quote())
      await next.click()
      const selected = await quote()
      await page.reload()
      assert.equal(await quote(),selected)
    }
    assert.equal(daily.size,31)
    await page.evaluate(()=>{
      Storage.prototype.setItem = ()=>{throw Error('denied')}
    })
    const before = await quote()
    await next.click()
    assert.notEqual(await quote(),before)
    assert.match(await page.locator('#quoteProgress').textContent(),/仅本次有效/)
    await page.evaluate(()=>{QUOTES.length=1;renderQuote()})
    assert.ok(await next.isDisabled() && await prev.isDisabled())
    assert.equal(await page.locator('#quoteProgress').textContent(),'仅有一句')
    await page.evaluate(()=>{QUOTES.length=0;renderQuote()})
    assert.equal(await quote(),'暂无可用语句')
    assert.deepEqual(errors,[])
    console.log('TC09/10 logic OK: 31 daily, 157 unique, reload, reverse, wrap, storage, small pools',browser.version())
  } finally { await browser.close() }
}
main().catch(e=>{console.error(e);process.exitCode=1})
