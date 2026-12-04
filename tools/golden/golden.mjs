import { chromium } from '/Users/nikolai/mcp-midi-control/node_modules/playwright-core/index.mjs';
import fs from 'fs';
const BASE=process.argv[2], OUT=process.argv[3], LOGIN=process.argv[4]; // LOGIN: json {url,body} or ''
const pages=JSON.parse(fs.readFileSync(process.argv[5],'utf8'));
const b=await chromium.launch({channel:'chrome',headless:true});
const ctx=await b.newContext({viewport:{width:390,height:844},deviceScaleFactor:2,isMobile:true,hasTouch:true});
const p=await ctx.newPage();
await p.goto(BASE+'/login',{waitUntil:'domcontentloaded'});
if(LOGIN){const L=JSON.parse(LOGIN);const s=await p.evaluate(async(L)=>{const r=L.form?await fetch(L.url,{method:'POST',headers:{'content-type':'application/x-www-form-urlencoded'},body:new URLSearchParams(L.body)}):await fetch(L.url,{method:'POST',headers:{'content-type':'application/json'},body:JSON.stringify(L.body)});return r.status},L);console.log('login',s)}
const snap=()=>p.evaluate(()=>{
  const vis=e=>{const r=e.getBoundingClientRect();const s=getComputedStyle(e);return r.width>0&&r.height>0&&s.visibility!=='hidden'&&s.display!=='none'};
  const txt=e=>(e.getAttribute('aria-label')||e.innerText||e.value||e.getAttribute('title')||e.getAttribute('placeholder')||'').replace(/\s+/g,' ').trim().slice(0,120);
  const out={title:document.title,url:location.pathname+location.search,headings:[],controls:[],texts:[]};
  document.querySelectorAll('h1,h2,h3,h4').forEach(e=>vis(e)&&out.headings.push(e.tagName.toLowerCase()+': '+txt(e)));
  document.querySelectorAll('a,button,input,select,textarea,[role=button],[role=tab],[role=switch],[role=checkbox],summary,[onclick]').forEach(e=>{
    if(!vis(e))return;
    const t=e.tagName.toLowerCase();
    out.controls.push({tag:t,role:e.getAttribute('role')||undefined,text:txt(e),href:e.getAttribute('href')||undefined,type:e.getAttribute('type')||undefined,name:e.getAttribute('name')||undefined,value:(t==='input'||t==='select'||t==='textarea')&&e.type!=='password'?(e.value||undefined):undefined,checked:e.checked||undefined,disabled:e.disabled||undefined,min:e.min||undefined,max:e.max||undefined,sel:e.getAttribute('aria-selected')||e.getAttribute('aria-pressed')||e.getAttribute('aria-current')||undefined});
  });
  const w=document.createTreeWalker(document.body,NodeFilter.SHOW_TEXT);let n;const seen=new Set();
  while(n=w.nextNode()){const s=n.textContent.replace(/\s+/g,' ').trim();if(s.length>1&&n.parentElement&&vis(n.parentElement)&&!['SCRIPT','STYLE','NOSCRIPT'].includes(n.parentElement.tagName)&&!seen.has(s)){seen.add(s);out.texts.push(s.slice(0,200))}}
  return out});
for(const pg of pages){
  try{
    const r=await p.goto(BASE+pg.path,{waitUntil:'networkidle',timeout:30000});
    await p.waitForTimeout(800);
    const s=await snap();s.status=r.status();s.finalPath=new URL(p.url()).pathname;
    s.scrollHeight=await p.evaluate(()=>document.documentElement.scrollHeight);
    fs.writeFileSync(OUT+'/'+pg.slug+'.json',JSON.stringify(s,null,1));
    console.log(pg.slug.padEnd(28),s.status,'->',s.finalPath.padEnd(28),'controls',s.controls.length,'texts',s.texts.length);
  }catch(e){console.log(pg.slug,'ERR',String(e).slice(0,100))}
}
await b.close();
