// Prints the frames that shoot.mjs must capture for one stage: node jobs.mjs textures|laptop|film|end
const GRAD='linear-gradient(100deg,#ff9d2e,#ff4f6d 45%,#6a4dff)';
const wobble=[...'MESSY.'].map((c,i)=>{const [r,y]=[[-9,.03],[7,-.05],[-12,.04],[10,-.03],[-7,.05],[0,0]][i];return `<span style="display:inline-block;transform:rotate(${r}deg) translateY(${y}em)">${c}</span>`}).join('');
const word=(name,size,text,extra={})=>({url:'mode=word&'+Object.entries({s:size,w:text,...extra}).map(([k,v])=>k+'='+encodeURIComponent(v)).join('&'),w:2400,h:800,clear:1,frames:[[0,`words/${name}.png`]]});
const still=(page,url,w,h,frames)=>({page,url,w,h,frames});
// Split a frame range between n Chrome processes.
const range=(page,url,h,a,b,out,n=4)=>Array.from({length:n},(_,k)=>({page,url,w:1920,h,frames:Array.from({length:b-a+1},(_,i)=>a+i).filter(f=>f%n==k).map(f=>[f/30,`${out}${String(f).padStart(4,'0')}.png`])}));
const STAGES={
 textures:()=>[
  word('too',700,'TOO.'),word('many',620,'MANY.'),word('messy',560,wobble),word('windows',470,'WINDOWS',{g:GRAD}),
  word('macbook',430,'MACBOOK.'),word('mini',430,'MAC MINI.'),word('more',430,'ONE MORE?',{g:GRAD}),word('open',350,'OPEN SOURCE.',{c:'#fff1da'}),
  still('ui.html','mode=main',1920,1080,[[0,'r3d/main.png']]),
  still('ui2.html','mon=m&t=30',1920,1080,[[27.6,'r3d/main2.png'],[65.4,'r3d/main3.png']]),
  still('ui2.html','mon=t&t=30',1080,1920,[[27.6,'r3d/tall.png'],[65.4,'r3d/tall3.png']])],
 laptop:()=>range('ui.html','mode=laptop',1200,0,474,'ui/l'),
 film:()=>[...range('ui.html','mode=film',1080,162,467,'ui/f',3),...range('ui2.html','t=30',1080,828,1961,'ui/g')],
 end:()=>range('end.html','',1080,2106,2267,'ui/e',2)};
console.log(JSON.stringify(STAGES[process.argv[2]]()));
