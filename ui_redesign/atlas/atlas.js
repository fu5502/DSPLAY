(() => {
 'use strict';
 const {icon,escape,asset,screen}=window.atlasUI, pages=window.atlasPages;
 const get=id=>document.getElementById(id);
 const devices={phone:'手机',tablet:'平板',desktop:'桌面',tv:'电视'}, views={before:'现状',after:'改版',compare:'并排'};
 const deviceTips={phone:'手机采用纵向阅读与底部主导航，常用操作贴近内容。',tablet:'平板按横屏触控设计，主导航靠侧边，适合并排的信息在同屏呈现。',desktop:'桌面增加侧栏文字，列表与表单按内容控制行宽。',tv:'电视放大主要操作，为当前焦点加亮描边，列表按遥控方向排列。'};
 const dimensions={desktop:[1280,800],tablet:[1024,768],tv:[1280,720],phone:[390,844]};
 const archiveKeys={home:'home','library-browse':'library','movie-detail':'md','series-detail':'md',player:'player',search:'search'};
 const presentGroups=[...new Set(pages.map(p=>p.group))];
 const preferred=['首页与探索','媒体库','影片与剧集','播放器','音乐','直播与录制','IPTV 订阅','下载与离线','存储与文件','扫描与识别','账号与连接','跨设备遥控','设置与外观','第三方服务','服务端管理','启动与系统'];
 const groups=[...preferred.filter(g=>presentGroups.includes(g)),...presentGroups.filter(g=>!preferred.includes(g))], idMap=new Map(pages.map(p=>[p.id,p]));
 const groupIcons={'首页与探索':'compass','媒体库':'grid','影片与剧集':'film','音乐':'music','播放器':'play','存储与文件':'folder','扫描与识别':'scan','IPTV 订阅':'tv','直播与录制':'tv','账号与连接':'user','设置与外观':'settings','下载与离线':'download','跨设备遥控':'remote','第三方服务':'link','启动与系统':'bolt'};
 const treeOpen=new Set(); let state={device:'desktop',id:'home',mode:'after'}, redrawBefore=false, previousPage='',previousDevice='',lastAnchor=null;
 const available=d=>pages.filter(p=>p.devices.includes(d));
 const page=()=>idMap.get(state.id);
 const href=(d,id,v)=>'#'+[d,id,v].join('/');
 function go(d,id,v){const target=href(d,id,v);if(location.hash===target)sync();else location.hash=target}
 const capture=(p,d)=>window.atlasEvidence?.[d+'-'+p.id];
 function archive(p,d){let key=archiveKeys[p.id];if(!key||key==='search'&&d!=='phone'||key==='player'&&d==='phone')return null;return '../screenshots/'+d+'-'+key+'.png'}
 function local(path){return (window.atlasRepoRoot||'../../')+path}
 function sync(){
   const [requested,id,mode]=location.hash.slice(1).split('/');
   const d=Object.hasOwn(devices,requested)?requested:(innerWidth<=560?'phone':'desktop');
   let p=idMap.get(id)||idMap.get('home');if(!p.devices.includes(d))p=idMap.get('home');
   state={device:d,id:p.id,mode:Object.hasOwn(views,mode)?mode:'after'};
   const changed=previousPage!==p.id||previousDevice!==d;
   if(changed){redrawBefore=false;treeOpen.clear();treeOpen.add(p.group);get('evidence').open=false;if(previousDevice!==d)get('findPage').value=''}
   previousPage=p.id;previousDevice=d;
   const list=available(d),i=list.indexOf(p);
   get('pageTitle').textContent=p.title;get('group').textContent=p.group;
   get('pos').textContent=(i+1)+' / '+list.length;get('total').textContent=list.length+' 项';
   get('prev').disabled=i===0;get('next').disabled=i===list.length-1;
   get('devices').innerHTML=Object.entries(devices).map(([key,label])=>'<button data-device="'+key+'" aria-pressed="'+(key===d)+'" title="'+(p.devices.includes(key)?'查看'+label+'版':'进入'+label+'图册首页')+'">'+icon(key)+escape(label)+'</button>').join('');
   get('modes').innerHTML=Object.entries(views).map(([key,v])=>'<button data-mode="'+key+'" aria-pressed="'+(state.mode===key)+'">'+v+'</button>').join('');
   renderTree();if(changed&&!get('findPage').value){const active=get('tree').querySelector('[aria-current=page]');if(active){const tree=get('tree'),r=active.getBoundingClientRect(),t=tree.getBoundingClientRect();if(r.bottom>t.bottom||r.top<t.top)tree.scrollTop+=r.top-t.top-60}}
   get('note').textContent=p.overrides?.[d]?.notes||p.notes;get('platformNote').textContent=(d==='phone'&&p.group==='播放器'?'手机播放面板按横屏布局，给视频画面和辅助面板分别留出空间。':deviceTips[d]);
   document.title=p.title+' · '+devices[d]+' · TTPlay 界面图册';renderBoard();renderSources();
 }
 function renderTree(){
   const search=get('findPage').value.trim().toLowerCase();const list=available(state.device);
   const norm=t=>t.toLowerCase().includes(search);
   const renderGroup=g=>{
    const hits=list.filter(p=>p.group===g&&(!search||norm(p.title+' '+p.id+' '+p.group+' '+p.before.title+' '+p.after.title+' '+p.notes)));
    if(!hits.length)return '';const open=treeOpen.has(g)||!!search;
    return '<div class="tree-section"><button class="tree-toggle" data-group="'+escape(g)+'" aria-expanded="'+open+'">'+icon(groupIcons[g]||'server')+tagLabel(g)+'<span class="chev">'+icon('next')+'</span></button>'+(open?'<div class="tree-children">'+hits.map(p=>'<a class="page-link" href="'+href(state.device,p.id,state.mode)+'" '+(state.id===p.id?'aria-current="page"':'')+'>'+escape(p.title)+'</a>').join('')+'</div>':'')+'</div>'
   };
   get('tree').innerHTML=groups.map(renderGroup).join('')||'<p class="nohits">此设备没有匹配的页面。可更换关键词或平台。</p>';
 }
 function tagLabel(s){return '<span>'+escape(s)+'</span>'}
 function frame(p,d,version,compare){
   const real=version==='before'&&!redrawBefore&&capture(p,d);
   const [w,h]=capture(p,d)||(d==='phone'&&(p.kind==='player'||p.group==='播放器')?[844,390]:dimensions[d]);
   const label=version==='after'?'改版效果':real?'现状 · Flutter 组件截帧':'现状 · 源码布局复原';
   const content=real?'<img class="frame-source" alt="'+escape(devices[d]+p.title+'现状截帧')+'" src="'+asset('captures/'+d+'-'+p.id+'.webp')+'">':screen(p,d,version);
   return '<article class="canvas-cell '+d+(w>h?' horizontal':'')+'">'+(compare?'<div class="frame-caption">'+escape(label)+'</div>':'')+'<div class="device-frame" data-width="'+w+'" data-height="'+h+'" aria-label="'+escape(label)+'">'+content+'</div></article>';
 }
 function renderBoard(){
   const p=page(),d=state.device,mode=state.mode,compare=mode==='compare',real=capture(p,d)&&!redrawBefore;
   get('boardTitle').textContent=compare?'同页对照':mode==='after'?'改版预览':'现状预览';
   get('canvases').className=compare?'compare':'';
   get('canvases').innerHTML=(compare?['before','after']:[mode]).map(v=>frame(p,d,v,compare)).join('');
   get('caption').textContent=mode==='after'?'改版设计稿 · 示例内容':compare?'左 / 上为'+(real?'组件截帧':'源码布局复原')+'，右 / 下为改版设计稿':real?'实际 Flutter 组件 · 离屏测试视口':'基于当前源码复原 · 示例内容';
   const fr=get('canvases').querySelector('.device-frame');get('resolution').textContent=devices[d]+' · '+fr.dataset.width+' × '+fr.dataset.height;
   layoutFrames();
 }
 function layoutFrames(){
  const large=get('board').classList.contains('big');
  for(const frame of document.querySelectorAll('.device-frame')){
    const w=Number(frame.dataset.width),h=Number(frame.dataset.height),cell=frame.parentElement;
    const heightLimit=large?Math.max(480,innerHeight-124):Math.max(460,Math.min(790,innerHeight-227));
    const pan=large&&innerWidth<720&&w>900;
    const displayed=pan?Math.min(w,1000):Math.max(10,Math.min(cell.clientWidth-(cell.classList.contains('tablet')?6:0),heightLimit*w/h,w));
    frame.style.width=displayed+'px';frame.style.height=(displayed*h/w)+'px';
    const app=frame.querySelector('.app');if(app){app.style.width=w+'px';app.style.height=h+'px';app.style.transform='scale('+displayed/w+')'}
  }
 }
 function renderSources(){
   const p=page(),d=state.device,c=capture(p,d),arch=archive(p,d);
   const files=[...new Set([...(p.id==='home'&&d==='phone'?['lib/screens/phone/phone_library_screen.dart']:[]),p.source,...(p.sources||[])])];
   get('sources').innerHTML='<p>'+(c?'本页有实际 Flutter 组件截帧。使用模拟视口和测试数据渲染，画面可能只含页面主体。':'本页按当前 Flutter 源码的控件、层级和平台条件绘制。尚无该设备与状态的直接截帧。')+'</p><div class="source-links">'+files.map(s=>'<a href="'+escape(local(s))+'" target="_blank" rel="noopener">'+escape(s)+'</a>').join('')+'</div>'+
   (c?'<button class="source-action" data-original>查看组件原图</button><button class="source-action" data-toggle-source>'+(redrawBefore?'现状使用组件截帧':'现状使用布局复原')+'</button>':'')+(arch?'<button class="source-action" data-archive>查看同类页面历史截图</button>':'');
 }
 function modal(title,html){get('info').querySelector('h2').textContent=title;get('infoContent').innerHTML=html;lastAnchor=document.activeElement;get('info').showModal();get('closeInfo').focus()}
 function openImage(path,title){modal(title,'<img class="large-img" src="'+asset(path)+'" alt="'+escape(title)+'">')}
 function showCoverage(){
   const cols=['phone','tablet','desktop','tv'];get('info').classList.add('matrix-dialog');
   modal('四端覆盖清单','<p>选择单元格可直接打开该页的现状与改版对照。</p><div class="matrix-tools"><input type="search" id="matrixSearch" placeholder="查找页面或模块" aria-label="在覆盖清单中查找"></div><div class="matrix-scroll"><table class="matrix"><thead><tr><th>页面</th>'+cols.map(d=>'<th>'+escape(devices[d])+'</th>').join('')+'</tr></thead><tbody id="matrixRows"></tbody></table></div>');
   const input=get('matrixSearch');
   function draw(){const q=input.value.toLowerCase().trim();let html='';for(const group of groups){const matched=pages.filter(p=>p.group===group&&(group+p.title+p.id).toLowerCase().includes(q));if(!matched.length)continue;html+='<tr class="matrix-group"><th colspan="5">'+escape(group)+'</th></tr>';for(const p of matched){html+='<tr><th scope="row">'+escape(p.title)+'</th>'+cols.map(d=>p.devices.includes(d)?'<td><a data-matrix-link href="'+href(d,p.id,'compare')+'" class="'+(capture(p,d)?'captured':'')+'">'+(capture(p,d)?'组件截帧':'源码复原')+'</a></td>':'<td class="absent" aria-label="该端无此入口">—</td>').join('')+'</tr>'}}get('matrixRows').innerHTML=html||'<tr><td colspan="5">未找到匹配页面。</td></tr>'}
   input.oninput=draw;draw();
 }
 function about(){
   const counts=Object.keys(devices).map(d=>devices[d]+' '+available(d).length+' 项').join('，');
   const allCombos=pages.reduce((sum,p)=>sum+p.devices.length,0);
   modal('设计依据','<h3>本次范围</h3><p>Flutter 客户端共 '+pages.length+' 个页面、任务标签和关键弹层，共 '+allCombos+' 个适用设备组合。'+counts+'。标有「保留实现」的组在当前代码中有页面实现，暂未找到主界面入口。</p>'+
    '<h3>现状图从哪里来</h3><p>'+Object.keys(window.atlasEvidence||{}).length+' 张当前 Flutter 组件截帧使用中文和本地测试数据。其余组合以源码布局复原，逐页列出对应文件。仓库另有 16 张历史截图可在相关页面查看。</p>'+
    '<h3>四端设计取舍</h3><p>观影页面用深色承托海报。手机、平板和桌面的管理页面采用浅底与绿色主按钮，呼应仓库中的手机参考图。手机让续播、选集和扫一扫靠近使用场景。平板利用横屏空间并列资料。桌面保留带文字的侧栏。电视用焦点框和相邻的播放、选集按钮组织遥控路径。</p>'+
    '<p>文件源与媒体库的组织参考 <a href="https://zh.vidhub.okaapps.com/newcomers-guide/" target="_blank" rel="noopener">VidHub 入门指南</a>。首页续播参考 <a href="https://support.firecore.com/hc/en-us/articles/360015608854-Settings-Overview" target="_blank" rel="noopener">Infuse 的 Up Next</a>。遥控焦点参考 <a href="https://developer.android.com/design/ui/tv/guides/styles/focus-system" target="_blank" rel="noopener">Android TV 焦点规范</a>。</p>'+
    '<h3>项目中的参考图</h3><div class="refgrid">'+['微信图片_20261130154317_135_188.jpg','微信图片_20261130154318_136_188.jpg','微信图片_20261130154319_137_188.jpg'].map((n,i)=>'<button data-ref="'+escape(n)+'"><img src="'+asset('../../参考图/'+n)+'" alt="项目手机参考图 '+(i+1)+'"></button>').join('')+'</div>'+
    '<h3>演示素材</h3><p>《山野来信》等片名、观看记录和账号用于版式演示。首页与海报使用内置 ImageGen 生成的无字剧照，主题为山间远行、渡口、列车、雨夜、戏台、沙丘和灯塔。预览中的客户端按钮为静态设计元素。</p>');
 }
 function modalClose(){get('info').close();lastAnchor?.focus?.()}
 function toggleBig(){const big=get('board').classList.toggle('big');document.body.style.overflow=big?'hidden':'';get('enlarge').innerHTML=icon(big?'close':'expand');get('enlarge').setAttribute('aria-label',big?'退出放大':'放大画板');get('enlarge').title=big?'退出放大':'放大画板';layoutFrames()}
 function nav(open){get('sidebar').classList.toggle('open',open);get('scrim').hidden=!open;get('openNav').setAttribute('aria-expanded',String(open))}
 function turnPage(step){const l=available(state.device),p=l[l.indexOf(page())+step];if(p)go(state.device,p.id,state.mode)}
 document.querySelectorAll('[data-glyph]').forEach(el=>el.innerHTML=icon(el.dataset.glyph));
 document.documentElement.style.setProperty('--glacier','url("'+asset('../../assets/login-glacier.webp')+'")');
 get('findPage').oninput=renderTree;get('prev').onclick=()=>turnPage(-1);get('next').onclick=()=>turnPage(1);get('enlarge').onclick=toggleBig;get('about').onclick=about;get('coverage').onclick=showCoverage;get('closeInfo').onclick=modalClose;
 get('info').addEventListener('close',()=>get('info').classList.remove('matrix-dialog'));
 get('info').onclick=e=>{if(e.target===get('info')||e.target.closest('[data-matrix-link]'))modalClose();const ref=e.target.closest('[data-ref]');if(ref){get('info').querySelector('h2').textContent='项目参考图';get('infoContent').innerHTML='<img class="large-img" src="'+asset('../../参考图/'+ref.dataset.ref)+'" alt="项目参考图">'}};
 get('openNav').onclick=()=>nav(!get('sidebar').classList.contains('open'));get('scrim').onclick=()=>nav(false);
 get('tree').onclick=e=>{const g=e.target.closest('[data-group]');if(g){const v=g.dataset.group;treeOpen.has(v)?treeOpen.delete(v):treeOpen.add(v);renderTree()}if(e.target.closest('.page-link'))nav(false)};
 get('devices').onclick=e=>{const b=e.target.closest('[data-device]');if(b)go(b.dataset.device,page().devices.includes(b.dataset.device)?state.id:'home',state.mode)};
 get('modes').onclick=e=>{const b=e.target.closest('[data-mode]');if(b)go(state.device,state.id,b.dataset.mode)};
 get('sources').onclick=e=>{const p=page(),d=state.device;if(e.target.closest('[data-original]'))openImage('captures/'+d+'-'+p.id+'.webp',devices[d]+' · '+p.title+' · 组件原图');if(e.target.closest('[data-archive]'))openImage(archive(p,d),'历史截图 · '+devices[d]+' · 同类页面');if(e.target.closest('[data-toggle-source]')){redrawBefore=!redrawBefore;if(state.mode==='after')go(d,p.id,'before');else{renderBoard();renderSources()}}};
 document.addEventListener('keydown',e=>{if(get('info').open)return;if(e.key==='Escape'){if(get('board').classList.contains('big'))toggleBig();nav(false);if(document.activeElement===get('findPage')){get('findPage').value='';renderTree();get('findPage').blur()}}if(e.key==='/'&&!e.ctrlKey&&!e.metaKey&&e.target.tagName!=='INPUT'){e.preventDefault();if(innerWidth<=820)nav(true);get('findPage').focus()}});
 window.addEventListener('hashchange',sync);new ResizeObserver(layoutFrames).observe(get('canvases'));window.addEventListener('resize',layoutFrames);sync();
})();
