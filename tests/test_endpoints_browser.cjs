const fs = require('fs'), vm = require('vm'), assert = require('assert/strict');
const store = new Map();
const ctx = vm.createContext({localStorage:{getItem:k=>store.get(k)||null,setItem:(k,v)=>store.set(k,v)}});
vm.runInContext(fs.readFileSync(process.argv[2]||'public/app.js','utf8'), ctx);
const point = (codigo,x,y,temCoord=true)=>({codigo,lat:y/100,lon:x/100,temCoord,endereco:'',cidade:'',prazo:'',ar:false,caixa:true});
const run = (paradas,prioritarios)=>JSON.parse(ctx.rotaOrdenar(JSON.stringify({baseTexto:'',baseLat:0,baseLon:0,paradas,prioritarios})));
const dist = (a,b)=>{
  const r=Math.PI/180, dLat=(b.lat-a.lat)*r,dLon=(b.lon-a.lon)*r;
  return 12742*Math.asin(Math.sqrt(Math.sin(dLat/2)**2+Math.cos(a.lat*r)*Math.cos(b.lat*r)*Math.sin(dLon/2)**2));
};
function cost(points) {
  let a=point('BASE',0,0), sum=0;
  for(const b of points){sum+=dist(a,b);a=b}
  return sum+dist(a,point('BASE',0,0));
}
function* permutations(a){
  if(a.length===0){yield [];return}
  for(let i=0;i<a.length;i++)for(const p of permutations(a.filter((_,j)=>i!==j)))yield [a[i],...p];
}
const urg=point('URG',7,6), normal=[point('A',3,1),point('B',7,3),point('C',4,4),point('D',2,1)];
const actual=run([urg,...normal],['URG']);
const best=Math.min(...[...permutations(normal)].map(p=>cost([urg,...p])));
assert.equal(actual.rota[0].codigo,'URG');
assert.deepEqual(actual.rota.map(x=>x.codigo).sort(),['A','B','C','D','URG']);
assert(Math.abs(actual.totalKm-best)<1e-7,`fixture: ${actual.totalKm}, optimum: ${best}`);
console.log('PASS actual browser fixture',actual.totalKm,best);
function greedy(start,items) {
  const todo=[...items],out=[];let a=start;
  while(todo.length){let j=0;for(let i=1;i<todo.length;i++)if(dist(a,todo[i])<dist(a,todo[j]))j=i;a=todo.splice(j,1)[0];out.push(a)}
  return out;
}
let state=3523;
function sample(){state=(Math.imul(state,1664525)+1013904223)>>>0;return (state%1000)/100}
for(const n of [8,16,32,64])for(let k=0;k<12;k++){
  const pts=Array.from({length:n},(_,i)=>point((i%2===0?'URG':'REG')+i,sample(),sample()));
  const first=greedy(point('BASE',0,0),pts.filter(p=>p.codigo.startsWith('URG')));
  const seed=[...first,...greedy(first.at(-1),pts.filter(p=>p.codigo.startsWith('REG')))];
  const route=run(pts,['URG']);
  assert.deepEqual(route.rota.map(x=>x.codigo).sort(),pts.map(x=>x.codigo).sort());
  assert(route.rota.slice(0,n/2).every(x=>x.codigo.startsWith('URG')));
  assert(route.rota.slice(n/2).every(x=>x.codigo.startsWith('REG')));
  assert(route.totalKm<=cost(seed)+1e-7);
}
console.log('PASS 48 generated mixed-priority routes');
assert.equal(run([],['URG']).rota.length,0);
const partial=run([urg,point('X',0,0,false),normal[0]],['URG']);
assert.deepEqual(partial.rota.map(x=>x.codigo).sort(),['A','URG','X']);
const logs=store.get('rota-mini-ia-observations-v1').trim().split('\n').map(JSON.parse);
assert(logs.slice(0,-2).every(x=>x.cost_objective==='fixed_adjacent_endpoints'&&x.reward===null));
assert(logs.slice(-2).every(x=>x.cost_objective===null&&x.cost_ratio===null&&x.reward===null));
console.log('PASS partial routes preserved, no invalid reward');
