/* Every concept uses the same coordinate system and content as its current view. */
(() => {
 const {asset,escape,screen} = window.atlasUI;
 const variants = ['a','b','c'];
 const sizes = {phone:[390,844],tablet:[1024,768],desktop:[1280,800],tv:[1280,720]};
 const devices = {phone:'手机',tablet:'平板',desktop:'Desktop',tv:'TV'};
 const generic = {
   a:['行间留白','将一处文字下移 2 px，调整与上方内容的距离。'],
   b:['文字层级','原位略加重一处标题的笔画。'],
   c:['局部分隔','在已有控件或分组内增加一条细边。']
 };
 function dimensions(p,dev){
   return window.layoutCaptures[dev+'-'+p.id] || (dev==='phone'&&(p.kind==='player'||p.group==='播放器')?[844,390]:sizes[dev]);
 }
 function proposal(p,dev,v){
   const native=window.microArtwork[dev+'-'+p.id]?.[variants.indexOf(v)];
   return native || {name:generic[v][0],why:generic[v][1]};
 }
 function view(p,dev,v){
   const key=dev+'-'+p.id,[w,h]=dimensions(p,dev),captured=Boolean(window.layoutCaptures[key]);
   let content;
   if(captured){
     content='<img class="baseline-image" src="'+asset('captures/'+key+'.webp')+'" alt="'+escape(p.title)+'运行截图" draggable="false">';
     if(v!=='current'){
       const data=proposal(p,dev,v),[x,y,width,height]=data.box;
       content+='<img class="micro-patch" alt="" draggable="false" src="data:image/png;base64,'+data.png+'" style="left:'+x+'px;top:'+y+'px;width:'+width+'px;height:'+height+'px">';
     }
   }else{
     content=screen(p,dev,'before');
   }
   return '<div class="micro-frame canvas-cell '+dev+(w>h?' horizontal':'')+'" data-key="'+key+'" data-design="'+v+'" style="width:'+w+'px;height:'+h+'px">'+content+'</div>';
 }
 const selectors={
   a:['.sheet .data-row small','.sheet .fields b','.sheet .app-hint','.data-row small','.media-card b','.fields label b','.hero-copy .app-hint','.pair-layout p','.app-hint','.sheet-head h2','.screen-bar strong'],
   b:['.sheet-head h2','.hero-copy h2','.pair-layout h2','.app-subhead','.data-row b','.fields label b','.screen-bar strong','.mini-music b'],
   c:['.sheet .mock-button.primary','.app-tabs .on','.fields label span','.mock-button.primary','.data-row','.mini-music','.sheet-head h2','.screen-bar strong']
 };
 function applyLocal(frame,card){
   const version=frame.dataset.design;if(version==='current'||!frame.querySelector('.app'))return;
   const rect=frame.getBoundingClientRect();
   const onScreen=node=>{const r=node.getBoundingClientRect();return r.width>0&&r.height>0&&r.top>=rect.top-.5&&r.bottom<rect.bottom+1&&r.left>=rect.left-.5&&r.right<=rect.right+1};
   const choose=selector=>Array.from(frame.querySelectorAll(selector)).find(onScreen);
   const node=selectors[version].map(choose).find(Boolean)||Array.from(frame.querySelectorAll('h2,h3,b,.app-hint,span,.ic')).find(onScreen);
   if(!node)return;
   const marked=frame.querySelector('.local-target');
   if(marked&&marked!==node)marked.classList.remove('local-target','local-edge','local-rule');
   node.classList.add('local-target');
   const edge=node.matches('.mock-button,.app-tabs .on,.fields label span,.mini-music');
   if(version==='c')node.classList.add(edge?'local-edge':'local-rule');
   const text=(node.matches('.data-row')?node.querySelector('b')?.textContent:node.textContent)||'当前控件';
   const short='「'+text.trim().slice(0,16)+(text.trim().length>16?'…':'')+'」';
   const note=version==='a'?short+'下移 2 px，调整与上一行的距离。':version==='b'?short+'略加重笔画，字号、行高沿用现版。':edge?short+'沿原控件边界增加一条细灰边。':short+'下沿增加一条淡分隔线，帮助分清相邻内容。';
   if(card){
     card.querySelector('.boardnote').textContent=note;
     if(!card.querySelector('[data-open]'))card.querySelector('.variant-title strong').textContent=version==='c'?(edge?'控件细边':'行间分隔'):generic[version][0];
   }
 }
 function region(frame){
   const key=frame.dataset.key,v=frame.dataset.design;
   const meta=window.microArtwork[key]?.[variants.indexOf(v)];
   if(meta)return meta.box;
   const target=frame.querySelector('.local-target');if(!target)return [0,0,frame.offsetWidth,52];
   const r=target.getBoundingClientRect(),f=frame.getBoundingClientRect(),scale=f.width/frame.offsetWidth;
   return [(r.left-f.left)/scale,(r.top-f.top)/scale,r.width/scale,r.height/scale];
 }
 window.microUI={devices,dimensions,proposal,view,applyLocal,region};
})();
