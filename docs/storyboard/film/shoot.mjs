// node shoot.mjs jobs.json : [{url,w,h,frames:[[t,out]...],clear}]
import {spawn} from 'node:child_process';import fs from 'node:fs';import path from 'node:path';import os from 'node:os';
const jobs=JSON.parse(fs.readFileSync(process.argv[2]));const dir=import.meta.dirname;
async function run(job){
const prof=fs.mkdtempSync(path.join(os.tmpdir(),'st-shoot-'));
const ch=spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',['--headless=new','--remote-debugging-port=0','--user-data-dir='+prof,'--no-first-run','--hide-scrollbars','--allow-file-access-from-files','--force-color-profile=srgb','about:blank'],{stdio:['ignore','ignore','pipe']});
const ws=await new Promise(r=>{let b='';ch.stderr.on('data',d=>{b+=d;const m=b.match(/ws:\/\/\S+/);if(m)r(m[0])})});
const port=new URL(ws).port;

 const tg=await (await fetch(`http://127.0.0.1:${port}/json`)).json().then(l=>l.find(x=>x.type=='page'));
 const s=new WebSocket(tg.webSocketDebuggerUrl);await new Promise(r=>s.onopen=r);let id=0;const p=new Map(),ev=[];
 s.onmessage=m=>{const d=JSON.parse(m.data);if(d.id){p.get(d.id)(d);p.delete(d.id)}else if(d.method=='Page.loadEventFired')ev.forEach(f=>f())};
 const c=(method,params={})=>new Promise((r,j)=>{const i=++id;p.set(i,d=>d.error?j(new Error(d.error.message)):r(d.result));s.send(JSON.stringify({id:i,method,params}))});
 await c('Page.enable');await c('Emulation.setDeviceMetricsOverride',{width:job.w,height:job.h,deviceScaleFactor:job.dpr||1,mobile:false});
 if(job.clear)await c('Emulation.setDefaultBackgroundColorOverride',{color:{r:0,g:0,b:0,a:0}});
 const l=new Promise(r=>ev.push(r));await c('Page.navigate',{url:'file://'+dir+'/'+(job.page||'ui.html')+'?'+job.url});await l;await new Promise(r=>setTimeout(r,250));
 for(const [t,o] of job.frames){const e=await c('Runtime.evaluate',{expression:`Promise.resolve(seek(${t})).then(()=>new Promise(r=>requestAnimationFrame(()=>r(1))))`,awaitPromise:true});if(e.exceptionDetails)throw new Error(JSON.stringify(e.exceptionDetails));
  const r=await c('Page.captureScreenshot',{format:'png'});fs.writeFileSync(path.resolve(dir,o),Buffer.from(r.data,'base64'))}
 s.close();ch.kill();await new Promise(r=>ch.on('exit',r));fs.rmSync(prof,{recursive:true,force:true,maxRetries:5})}
await Promise.all(jobs.map(j=>run(j).catch(e=>{console.error(e);process.exit(1)})));
process.exit(0); // a closed DevTools socket can otherwise keep Node alive
