(() => {
 const pages=window.atlasPages, byId=new Map(pages.map(p=>[p.id,p])), plans=window.reviewFlows;
 const {escape,icon,asset}=window.atlasUI;
 const {devices,dimensions,proposal,view,applyLocal,region}=window.microUI;
 const el=id=>document.getElementById(id);
 const groupOrder=[...new Set(pages.map(p=>p.group))];
 const refs=[['头像菜单','a-home-account.png'],['设置入口','b-settings.png'],['首页快捷入口','c-home-shortcut.png']];
 const letters=['a','b','c'], modes=['all','a','b','c','current','flow-a','flow-b','flow-c','compare-a','compare-b','compare-c'];
 let refIndex=0, state;
 function address(device,id,mode){
  const h='#'+[device,id,mode].join('/');
  if(location.hash!==h)location.hash=h;else render();
 }
 function read(){
  const parts=location.hash.slice(1).split('/');
  const device=Object.hasOwn(devices,parts[0])?parts[0]:'phone';
  const p=byId.get(parts[1])||byId.get('home');
  return {device:p.devices.includes(device)?device:p.devices[0],p,mode:modes.includes(parts[2])?parts[2]:'compare-a'};
 }
 function controls(id,items,selected,attr){
  el(id).innerHTML=items.map(([key,title,glyph])=>'<button '+attr+'="'+escape(key)+'" aria-pressed="'+(key===selected)+'">'+(glyph?icon(glyph):'')+escape(title)+'</button>').join('');
 }
 function devicePage(id,requested,mode){const p=byId.get(id);if(p)address(p.devices.includes(requested)?requested:p.devices[0],id,mode)}
 function card(p,dev,v,props={}){
  const current=v==='current', key=dev+'-'+p.id, capture=window.layoutCaptures[key];
  const [width,height]=dimensions(p,dev),pic=view(p,dev,v);
  const data=current?null:proposal(p,dev,v);
  const name=props.label||(current?(capture?'现状 · 运行截图':'现状 · 源码复原'):data.name);
  const note=props.note||(current?(capture?'来自项目离屏运行，使用演示数据。':'依据此端页面源码排版复原，尚缺运行截图。'):data.why);
  let buttons='';
  if(!current&&!props.step){
   buttons+='<button data-lens>'+icon('expand')+' 局部放大</button><button data-flip aria-pressed="false">看原样</button>';
   buttons+='<button data-mode="flow-'+v+'">看流程 '+icon('next')+'</button>';
  } else if(props.step){buttons='<button data-open="'+escape(p.id)+'" data-target-device="'+dev+'" data-version="'+v+'">单看 '+icon('expand')+'</button>'}
  return '<article class="board-cell '+dev+' variant-'+v+'"><div class="card-head"><div class="variant-title"><span class="letter">'+(props.step|| (current?'今':v.toUpperCase()))+'</span><strong>'+escape(name)+'</strong></div><div class="card-tools">'+buttons+'</div></div><div class="sheet-stage"><div class="viewport" data-width="'+width+'" data-height="'+height+'">'+pic+'</div></div><p class="boardnote">'+escape(note)+'</p></article>';
 }
 function flowCards(){
  const {p,device,mode}=state,v=mode.slice(-1),plan=plans[p.id];
  const scan=p.id==='auth-camera'||p.id==='auth-consent';
  const ids=scan?[device==='phone'?'home':'settings-hub','auth-camera','auth-consent']:plan.flowByDevice?.[device]||plan.flow;
  return ids.map((id,i)=>{
   const item=byId.get(id),dev=item.devices.includes(device)?device:item.devices[0];
   const label=scan?[device==='phone'?'首页头像菜单':'设置中的扫码入口','扫描登录码','核对设备并授权'][i]:item.title;
   let note=proposal(item,dev,v).why;
   if(dev!==device)note=devices[dev]+'端 · '+note;
   return card(item,dev,v,{step:i+1,label,note});
  }).join('');
 }
 function sources(){
  const {device,p}=state,has=window.layoutCaptures[device+'-'+p.id];
  const paths=[...new Set([p.source,...(p.sources||[])])].filter(Boolean);
  const root=window.layoutRepoRoot||'../../';
  const links=paths.map(f=>'<a href="'+root+encodeURI(f)+'">'+escape(f)+'</a>').join(' · ');
  el('source').innerHTML='<p>'+escape(has?'此端现状提供 Flutter 离屏运行截图，画面使用演示数据。':'此端现状依源码复原，尚缺运行截图。')+'</p>'+(plans[p.id].flowNote?'<p>'+escape(plans[p.id].flowNote)+'</p>':'')+'<p>'+links+'</p>';
 }
 function fit(){
  el('board').querySelectorAll('.viewport').forEach(box=>{
   const parent=box.parentElement,style=getComputedStyle(parent),w=Number(box.dataset.width),h=Number(box.dataset.height);
   const room=parent.clientWidth-parseFloat(style.paddingLeft)-parseFloat(style.paddingRight);
   const maxHeight=Math.max(535,Math.min(920,innerHeight-200));
   const scale=Math.max(.05,Math.min(room/w,maxHeight/h,1.32));
   box.style.width=Math.floor(w*scale)+'px';box.style.height=Math.floor(h*scale)+'px';
   const design=box.firstElementChild;
   design.style.transform='scale('+scale+')';
   applyLocal(design,box.closest('.board-cell'));
  });
 }
 function render(){
  state=read();const {device,p,mode}=state,flow=mode.startsWith('flow-'),compare=mode.startsWith('compare-');
  el('page-name').textContent=p.title;el('section-name').textContent=p.group+' / 页面目录';el('select-icon').innerHTML=icon('down');
  controls('devices',Object.entries(devices).map(([k,label])=>[k,label,k]),device,'data-device');
  const options=[['compare-a','现状 / A'],['compare-b','现状 / B'],['compare-c','现状 / C'],['all','三案同看'],['current','只看现状']];
  if(flow)options.push([mode,mode.slice(-1).toUpperCase()+' · 三步流程']);
  if(letters.includes(mode))options.push([mode,'单看 '+mode.toUpperCase()]);
  controls('versions',options,mode,'data-mode');
  el('coverage').textContent=devices[device]+'端 · '+pages.filter(a=>a.devices.includes(device)).length+' 个页面与状态';
  el('board').className=compare?'compare':mode==='all'||flow?'':'solo';
  el('board').innerHTML=flow?flowCards():(compare?['current',mode.slice(-1)]:mode==='all'?letters:[mode]).map(v=>card(p,device,v)).join('');
  sources();fit();document.title='DSPLAY · '+p.title+' · '+devices[device]+'现有布局微调';
 }
 function directory(){
  const q=el('query').value.trim().toLowerCase();
  const list=pages.filter(p=>p.devices.includes(state.device)&&[p.title,p.group,p.id,p.source,...(p.sources||[])].join(' ').toLowerCase().includes(q));
  el('page-list').innerHTML=groupOrder.map(g=>{const items=list.filter(p=>p.group===g);
   return items.length?'<h3>'+escape(g)+'</h3><div class="page-grid">'+items.map(p=>'<button data-open="'+p.id+'"'+(p.id===state.p.id?' aria-current="page"':'')+'>'+escape(p.title)+'</button>').join('')+'</div>':'';
  }).join('')||(q?'<p>没有匹配的页面，试试功能名或文件名。</p>':'');
 }
 function reference(i){
  refIndex=i;controls('ref-picks',refs.map((r,n)=>[String(n),letters[n].toUpperCase()+' · '+r[0]]),String(i),'data-ref');
  const img=el('reference-image');img.src=asset('ref/'+refs[i][1]);img.alt=refs[i][0]+'、扫描与确认登录三步原始参考图';
 }
 function openMenu(){el('query').value='';directory();el('menu').showModal();el('query').focus()}
 function openLens(card){
  const frame=card.querySelector('.micro-frame'),[x,y,w,h]=region(frame);
  const width=frame.offsetWidth,height=frame.offsetHeight;
  const cropWidth=Math.min(width,Math.max(155,Math.min(w+62,360)));
  const cropHeight=Math.min(height,Math.max(76,Math.min(h+60,290)));
  const left=Math.max(0,Math.min(width-cropWidth,x+Math.min(w,cropWidth)/2-cropWidth/2));
  const top=Math.max(0,Math.min(height-cropHeight,y+Math.min(h,cropHeight)/2-cropHeight/2));
  const dialog=el('detail-lens');
  el('lens-title').textContent=state.p.title+' · 局部对照';
  el('lens-intro').textContent=card.querySelector('.boardnote').textContent;
  el('lens-caption').textContent='方案 '+frame.dataset.design.toUpperCase()+' · '+card.querySelector('.variant-title strong').textContent;
  dialog.showModal();
  dialog.querySelectorAll('.lens-view').forEach((target,i)=>{
   const copy=frame.cloneNode(true);
   if(i===0){copy.dataset.design='current';copy.querySelector('.micro-patch')?.remove()}
   target.replaceChildren(copy);
   const resize=()=>{const s=target.clientWidth/cropWidth;target.style.height=Math.ceil(cropHeight*s)+'px';copy.style.transform='translate('+(-left*s)+'px,'+(-top*s)+'px) scale('+s+')'};
   resize();const observer=new ResizeObserver(resize);observer.observe(target);
   dialog.addEventListener('close',()=>{observer.disconnect();target.replaceChildren()},{once:true});
  });
 }
 el('choose').onclick=openMenu;el('query').oninput=directory;
 el('refs').onclick=()=>{reference(0);el('reference').showModal()};
 el('open-login').onclick=()=>{el('reference').close();address('phone','auth-camera','flow-'+letters[refIndex])};
 el('board').addEventListener('scroll',event=>{
  if(!el('board').classList.contains('compare'))return;
  const source=event.target;
  if(!(source instanceof Element))return;
  const selector=source.matches('.app-scroll')?'.app-scroll':source.matches('.sheet')?'.sheet':null;
  if(selector)el('board').querySelectorAll(selector).forEach(other=>{if(other!==source&&Math.abs(other.scrollTop-source.scrollTop)>1)other.scrollTop=source.scrollTop});
 },true);
 document.addEventListener('click',e=>{
  const button=e.target.closest('button');if(!button)return;
  const a=button.dataset;
  if(button.hasAttribute('data-close')){button.closest('dialog').close();return}
  if(a.ref!==undefined){reference(+a.ref);return}
  if(button.hasAttribute('data-lens')){openLens(button.closest('.board-cell'));return}
  if(button.hasAttribute('data-flip')){
   const show=button.closest('.board-cell').classList.toggle('peek-original');button.textContent=show?'看微调':'看原样';button.setAttribute('aria-pressed',String(show));return;
  }
  if(a.mode){address(state.device,state.p.id,a.mode);return}
  if(a.device){address(a.device,state.p.devices.includes(a.device)?state.p.id:'home',state.mode);return}
  if(a.open){if(el('menu').open)el('menu').close();devicePage(a.open,a.targetDevice||state.device,a.version||state.mode);return}
 });
 document.addEventListener('keydown',e=>{if(e.key==='/'&&!document.querySelector('dialog[open]')&&!e.ctrlKey&&!e.metaKey){e.preventDefault();openMenu()}});
 document.querySelectorAll('dialog').forEach(d=>d.addEventListener('click',e=>{if(e.target===d){const r=d.getBoundingClientRect();if(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom)d.close()}}));
 document.documentElement.style.setProperty('--glacier','url("'+asset('../../assets/login-glacier.webp')+'")');
 window.addEventListener('hashchange',render);window.addEventListener('resize',fit);
 new ResizeObserver(fit).observe(el('board'));render();
})();
