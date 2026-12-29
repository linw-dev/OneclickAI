"use strict";
(() => {
  const el = id => document.getElementById(id)
  const db = JSON.parse(el("bench").textContent)
  const labels = {
    core:["Swift 库","Swift libraries"],pipe:["CLI 管道","CLI pipe"],file:["CLI 文件重定向","CLI file redirect"],
    stream:["本地解码","Local decoder"],replace:["旧工作台换稿","Legacy import"],preview:["旧工作台预览","Legacy preview"]
  }
  const names = {
    front:["开头改字","Edit near start"],quarter:["四分之一处改字","Edit one quarter in"],
    middle:["中间改字","Edit in middle"],tail:["末尾改字","Edit near end"],
    selected:["旧预览有选区，末尾改字","Edit near end, selection in previous result"],selected_middle:["旧预览有选区，中间改字","Edit in middle, selection in previous result"],
    switch_short:["更换字体，换成短稿","Change font and import short text"],same_short:["保留字体，换成短稿","Keep font and import short text"],
    switch_equal:["更换字体，换成等长稿","Change font and import text of the same length"],
    join_cjk:["合并中文断行","Join Chinese lines"],join_mixed:["合并中英文断行","Join bilingual lines"],
    join_varied_zh:["中文段落，八种分隔符","Chinese text, eight line endings"],
    join_numbered:["整理 4 万条编号笔记","Join 40,000 numbered notes"],join_chinese_list:["保留顿号编号","Keep Chinese list markers"],
    join_mixed_digits:["保留混合数字编号","Keep mixed-digit list markers"],
    clean_unique:["清理空白后去重","Clean spaces, then deduplicate"],
    clean_mixed_ready:["已整理的双语空白","Already spaced bilingual text"],
    clean_wide:["清理全角空白","Collapse full-width spaces"],clean_paste:["清理粘贴的空白","Normalize pasted text"],
    clean_short:["清理短句空白","Clean a short sentence"],clean_cjk_ready:["已整理的中文空白","Already spaced Chinese text"],
    unique_500k:["50 万行全不相同","500,000 distinct lines"],unique_repeated_500k:["50 万行重复区块","500,000 lines in repeated blocks"],
    unique_shuffled_500k:["50 万行乱序重复","500,000 lines in shuffled blocks"],
    check_64mib:["64 MiB 去重预检","64 MiB deduplication check"],
    sentence:["单句对比","Compare one sentence"],review_sparse:["分散的改动","Scattered edits"],
    review_cjk:["中文长稿","Long Chinese draft"],review_equal_copy:["内容相同","Identical content"],
    review_changed_tail:["结尾时间","Time near the end"],notes_head:["笔记开头","Start of notes"],notes_middle:["笔记中段","Middle of notes"],
    notes_tail:["笔记结尾","End of notes"],notes_both_ends:["笔记首尾","Both ends of notes"],
    review_fields:["时间、金额与链接","Time, price and link"],review_distant_fields:["间隔很远的三个字段","Three distant fields"],
    review_repeated_words:["有重复用词的修改","Edits with repeated words"],
    review_link_short:["短链接","Short link"],review_link_long:["超长链接压力样本","Very long link stress case"],
    review_link_long_mixed:["超长链接，末段含中文","Chinese near the end of a long path"],
    review_link_unicode_host:["短链接，中文域名","Short link with a Chinese domain"],
    review_link_unicode_start:["超长链接，首段含中文","Long path starting in Chinese"],
    review_link_escaped:["超长链接，含 %20","Long path with %20 escapes"],
    review_price_order:["价格与订单编号","Price and order ID"],review_price_percent:["价格与百分比","Price and percentage"],
    review_meeting:["会议时间","Meeting time"],review_price:["远处金额","Price at the far end"],
    review_temperature:["远处温度","Temperature at the far end"],review_dimensions:["远处尺寸","Dimensions at the far end"],
    review_distant_temperature:["远处温度","Distant temperature"],review_distant_weight:["远处重量","Distant weight"],
    review_distant_phrase:["远处短语","Distant phrase"],review_distant_word:["远处单词","Distant word"],
    review_distant_dimensions:["远处尺寸","Distant dimensions"],
    json_object_short:["排版短 JSON","Format a short JSON object"],json_numbers:["排版大量数字","Format dense numeric JSON"],
    json_escaped:["排版转义字符","Format escaped text"],json_long_ascii:["排版长 ASCII 字符串","Format a long ASCII string"],
    json_long_mixed:["排版混排字符串","Format a mixed-script string"],
    json_field:["排版单一长字段","Format one long field"],json_field_ready:["已排版长字段","Previously formatted field"],
    json_duplicate_keys:["带重复键的 JSON","JSON with duplicate keys"],
    stream_short:["128 个结构化事件","128 structured events"],stream_mixed:["512 个混排结构化事件","512 mixed-script structured events"],
    stream_long:["2,048 个结构化事件","2,048 structured events"],
    stream_burst:["2,048 个密集结构化事件","2,048 clustered structured events"],stream_plain:["2,048 个纯文本事件","2,048 plain-text events"],
    stream_held_0:["不保留旧预览","No earlier preview retained"],stream_held_1:["保留一份旧预览","One preview retained"],
    stream_held_2:["保留两份旧预览","Two previews retained"],
    stream_plain_held:["16,384 个纯文本事件","16,384 plain-text events"],stream_burst_held:["16,384 个密集事件","16,384 clustered events"],
    stream_large_delta:["256 × 8 KiB 纯文本","256 × 8 KiB of plain text"]
  }
  const words = {
    back:["← Mac 演示","← Mac demo"],about:["计时方法","Method"],
    title:["历史性能数据","Historical benchmarks"],
    intro:["同一台 Mac 上的 v1.5.0 与 v1.6.0 候选版对比。换稿和预览数据来自已在 v1.7.0 移除的文本工作台。这组测试不含当前菜单操作和 AI 响应耗时。","We compared v1.5.0 with the v1.6.0 candidate on one Mac. Import and preview timings cover the workbench removed in v1.7.0. These tests exclude the current menu and AI response times."],
    "section-label":["测量范围","Suite"],"order-label":["显示顺序","Sort by"],"query-label":["搜索名称或编号","Search tasks and IDs"],
    reset:["重置","Reset"],"results-label":["耗时（毫秒）","Time in milliseconds"],
    "case-label":["操作","Task"],"change-label":["变化","Change"],"to-list":["返回列表","Back to list"],
    prev:["上一页","Previous"],next:["下一页","Next"],
    empty:["未匹配到测试。请换个关键词，或重置筛选。","No matching tests. Try a different term or reset the filters."],
    legend:["每列显示耗时中位数。变化按未舍入的中位数计算，新版减旧版。负数表示用时减少。","Each column shows median time. Change is new minus old, before rounding. A negative value means less time."],
    "method-title":["怎么看这组数据","How to read the measurements"],
    raw:["原始 CSV","Raw CSV"],summary:["复现方法","Reproduce"],close:["收起","Close"],
    "records-title":["计时读数","Recorded times"],details:["完整报告","Full report"],verify:["测量脚本","Benchmark scripts"],
    up:["回到开头 ↑","Back to top ↑"]
  }
  const groupNames = {all:["全部六组","All six suites"],...labels}
  const orders = {key:["代表样例优先","Examples first"],high:["增加时间最多","Time added"],
    low:["节省时间最多","Time saved"],slow:["候选版耗时最长","Slowest candidate"],raw:["按原始记录","CSV order"]}
  const first = [
    ["review_link_unicode_start"],["cli_review_link_unicode_start"],["cli_review_link_short"],
    ["review_price_percent"],["join_mixed_digits"],["stream_held_2"],["front",262144],
    ["cli_file_review_link_unicode_start"],["stream_held_1"],["switch_equal"]
  ]
  const svg = "http://www.w3.org/2000/svg"
  const pageSize = 10
  const initialEnglish = !/^zh(?:-|$)/i.test(navigator.language)
  let english = location.hash === "#en" || (location.hash !== "#zh" && initialEnglish)
  let page = 0, selected = null, readings = false
  const txt = pair => pair[+english]
  const t = (z,e) => english ? e : z
  const native = r => r.group === "replace" || r.group === "preview"
  function title(r, en=english) {
    const txt = pair => pair[+en]
    const t = (z,e) => en ? e : z
    let key = r.key.replace(/^cli_(file_)?/,""), compound = key.endsWith("_preview")
    if(compound) key=key.slice(0,-8)
    let title = names[key] ? txt(names[key]) : ""
    const parts = key.split("_")
    if(!title && key.startsWith("json_")) {
      const kind = {short:["短稿","short"],ascii:["ASCII","ASCII"],cjk:["中文","Chinese"],mixed:["混排","mixed"],late:["末尾","late"]}
      const operation = {diagnose:["诊断","diagnose"],locate:["定位已知错误","locate known error"],total:["诊断与定位","diagnose and locate"]}
      if(kind[parts[1]] && operation[parts[2]]) title="JSON · "+txt(kind[parts[1]])+" · "+txt(operation[parts[2]])
    }
    if(key.startsWith("review_break_"))title=t("改时间，换行符 · ","Change time, line break · ")+parts[2].toUpperCase()
    if(key.startsWith("review_inventory_"))title=t("库存清单改时间 · ","Change time in inventory · ")+parts[2].toUpperCase()
    if(key.startsWith("unique_prefix_"))title=t("去重，共同前缀 ","Shared prefix · ")+parts[2]+" B"
    if(key.startsWith("stress_marks_"))title=t("合并断行，","Join lines, ")+parts[2]+t(" 个组合字符"," combining marks")
    if(!title) title=key.split("_").join(" ")
    if(compound) title+=t("，含预览"," incl. preview")
    if(r.group==="preview") title=r.input/1024+" KiB · "+title
    return title
  }
  const titles = new Map(db.rows.map(r=>[r,[title(r,false),title(r,true)]]))
  const search = new Map(db.rows.map(r=>[r,[
    ...titles.get(r),r.id,r.key,...labels[r.group],r.input,r.input.toLocaleString("en-US"),
    r.group==="preview"?"json Mac 预览 Mac preview":"", r.group==="replace"?"Mac 换稿 Mac import":"",
    r.key.includes("_link_")?"url links 网址":""
  ].join(" ").toLowerCase()]))
  const address = r => "#"+(english?"en":"zh")+(r?"/"+r.id:"")
  // Filters and queries belong only to this tab. An explicit choice can
  // be bookmarked even when changing rows via keyboard.
  // Browsers limit history writes. Allow a short burst, then coalesce
  // rapid choices. The share link itself always updates immediately.
  const interval=400, burst=10
  let nextWrite=-burst*interval, pendingAddress
  function cancelAddress(){
    clearTimeout(pendingAddress)
    pendingAddress=undefined
  }
  function replaceAddress(hash){
    try { history.replaceState(null,"",hash) }
    catch { /* Some local file viewers only support the ordinary link. */ }
  }
  function syncAddress(r){
    cancelAddress()
    const hash=address(r), before=location.hash
    if(before===hash)return
    function write(){
      pendingAddress=undefined
      if(location.hash!==before)return
      const now=performance.now()
      nextWrite=Math.max(nextWrite,now-(burst-1)*interval)+interval
      replaceAddress(hash)
    }
    const delay=nextWrite-performance.now()
    if(delay>0)pendingAddress=setTimeout(write,delay)
    else write()
  }
  const set = (key,str)=>{el(key).textContent=str}
  const create = (tag,str,className)=>{
    const node=document.createElement(tag)
    if(str!==undefined)node.textContent=str
    if(className)node.className=className
    return node
  }
  // The source reports integer KiB. At a half-tenth, use the same
  // round-to-even rule as the Python summary (24.25 MiB becomes 24.2).
  function memory(n){
    const units=n*10, lower=Math.floor(units)
    return (units-lower===0.5 && lower%2===0 ? lower/10 : n).toFixed(1)
  }
  const numberFormats = new Map([2,3,4,6].map(places=>[places, new Intl.NumberFormat("en-US",{
    useGrouping:false,minimumFractionDigits:places,maximumFractionDigits:places
  })]))
  const amt = (n,precise=false)=>{
    const x=Math.abs(n)
    if(x>0 && x<0.000001) return n<0?"−<0.000001":"<0.000001"
    return numberFormats.get(precise?6:x>=100?2:x>=1?3:x>=.1?4:6).format(n).replace("-","−")
  }
  // Never make two distinct medians look identical. Flag near-unity
  // ratios so the counts of faster and slower rounds remain intelligible.
  function timings(a,b){
    const pair=[amt(a),amt(b)]
    return a!==b && pair[0]===pair[1] ? [amt(a,true),amt(b,true)] : pair
  }
  function ratio(value){
    const label=value.toFixed(2)
    return (value!==1 && label==="1.00"?"≈":"")+label+"×"
  }
  const diff = (r)=>r.b-r.a
  function change(r) {
    const n=diff(r)
    if(n===0)return "0"
    return (n>0?"+":"−")+amt(Math.abs(n))
  }
  const priority = r => {
    const i=first.findIndex(([name,size])=>name===r.key && (size===undefined || size===r.input))
    return i<0?first.length:i
  }
  function options(select, values) {
    const current=select.value
    select.replaceChildren()
    for(const [key,value] of Object.entries(values))select.add(new Option(txt(value),key))
    if(Object.hasOwn(values,current))select.value=current
  }
  function translate() {
    document.documentElement.lang=english?"en":"zh-Hans"
    document.title="OneclickAI · "+txt(words.title)
    for(const [key,values] of Object.entries(words))set(key,txt(values))
    set("lang",t("English","简体中文"))
    el("lang").hidden=false
    el("lang").lang=english?"zh-Hans":"en"
    el("back").href=(location.protocol==="file:"?"../index.html":"../")+address()
    document.querySelectorAll(".method-copy").forEach(p=>{p.hidden=p.lang!==document.documentElement.lang})
    el("query").placeholder=t("链接、编号、JSON…","Link, price, JSON…")
    el("pagination").setAttribute("aria-label",t("分页","Pagination"))
    set("baseline","v1.5.0 · "+db.base.slice(0,7))
    set("candidate",t("v1.6.0 候选 · ","v1.6.0 candidate · ")+db.head.slice(0,7))
    options(el("section"),groupNames)
    options(el("order"),orders)
  }
  function choose(r, keyboard) {
    selected=r
    syncAddress(r)
    for(const b of el("list").children)b.setAttribute("aria-pressed",String(b.id==="row-"+r.id))
    showDetails()
    // In a single column the details are below the entire list.
    const stacked=el("detail").getBoundingClientRect().left<el("list").getBoundingClientRect().right
    if(keyboard || stacked) focusPanel("detail","case-title")
  }
  function addBar(version,value,cls,max,text) {
    const labels=create("div",undefined,"labels")
    labels.append(create("span",version),create("span",text+" ms","clock"))
    const track=document.createElementNS(svg,"svg")
    track.setAttribute("aria-hidden","true")
    const rect=document.createElementNS(svg,"rect")
    rect.setAttribute("width",String(value*100/max)+"%")
    rect.setAttribute("height","100%")
    rect.setAttribute("class",cls)
    track.append(rect)
    el("bars").append(labels,track)
  }
  // Match related operations by fixture, not by duration or rank. Pipe and
  // file runs include CLI overhead. Preview variants also build the result.
  function relatedCases(r){
    const root = x=>x.key.replace(/^cli_(file_)?/,"").replace(/_preview$/,"")
      .replace(/^review_distant_(temperature|dimensions)$/,"review_$1")
      .replace(/^stream_held_[012]$/,"stream_held")
      .replace(/^(json_[a-z]+)_(diagnose|locate|total)$/,"$1")
    const other=db.rows.filter(x=>x!==r && root(x)===root(r))
    const box=el("related")
    box.hidden=!other.length
    box.replaceChildren()
    if(!other.length)return
    box.append(create("span",t("相关测量","See also"),"quiet"))
    for(const item of other){
      let label=txt(labels[item.group])
      if(item.group==="preview")label=item.input/1024+" KiB"
      if(item.key.endsWith("_preview"))label=t("Swift 含预览","Swift with preview")
      if(item.group==="stream")label=title(item)
      if(/_(diagnose|locate|total)$/.test(item.key))label=title(item).split(" · ").pop()
      const link=create("a",label)
      link.setAttribute("href",address(item))
      box.append(link)
    }
  }
  function showDetails(){
    const r=selected
    el("detail").hidden=!r
    el("readings").hidden=!r || !readings
    if(!r) return
    set("case-kind",txt(labels[r.group]))
    set("case-title",title(r))
    set("case-key",r.key)
    const size = r.input.toLocaleString("en-US")
    let detail = r.group==="replace" ? "66,012 → "+size+t(" 个 UTF-16 码元"," UTF-16 units")
       : (r.group==="core" && r.choices?t("原稿 ","Original "):t("输入 ","Input "))+size+t(" 字节"," bytes")
    if(r.key.startsWith("stream_held_"))detail+=" · 16,384 "+t("个结构化事件","structured events")
    if(r.key.startsWith("cli_") && r.key.includes("_review_")) detail+=t("，含两稿及 JSON 语法",", both drafts with JSON syntax")+" · review --keep-flagged"
    set("size",detail)
    const scale=Math.max(r.a,r.b), [a,b]=timings(r.a,r.b)
    el("bars").replaceChildren()
    addBar("v1.5.0",r.a,"old",scale,a)
    addBar("v1.6.0",r.b,"new",scale,b)
    set("scale",t("本项从 0 到 ","This case spans 0 to ")+(scale===r.a?a:b)+t(" 毫秒。切换项目时刻度会变。"," ms. Scale changes with the selected task."))
    const result=diff(r)===0?t("两列中位耗时相同","Equal median times"):
      (diff(r)<0?t("中位耗时减少 ","Median time fell by "):t("中位耗时增加 ","Median time rose by "))+amt(Math.abs(diff(r)))+" ms"
    set("finding",result)
    const area=el("secondary")
    area.replaceChildren()
    function explain(value) {area.append(create("p",value,"quiet"))}
    if(native(r))explain(t("Mac 工作台已于 v1.7.0 移除。每版 18 个样本。旧 / 新为 ","Mac workbench removed in v1.7.0. 18 observations per version. Old / new is ")+ratio(r.ratio))
    else {
      explain(t("五轮耗时比中位数（旧 / 新）","Median paired ratio (old / new)  ")+ratio(r.ratio))
      const ties=5-r.wins-r.losses
      explain(t("新版更快　","Faster  ")+r.wins+"/5 · "+t("更慢　","Slower  ")+r.losses+"/5"+
        (ties?" · "+t("持平　","Tied  ")+ties+"/5":""))
      if(Math.sign(r.a-r.b)!==Math.sign(r.ratio-1))explain(t(
        "两种算法的结果有差别。横条比较两列各自的中位数，耗时比先在同一轮内相除，再取中位数。",
        "The bars compare separate medians. Pairing the runs first gives a different result here."
      ))
    }
    if(r.tails) explain("p95　"+timings(...r.tails).join(" → ")+" ms")
    if(r.peak) explain(t("进程峰值内存　","Peak RSS  ")+r.peak.map(memory).join(" → ")+" MiB")
    if(r.choices)explain(t("可选改动　","Selectable edits  ")+r.choices.join(" → "))
    if(r.layouts)explain(t("复用排版管理器　","Layout manager reused  ")+r.layouts.map(n=>n+"/18").join(" → "))
    if(r.group==="stream"){
      const ms=r.key.includes("burst")?5:40
      const kept=r.key.startsWith("stream_held_")?Number(r.key.slice(-1)):1
      explain(t("模拟间隔 "+ms+" ms，保留 "+kept+" 份旧预览。","Simulated interval "+ms+" ms. Earlier previews retained "+kept+"."))
      explain(t("输入含事件封装和结束标记。计入本地解码与生成预览，未调用模型或连接网络。",
                "Input includes event headers and the end marker. Times include local decoding and preview generation. No model or network."))
    }
    if(r.group==="preview")explain(t("含 80 ms 等待和首屏排版。大稿预览的标点间距和换行可能不同。","Includes the 80 ms wait and visible layout. Punctuation spacing and line breaks may change."))
    if(r.group==="replace")explain(t("从已有选区换稿，计至新输入开头排版。","From a previous selection to layout at the start of the new text."))
    if(r.group==="pipe")explain(t("管道输入，计入 CLI 启动、读取和输出。","Piped input. Includes CLI startup, input and output."))
    if(r.group==="file")explain(t("普通文件重定向到标准输入，计入 CLI 启动、读取和输出。","Regular file redirected to stdin. Includes CLI startup, input and output."))
    if(r.key.endsWith("_preview"))explain(t("计入全部采用时的预览和改动范围，不含界面排版。","Includes the preview and ranges with all edits accepted. Excludes layout."))
    if(r.key.endsWith("_locate"))explain(t("已知错误位置的查找成本，不含诊断。","Only looks up a known error. Excludes diagnosis."))
    if(/link_(long|unicode_start)/.test(r.key))explain(t("路径重复 24,000 组 hthx-，用于压力测试。","Stress test with hthx- repeated 24,000 times in a URL."))
    if(r.key==="clean_short"||r.key==="json_object_short")explain(t("每个观测值是连续 1,024 次调用的平均耗时。","Each observation averages 1,024 consecutive calls."))
    if(r.key.endsWith("check_64mib"))explain(t("这次预检没有正文输出。","This check emits no text."))
    relatedCases(r)
    el("raw").href="https://github.com/linw-dev/OneclickAI/blob/v1.6.0/docs/"+db.files[r.group]
    el("metric-link").href=address(r)
    set("metric-link",t("本项链接","Link to this case"))
    el("samples-link").setAttribute("aria-expanded",String(readings))
    set("samples-link",readings?t("查看下方读数 ↓","Go to readings ↓"):t("展开本项读数","Show readings"))
    if(readings)showRecords()
  }
  function showRecords() {
    const r=selected, h=native(r), dst=el("records")
    dst.replaceChildren()
    set("records-case",title(r)+" · "+r.key)
    const text = h ? t("分批单次观测，单位为毫秒。每版两批，每批九次，批次之间不配对。","Individual milliseconds, two batches of nine for each version. Observations are unpaired.")
       : t("每格是该轮 21 次记录的中位耗时，单位为毫秒。耗时比用未舍入的原始数据计算。","Each entry is the median of 21 observations in milliseconds. The ratio uses unrounded data.")
    set("record-note",text)
    const make=(title,head,entries)=>{
      // Preserve table semantics when narrow views stack the cells.
      function role(node,name){
        node.setAttribute("role",name)
        return node
      }
      const table=role(create("table"),"table")
      table.createCaption().textContent=title
      const heading=role(table.createTHead(),"rowgroup")
      const tr=role(heading.insertRow(),"row")
      for(const x of head){
        const th=role(create("th",x),"columnheader")
        th.scope="col"
        tr.append(th)
      }
      const body=role(table.createTBody(),"rowgroup")
      for(const items of entries){
        const row=role(body.insertRow(),"row")
        items.forEach((value,column)=>{
          const cell=role(row.insertCell(),"cell")
          cell.dataset.label=head[column]
          cell.textContent=value
        })
      }
      dst.append(table)
    }
    if(h){
      for(let side=0;side<2;side++){
        const ab=side?[2,3]:[1,4]
        make(side?"v1.6.0":"v1.5.0",[t("样本","Trial"),...ab.map(i=>t("批次 ","Batch ")+i)],
          r.times[side].slice(0,9).map((v,i)=>[i+1,amt(v,true),amt(r.times[side][9+i],true)]))
      }
    }else{
      make(t("五轮 p50","Five rounds of p50"),[t("轮次","Round"),"v1.5.0","v1.6.0",t("旧 / 新","Old / new")],
        r.times[0].map((v,i)=>[i+1,amt(v,true),amt(r.times[1][i],true),ratio(v/r.times[1][i])]))
    }
    el("readings").hidden=false
  }
  function render(requested){
    const kind=el("section").value, term=el("query").value.toLowerCase().trim()
    const filtered=db.rows.filter(r=>
      (kind==="all" || kind===r.group) && search.get(r).includes(term)
    )
    const sorts={high:(a,b)=>diff(b)-diff(a), low:(a,b)=>diff(a)-diff(b), slow:(a,b)=>b.b-a.b, key:(a,b)=>priority(a)-priority(b)}
    if(sorts[el("order").value])filtered.sort(sorts[el("order").value])
    const n=filtered.length, pages=Math.ceil(n/pageSize)
    if(requested && filtered.includes(requested))page=Math.floor(filtered.indexOf(requested)/pageSize)
    if(page>=pages)page=0
    const view=filtered.slice(page*pageSize,(page+1)*pageSize)
    if(!view.includes(selected))selected=view[0]||null
    el("list").replaceChildren()
    for(const r of view) {
      const button=create("button",undefined,"choice")
      button.type="button"
      button.id="row-"+r.id
      button.setAttribute("aria-controls","detail")
      button.setAttribute("aria-pressed",String(selected===r))
      const description=create("span",title(r))
      description.append(create("small",txt(labels[r.group])))
      const [a,b]=timings(r.a,r.b)
      const amount=(value,label,extra="")=>{
        const span=create("span",value,"amount "+extra)
        span.dataset.label=label
        return span
      }
      button.append(description,amount(a,"1.5.0"),amount(b,"1.6.0"),
        amount(change(r),txt(words["change-label"]),diff(r)<0?"faster":diff(r)>0?"slower":""))
      button.setAttribute("aria-label",[title(r),txt(labels[r.group]),"v1.5.0 "+a+" ms","v1.6.0 "+b+" ms",t("变化 ","Change ")+change(r)+" ms"].join(", "))
      button.addEventListener("click",event=>choose(r,event.detail===0))
      el("list").append(button)
    }
    el("empty").hidden=n>0
    el("columns").hidden=!n
    el("pagination").hidden=pages<=1
    el("prev").disabled=page===0
    el("next").disabled=page+1>=pages
    set("status",n+" / "+db.rows.length+t(" 项"," metrics"))
    set("page",(page+1)+" / "+pages)
    showDetails()
  }
  function resetPage(){
    page=0
    selected=null
    readings=false
    syncAddress(null)
    render()
  }
  el("lang").addEventListener("click",()=>{english=!english;syncAddress(selected);translate();render()})
  el("query").addEventListener("input",resetPage)
  el("section").addEventListener("change",resetPage)
  el("order").addEventListener("change",resetPage)
  el("reset").addEventListener("click",()=>{
    el("section").value="all";el("order").value="key";el("query").value=""
    resetPage()
    el("section").focus()
  })
  for(const [key,step] of [["prev",-1],["next",1]])el(key).addEventListener("click",()=>{
    page+=step;selected=null;readings=false;syncAddress(null);render()
    const first=el("list").firstElementChild
    if(first)focusControl(first)
  })
  // Native focus may leave a partially visible heading at the bottom
  // of a short viewport. Bring its content into view as one section.
  function focusPanel(panel,title){
    const heading=el(title)
    heading.focus({preventScroll:true})
    el(panel).scrollIntoView({block:"start"})
    // With enlarged text the panel controls and a long heading can
    // exceed the viewport together. Give the focused heading priority.
    const box=heading.getBoundingClientRect()
    if(box.bottom>innerHeight-6 || box.top<6){
      heading.scrollIntoView({block:box.height>innerHeight-12?"start":"center"})
    }
  }
  function focusControl(control){
    control.focus({preventScroll:true})
    control.scrollIntoView({block:"nearest"})
  }
  function returnToList(){
    if(selected)focusControl(el("row-"+selected.id))
  }
  el("to-list").addEventListener("click",returnToList)
  for(const key of ["detail","readings"])el(key).addEventListener("keydown",event=>{
    if(event.key!=="Escape" || event.defaultPrevented || event.isComposing ||
        event.altKey || event.metaKey || event.shiftKey || event.ctrlKey)return
    event.preventDefault()
    if(key==="readings")el("close").click()
    else returnToList()
  })
  el("samples-link").addEventListener("click",e=>{
    e.preventDefault()
    readings=true
    showDetails()
    focusPanel("readings","records-title")
  })
  el("close").addEventListener("click",()=>{
    readings=false
    showDetails()
    focusControl(el("samples-link"))
  })
  // Only accept an exact public metric ID. Search text stays in this tab.
  function openMetric(){
    const match=/^#(en|zh)\/([a-z0-9_-]{1,120})$/.exec(location.hash)
    if(!match) return false
    const metric=db.rows.find(r=>r.id===match[2])
    if(!metric) return false
    english=match[1]==="en"
    translate()
    if(selected!==metric){
      el("section").value="all"
      el("order").value="key"
      el("query").value=""
      page=0
      readings=false
      selected=metric
      render(metric)
    }else render()
    el("app").hidden=false
    focusPanel("detail","case-title")
    return true
  }
  // Back should return to the task the visitor just left, even if a
  // rapid selection has not yet reached the address bar.
  el("related").addEventListener("click",e=>{
    if(pendingAddress===undefined || !selected || !e.target.closest("a") ||
       e.defaultPrevented || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey)return
    cancelAddress()
    replaceAddress(address(selected))
  })
  el("metric-link").addEventListener("click",e=>{
    if(location.hash===e.currentTarget.getAttribute("href")&&!e.metaKey&&!e.ctrlKey&&!e.shiftKey&&!e.altKey){
      e.preventDefault()
      openMetric()
    }
  })
  window.addEventListener("pagehide",cancelAddress)
  window.addEventListener("hashchange",()=>{
    cancelAddress()
    if(openMetric())return
    if(!location.hash||location.hash==="#en"||location.hash==="#zh"){
      english=location.hash?location.hash==="#en":initialEnglish
      translate()
      render()
    }
  })
  if(!openMetric()){
    translate()
    render()
    el("app").hidden=false
  }
})()
