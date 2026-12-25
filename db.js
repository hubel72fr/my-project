window.BalanceDB=(()=>{
 const NAME='v60',VERSION=2;let db;
 const req=r=>new Promise((resolve,reject)=>{r.onsuccess=()=>resolve(r.result);r.onerror=()=>reject(r.error)});
 const tx=(name,mode='readonly')=>db.transaction(name,mode).objectStore(name);
 async function open(){const request=indexedDB.open(NAME,VERSION);request.onupgradeneeded=()=>{const d=request.result;if(!d.objectStoreNames.contains('recipes'))d.createObjectStore('recipes',{keyPath:'id'});if(!d.objectStoreNames.contains('journal'))d.createObjectStore('journal',{keyPath:'id'});if(!d.objectStoreNames.contains('beans'))d.createObjectStore('beans',{keyPath:'id'});if(!d.objectStoreNames.contains('prefs'))d.createObjectStore('prefs',{keyPath:'id'});};db=await req(request);return db}
 function all(name){return req(tx(name).getAll())}
 function put(name,value){return req(tx(name,'readwrite').put(value))}
 function remove(name,id){return req(tx(name,'readwrite').delete(id))}
 function normalizeRecipe(recipe){if(typeof recipe.steps!=='string')return recipe;const steps=recipe.steps.split(/\r?\n/).map(line=>{const m=/^(\d+):([0-5]\d)\s+(\d+|tourner)$/i.exec(line.trim());if(!m)return null;return {time:+m[1]*60+(+m[2]),...(m[3].toLowerCase()==='tourner'?{type:'swirl'}:{type:'pour',weight:+m[3]})}}).filter(Boolean);return {...recipe,steps}}
 async function seed(){const existing=await all('recipes'),ids=existing.map(x=>x.id);for(const r of existing){const fixed=normalizeRecipe(r);if(fixed!==r)await put('recipes',fixed)}for(const r of BALANCE_DATA.defaults)if(!ids.includes(r.id))await put('recipes',r)}
 async function exportAll(){const [recipes,journal,beans,prefs]=await Promise.all(['recipes','journal','beans','prefs'].map(all));return {version:2,exportedAt:new Date().toISOString(),recipes,journal,beans,prefs}}
 async function importAll(data){if(!data||![1,2].includes(data.version??data.v)||!Array.isArray(data.recipes)||!Array.isArray(data.journal))throw Error('Sauvegarde non reconnue');const recipes=data.recipes.map(normalizeRecipe),journal=data.journal,beans=data.beans||[],prefs=data.prefs||[];if(recipes.some(x=>!x||typeof x.id!=='string')||journal.some(x=>!x||typeof x.id!=='string')||beans.some(x=>!x||typeof x.id!=='string'))throw Error('Données invalides');for(const r of recipes)await put('recipes',r);for(const j of journal)await put('journal',j);for(const b of beans)await put('beans',b);for(const p of prefs)await put('prefs',p)}
 return {open,all,put,remove,seed,exportAll,importAll};
})();