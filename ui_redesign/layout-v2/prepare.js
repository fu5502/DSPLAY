window.layoutPlans={};
if(!window.atlasAssets)window.atlasAssets=new Proxy({},{
 get(target,key){
  if(typeof key!=='string')return undefined;
  if(key.startsWith('v2/'))return 'art/'+key.slice(3);
  if(key.startsWith('ref/'))return '../mobile-tv-login/'+key.slice(4);
  if(key.startsWith('art/')||key.startsWith('captures/'))return '../atlas/'+key;
  return key;
 }
});
