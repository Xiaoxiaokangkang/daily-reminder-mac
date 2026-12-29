const fs = require('node:fs')
const path = require('node:path')
const assert = require('node:assert/strict')
const root = path.resolve(__dirname,'..')
const html = fs.readFileSync(path.join(root,'desktop-sidebar.html'),'utf8')
const lines = html.split('const QUOTES = [\n')[1].split('\n];')[0].split('\n')
const rows = lines.map(line=>JSON.parse(line.trim().replace(/,$/,''))).sort((a,b)=>a.id-b.id)
assert.equal(rows.length,157)
assert.equal(new Set(rows.map(x=>x.id)).size,rows.length)
assert.equal(new Set(rows.map(x=>x.t.trim())).size,rows.length)
const links = {
  45:'[《新生》A04](https://github.com/xiaolai/reborn/blob/master/A04.md)',
  46:'[《把时间当作朋友》第三章](https://github.com/xiaolai/time-as-a-friend/blob/master/Chapter3.md)',
  48:'[《把时间当作朋友》第二章](https://github.com/xiaolai/time-as-a-friend/blob/master/Chapter2.md)'
}
links[47]=links[46]
links[49]=links[45]
const content = [
  '# 每日一句 · 157 条选句','',
  '编号与应用一致，保留原编号以便查找。按项目选句记录，5 条附作者及原文链接，56 条为编辑改写，5 条为个人摘记，91 条出处待核。后三类不作为署名原文引用。','',
  '本页文字和应用内对应文案不在代码 MIT 许可范围内。','',
  '| 编号 | 选句 | 类型或来源 |','| ---: | --- | --- |',
  ...rows.map(({id,t,a})=>{
    assert(Number.isInteger(id) && !t.includes('<'))
    assert(links[id] ? a==='李笑来' : ['编辑改写','个人摘记','出处待核'].includes(a))
    const label = links[id] ? a+' · '+links[id] : a
    return '| '+id+' | '+t.replaceAll('|','&#124;').replaceAll('\n','<br>')+' | '+label+' |'
  }), ''
].join('\n')
const file=path.join(root,'QUOTES.md')
if(process.argv.includes('--write')) fs.writeFileSync(file,content)
assert.equal(fs.readFileSync(file,'utf8'),content)
console.log('Verified collection:',rows.length)
