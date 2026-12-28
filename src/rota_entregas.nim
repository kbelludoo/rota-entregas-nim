import std/[asynchttpserver, asyncdispatch, os, strutils]

const pagina = """
<!doctype html><html lang="pt-BR"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Rota de Entregas</title>
<style>body{font-family:system-ui;margin:0;background:#111;color:#eee}main{max-width:720px;margin:auto;padding:16px}
label{display:block;margin:14px 0 6px;font-weight:700}input,textarea,button{width:100%;box-sizing:border-box;padding:14px;border-radius:12px;border:1px solid #444;font-size:17px}
input,textarea{background:#1c1c1c;color:#eee}button{background:#16a34a;color:white;border:0;font-weight:800;margin-top:14px}
button.sec{background:#333}.card{background:#1c1c1c;border:1px solid #333;border-radius:14px;padding:14px;margin:10px 0}
a{color:#4ade80;font-weight:800}.muted{color:#aaa;font-size:14px}.prio{border-color:#eab308}
.foto-botoes{display:grid;grid-template-columns:1fr 1fr;gap:10px}
.foto-btn{display:block;margin:0;padding:16px 8px;border-radius:12px;background:#16a34a;color:#fff;font-weight:800;font-size:17px;text-align:center;cursor:pointer}
.foto-btn.sec{background:#333}input.oculto{position:absolute;width:1px;height:1px;opacity:0;overflow:hidden;padding:0;border:0}
#previas{display:grid;grid-template-columns:repeat(auto-fill,minmax(96px,1fr));gap:10px;margin-top:10px}
#previas img{width:100%;height:96px;object-fit:cover;border-radius:10px;display:block}</style></head>
<body><main><h1>🚚 Rota de Entregas</h1>
<p class="muted">Foto é lida no próprio celular. Confira o texto antes de ordenar.</p>
<label>Onde você começa e termina</label><input id="base" placeholder="Ex.: endereço da base ou sua casa">
<label>Códigos prioritários (separados por vírgula)</label><input id="prio" placeholder="Ex.: COD1, COD2">
<label>Foto(s) da lista — tire agora ou escolha várias telas</label>
<div class="foto-botoes">
<label class="foto-btn" for="fotoCamera">📷 Tirar foto</label>
<label class="foto-btn sec" for="fotoGaleria">🖼️ Escolher da galeria</label>
</div>
<input id="fotoCamera" class="oculto" type="file" accept="image/*" capture="environment">
<input id="fotoGaleria" class="oculto" type="file" accept="image/*" multiple>
<p id="fotoInfo" class="muted">Nenhuma foto ainda.</p><div id="previas"></div>
<button class="sec" onclick="lerFoto()">Ler foto(s)</button>
<label>Lista: código - endereço, uma entrega por linha</label>
<textarea id="lista" rows="10" placeholder="ABC123 - Rua Exemplo, 100, Cidade - UF&#10;DEF456 - Avenida Exemplo, 200, Cidade - UF"></textarea>
<button onclick="montar()">Montar rota</button><p id="status" class="muted"></p><div id="resultado"></div>
</main>
<script src="https://cdn.jsdelivr.net/npm/tesseract.js@5/dist/tesseract.min.js"></script>
<script>
const $=id=>document.getElementById(id);
for(const id of ['base','prio','lista']){$(id).value=localStorage.getItem('rota-'+id)||'';$(id).oninput=()=>localStorage.setItem('rota-'+id,$(id).value)}
let fotos=[];
function adicionarFotos(lista){for(const f of lista)if(f.type.startsWith('image/'))fotos.push(f);
 $('previas').innerHTML=fotos.map(f=>`<img alt="Prévia da foto" src="${URL.createObjectURL(f)}">`).join('');
 $('fotoInfo').textContent=fotos.length?fotos.length+' foto(s) pronta(s).':'Nenhuma foto ainda.'}
for(const id of ['fotoCamera','fotoGaleria'])
 $(id).addEventListener('change',e=>{adicionarFotos(e.target.files);e.target.value=''});
async function lerFoto(){if(!fotos.length)return alert('Tire uma foto ou escolha da galeria');
 $('status').textContent='Lendo foto(s) no celular...';
 try{let texto='';for(const f of fotos){const r=await Tesseract.recognize(f,'por');texto+=(texto?'\n':'')+r.data.text}
 $('lista').value=texto;$('lista').dispatchEvent(new Event('input'));
 $('status').textContent='Foto(s) lida(s). Confira código e endereço de cada linha.'}
 catch(e){$('status').textContent='Não consegui ler a foto. Cole ou digite a lista.'}}
function cidadeDe(end){let m=end.match(/,\s*([^,]+?)\s*(?:-|\/)\s*[A-Za-z]{2}\s*$/);return m?m[1].trim():''}
function extrair(t){return t.split(/\n/).map(l=>l.trim()).filter(l=>l.length>4).map(l=>{
 const m=l.match(/^([A-Za-z0-9][A-Za-z0-9_-]*)\s*(?:\||;|-|:)\s*(.+)$/);
 return m?{codigo:m[1],endereco:m[2],cidade:cidadeDe(m[2]),caixa:!/envelope/i.test(m[2])}:null}).filter(Boolean)}
async function geo(end,ref){const u='https://nominatim.openstreetmap.org/search?format=json&limit=5&q='+encodeURIComponent(end);
 const r=await fetch(u,{headers:{'Accept-Language':'pt-BR'}});const j=await r.json();
 if(!j.length)return null;const cs=j.map(x=>({lat:+x.lat,lon:+x.lon}));
 // Mesmo nome em mais de um lugar: fica o mais perto da base, nao o distante.
 return ref?cs.sort((a,b)=>dist(ref,a)-dist(ref,b))[0]:cs[0]}
function dist(a,b){if(!a||!b)return 999;const R=6371,d=x=>x*Math.PI/180;
 const h=Math.sin(d(b.lat-a.lat)/2)**2+Math.cos(d(a.lat))*Math.cos(d(b.lat))*Math.sin(d(b.lon-a.lon)/2)**2;
 return 2*R*Math.asin(Math.sqrt(h))}
function ordenar(inicio,itens){let rest=[...itens],out=[],atual=inicio;
 while(rest.length){let mi=0,md=1e18;rest.forEach((p,i)=>{const d=dist(atual,p.coord);if(d<md){md=d;mi=i}});
  atual=rest.splice(mi,1)[0];out.push(atual)}return out}
async function montar(){const baseTxt=$('base').value.trim();if(!baseTxt)return alert('Informe onde começa e termina');
 let paradas=extrair($('lista').value);if(!paradas.length)return alert('Nenhuma linha código - endereço encontrada');
 $('status').textContent='Localizando endereços...';
 const base=await geo(baseTxt);if(!base)return alert('Não achei o lugar inicial. Confira a cidade escrita no endereço.');
 for(const p of paradas){p.coord=await geo(p.endereco,base);await new Promise(r=>setTimeout(r,1100))}
 const prio=new Set($('prio').value.split(',').map(s=>s.trim().toUpperCase().replace(/[-_ ]/g,'')).filter(Boolean));
 const norm=s=>s.toUpperCase().replace(/[-_ ]/g,'');
 const primeiros=ordenar(base,paradas.filter(p=>prio.has(norm(p.codigo))));
 const resto=ordenar(primeiros.at(-1)?.coord||base,paradas.filter(p=>!prio.has(norm(p.codigo))));
 const rota=[...primeiros,...resto];let atual=base,total=0,html='';
 rota.forEach((p,i)=>{const d=dist(atual,p.coord);if(d<900)total+=d;atual=p.coord||atual;
  const mapa='https://www.google.com/maps/search/?api=1&query='+encodeURIComponent(p.endereco);
  html+=`<div class="card ${prio.has(norm(p.codigo))?'prio':''}"><b>${i+1}. ${p.codigo}</b>${prio.has(norm(p.codigo))?' ⭐ prioridade':''}<br>${p.endereco}${p.cidade?' · '+p.cidade:''} · ${p.caixa?'📦 caixa':'envelope'}<br><span class="muted">${p.coord?'≈ '+d.toFixed(1)+' km do ponto anterior':'endereço não localizado — confira a cidade escrita na lista'}</span><br><a href="${mapa}" target="_blank">Abrir no mapa</a></div>`});
 const volta=dist(atual,base);if(volta<900)total+=volta;
 html+=`<div class="card"><b>Fim: voltar para ${baseTxt}</b><br><span class="muted">Total estimado em linha reta: ${total.toFixed(1)} km</span></div>`;
 $('resultado').innerHTML=html;$('status').textContent='Rota pronta: '+rota.length+' paradas.'}
</script></body></html>
"""

proc main() {.async.} =
  let porta = Port(parseInt(getEnv("PORT", "8090")))
  var servidor = newAsyncHttpServer()
  proc responder(req: Request) {.async.} =
    if req.url.path == "/saude":
      await req.respond(Http200, "ok", newHttpHeaders([("Content-Type","text/plain")]))
    else:
      await req.respond(Http200, pagina, newHttpHeaders([("Content-Type","text/html; charset=utf-8")]))
  echo "Rota de Entregas em http://127.0.0.1:", porta.int
  await servidor.serve(porta, responder)

waitFor main()
