// T007：在 Chromium 临时上下文中验证。仅写入虚构样本，不连接用户配置。
const { chromium } = require('playwright')
const assert = require('node:assert/strict')
const { pathToFileURL } = require('node:url')
const path = require('node:path')

async function main() {
  const browser = await chromium.launch({ channel: 'chrome' })
  try {
    const page = await browser.newPage({ viewport: { width: 420, height: 760 }, timezoneId: 'Asia/Shanghai' })
    const errors = []
    page.on('pageerror', e => errors.push(e.message))
    await page.clock.setFixedTime(new Date('2026-12-28T12:00:00+08:00'))
    await page.goto(pathToFileURL(path.resolve(__dirname, '../desktop-sidebar.html')).href)
    const el = selector => page.locator(selector)
    const count = async value => assert.equal(await el('#taskCount').textContent(), value)
    await count('0/0')
    assert.equal(await el('.day').count(), 42)
    assert.equal(await el('.today').textContent(), '28')
    const prompt = el('#planPrompt')
    assert.equal((await prompt.textContent()).replace(/\s/g,''),'写计划前，问自己：值得做吗？能开始吗？怎么算完成？')
    assert.ok(await prompt.isVisible())
    for (const day of ['27','29','28']) {
      await el('[data-date="2026-12-'+day+'"]').click()
      assert.equal(await prompt.isVisible(),day !== '27')
    }
    await el('#nextMonth').click()
    assert.equal(await el('#calYear').textContent(), '2027')
    await el('#prevMonth').click()
    await el('#taskInput').fill('示例')
    await el('#taskInput').press('Enter')
    await el('#taskInput').fill('示例二')
    await el('#taskAdd').click()
    const box = el('.task-item input[aria-label="示例"]')
    await box.check()
    await page.reload()
    await count('1/2')
    await box.uncheck()
    await count('0/2')
    await el('.task-item').first().hover()
    await el('.remove').first().click()
    await count('0/1')
    await el('#quoteRefresh').click()
    assert.ok(await el('#quoteText').textContent())
    await page.evaluate(() => {
      const rows = ['写完课程开场白','整理上周的课堂反馈','给演示视频加字幕','确认明天的场地','测试投影和麦克风']
      localStorage.setItem('tasks_v3', JSON.stringify(rows.map((text,i) => ({
        text, completedDay:i>2?'2026-12-28':null, ended:null,versions:[],plan:i===1?'2026-12-27':'2026-12-28'
      }))))
      renderTasks()
      document.querySelector('#quoteText').innerText = '把今天的一小步走稳，\n明天就有了新的起点。'
      document.querySelector('#quoteAuthor').textContent = '—— 示例文案'
    })
    await count('2/5')
    assert.equal(await el('.carry-badge').count(), 1)
    const card = el('.widget')
    const {width,height} = await card.boundingBox()
    assert.deepEqual([width,height],[320,664])
    await page.mouse.move(0, 0)
    if (process.env.PAPER_PREVIEW) await card.screenshot({path:process.env.PAPER_PREVIEW})
    await page.setViewportSize({width:280,height:480})
    await page.evaluate(() => {
      localStorage.setItem('tasks_v3',JSON.stringify(Array.from({length:25},()=>({
        text:'X'.repeat(60),completedDay:null,ended:null,versions:[],plan:'2026-12-28'
      }))))
      renderTasks()
      document.querySelector('#quoteText').textContent='长文样本'.repeat(30)
    })
    await count('0/25')
    assert.ok((await card.boundingBox()).height > 664)
    assert.ok(await page.evaluate(() => [document.documentElement, ...document.querySelectorAll('.widget,.task-list,.quote')].every(e => e.scrollWidth <= e.clientWidth)))
    assert.ok(await el('.task-list').evaluate(e => e.scrollHeight > e.clientHeight))
    await el('.task-item input').last().check()
    await count('1/25')
    assert.deepEqual(errors,[])
    console.log('TC13 passed',browser.version(),width,height)
  } finally { await browser.close() }
}
main().catch(e => {console.error(e);process.exitCode=1})
