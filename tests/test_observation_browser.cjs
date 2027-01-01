const fs=require('fs'),vm=require('vm'),assert=require('assert/strict');
const key='rota-mini-ia-observations-v1';
const state=new Map();
function load(file,store=state) {
  const ctx=vm.createContext({localStorage:{getItem:k=>store.get(k)??null,setItem:(k,v)=>store.set(k,v)}});
  vm.runInContext(fs.readFileSync(file,'utf8'),ctx);
  return ctx;
}
const file=process.argv[2]||'public/app.js';
const base=process.env.ROTA_BASE_APP ? load(process.env.ROTA_BASE_APP,new Map()) : null;
const point=(n,lat,lon,temCoord=true)=>({codigo:'PRIVATE-'+n,endereco:'PRIVATE-ADDRESS',cidade:'PRIVATE-CITY',prazo:'PRIVATE-DATE',ar:false,caixa:true,lat,lon,temCoord});
const points=[point('1',.01,.03),point('2',.03,.01),point('3',.03,.03),point('4',.01,.01),point('5',.02,.04),point('6',.04,.02)];
const payload=(paradas,prioritarios=[])=>JSON.stringify({baseTexto:'PRIVATE-BASE',baseLat:0,baseLon:0,paradas,prioritarios});
function route(ctx, p){return JSON.parse(ctx.rotaOrdenar(p))}
function compare(ctx,p) {
  const actual=route(ctx,p);
  if(base) assert.deepEqual(actual,route(base,p));
  const req=JSON.parse(p);
  assert.deepEqual(actual.rota.map(x=>x.codigo).sort(),req.paradas.map(x=>x.codigo).sort());
  return actual;
}
function rows(){return (state.get(key)||'').trim().split('\n').filter(Boolean).map(JSON.parse)}
let ctx=load(file);
let p=payload(points);
compare(ctx,p); assert.equal(rows().length,1);
let event=rows()[0]; assert.equal(event.schema,1); assert.equal(event.action_applied,true);
assert.equal(event.all_coordinates,true); assert(event.passes>0&&event.passes<=event.cap);
assert(event.cost_ratio<=1.00000001); assert.equal(event.reward,null);
assert(!state.get(key).includes('PRIVATE'));
console.log('PASS actual 2-opt with real measurements');
ctx=load(file); p=payload(points.slice(0,2),['PRIVATE-1']);
compare(ctx,p); assert.equal(rows().length,3);
assert(rows().slice(1).every(e=>e.passes===0&&!e.action_applied&&e.reward===null));
assert(rows()[1].priority_group); assert(!rows()[2].priority_group);
console.log('PASS short route + priority, reopened storage');
p=payload([point('X',0,0,false),...points.slice(0,4)]);
compare(ctx,p); event=rows().at(-1);
assert.equal(event.all_coordinates,false); assert.equal(event.cost_ratio,null);
assert.equal(event.reward,null);
console.log('PASS missing coordinate not mislabeled');
p=payload([]); route(ctx,p); assert.equal(rows().length,4);
console.log('PASS empty route no fake sample');
state.set(key,'x'.repeat(256*1024));
compare(ctx,payload(points));
assert.equal(state.get(key).length,256*1024);
console.log('PASS full storage unchanged');
const blocked=load(file,{get(){throw new Error('blocked')},set(){throw new Error('blocked')}});
compare(blocked,payload(points));
console.log('PASS blocked storage still routes');


// Exercise the actual inline download handler, without any external requests.
(async()=>{
 const saved=new Map();
 const els=new Map();
 let blob=null, download=null, clicked=false;
 const doc={
   getElementById:id=>{if(!els.has(id))els.set(id,{addEventListener(){}});return els.get(id)},
   createElement:()=>({click(){clicked=true;download=this.download},remove(){}}),
   body:{appendChild(){}}
 };
 const context=vm.createContext({document:doc,navigator:{},Blob,
   URL:{createObjectURL:b=>{blob=b;return 'blob:test'},revokeObjectURL(){}},
   setTimeout:fn=>fn(),localStorage:{getItem:k=>saved.get(k)||'',setItem:(k,v)=>saved.set(k,v)},
   alert(){throw new Error('unexpected alert')},fetch(){throw new Error('unexpected fetch')}});
 const html=fs.readFileSync('public/index.html','utf8');
 const script=[...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].at(-1)[1];
 vm.runInContext(script,context);
 const sample='{"schema":1,"reward":null}\n';saved.set(key,sample);
 els.get('exportarMiniIA').onclick();
 assert(clicked);assert.equal(download,'mini_ia.observations.jsonl');
 assert.equal(await blob.text(),sample);assert.equal(saved.get(key),sample);
 console.log('PASS actual download handler exports only local log');
})().catch(err=>{console.error(err);process.exitCode=1});
