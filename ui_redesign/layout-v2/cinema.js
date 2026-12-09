/* Editable HTML concept screens. The fixture data describes layouts only. */
(() => {
 const {icon,escape,asset}=window.atlasUI;
 const films=[
  {title:'夜渡',en:'NIGHT FERRY',pic:'v2/night-ferry.webp',year:'2025',genre:'剧情',length:'108 分钟'},
  {title:'长街微雨',en:'AFTER THE RAIN',pic:'art/rain.webp',year:'2024',genre:'悬疑',length:'124 分钟'},
  {title:'山海之间',en:'BEYOND THE VALLEY',pic:'art/mountains.webp',year:'2025',genre:'纪录片',length:'117 分钟'},
  {title:'南方来信',en:'LETTERS FROM THE SOUTH',pic:'art/train.webp',year:'2026',genre:'剧集',length:'42 分钟 / 集'},
  {title:'风起河西',pic:'v2/hexi.webp',year:'2025',genre:'冒险'},
  {title:'粉墨',pic:'v2/opera.webp',year:'2024',genre:'戏曲'},
  {title:'海线',pic:'v2/sea.webp',year:'2025',genre:'纪录片'},
  {title:'晒秋',pic:'v2/autumn.webp',year:'2026',genre:'剧情'},
  {title:'过客',pic:'v2/stranger.webp',year:'2025',genre:'剧情'}
 ];
 const oldFilms=['山野来信','落日渡口','春日列车','雨夜回声','粉墨人间','风过沙丘','海岸灯塔'],oldPics=['mountains','ferry','train','rain','opera','desert','sea'];
 const times=['42:18','28:09','18:06'];
 const devices={phone:'手机',tablet:'平板',desktop:'桌面',tv:'电视'};
 const idx=v=>'abc'.indexOf(v);
 const clean=a=>(a||[]).map(s=>String(s));
 const txt=v=>escape(v);
 const pict=(path,cl='')=>'<img class="'+cl+'" src="'+asset(path)+'" alt="" draggable="false">';
 const mark=()=>'<span class="v-brand">'+pict('../../assets/dsplay_icon.png')+'<b>DSPLAY</b></span>';
 const route=(id,content,cl='',film='')=>'<button class="'+cl+'" data-page="'+txt(id)+'"'+(film?' data-film="'+txt(film)+'"':'')+'>'+content+'</button>';
 const simple=(content,cl='')=>'<span class="'+cl+'">'+content+'</span>';
 function photo(t,i=0){const f=films.find(m=>t&&String(t).includes(m.title));if(f)return f.pic;const n=oldFilms.findIndex(m=>t&&String(t).includes(m));return n<0?'art/'+oldPics[(i+2)%oldPics.length]+'.webp':'art/'+oldPics[n]+'.webp'}
 const synopses=['最后一班渡轮上，一位归乡的乘客遇见旧友。','雨停之前，老街的住户重新拼起一个失踪夜晚。','沿山脊与海岸前行，记录四季里的人与自然。','一趟南行的列车，连起几封没有署名的信。','穿过河西走廊，一队旅人沿古道寻找故乡。','开锣前的最后一晚，年轻演员第一次登台。','沿着海岸线，跟随渔人走过一个完整的潮汐。','秋收时节，一家人在返乡途中重逢。','在陌生的车站，两个过客分享了一段短途旅程。'];
 function movieData(t){
  const i=films.findIndex(f=>f.title===t);if(i>=0)return {...films[i],story:synopses[i],position:['37:18','42:18','28:09','18:06'][i],duration:['1:48:00','2:04:00','1:57:00','42:00'][i]};
  const j=oldFilms.indexOf(t);if(j>=0)return {title:t,pic:photo(t),year:['2025','2024','2026','2025','2024','2025','2026'][j],genre:['剧情','公路','剧情','悬疑','戏曲','冒险','纪录'][j],story:['一封来信，把远行的女儿带回山村。','一趟沿江旅程，让故人的约定再度浮现。','两位陌生乘客在春日列车上相识。','一段录音，让多年前的雨夜重现。','戏台上的一出老戏，牵动两代人的选择。','旅人沿着旧路，穿过风沙中的村落。','一位守塔人记录四季的潮汐。'][j]};
  return {...films[0],story:synopses[0],position:'37:18',duration:'1:48:00'};
 }
 function heading(title,more=''){return '<div class="v-sub"><h3>'+txt(title)+'</h3>'+(more?route(more,'查看全部 '+icon('next'),'v-more'):'')+'</div>'}
 function act(label,primary=false,go,ic){const t=(ic?icon(ic):'')+txt(label);return go?route(go,t,'v-btn '+(primary?'primary':'')):simple(t,'v-btn '+(primary?'primary':''))}
 const actionBar=(items)=>items?.length?'<div class="v-actions">'+items.map((s,i)=>act(s,!i)).join('')+'</div>':'';
 const tabs=a=>a?.length?'<div class="v-tabs">'+clean(a).map((s,i)=>simple(txt(s),i?'':'active')).join('')+'</div>':'';
 function mediaTabs(p){return '<div class="v-media-tabs">'+['精选','电影','剧集','纪录片'].map((s,i)=>route(i===0?'home':i===2?'series-detail':'library-browse',txt(s),(p.id==='home'?i===0:i===1)?'on':'')).join('')+'</div>'}
 function status(){return '<div class="v-status"><b>9:41</b><span>'+icon('signal')+icon('battery')+'</span></div>'}
 function nav(p,dev,v){
  const small=dev==='phone';
  const items=small?[['home','grid','媒体库'],['phone-servers','server','服务器'],['iptv-channels','tv','直播'],['search','search','搜索'],['settings-hub','settings','设置']]:[['home','home','首页'],['library-browse','grid','媒体库'],['iptv-channels','tv','直播'],['search','search','搜索'],['settings-hub','settings','设置']];
  const current=p.id==='phone-category'||(small&&p.id==='library-browse')?'home':p.id;
  return '<nav class="v-nav">'+(!small?mark():'')+'<div>'+items.map(([id,ic,title])=>route(id,icon(ic)+'<span>'+title+'</span>',current===id?'selected':'')).join('')+'</div>'+(!small&&dev==='desktop'?'<div class="v-nav-profile">'+icon('users')+' 家庭影院</div>':'')+'</nav>'
 }
 function bar(dev,v,menu=false){
  const phone=dev==='phone', handheld=phone||dev==='tablet', showMenu=v==='a'&&handheld;
  const account=showMenu?'<button data-account-menu aria-label="账号菜单" aria-expanded="'+menu+'" class="v-avatar">林</button>':route('settings-hub','林','v-avatar');
  const controls=route('search',icon('search'),'v-icon')+(v==='c'&&handheld?route('auth-camera',icon('scan')+' 扫码登录 TV','v-shortcut'):account);
  return '<div class="v-top">'+(phone?mark():v==='b'?'<b>家庭影院</b>':mediaTabs({id:'home'}))+'<div class="v-tools">'+controls+'</div></div>'+(showMenu?'<div class="v-avatar-menu"'+(menu?'':' hidden')+'>'+route('auth-camera',icon('scan')+' 扫一扫登录 TV')+route('profile-switch',icon('users')+' 切换成员')+'</div>':'');
 }
 function hero(dev,v){
  const f=films[0];const progress=v==='c'?'<div class="v-hero-progress"><i class="v-progress"><i style="width:35%"></i></i><small>37:18 / 1:48:00</small></div>':'';
  return '<section class="v-hero">'+pict(f.pic,'v-photo')+'<div class="v-shade"></div><div class="v-hero-copy"><h2>夜渡</h2><div class="v-film-en">NIGHT FERRY</div>'+(progress||'<p>2025 · 剧情 · 已看到 37:18</p>')+'<div class="v-actions">'+act(v==='c'?'继续播放':'接着看',true,'player','play')+act('影片详情',false,'movie-detail')+'</div></div></section>';
 }
 function resume(list=false){
  return '<div class="v-resume '+(list?'as-list':'')+'">'+films.slice(1,4).map((f,i)=>route('player','<div class="v-still">'+pict(f.pic)+'<i class="v-progress"><i style="width:'+([34,25,56][i])+'%"></i></i></div><div class="v-resume-name"><b>'+f.title+'</b><small>'+(['已看到 '+times[i],'已看到 '+times[i],'第 3 集 · '+times[i]][i])+'</small></div>','v-resume-card',f.title)).join('')+'</div>';
 }
 function posters(list=films.slice(4)){
  return '<div class="v-posters">'+list.map(f=>route('movie-detail','<div class="v-poster-art">'+pict(f.pic)+'</div><b>'+f.title+'</b><small>'+f.year+' · '+f.genre+'</small>','v-poster',f.title)).join('')+'</div>';
 }
 function home(p,dev,v,entry){
  let top=bar(dev,v,entry==='avatar');const h=hero(dev,v),recent=heading('最近入库','library-browse')+posters();let body;
  if(v==='a'){
   const lower='<section class="v-home-pad">'+heading('继续观看')+resume()+(dev==='tv'?'':recent)+'</section>';
   body=top+(dev==='tablet'?'<div class="v-tablet-duo">'+h+'<div>'+heading('继续观看')+resume(true)+'</div></div><section class="v-home-pad">'+recent+'</section>':h+lower);
  } else if(v==='b'){
   const feature='<div class="v-b-feature">'+pict(films[0].pic)+'<div><small>上次观看</small><h2>夜渡</h2><p>家庭电影库 · 已看到 37:18</p>'+act('接着看',true,'player','play')+'</div></div>';
   body=top+'<section class="v-home-pad v-light-home"><div class="v-b-title"><h2>我的媒体库</h2>'+route('search',icon('search')+' 搜索片名或演员','v-searchmini')+'</div>'+mediaTabs({id:'home'})+'<div class="v-b-duo">'+feature+'<div>'+heading('继续观看')+resume(true)+'</div></div>'+recent+'</section>';
  } else {
   const tools='<div class="v-quick">'+route('library-browse',icon('grid')+' 浏览片库')+route('library-collections',icon('layers')+' 影片合集')+route('storage-mounts',icon('server')+' 媒体源')+'</div>';
   body=top+'<div class="v-c-lead">'+h+'<aside><div class="v-next-label">'+icon('clock')+' 继续观看</div>'+resume(true)+'</aside></div><section class="v-home-pad">'+tools+recent+'</section>';
  }
  return nav(p,dev,v)+'<div class="v-main v-home-scroll">'+body+'</div>';
 }
 function imageRows(rows,format){return '<div class="v-image-grid '+format+'">'+(rows||[]).map(([title,s],i)=>'<div><div class="v-art">'+pict(photo(title,i))+'</div><b>'+txt(title)+'</b><small>'+txt(s)+'</small></div>').join('')+'</div>'}
 function rows(list,format='',kind=''){
  return '<div class="v-records '+format+'">'+(list||[]).map(([t,s],i)=>'<div class="v-record">'+(format==='numbered'?'<i class="v-stepnum">'+(i+1)+'</i>':kind==='files'?icon(/\.(mkv|mp4|ts)$/i.test(t)?'file':'folder'):kind==='queue'?pict(photo(t,i),'v-thumb'):'')+'<div><b>'+txt(t)+'</b><small>'+txt(s)+'</small></div>'+(format==='compact'?'':icon('next'))+'</div>').join('')+'</div>';
 }
 function fields(list){return list?.length?'<div class="v-fields">'+list.map(([t,s])=>'<div><b>'+txt(t)+'</b><span>'+txt(s||'请输入')+'</span></div>').join('')+'</div>':''}
 function topTitle(p,d){return '<div class="v-page-title">'+route('home',icon('arrow'),'v-back')+'<h2>'+txt(d.title)+'</h2></div>'}
 function loginSrc(dev,v){return dev==='phone'||dev==='tablet'?route('auth-camera',icon('scan')+' 扫一扫登录 TV','v-setting-scan'):''}
 function auth(p,d,dev,v){
  if(p.id==='auth-camera')return '<div class="v-camera">'+pict('v2/room-'+v+'.webp','v-photo')+topTitle(p,{title:'扫描电视二维码'})+'<div class="v-flash">'+icon('scan')+'对准电视二维码<small>从相册选择</small></div></div>';
  if(p.id==='auth-consent')return '<div class="v-camera">'+pict('v2/room-'+v+'.webp','v-photo')+'<div class="v-consent"><i class="v-handle"></i><h2>登录这台电视？</h2><div class="v-device">'+icon('tv')+'<div><b>客厅电视</b><small>Android TV</small></div></div>'+rows([['服务器','家庭影院'],['账号','示例账号'],['成员','小林']],'compact')+actionBar(['确认授权登录','取消'])+'</div></div>';
  return '';
 }
 function special(p,d,dev,v){
  if(p.id==='auth-camera'||p.id==='auth-consent')return auth(p,d,dev,v);
  if(p.kind==='player'){
   const preview=p.id==='storage-preview', hint=preview?d.hint:[d.movie.position||'00:00',d.movie.duration].filter(Boolean).join(' / ');
   const controls=preview?route('storage-browser',icon('folder')+' 返回目录'):route('player-tracks',icon('caption')+' 字幕')+route('player-speed','1.0×')+route('player-settings',icon('settings'));
   return '<div class="v-play">'+pict(preview?photo(d.hero):d.movie.pic,'v-photo')+'<div class="v-play-gradient"></div><div class="v-play-title">'+route(preview?'storage-browser':'movie-detail',icon('arrow'),'v-back')+' '+txt(preview?d.title:d.movie.title)+'</div><div class="v-hud"><b>'+txt(hint)+'</b><i class="v-progress"><i style="width:35%"></i></i><div class="v-hud-controls">'+icon('pause')+icon('skip')+'<span></span>'+controls+'</div></div></div>';
  }
  return '';
 }
 function structured(p,d,v,plan){
  const chosen=plan.lead,rs=d.rows||[],fs=d.fields||[],acts=d.actions||[],k=p.kind;
  const lead=rs.find(r=>r[0]===chosen)||fs.find(r=>r[0]===chosen);
  const focalText=chosen||lead?.[0]||d.hero||d.title;
  const hint=d.hint||'';
  const list=lead?rs.filter(r=>r!==lead):rs;
  const fieldList=lead?fs.filter(r=>r!==lead):fs;
  const buttons=acts.filter(a=>a!==chosen);const layout=plan.layout;
  const rowsMode=({timeline:'numbered',steps:'numbered',catalog:'tiles',dashboard:'tiles',gallery:'tiles',compact:'compact',index:'compact'})[layout]||'';
  let stage='';
  if(k==='qr'){const trackerCode=p.id==='tracker-device-code';stage=trackerCode?'<div class="v-code">C8FX 4K2M</div>':'<div class="v-qr">'+pict('art/demo-qr.png')+'</div>'}
  if(k==='search')stage='<div class="v-query">'+icon('search')+txt(d.fields?.[0]?.[1]||hint||d.title)+'</div>';
  if(k==='remote'&&p.id==='remote-dpad')stage='<div class="v-dpad"><span>⌃</span><span>‹</span><b>确定</b><span>›</span><span>⌄</span></div>';
  if(k==='accounts')stage='<div class="v-members">'+rs.map(([s])=>'<span>'+txt(s.slice(0,1))+'</span>').join('')+'</div>';
  if(k==='code')stage='<pre class="v-code">'+rs.filter(r=>r[1].includes('=')).map(r=>txt(r[1])).join('\n')+'</pre>';
  if(k==='keyboard')stage='<div class="v-keys">'+['1234567890','qwertyuiop','asdfghjkl','zxcvbnm'].map(l=>'<div>'+[...l].map(s=>'<i>'+s+'</i>').join('')+'</div>').join('')+'</div>';
  if(p.id==='subtitle-style')stage='<div class="v-sample">'+pict('art/mountains.webp')+'<span>'+txt(d.hero||'我们终于，看见了星星。')+'</span></div>';
  const media=['home','detail','music','grid','mini'].includes(k)&&!['about-app','license-detail'].includes(p.id);
  let fill;
  if(k==='schedule')fill='<div class="v-guide">'+rs.map(([s,val])=>'<div><b>'+txt(s)+'</b>'+val.split(/　|\s(?=\d\d:\d\d)/).map(t=>'<span>'+txt(t)+'</span>').join('')+'</div>').join('')+'</div>';
  else if(k==='grid'||k==='home')fill=imageRows(list,layout==='compact'||layout==='index'?'landscape':'');
  else fill=rows(list,rowsMode,k);
  const feature=(media&&d.hero)?'<div class="v-keyart">'+pict(photo(d.hero),'v-photo')+'<div><h3>'+txt(d.hero)+'</h3><small>'+txt(hint)+'</small></div></div>':'';
  const badge=lead&&fs.includes(lead)?'v-input-lead':'';
  const headline=acts.includes(chosen)?act(chosen,true):'<h3>'+txt(focalText)+'</h3>';
  const focus='<section class="v-focal '+badge+'">'+feature+stage+'<div class="v-focus-body">'+headline+(lead?.[1]?'<p>'+txt(lead[1])+'</p>':'')+(!feature&&hint&&k!=='search'&&hint!==focalText?'<small>'+txt(hint)+'</small>':'')+'</div></section>';
  const rest='<div class="v-rest">'+(d.sections?.length?'<div class="v-index">'+d.sections.map(s=>simple(txt(s))).join('')+'</div>':'')+fields(fieldList)+fill+actionBar(buttons)+'</div>';
  return topTitle(p,d)+tabs(d.tabs)+'<div class="v-arrange '+layout+'">'+focus+rest+'</div>';
 }
 function screen(p,dev,v,opts={}){
  const d={...p.after,...p.overrides?.[dev]?.after};
  if(p.id==='movie-detail'||p.id==='player')d.movie=movieData(opts.film);
  const spec=window.layoutPlans[p.id],plan=(spec.variantsByDevice?.[dev]||spec.variants)[idx(v)];const specific=special(p,d,dev,v);
  const primary=window.primaryLayouts(p,d,dev,v,{route,act,pict,icon,photo,txt,heading,posters,topTitle,loginSrc});
  const isHome=p.id==='home';const mainNav=['settings-hub','library-browse','phone-category','iptv-channels','search','phone-servers','downloads-queue'].includes(p.id);
  let content;
  if(isHome)content=home(p,dev,v,opts.entry);
  else if(specific)content=specific;
  else if(p.id==='settings-hub'&&opts.entry==='settings')content=nav(p,dev,v)+'<div class="v-main v-setting-entry-scene">'+primary+'</div>';
  else if(p.kind==='startup')content='<div class="v-launch"><div class="v-launch-mark">'+mark()+'</div><div>'+structured(p,d,v,plan)+'</div></div>';
  else if(p.kind==='mini')content=nav(p,dev,v)+'<div class="v-main v-mini">'+heading('我的音乐')+posters()+ '<div class="v-musicbar">'+pict('art/mountains.webp')+'<div><b>'+txt(d.hero)+'</b><small>'+txt(d.hint)+'</small></div>'+route('music-now',icon('pause'),'v-icon')+route('music-queue',icon('skip'),'v-icon')+'</div></div>';
  else if(p.kind==='overlay'||(p.group==='播放器'&&p.id!=='player-mac-pip'))content='<div class="v-overlay-scene">'+(p.group==='播放器'?pict(films[0].pic,'v-photo'):'<div class="v-under">'+heading(p.group)+rows((d.rows||[]).slice(0,3))+'</div>')+'<div class="v-overlay-panel">'+structured(p,d,v,plan)+'</div></div>';
  else content=(mainNav?nav(p,dev,v):'')+'<div class="v-main '+(primary?'':'v-document')+'">'+(primary||structured(p,d,v,plan))+'</div>';
  return '<div class="v-screen '+dev+' v-'+v+' type-'+p.kind+' page-'+p.id+' lay-'+plan.layout+'">'+(dev==='phone'&&p.kind!=='player'?status():'')+content+'</div>';
 }
 window.designV2={screen,icon,escape,asset,devices};
})();
