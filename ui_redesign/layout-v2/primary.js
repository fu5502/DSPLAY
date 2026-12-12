/* Main browsing and management surfaces have their own compositions. */
window.primaryLayouts = function(p,d,dev,v,ui){
 const {route,act,pict,icon,photo,txt,heading,posters,topTitle,loginSrc}=ui;
 const grid=items=>'<div class="v-results">'+items.map(([t,s],i)=>route(s.includes('演员')?'actor-detail':s.includes('剧集')?'series-detail':'movie-detail',pict(photo(t,i))+'<div><b>'+txt(t)+'</b><small>'+txt(s)+'</small></div>','v-result',t)).join('')+'</div>';
 const pills=items=>'<div class="v-filterline">'+items.map((s,i)=>'<span class="'+(i?'':'chosen')+'">'+txt(s)+'</span>').join('')+'</div>';
 if(p.id==='auth-device-qr'){
  const entry={a:'打开首页右上角头像，选择「扫一扫登录 TV」。',b:'在设置中点「扫一扫登录 TV」。',c:'点首页右上角「扫码登录 TV」。'}[v];
  const brand='<div class="v-auth-brand">'+pict('../../assets/dsplay_icon.png')+'<b>DSplay</b></div>';
  const code='<div class="v-login-code">'+pict('art/demo-qr.png')+'<small>2 分 41 秒后过期</small></div>';
  const instructions='<div class="v-auth-steps"><div><i>1</i><span><b>用手机打开 DSplay</b><small>'+entry+'</small></span></div><div><i>2</i><span><b>扫码并确认设备</b><small>核对设备名称后，在手机上确认登录。</small></span></div></div>';
  const manual=act('使用账号密码登录',v==='c','auth-password','user');
  return '<div class="v-qr-scene">'+(v==='a'?pict('v2/night-ferry.webp','v-auth-wall'):'')+brand+'<div class="v-pairing"><div class="v-pair-lead"><h2>'+txt(d.title)+'</h2>'+instructions+manual+'</div>'+code+'</div></div>';
 }
 if(p.id==='auth-password'||p.id==='auth-register'||p.id==='auth-entry'){
  const entry=p.id==='auth-entry',register=p.id==='auth-register',partner=dev==='tv'||dev==='desktop'?'auth-device-qr':'auth-password';
  const f=(d.fields||[]).map(([name,hint])=>'<div><b>'+txt(name)+'</b><span>'+txt(hint)+'</span></div>').join('');
  const form=entry?(d.rows||[]).map(([name,hint],i)=>route(i?partner:'home','<i>'+icon(i?'user':'grid')+'</i><span><b>'+txt(name)+'</b><small>'+txt(hint)+'</small></span>'+icon('next'),'v-auth-choice')).join(''):'<div class="v-fields">'+f+'</div><div class="v-actions">'+act(d.actions[0],true,'home')+act(register?'已有账号':'注册账号',false,register?'auth-password':'auth-register')+'</div>';
  const copy=entry?'家庭影院':register?'创建账号':'账号登录';
  return '<div class="v-credentials"><div class="v-credential-art">'+pict('v2/night-ferry.webp','v-photo')+'<div class="v-shade"></div><div class="v-auth-brand">'+pict('../../assets/dsplay_icon.png')+'<b>DSplay</b></div></div><section class="v-credential-form"><small>'+copy+'</small><h2>'+txt(d.title)+'</h2>'+((d.hint&&!entry)?'<p>'+txt(d.hint)+'</p>':'')+form+'</section></div>';
 }
 if(p.id==='movie-detail'){
  const play=act(d.movie.position?'继续播放':'播放影片',true,'player','play'),more=act('更多',false,'media-actions','more');
  const f=d.movie, art=pict(f.pic,'v-photo'), meta='<p>'+[f.year,'中国大陆',f.genre,f.length].filter(Boolean).map(txt).join(' · ')+'</p>';
  const story='<section class="v-story">'+heading('剧情简介')+'<p>'+txt(f.story)+'</p></section>';
  const cast='<section class="v-cast">'+heading('演职员')+'<div>'+['林野','方宁'].map((n,i)=>route('actor-detail','<i>'+n[0]+'</i><span><b>'+n+'</b><small>'+['饰 归乡旅客','饰 渡轮乘客'][i]+'</small></span>')).join('')+'</div></section>';
  const progress='<div class="v-watchline"><div><b>观看进度</b><small>'+[f.position||'尚未播放',f.duration].filter(Boolean).join(' / ')+'</small></div><i class="v-progress"><i style="width:'+(f.position?'35':'0')+'%"></i></i></div>';
  const titles='<h2>'+txt(f.title)+'</h2>'+(f.en?'<div class="v-film-en">'+txt(f.en)+'</div>':'')+meta;
  const deck='<section class="v-film-shelf">'+heading('相似作品')+posters()+'</section>';
  const buttons='<div class="v-actions">'+play+act('从头播放',false,'player')+more+'</div>';
  if(v==='b')return '<div class="v-film-page film-info">'+topTitle(p,d)+'<div class="v-filecard"><div class="v-filecover">'+art+'</div><div>'+titles+progress+buttons+'</div></div><div class="v-editorial-columns">'+cast+story+'</div>'+deck+'</div>';
  if(v==='c')return '<div class="v-film-page film-resume">'+topTitle(p,d)+'<section class="v-film-cover">'+art+'<div class="v-shade"></div><div class="v-film-copy">'+titles+'</div></section><div class="v-play-strip">'+progress+buttons+'</div><div class="v-editorial-columns">'+story+cast+'</div>'+deck+'</div>';
  return '<div class="v-film-page film-poster"><section class="v-film-cover">'+art+'<div class="v-shade"></div>'+route('home',icon('arrow'),'v-back')+'<div class="v-film-copy">'+titles+buttons+'</div></section><div class="v-film-body"><div class="v-editorial-columns">'+story+cast+'</div>'+deck+'</div></div>';
 }
 if(p.id==='library-browse'||p.id==='phone-category'){
  const listing=d.rows||[], cards=listing.map(([t,s],i)=>route('movie-detail','<div class="v-shelf-art">'+pict(photo(t,i))+'</div><b>'+txt(t)+'</b><small>'+txt(s)+'</small>','v-shelf-item',t)).join('');
  const filters='<div class="v-lib-tools">'+act('筛选',v==='c','browse-filters','settings')+act('入库时间',false,'browse-sort','clock')+'</div>';
  const head=topTitle(p,d)+pills(d.tabs||[]);
  if(v==='b')return '<div class="v-lib-page lib-index">'+head+'<div class="v-lib-heading"><h3>全部影片</h3>'+filters+'</div>'+grid(listing)+'</div>';
  if(v==='c')return '<div class="v-lib-page lib-filter">'+head+'<div class="v-lib-shell"><aside>'+heading('筛选与排序')+filters+route('library-genres','影片类型 '+icon('next'))+'</aside><div class="v-shelf-grid">'+cards+'</div></div></div>';
  return '<div class="v-lib-page lib-gallery">'+head+'<section class="v-lib-cover">'+pict(photo(listing[0]?.[0]),'v-photo')+'<div class="v-shade"></div><div><h3>'+txt(listing[0]?.[0])+'</h3><p>'+txt(listing[0]?.[1])+'</p></div></section><div class="v-lib-heading"><h3>全部影片</h3>'+filters+'</div><div class="v-shelf-grid">'+cards+'</div></div>';
 }
 if(p.id==='search'){
  const results=d.rows||[],query='<div class="v-qbox">'+icon('search')+'<b>'+txt(d.hint||'山野')+'</b>'+icon('close')+'</div>';
  const recommended=results[0]||['',''];const actor=results[results.length-1]||['',''];
  const head=topTitle(p,d)+query+pills(d.tabs||[]);
  if(v==='a')return '<div class="v-find-page">'+head+heading('最匹配')+'<div class="v-lib-cover">'+pict(photo(recommended[0]),'v-photo')+'<div class="v-shade"></div><div><h3>'+txt(recommended[0])+'</h3><p>'+txt(recommended[1])+'</p></div></div>'+heading('其他结果')+grid(results.slice(1))+'</div>';
  if(v==='c')return '<div class="v-find-page">'+head+'<div class="v-found-person">'+icon('user')+'<div><b>'+txt(actor[0])+'</b><small>'+txt(actor[1])+'</small></div>'+route('actor-detail','查看作品 '+icon('next'))+'</div>'+heading('影片结果')+grid(results.slice(0,-1))+'</div>';
  return '<div class="v-find-page">'+head+heading('搜索结果')+grid(results)+'</div>';
 }
 if(p.id==='settings-hub'){
  const data=d.rows||[], icons=['user','play','server','layers','download','settings'];
  const links=['profile-switch','playback-settings','storage-mounts','theme-picker','downloads-queue','diagnostic-logs'];
  const tiles=data.map(([name,hint],i)=>i===0&&v!=='a'?'':route(links[i]||'settings-hub','<i>'+icon(icons[i]||'settings')+'</i><span><b>'+txt(name)+'</b><small>'+txt(hint)+'</small></span>'+icon('next'),'v-setting-tile')).join('');
  const user=data[0]||['小林','家庭影院'];
  const featured=v!=='a'?'<div class="v-user-band">'+icon('user')+'<div><h3>'+txt(user[0])+'</h3><small>'+txt(user[1])+'</small></div>'+route('profile-switch','切换成员')+'</div>':'<div class="v-pref-cover">'+pict('v2/night-ferry.webp','v-photo')+'<div class="v-shade"></div><div>'+icon('play')+'<h3>播放与字幕</h3><p>画面、字幕、音轨</p></div></div>';
  return '<div class="v-config-page">'+topTitle(p,d)+featured+(v==='b'?loginSrc(dev,v):'')+'<div class="v-setting-tiles">'+tiles+'</div></div>';
 }
 if(p.id==='storage-mounts'){
  const data=d.rows||[],names=['server','folder','cloud'],targets=['storage-browser','storage-browser','storage-quark'];
  const tile=(pair,i)=>route(targets[i],'<i>'+icon(names[i])+'</i><div><small>'+txt((pair[1]||'').split(' · ')[0])+'</small><h3>'+txt(pair[0])+'</h3><p>'+txt(pair[1])+'</p></div>'+icon('next'),'v-source-card');
  const tiles=v==='b'?[2,1,0].filter(i=>data[i]).map(i=>tile(data[i],i)).join(''):data.map(tile).join('');
  const buttons=act('添加存储',true,'storage-kind','server')+act('授权网盘',false,'storage-quark','cloud');
  return '<div class="v-sources-page">'+topTitle(p,d)+(v==='c'?'<div class="v-source-actions">'+buttons+'</div>':'')+'<div class="v-sources-list">'+tiles+'</div>'+(v==='c'?'':'<div class="v-source-actions">'+buttons+'</div>')+'</div>';
 }
 return '';
};

