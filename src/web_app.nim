## Ponte Nim -> JavaScript da página pública (Vercel).
## Toda a regra de rota fica em rota_core.nim; o navegador só faz foto (OCR),
## localização de endereço e desenho da tela. JSON usa o nativo do navegador
## para o arquivo gerado ficar pequeno.
import std/jsffi
import rota_core

var JSON {.importc, nodecl.}: JsObject

proc paradaJs(p: Parada): JsObject =
  result = newJsObject()
  result["codigo"] = cstring(p.codigo)
  result["endereco"] = cstring(p.endereco)
  result["cidade"] = cstring(p.cidade)
  result["prazo"] = cstring(p.prazo)
  result["ar"] = p.ar
  result["caixa"] = p.caixa
  result["lat"] = p.lat
  result["lon"] = p.lon
  result["temCoord"] = p.temCoord

proc rotaConsultaBase*(base, lista: cstring): cstring {.exportc.} =
  cstring(consultaBase($base, extrairParadas($lista)))

proc rotaExtrair*(texto: cstring): cstring {.exportc.} =
  var arr: seq[JsObject]
  for p in extrairParadas($texto): arr.add paradaJs(p)
  JSON.stringify(arr.toJs).to(cstring)

proc rotaOrdenar*(payload: cstring): cstring {.exportc.} =
  let j = JSON.parse(payload)
  let base = Parada(codigo: "BASE", endereco: $j["baseTexto"].to(cstring),
                    lat: j["baseLat"].to(float), lon: j["baseLon"].to(float),
                    temCoord: true)
  var paradas: seq[Parada]
  for item in j["paradas"].to(seq[JsObject]):
    paradas.add Parada(codigo: $item["codigo"].to(cstring),
                       endereco: $item["endereco"].to(cstring),
                       cidade: $item["cidade"].to(cstring),
                       prazo: $item["prazo"].to(cstring),
                       ar: item["ar"].to(bool),
                       caixa: item["caixa"].to(bool),
                       lat: item["lat"].to(float), lon: item["lon"].to(float),
                       temCoord: item["temCoord"].to(bool))
  var prio: seq[string]
  for item in j["prioritarios"].to(seq[JsObject]): prio.add $item.to(cstring)
  let rota = ordenarRota(base, paradas, prio)
  var arr: seq[JsObject]
  var atual = base
  var total = 0.0
  for p in rota:
    var node = paradaJs(p)
    let d = if p.temCoord: distanciaKm(atual, p) else: -1.0
    if d >= 0: total += d
    node["distanciaAnteriorKm"] = d
    node["prioridade"] = ehPrioritaria(p, prio)
    arr.add node
    if p.temCoord: atual = p
  let volta = distanciaKm(atual, base)
  total += volta
  var saida = newJsObject()
  saida["rota"] = arr.toJs
  saida["voltaKm"] = volta
  saida["totalKm"] = total
  JSON.stringify(saida).to(cstring)
