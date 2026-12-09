/* Render a design board at the device's logical viewport. All media and account contents are local examples. */
(() => {
 const paths={
  home:'M3 10.5 12 3l9 7.5 M5 9v11h5v-6h4v6h5V9',
  grid:'M3 3h7v7H3z M14 3h7v7h-7z M3 14h7v7H3z M14 14h7v7h-7z',
  compass:'M12 2a10 10 0 1 1-.01 0 M16 8l-2.5 5.5L8 16l2.5-5.5z',
  search:'M10.5 3a7.5 7.5 0 1 1-.01 0 M16 16l5 5',
  folder:'M3 6h6l2 2h10v11H3z',files:'M4 6h6l2 2h9v11H4z M6 3h6l2 2h4',
  film:'M3 6h18v14H3z M3 10h18 M6 6l3 4 M12 6l3 4 M17 6l3 4',
  monitor:'M3 4h18v13H3z M12 17v4 M8 21h8',desktop:'M3 4h18v13H3z M12 17v4 M8 21h8',
  tv:'M3 6h18v13H3z M8 22h8 M9 2l3 4 3-4',
  phone:'M8 2h8a2 2 0 0 1 2 2v16a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2z M10 18h4',
  tablet:'M3 4h18v16H3z M10 17h4',settings:'M3 6h9m4 0h5 M3 12h3m4 0h11 M3 18h11m4 0h3 M12 3v6 M6 9v6 M14 15v6',
  music:'M9 18V5l11-2v12 M9 9l11-2 M6 16a3 3 0 1 1-.01 0 M17 13a3 3 0 1 1-.01 0',
  play:'M7 4l13 8-13 8z',pause:'M8 5v14 M16 5v14',skip:'M5 5l12 7-12 7z M20 5v14',
  volume:'M3 10h4l5-5v14l-5-5H3z M15 8q5 4 0 8 M18 5q8 7 0 14',
  user:'M12 3a4 4 0 1 1-.01 0 M4 21v-2a8 8 0 0 1 16 0v2',
  users:'M9 3a4 4 0 1 1-.01 0 M2 20v-2a7 7 0 0 1 14 0v2 M17 4q6 4 0 8 M18 14q4 1 4 6',
  download:'M12 3v12 M7 10l5 5 5-5 M4 16v4h16v-4',
  server:'M3 4h18v6H3z M3 14h18v6H3z M6 7h2 M6 17h2',
  link:'M10 7l2-2a5 5 0 0 1 7 7l-2 2 M14 17l-2 2a5 5 0 0 1-7-7l2-2 M8 16l8-8',
  edit:'m5 15 11-11 4 4L9 19l-5 1z M14 6l4 4',book:'M3 4q6-2 9 1 4-3 9-1v15q-5-2-9 1-4-3-9-1z M12 5v15',
  expand:'M3 9V3h6 M15 3h6v6 M21 15v6h-6 M9 21H3v-6',
  frame:'M3 8V4h5 M16 4h5v4 M21 16v4h-5 M8 20H3v-4 M7 8h10v8H7z',
  prev:'m14 5-7 7 7 7',next:'m9 5 7 7-7 7',down:'m5 9 7 7 7-7',menu:'M3 6h18 M3 12h18 M3 18h18',close:'m5 5 14 14 M19 5 5 19',
  more:'M4 12h1 M11.5 12h1 M19 12h1',check:'m4 12 5 5 11-12',
  clock:'M12 2a10 10 0 1 1-.01 0 M12 6v6l4 2',remote:'M9 2h6a3 3 0 0 1 3 3v14a3 3 0 0 1-3 3H9a3 3 0 0 1-3-3V5a3 3 0 0 1 3-3z M12 6a2 2 0 1 1-.01 0 M10 15h4',
  layers:'m3 8 9-5 9 5-9 5z M3 12l9 5 9-5 M3 16l9 5 9-5',headset:'M3 14v-2a9 9 0 0 1 18 0v2 M3 12h4v7H3z M17 12h4v7h-4z',
  heart:'M12 20 4 12C-1 5 7 1 12 7c5-6 13-2 8 5z',signal:'M2 8q10-10 20 0 M5 12q7-7 14 0 M8 16q4-4 8 0 M12 20h.1',battery:'M2 7h17v10H2z M22 10v4',arrow:'M20 12H4 M10 6l-6 6 6 6',bolt:'m13 2-9 12h6l-1 8 11-14h-7z',split:'M3 4h18v16H3z M12 4v16',
  file:'M5 2h9l5 5v15H5z M14 2v6h5',caption:'M2 5h20v14H2z M5 11h5 M12 11h6 M5 15h13',cloud:'M6 18a4 4 0 1 1 0-8 6 6 0 0 1 12-1 4.5 4.5 0 0 1 0 9z',
  scan:'M3 8V3h5 M16 3h5v5 M21 16v5h-5 M8 21H3v-5 M5 12h14'
 };
 function icon(name){return '<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"><path d="'+(paths[name]||paths.layers)+'"/></svg>'}
 const escape=value=>String(value??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
 const asset=path=>window.atlasAssets?.[path]||path;
 const titles=['山野来信','落日渡口','春日列车','雨夜回声','粉墨人间','风过沙丘','海岸灯塔'];
 const images=['mountains','ferry','train','rain','opera','desert','sea'];
 function art(name,index=0){const match=titles.findIndex(t=>String(name||'').includes(t));return asset('art/'+images[match>=0?match:index%images.length]+'.webp')}
 function picture(title,i,cls=''){return '<img class="'+cls+'" src="'+art(title,i)+'" alt="" draggable="false">'}
 function tag(text,cls=''){return '<span class="'+cls+'">'+escape(text)+'</span>'}
 function glyphFor(text){for(const [pattern,name] of [[/服务器|NAS|服务端/,'server'],[/文件|路径|目录|文件夹/,'folder'],[/影片|视频|电影|剧集|播放/,'film'],[/账户|账号|档案|家庭/,'user'],[/网盘|夸克|云端/,'cloud'],[/字幕|语言/,'caption'],[/音|声/,'headset'],[/更新|下载|备份/,'download'],[/连接|地址|来源/,'link'],[/直播|频道|电视/,'tv'],[/设置|外观|选项/,'settings'],[/时间|进度|计划/,'clock']])if(pattern.test(text))return name;return 'layers'}
 function actions(arr=[],cinema=false){return arr.length?'<div class="app-actions">'+arr.map((v,i)=>'<span class="mock-button '+(!i?'primary':'')+'">'+(cinema&&!i?icon('play'):'')+escape(v)+'</span>').join('')+'</div>':''}
 const tabs=(a=[])=>a.length?'<div class="app-tabs">'+a.map((v,i)=>tag(v,i===(a.selectedIndex||0)?'on':'')).join('')+'</div>':'';
 const textHint=s=>s?'<p class="app-hint">'+escape(s)+'</p>':'';
 const heading=s=>s?'<h3 class="app-subhead">'+escape(s)+'</h3>':'';
 function cards(rows,wide=false){return '<div class="media-cards '+(wide?'wide':'')+'">'+rows.map(([t,s],i)=>'<div class="media-card"><div class="card-art">'+picture(t,i+1)+(wide?'<div class="card-progress"><i style="width:'+([56,34,70,24,63,29,18][i%7])+'%"></i></div>':'')+'</div><b>'+escape(t)+'</b><small>'+escape(s)+'</small></div>').join('')+'</div>'}
 function hero(d,home){const title=d.hero||d.title;return '<div class="film-hero">'+picture(title,0,'hero-image')+'<div class="hero-shade"></div><div class="hero-copy">'+(home?'<span class="hero-brow">'+icon('film')+' '+(d.hero==='山野来信'?'继续观看':'影片推荐')+'</span>':'')+'<h2>'+escape(title)+'</h2>'+textHint(d.hint)+actions(d.actions,true)+'</div></div>'}
 function navInfo(p){if(p.group.includes('直播')||p.group.includes('IPTV'))return '直播';if(p.group.includes('设置')||p.group.includes('第三方')||p.group.includes('账号'))return '设置';if(p.group.includes('存储')||p.group.includes('管理')||p.group.includes('扫描'))return '媒体源';if(p.group.includes('下载'))return '下载';if(p.id.includes('search'))return '搜索';if(p.id==='home')return '首页';return '媒体库'}
 const navIcons={'首页':'home','媒体库':'grid','探索':'compass','直播':'tv','下载':'download','设置':'settings','媒体源':'server','搜索':'search','服务器':'server','我的':'user'};
 const logo=()=>'<span class="app-wordmark"><img src="'+asset('../../assets/dsplay_icon.png')+'" alt="">DSPLAY</span>';
 function appNav(p,device,old){const phone=device==='phone';const items=phone?(old?['媒体库','服务器','直播','搜索','设置']:['媒体库','服务器','直播','搜索','我的']):['首页','媒体库','探索','直播','搜索',...(device==='tv'?[]:['下载']),'设置'];
   let active=navInfo(p);if(phone&&active==='首页')active='媒体库';if(active==='媒体源')active=phone?'服务器':'设置';if(phone&&!old&&active==='设置')active='我的';
   return '<div class="app-nav">'+(!phone?logo():'')+'<div class="navitems">'+items.map(v=>'<div class="navitem '+(active===v?'active':'')+'">'+icon(navIcons[v])+tag(v)+'</div>').join('')+'</div>'+(!phone&&!old&&device==='desktop'?'<div class="app-profile"><i>家</i><span>家庭影院</span></div>':'')+'</div>'}
 function status(){return '<div class="phone-status"><b>9:41</b><span>'+icon('signal')+icon('battery')+'</span></div>'}
 function rows(items=[],style='list'){return '<div class="data-rows '+style+'">'+items.map(([name,value],i)=>{
   const media=style==='results'||style==='queue';
   const left=media?picture(name,(i+1)%7,'row-thumb'):style==='files'?'<i class="row-ico">'+icon(/\.(mkv|mp4|mov|ts)$/i.test(name)?'file':'folder')+'</i>':style==='choice'?'<i class="radio '+(/已选|当前|使用中/.test(value)?'chosen':'')+'"></i>':'<i class="row-ico">'+icon(glyphFor(name))+'</i>';
   const end=style==='settings'&&/^(开启|打开|关闭|已开|已关)/.test(value)?'<i class="switch '+(/开/.test(value)?'yes':'')+'"></i>':style==='log'?'':icon('next');
   return '<div class="data-row">'+left+'<div><b>'+escape(name)+'</b>'+(value?'<small>'+escape(value)+'</small>':'')+(/\d+%/.test(value)&&style==='queue'?'<div class="bar"><i style="width:'+parseInt(value.match(/\d+(?=%)/)?.[0]||'0')+'%"></i></div>':'')+'</div>'+end+'</div>'}).join('')+'</div>'}
 function fields(list=[]){return list.length?'<div class="fields">'+list.map(([name,value])=>'<label><b>'+escape(name)+'</b><span>'+escape(value||'请输入')+'</span></label>').join('')+'</div>':''}
 function sections(arr=[]){return arr.length?'<div class="section-index">'+arr.map((v,i)=>tag(v,i?'':'on')).join('')+'</div>':''}
 function search(d){const field=d.fields?.[0],query=field?.[1]||d.hint||d.title;return (field?textHint(d.hint)+'<b class="query-label">'+escape(field[0])+'</b>':'')+'<div class="search-input">'+icon('search')+tag(query)+'</div>'+tabs(d.tabs)+fields(d.fields?.slice(1))+sections(d.sections)+rows(d.rows,'results')+actions(d.actions)}
 function qr(d,p){
   const camera=p.id==='auth-camera';const code=p.id==='tracker-device-code';const img=camera?'<div class="scan-finder">'+icon('scan')+'</div>':code?'<strong class="pair-code">C8FX 4K2M</strong>':'<img class="demo-code" src="'+asset('art/demo-qr.png')+'" alt="演示二维码">';
   return '<div class="pair-layout"><div class="qr-card">'+img+'</div><div>'+textHint(d.hint)+tabs(d.tabs)+rows(d.rows)+fields(d.fields)+actions(d.actions)+'</div></div>'
 }
 function player(d){return '<div class="player-scene">'+picture(d.hero||d.title,0,'hero-image')+'<div class="player-ghost"></div><div class="player-name">'+icon('arrow')+escape(d.title)+'</div><div class="play-mid">'+icon('pause')+'</div><div class="player-hud"><div class="timeline"><i></i></div><div class="hud-line">'+icon('pause')+icon('skip')+tag(d.hint||'37:18 / 1:30:00')+'<span class="hud-space"></span>'+icon('volume')+icon('caption')+icon('expand')+'</div>'+actions(d.actions)+'</div></div>'}
 function music(d,p){if(p.id==='music-lyrics')return '<div class="lyrics">'+textHint(d.hint)+(d.rows||[]).map(([k,v])=>'<p class="'+(v.includes('正在')?'current':'')+'">'+escape(k)+'</p>').join('')+actions(d.actions)+'</div>';
   return '<div class="album">'+picture(d.hero||d.title,2,'album-cover')+'<div>'+heading(d.hero||d.title)+textHint(d.hint)+actions(d.actions)+'</div></div>'+tabs(d.tabs)+sections(d.sections)+rows(d.rows,'queue')
 }
 function panel(d,p){
  const k=p.kind;let content='';
  if(k==='schedule'){content=tabs(d.tabs)+textHint(d.hint)+'<div class="epg-clock"><b>频道</b><b>19:30</b><b>20:00</b><b>20:30</b></div><div class="epg">'+(d.rows||[]).map(([ch,s])=>'<div class="epg-row"><b>'+escape(ch)+'</b><div>'+s.split(/　|\s(?=\d\d:\d\d)/).map(t=>tag(t)).join('')+'</div></div>').join('')+'</div>'+actions(d.actions)}
  else if(k==='qr')content=qr(d,p);
  else if(k==='search')content=search(d);
  else if(k==='accounts')content=textHint(d.hint)+'<div class="accounts">'+(d.rows||[]).map(([name,v])=>'<div><i>'+escape(name.slice(0,1))+'</i><b>'+escape(name)+'</b><small>'+escape(v)+'</small></div>').join('')+'</div>'+actions(d.actions);
  else if(k==='remote'&&p.id==='remote-control')content=tabs(d.tabs)+'<div class="remote-now">'+picture(d.hero||d.title,2)+'<div>'+heading(d.hero||d.rows?.[0]?.[0])+textHint(d.rows?.find(r=>/进度/.test(r[0]))?.[1]||d.hint)+'<div class="timeline"><i></i></div>'+actions(d.actions)+'</div></div>'+rows(d.rows);
  else if(k==='remote')content=tabs(d.tabs)+textHint(d.hint)+'<div class="controlpad"><span>⌃</span><span>‹</span><b>确定</b><span>›</span><span>⌄</span></div>'+rows(d.rows)+actions(d.actions);
  else if(k==='music')content=music(d,p);
  else if(k==='keyboard')content=textHint(d.hint)+'<div class="keyboard">'+['1234567890','qwertyuiop','asdfghjkl','zxcvbnm'].map(row=>'<div>'+[...row].map(ch=>tag(ch)).join('')+'</div>').join('')+'</div>'+actions(d.actions);
  else if(k==='startup')content='<div class="splash-logo">'+logo()+'</div>'+textHint(d.hint)+rows(d.rows);
  else if(k==='code')content=textHint(d.hint)+'<div class="codebox">'+(d.rows||[]).map(([t,v])=>'<p><i>'+escape(t)+'</i> '+escape(v)+'</p>').join('')+'</div>'+actions(d.actions);
  else if(k==='split'&&p.id==='iptv-channels')content=textHint(d.hint)+tabs(d.tabs)+'<div class="channel-layout"><div class="channel-preview">'+picture('海岸灯塔',6)+tag(d.rows?.[0]?.[0]||'直播')+'</div>'+rows(d.rows)+'</div>'+actions(d.actions);
  else {
    const type=['files','choice','settings','queue','log'].includes(k)?k:'list';
    const bespoke=p.id==='theme-editor'?'<div class="palette"><b>界面配色</b><i></i><i></i><i></i><i></i></div>':p.id==='subtitle-style'?'<div class="subtitle-demo">'+picture('山野来信',0)+tag(d.hero||'穿过这片山林，就能听到回声。')+'</div>':p.id==='about-app'?'<div class="about-logo">'+logo()+'</div>':p.id==='live-program-detail'?'<div class="channel-preview">'+picture(d.hero,0)+tag(d.hero)+'</div>':'';
    content=textHint(d.hint)+tabs(d.tabs)+sections(d.sections)+bespoke+fields(d.fields)+rows(d.rows,type)+actions(d.actions);
  }
  return content;
 }
 function body(p,d,old){
  if(p.kind==='mini')return heading('我的片库')+cards(titles.slice(1,5).map(t=>[t,'家庭收藏']))+'<div class="mini-music">'+picture(d.hero,2)+'<div><b>'+escape(d.hero)+'</b><small>'+escape(d.hint)+'</small></div>'+icon('pause')+icon('skip')+'</div>';
  if(p.kind==='player')return player(d);
  if(p.kind==='home'){
   const r=d.rows||[], s=d.sections||[];return tabs(d.tabs)+hero(d,true)+'<div class="library-content">'+heading(s[0])+cards(r,true)+(s.length>1?heading(s[1])+cards(titles.slice(1).map((t,i)=>[t,['剧情 · 电影','剧情 · 剧集','悬疑 · 剧集','戏曲 · 电影','冒险 · 电影','纪录片'][i]])): '')+'</div>'
  }
  if(p.kind==='grid')return textHint(d.hint)+tabs(d.tabs)+fields(d.fields)+sections(d.sections)+actions(d.actions)+cards(d.rows||[]);
  if(p.kind==='detail'&&p.group!=='设置与外观'&&p.id!=='live-program-detail')return hero(d,false)+'<div class="library-content">'+tabs(d.tabs)+sections(d.sections)+rows(d.rows)+'</div>';
  return panel(d,p);
 }
 const topIds=new Set(['home','home-empty','explore','library-browse','library-recommended','library-genres','library-collections','library-playlists','search','search-idle','search-empty','iptv-channels','phone-servers','phone-server-libraries','phone-category','live-guide','live-now','live-recordings','downloads-queue','downloads-films','downloads-music','downloads-shows','settings-hub','music-mini']);
 function screen(p,device,version){
  const old=version==='before',d={...p[version],...p.overrides?.[device]?.[version]};const isRoot=topIds.has(p.id);
  const selected={'library-browse':'浏览','library-collections':'合集','library-genres':'类型','library-playlists':'播放列表','downloads-shows':'电视剧','downloads-films':'电影','downloads-music':'音乐','remote-dpad':'方向键','remote-catalog':'媒体','auth-register':'注册','phone-category':'电影','live-recordings':'录制','live-now':'播出'};
  if(d.tabs){d.tabs=[...d.tabs];d.tabs.selectedIndex=Math.max(0,d.tabs.findIndex(t=>selected[p.id]&&t.includes(selected[p.id])))}
  const inPlayer=p.group==='播放器'&&p.id!=='player';const modal=p.kind==='overlay'||inPlayer;
  const noShell=['startup','qr','player'].includes(p.kind)||/^auth-|^startup-/.test(p.id);
  const daytime=!old&&device!=='tv'&&/存储|扫描|设置与|管理|家庭媒体源|跨设备|第三方|下载与|账号与/.test(p.group)&&!/^auth-/.test(p.id)&&p.kind!=='player';
  const appClass=['app',device,old?'current':'proposal',daytime?'day':'','kind-'+p.kind,modal?'modal-view':'',isRoot?'root-view':'sub-view',noShell?'no-shell':'','id-'+p.id,device==='tv'?'focus-demo':''].join(' ');
  const normalHeader=p.kind==='player'||p.kind==='startup'?'':'<div class="screen-bar">'+(!isRoot?icon('arrow'):'')+'<strong>'+escape(d.title)+'</strong>'+(isRoot?'<span class="bar-end">'+icon('search')+'<i class="userdot">家</i></span>':'')+'</div>';
  let content;
  if(modal){
    const back=inPlayer?'<div class="modal-picture">'+picture('山野来信',0)+'</div>':'<div class="underlay"><div>'+icon(glyphFor(p.group))+escape(p.group)+'</div><i></i><i></i><i></i></div>';
    content=back+'<div class="veil"><section class="sheet"><i class="handle"></i><div class="sheet-head"><h2>'+escape(d.title)+'</h2>'+icon('close')+'</div>'+panel(d,p)+'</section></div>';
  }else{
    const cinema=['home','detail','player'].includes(p.kind)&&p.id!=='about-app'&&p.id!=='license-detail'&&p.id!=='live-program-detail';
    const auth=/^auth-(entry|password|register)$/.test(p.id);
    content=(isRoot?appNav(p,device,old):'')+'<div class="app-main '+(auth?'auth-wall':'')+'"><div class="app-scroll">'+(auth?'<div class="auth-card"><div class="auth-intro">'+logo()+'<h2>'+escape(d.title)+'</h2></div><div>'+panel(d,p)+'</div></div>':normalHeader+'<div class="'+(cinema?'cinema':'content')+'">'+body(p,d,old)+'</div>')+'</div></div>';
  }
  return '<div class="'+appClass+'">'+(device==='phone'&&p.kind!=='player'?status():'')+content+'</div>'
 }
 window.atlasUI={icon,escape,asset,screen};
})();
