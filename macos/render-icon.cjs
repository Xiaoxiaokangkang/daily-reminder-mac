// Optional artwork refresh. Regular builds use the checked-in ICNS.
const { chromium } = require('playwright')
const fs = require('node:fs')
const path = require('node:path')
const { execFileSync } = require('node:child_process')
const os = require('node:os')
const assets = path.join(__dirname, '..', 'assets')
const svg = fs.readFileSync(path.join(assets,'AppIcon.svg')).toString('base64')
async function render() {
  const folder = fs.mkdtempSync(path.join(os.tmpdir(),'paper-icon-'))
  const set = path.join(folder, 'AppIcon.iconset')
  fs.mkdirSync(set)
  const browser = await chromium.launch({channel:'chrome'})
  try {
    const page = await browser.newPage({viewport:{width:1024,height:1024}})
    await page.setContent(`<style>
      body{margin:0;display:grid;place-items:center;height:100vh}
      img{width:824px;height:824px;border-radius:23%;
          box-shadow:0 12px 20px #12312a30,0 2px 4px #122e2520}
    </style><img src="data:image/svg+xml;base64,${svg}">`)
    await page.evaluate(()=>document.images[0].decode())
    const master = path.join(assets,'AppIcon.png')
    await page.screenshot({path:master,omitBackground:true})
    for(const size of [16,32,128,256,512]) {
      for(const scale of [1,2]) {
        const file = path.join(set,`icon_${size}x${size}${scale===2?'@2x':''}.png`)
        if(size*scale===1024) fs.copyFileSync(master,file)
        else execFileSync('sips',['-Z',String(size*scale),master,'--out',file])
      }
    }
    execFileSync('iconutil',['-c','icns',set,'-o',path.join(assets,'AppIcon.icns')])
  } finally { await browser.close() }
}
render().catch(e=>{console.error(e);process.exitCode=1})
