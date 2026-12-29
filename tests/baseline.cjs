// 接管时的逻辑检查。使用内存存储和最小 DOM，输出偏差，不接触浏览器数据。
const fs = require('node:fs'), vm = require('node:vm'), assert = require('node:assert/strict')
process.env.TZ = 'Asia/Shanghai'
const src = fs.readFileSync(process.argv[2] || __dirname+'/../desktop-sidebar.html','utf8').split('<script>')[1].split('</script>')[0]
class Element {
  dataset={}; focus(){} setAttribute(){} children=[]; classList={add:s=>this.className+=' '+s}
  set innerHTML(v){this.children=[]}
  append(...els){this.children.push(...els)}
  appendChild(el){this.append(el)}
  addEventListener(k,f){this[k]=f}
}
const store=new Map(), localStorage={get length(){return store.size},key:i=>[...store.keys()][i],getItem:k=>store.get(k)??null,setItem:(k,v)=>store.set(k,String(v)),removeItem:k=>store.delete(k)}
const fixed=Date.parse('2026-12-28T01:00:00+08:00')
class Clock extends Date {constructor(...a){super(...(a.length?a:[fixed]))} static now(){return fixed}}
function boot(){
  const els={}, document={addEventListener(){},createElement:()=>new Element(),getElementById:k=>els[k]??=new Element()}
  const inspect=vm.runInNewContext(src+'\n;({today:todayKey(),renderTasks,count:QUOTES.length,authors:new Set(QUOTES.map(q=>q.a)).size})',{Date:Clock,document,localStorage,window:{addEventListener(){}},setInterval(){}})
  return {...els,...inspect}
}
let p=boot()
console.log('quotes',p.count,p.authors,'local 2026-12-28 key',p.today)
p.nextMonth.onclick();assert.equal(p.calYear.textContent,'2027')
p.prevMonth.onclick();assert.equal(p.calMonth.textContent,'十二月')
p.taskInput.value='  ';p.taskAdd.onclick();assert.equal(p.taskCount.textContent,'0/0')
p.taskInput.value='测试';p.taskInput.keydown({key:'Enter'})
p.taskInput.value='测试二';p.taskAdd.onclick()
p.taskList.children[0].children[0].onchange()
const q=p.quoteText.textContent; p=boot()
assert.equal(p.quoteText.textContent,q);assert.equal(p.taskCount.textContent,'1/2')
p.taskList.children[0].children.at(-1).onclick();assert.equal(p.taskCount.textContent,'1/1')
console.log('basic checks passed')
store.clear();store.set('tasks_v2',JSON.stringify([{text:'旧任务',done:false,createdAt:'2026-12-18'}]))
p=boot();assert.equal(p.taskList.children[0].children[2].textContent,'↺')
p.taskList.children[0].children[0].onchange()
console.log('just completed expected 1/1 actual',p.taskCount.textContent)
assert.equal(p.today,'2026-12-28');assert.equal(p.taskCount.textContent,'1/1')
store.clear();store.set('tasks_v2','{'); p=boot(); p.taskInput.value='新任务';p.taskAdd.onclick()
console.log('damaged storage preserved?',store.get('tasks_v2')==='{')
assert.equal(store.has('tasks_v3'),false);assert.equal(p.warning.hidden,false)
