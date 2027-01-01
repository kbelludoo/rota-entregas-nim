## Mini IA especialista somente do programa de rota: nao conversa,
## nao guarda endereco nenhum e nao decide prioridade (prioridade
## continua sendo so o que o dono escreve). So ajusta parametros
## internos -- voltas de otimizacao 2-opt, pausa entre buscas de
## endereco e peso de prazo -- a partir de numero de paradas,
## fracao sem coordenada, fracao prioritaria e distancia media,
## dentro de limite com numero. Pesos ternarios -1/0/+1
## (1,58 bit), empacotados 5 por byte.
import std/[math, json]
when not defined(js):
  import std/[os, strutils, times]

const Entradas = 4
const Saidas = 3

type
  MedidasRota* = object
    numParadas*: int
    fracaoSemCoordenada*: float  ## 0..1
    fracaoPrioritaria*: float    ## 0..1
    distanciaMediaKm*: float
  AjusteRota* = object
    voltasOtimizacao*: int  ## 10..60 (clamp); padrao atual 30
    pausaGeocodeMs*: int    ## 1100..2000 (clamp); nunca abaixo
                            ## dos 1100ms de respeito ao servico
    pesoPrazoPct*: int      ## 0..100 (clamp)
  MiniIaRota* = object
    pesos*: array[Saidas, array[Entradas, int]]
    logPath*: string  ## "" = sem log; carregar* usa mini_ia.log

proc novaMiniIaRota*(): MiniIaRota =
  ## Linha 0 = voltas, linha 1 = pausa, linha 2 = peso do prazo.
  ## Colunas: paradas, sem coordenada, prioritarias, distancia.
  result.pesos = [[1, -1, 1, 1],
                  [1, 1, 0, 0],
                  [0, -1, 1, -1]]

proc normalizar(m: MedidasRota): array[Entradas, float] =
  result[0] = clamp(m.numParadas.float / 50.0, 0.0, 1.0)
  result[1] = clamp(m.fracaoSemCoordenada, 0.0, 1.0)
  result[2] = clamp(m.fracaoPrioritaria, 0.0, 1.0)
  result[3] = clamp(m.distanciaMediaKm / 10.0, 0.0, 1.0)

proc pontuar(ia: MiniIaRota, saida: int,
             x: array[Entradas, float]): float =
  for i in 0 ..< Entradas:
    case ia.pesos[saida][i]
    of 1: result += x[i]
    of -1: result -= x[i]
    else: discard

proc ajustar*(ia: MiniIaRota, m: MedidasRota): AjusteRota =
  ## Sem dados devolve o padrao atual: 30 voltas, pausa 1100ms.
  let x = normalizar(m)
  result.voltasOtimizacao = clamp(
    30 + int(round(pontuar(ia, 0, x) * 20.0)), 10, 60)
  result.pausaGeocodeMs = clamp(
    1_100 + int(round(pontuar(ia, 1, x) * 450.0)), 1_100, 2_000)
  result.pesoPrazoPct = clamp(
    50 + int(round(pontuar(ia, 2, x) * 40.0)), 0, 100)

proc registrarLog*(ia: MiniIaRota, m: MedidasRota, saida: int, funcionou: bool)

proc aprender*(ia: var MiniIaRota, m: MedidasRota, saida: int,
               funcionou: bool) =
  if saida < 0 or saida >= Saidas: return
  let x = normalizar(m)
  let passo = if funcionou: 1 else: -1
  for i in 0 ..< Entradas:
    if x[i] >= 0.5:
      ia.pesos[saida][i] = clamp(ia.pesos[saida][i] + passo, -1, 1)
  ia.registrarLog(m, saida, funcionou)

proc empacotarTernario*(pesos: openArray[int]): seq[byte] =
  var i = 0
  while i < pesos.len:
    var valor = 0
    var potencia = 1
    for j in 0 ..< 5:
      if i + j < pesos.len:
        valor += (clamp(pesos[i + j], -1, 1) + 1) * potencia
      potencia *= 3
    result.add(byte(valor))
    i += 5

proc desempacotarTernario*(bytes: openArray[byte],
                           quantidade: int): seq[int] =
  for b in bytes:
    var valor = int(b)
    for _ in 0 ..< 5:
      if result.len >= quantidade: return
      result.add(valor mod 3 - 1)
      valor = valor div 3

proc pesosEmpacotados*(ia: MiniIaRota): seq[byte] =
  var todos: seq[int]
  for s in 0 ..< Saidas:
    for i in 0 ..< Entradas: todos.add(ia.pesos[s][i])
  empacotarTernario(todos)

## --- Log persistente ---
## Ao aprender, anexa uma linha legivel em mini_ia.log (caminho
## em logPath) para IA ou programador ler depois; ao carregar,
## retoma os pesos da ultima linha valida, entao reiniciar nao
## perde o que ela coletou. Formato da linha:
## ts=<epoch> entradas=<csv normalizado> ajuste=<saida>
## resultado=bom|ruim pesos=<hex ternario empacotado>
## Sem segredo: so medidas normalizadas do proprio programa.
const LogPadrao* = "mini_ia.log"

when defined(js):
  proc registrarLog*(ia: MiniIaRota, m: MedidasRota, saida: int,
                     funcionou: bool) = discard
  proc carregarMiniIaRota*(logPath = LogPadrao): MiniIaRota =
    novaMiniIaRota()
else:
  proc pesosHex(ia: MiniIaRota): string =
    for b in ia.pesosEmpacotados():
      result.add(toHex(int(b), 2).toLowerAscii())

  proc registrarLog*(ia: MiniIaRota, m: MedidasRota, saida: int,
                     funcionou: bool) =
    if ia.logPath.len == 0: return
    var csv: seq[string]
    for v in normalizar(m):
      csv.add(formatFloat(v, ffDecimal, 3))
    let linha = "ts=" & $int(epochTime()) &
      " entradas=" & csv.join(",") &
      " ajuste=" & $saida &
      " resultado=" & (if funcionou: "bom" else: "ruim") &
      " pesos=" & ia.pesosHex() & "\n"
    try:
      let f = open(ia.logPath, fmAppend)
      f.write(linha)
      f.close()
    except CatchableError:
      discard  # log nunca derruba o programa

  proc carregarMiniIaRota*(logPath = LogPadrao): MiniIaRota =
    ## Ausente ou corrompido = pesos iniciais, sem crash.
    result = novaMiniIaRota()
    result.logPath = logPath
    if not fileExists(logPath): return
    try:
      for linha in lines(logPath):
        let i = linha.rfind(" pesos=")
        if i < 0: continue
        let hex = linha[i + 7 .. ^1].strip()
        if hex.len != ((Saidas * Entradas + 4) div 5) * 2: continue
        var bytes: seq[byte]
        var ok = true
        for j in countup(0, hex.len - 2, 2):
          try:
            bytes.add(byte(parseHexInt(hex[j .. j + 1])))
          except ValueError:
            ok = false
            break
        if not ok: continue
        let pesos = desempacotarTernario(bytes, Saidas * Entradas)
        if pesos.len != Saidas * Entradas: continue
        var k = 0
        for s in 0 ..< Saidas:
          for e in 0 ..< Entradas:
            result.pesos[s][e] = pesos[k]
            inc k
    except CatchableError:
      discard


const LogObservacoesRota* = "mini_ia.observations.jsonl"

when defined(js):
  proc epochJs(): float {.importjs: "(Date.now()/1000)".}
  proc appendBrowser(line: cstring) {.importjs: """(function(line) {
    try {
      const key = 'rota-mini-ia-observations-v1';
      const old = localStorage.getItem(key) || '';
      if (old.length + line.length <= 262144) localStorage.setItem(key, old + line);
    } catch (err) {}
  })(#)""".}
else:
  proc epochJs(): float = epochTime()

proc registrarObservacaoRota*(m: MedidasRota, prioritario: bool,
    cap, voltas: int, coordsValidas: bool, custoAntes, custoDepois: float) =
  ## Distancia relativa do trecho estimado, nao desempenho em transito.
  ## O resultado nao prova que o cap selecionado venceu outro cap.
  if m.numParadas == 0: return
  let valido = coordsValidas and
    custoAntes.classify notin {fcNan, fcInf, fcNegInf} and
    custoDepois.classify notin {fcNan, fcInf, fcNegInf}
  let ratio = if valido and custoAntes > 0: %(custoDepois / custoAntes)
              else: newJNull()
  let evento = %*{
    "schema": 1, "project": "rota-entregas-nim", "event": "optimization_observation",
    "ts": epochJs(), "stops": m.numParadas, "missing_fraction": m.fracaoSemCoordenada,
    "priority_group": prioritario, "all_coordinates": valido,
    "distance_feature": (if valido: %clamp(m.distanciaMediaKm / 10, 0.0, 1.0) else: newJNull()),
    "cap": cap, "passes": voltas, "action_applied": voltas > 0,
    "cost_ratio": ratio, "cost_objective": (if valido: %"fixed_adjacent_endpoints" else: newJNull()),
    "reward": newJNull()
  }
  let linha = $evento & "\n"
  when defined(js):
    appendBrowser(cstring(linha))
  else:
    const limite = 16 * 1024 * 1024
    try:
      if symlinkExists(LogObservacoesRota) or dirExists(LogObservacoesRota): return
      let size = if fileExists(LogObservacoesRota): getFileSize(LogObservacoesRota) else: 0
      if size > limite - linha.len: return
      var f: File
      if open(f, LogObservacoesRota, fmAppend):
        defer: f.close()
        f.write(linha)
    except IOError, OSError:
      discard
