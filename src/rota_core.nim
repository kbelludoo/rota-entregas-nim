import std/[strutils, math, sequtils]
import mini_ia

## Nenhum endereço de base fica no código: o lugar de início/fim é
## preenchido pelo usuário e salvo só no aparelho dele.

type
  Parada* = object
    codigo*: string
    chaveLinha: string ## LOEC + Ordem Tms, somente quando ambos legíveis
    codigoDeclarado: bool ## código explícito no formato CODIGO - endereço
    endereco*: string
    cidade*: string ## lida do próprio endereço/foto; nunca cidade fixa assumida
    prazo*: string ## data escrita na lista, quando houver
    ar*: bool ## marca AR escrita na lista; prioridade só se ele configurar
    caixa*: bool ## entrega normalmente em caixa
    lat*: float
    lon*: float
    temCoord*: bool

proc normalizarCodigo*(s: string): string =
  s.strip().toUpperAscii().replace(" ", "").replace("-", "").replace("_", "")

proc extrairCidade*(endereco: string): string =
  ## Cidade vem escrita no endereço (foto/lista), ex.:
  ## "Rua A, 100, Centro, Belo Horizonte - MG" ou "..., Contagem/MG".
  var limpo = endereco.strip()
  for sufixo in [", Brasil", " - Brasil", ",Brazil"]:
    if limpo.toLowerAscii().endsWith(sufixo.toLowerAscii()):
      limpo = limpo[0..<limpo.len - sufixo.len].strip()
  # Formato Cidade/UF no fim
  let barra = limpo.rfind('/')
  if barra > 0 and limpo.len - barra == 3:
    let antes = limpo[0..<barra]
    let virgula = antes.rfind(',')
    if virgula >= 0: return antes[virgula+1..^1].strip()
  # Formato Cidade - UF no fim (UF = 2 letras)
  let traco = limpo.rfind(" - ")
  if traco > 0:
    let uf = limpo[traco+3..^1].strip()
    if uf.len == 2 and uf.allIt(it.isAlphaAscii()):
      let antes = limpo[0..<traco]
      let virgula = antes.rfind(',')
      if virgula >= 0: return antes[virgula+1..^1].strip()
      return antes.strip()
  ""

proc extrairCidadeUf*(endereco: string): string =
  ## "Cidade - UF" lida do endereço; vazio quando a lista não disser.
  var limpo = endereco.strip()
  for sufixo in [", Brasil", " - Brasil", ",Brazil"]:
    if limpo.toLowerAscii().endsWith(sufixo.toLowerAscii()):
      limpo = limpo[0..<limpo.len - sufixo.len].strip()
  let barra = limpo.rfind('/')
  if barra > 0 and limpo.len - barra == 3:
    let uf = limpo[barra+1..^1].strip().toUpperAscii()
    let cidade = extrairCidade(endereco)
    if cidade.len > 0 and uf.allIt(it.isAlphaAscii()):
      return cidade & " - " & uf
  let traco = limpo.rfind(" - ")
  if traco > 0:
    let uf = limpo[traco+3..^1].strip().toUpperAscii()
    let cidade = extrairCidade(endereco)
    if cidade.len > 0 and uf.len == 2 and uf.allIt(it.isAlphaAscii()):
      return cidade & " - " & uf
  ""

proc consultaBase*(base: string, paradas: seq[Parada]): string =
  ## Texto para localizar a base. Se a base não disser a cidade, usa a
  ## cidade/UF lida da lista; sem cidade na lista, não inventa nenhuma.
  result = base.strip()
  if result.len == 0: return
  if extrairCidade(result).len > 0: return
  for p in paradas:
    var referencia = extrairCidadeUf(p.endereco)
    if referencia.len == 0: referencia = p.cidade.strip()
    if referencia.len > 0:
      if referencia.toLowerAscii() notin result.toLowerAscii():
        result &= ", " & referencia
      return

proc nomeLugar*(endereco: string): string =
  ## Nome da rua/lugar sem número, para reconhecer mesmo nome em lugares distintos.
  var nome = endereco.split(',')[0].strip().toLowerAscii()
  nome = nome.multiReplace(("rua ", ""), ("avenida ", ""), ("av. ", ""), ("av ", ""))
  nome.splitWhitespace().filterIt(not it.allIt(it.isDigit())).join(" ")

proc corrigirDigitosOcr(s: string): string =
  ## OCR de foto de tela troca dígito por letra parecida (8 vira S/B, 0 vira O).
  for c in s:
    result.add case c
      of 'O', 'Q', 'D': '0'
      of 'I', 'L', '|': '1'
      of 'Z': '2'
      of 'S': '8'
      of 'B': '8'
      of 'G': '6'
      else: c

proc codigoOcrNaLinha(linha: string): string =
  ## Código completo ou parcial terminando em BR, mesmo com troca de OCR
  ## ou prefixo apagado pelo reflexo. Vazio quando não há código plausível.
  for bruto in linha.splitWhitespace():
    var t = ""
    for c in bruto.toUpperAscii():
      if c.isAlphaNumeric(): t.add c
    if t.len < 8 or t.len > 13 or not t.endsWith("BR"): continue
    let corpo = t[0..^3]
    if corpo.len == 11 and corpo[0].isAlphaAscii() and corpo[1].isAlphaAscii():
      let digitos = corrigirDigitosOcr(corpo[2..^1])
      if digitos.allIt(it.isDigit()): return corpo[0..1] & digitos & "BR"
    elif corpo.len >= 6:
      var digitos = corrigirDigitosOcr(corpo)
      # Prefixo cortado pelo reflexo pode sobrar uma letra (ex. W + dígitos).
      if digitos.len > 6 and digitos[0].isAlphaAscii() and
         digitos[1..^1].allIt(it.isDigit()):
        digitos = digitos[1..^1]
      if digitos.allIt(it.isDigit()): return digitos & "BR"
  ""

proc ehCodigoCorreio(token: string): bool =
  token.len == 13 and token[0].isAlphaAscii() and token[1].isAlphaAscii() and
    token[2..10].allIt(it.isDigit()) and token.endsWith("BR")

proc extrairPrazo(bloco: string): string =
  let baixo = bloco.toLowerAscii()
  var i = baixo.find("prazo")
  if i < 0: i = baixo.find("brazo")
  if i < 0: return ""
  var digitos = ""
  for c in bloco[i..^1]:
    if c.isDigit(): digitos.add c
    elif c in {'S', 'B'} and digitos.len > 0: digitos.add '8'
    elif c in {'O', 'Q'} and digitos.len > 0: digitos.add '0'
    elif digitos.len > 0 and c notin {'/', '-', '.', ' '}:
      if digitos.len >= 8: break
      digitos = ""
  if digitos.len >= 8:
    return digitos[0..1] & "/" & digitos[2..3] & "/" & digitos[4..7]
  ""

proc ordemNaLinha(linha: string): string =
  let baixo = linha.toLowerAscii()
  let i = baixo.find("ordem")
  if i < 0: return ""
  for token in linha[i..^1].splitWhitespace():
    let t = token.strip(chars = {':', ',', ';', '.'})
    if t.len > 0 and t.allIt(it.isDigit()): return t
  ""

proc chaveLinhaLoec(linha: string): string =
  ## Identidade de linha na lista, não apenas o endereço. Exige LOEC de
  ## 13 dígitos e ordem legível; se ambígua, não inventa identificador.
  let ordem = ordemNaLinha(linha)
  let posOrdem = linha.toLowerAscii().find("ordem")
  if ordem.len == 0 or posOrdem < 0: return ""
  var candidatos: seq[string]
  var digits = ""
  for c in linha[0..<posOrdem] & " ":
    if c.isDigit(): digits.add c
    else:
      if digits.len == 13: candidatos.add digits
      digits = ""
  if candidatos.len == 1: return candidatos[0] & ":" & ordem
  ""

proc ehLinhaLoec(linha: string): bool =
  let baixo = linha.toLowerAscii()
  ("loec" in baixo or "lofc" in baixo or "l0ec" in baixo or
   "ordem" in baixo) and linha.anyIt(it.isDigit())

proc ehEnderecoOcr(linha: string): bool =
  var baixo = linha.toLowerAscii().strip()
  while baixo.len > 0 and not baixo[0].isAlphaAscii():
    baixo = baixo[1..^1].strip()
  if baixo.startsWith("rua ") or baixo.startsWith("tua ") or
     baixo.startsWith("rus ") or baixo.startsWith("bus ") or
     baixo.startsWith("avenida ") or baixo.startsWith("av. ") or
     baixo.startsWith("av ") or baixo.startsWith("praça ") or
     baixo.startsWith("praca ") or baixo.startsWith("alameda ") or
     baixo.startsWith("estrada ") or baixo.startsWith("rodovia ") or
     baixo.startsWith("travessa "):
    return true
  # Rua cortada pelo reflexo: nome da rua, número e bairro/cidade na linha.
  ',' in baixo and baixo.anyIt(it.isDigit()) and
    baixo.splitWhitespace().len >= 3 and "ordem" notin baixo

proc extrairBlocosCorreio(texto: string): seq[Parada] =
  ## Lista real em blocos, tolerante a OCR de foto de tela: código pode vir
  ## parcial/trocado ou sumir; LOEC/Ordem ancora o bloco e o endereço manda.
  var atual: Parada
  var temAtual = false
  var linhasEndereco: seq[string]
  template fechar() =
    if temAtual:
      atual.endereco = linhasEndereco.join(" ").strip()
      atual.cidade = extrairCidade(atual.endereco)
      if atual.endereco.len >= 4:
        if atual.codigo.len == 0: atual.codigo = "CONFERIR CÓDIGO"
        result.add atual
      atual = Parada(caixa: true)
      temAtual = false
    linhasEndereco.setLen(0)
  for linhaBruta in texto.splitLines():
    let linha = linhaBruta.strip()
    if linha.len == 0: continue
    let baixo = linha.toLowerAscii()
    if baixo in ["seleção", "selecao", "baixas", "resumo"]: continue
    let codigo = codigoOcrNaLinha(linha)
    if codigo.len > 0 and not ehLinhaLoec(linha):
      # Novo código depois de endereço fecha o bloco anterior; código que
      # aparece antes do endereço só completa o bloco ancorado pelo LOEC.
      if temAtual and linhasEndereco.len > 0: fechar()
      if not temAtual:
        atual = Parada(caixa: true); temAtual = true
      if atual.codigo.len == 0 or atual.codigo.startsWith("CONFERIR"):
        atual.codigo = codigo
      continue
    if ehLinhaLoec(linha):
      let ordem = ordemNaLinha(linha)
      if temAtual and linhasEndereco.len > 0:
        fechar(); atual = Parada(caixa: true); temAtual = true
      elif not temAtual:
        atual = Parada(caixa: true); temAtual = true
      let chave = chaveLinhaLoec(linha)
      if chave.len > 0: atual.chaveLinha = chave
      if atual.codigo.len == 0 and ordem.len > 0:
        atual.codigo = "CONFERIR CÓDIGO (ordem " & ordem & ")"
      continue
    if not temAtual: continue
    if linha.replace(" ", "").toUpperAscii() in ["AR", "ARE", "ARA"]:
      atual.ar = true
      continue
    if "prazo" in baixo or "brazo" in baixo:
      let prazo = extrairPrazo(linha)
      if prazo.len > 0: atual.prazo = prazo
      continue
    if "envelope" in baixo: atual.caixa = false
    if ehEnderecoOcr(linha) or linhasEndereco.len > 0 or
       "brasil" in baixo or "horizonte" in baixo:
      # Continuação bairro/cidade quebrada pela tela entra no mesmo bloco,
      # mas lixo curto sem letra não vira endereço.
      if linha.anyIt(it.isAlphaAscii()):
        linhasEndereco.add linha
  fechar()

proc lerParadas(texto: string): seq[Parada] =
  ## Primeiro tenta o formato real em blocos; senão, uma entrega por linha:
  ## CODIGO separador ENDERECO. Separadores: - | : ; tab ou 2+ espaços.
  result = extrairBlocosCorreio(texto)
  if result.len > 0: return
  for linhaBruta in texto.splitLines():
    let linha = linhaBruta.strip()
    if linha.len < 5: continue
    var codigo, endereco = ""
    for sep in ["|", ";", "\t", " - ", " – ", ": "]:
      let i = linha.find(sep)
      if i > 0:
        codigo = linha[0..<i].strip()
        endereco = linha[i+sep.len..^1].strip()
        break
    if codigo.len == 0:
      let partes = linha.splitWhitespace()
      if partes.len >= 3 and partes[0].anyIt(it.isDigit()):
        codigo = partes[0]
        endereco = partes[1..^1].join(" ")
    if codigo.len > 0 and endereco.len >= 4:
      # Entrega normalmente em caixa; só não é caixa se a lista disser envelope.
      let caixa = "envelope" notin endereco.toLowerAscii()
      result.add Parada(codigo: codigo, endereco: endereco,
                        cidade: extrairCidade(endereco), caixa: caixa,
                        codigoDeclarado: true)

proc extrairParadas*(texto: string): seq[Parada] =
  ## Deduplica telas sobrepostas, preservando diferentes linhas de uma
  ## lista LOEC mesmo quando um código está ilegível. O endereço sozinho
  ## continua sendo um fallback para OCR sem identidade legível.
  for p in lerParadas(texto):
    let endereco = p.endereco.toLowerAscii().replace(',', ' ').replace('.', ' ').
      splitWhitespace().join(" ")
    let codigo = normalizarCodigo(p.codigo)
    let completo = ehCodigoCorreio(codigo)
    var i = -1
    for j, q in result:
      let codQ = normalizarCodigo(q.codigo)
      let endQ = q.endereco.toLowerAscii().replace(',', ' ').replace('.', ' ').
        splitWhitespace().join(" ")
      if completo and codQ == codigo: i = j; break
      if completo and ehCodigoCorreio(codQ) and codQ != codigo: continue
      # Códigos declarados em linhas distintas identificam entregas
      # distintas, mesmo que não tenham o formato postal de 13 caracteres.
      if p.codigoDeclarado and q.codigoDeclarado and codigo != codQ: continue
      if p.chaveLinha.len > 0 and q.chaveLinha.len > 0:
        if p.chaveLinha == q.chaveLinha: i = j; break
        continue # endereços iguais não identificam pacotes distintos
      if endereco.len > 0 and endQ == endereco:
        i = j; break
    if i < 0:
      result.add p
    else:
      if completo and not ehCodigoCorreio(normalizarCodigo(result[i].codigo)):
        result[i].codigo = p.codigo
      if result[i].chaveLinha.len == 0: result[i].chaveLinha = p.chaveLinha
      result[i].ar = result[i].ar or p.ar
      if result[i].prazo.len == 0: result[i].prazo = p.prazo

proc distanciaKm*(a, b: Parada): float =
  if not (a.temCoord and b.temCoord): return 0.0
  let r = 6371.0
  let dLat = degToRad(b.lat - a.lat)
  let dLon = degToRad(b.lon - a.lon)
  let h = sin(dLat/2)^2 + cos(degToRad(a.lat)) * cos(degToRad(b.lat)) * sin(dLon/2)^2
  2 * r * arcsin(sqrt(h))

proc escolherMaisPerto*(referencia: Parada, candidatos: seq[Parada]): Parada =
  ## Mesmo nome de rua/lugar em mais de um ponto: fica o mais perto da referência
  ## (base/ponto atual), nunca o distante só por ter o mesmo nome.
  result = candidatos[0]
  var melhor = Inf
  for c in candidatos:
    let d = distanciaKm(referencia, c)
    if d < melhor:
      melhor = d
      result = c

proc custoTrecho(inicio, fim: Parada, paradas: seq[Parada]): float =
  var atual = inicio
  for p in paradas:
    result += distanciaKm(atual, p)
    atual = p
  result += distanciaKm(atual, fim)

proc custoRota*(inicio: Parada, paradas: seq[Parada]): float =
  custoTrecho(inicio, inicio, paradas)

proc doisOpt(inicio, fim: Parada, rota: var seq[Parada],
             voltasMax = 30): int =
  if rota.len < 4: return 0
  var melhorou = true
  var voltas = 0
  while melhorou and voltas < voltasMax:
    melhorou = false
    inc voltas
    for i in 0..<rota.len-1:
      for j in i+1..<rota.len:
        var candidata = rota
        var a = i; var b = j
        while a < b:
          swap(candidata[a], candidata[b]); inc a; dec b
        if custoTrecho(inicio, fim, candidata) + 1e-9 < custoTrecho(inicio, fim, rota):
          rota = candidata
          melhorou = true
  result = voltas

proc vizinhoMaisProximo(inicio: Parada, itens: seq[Parada]): seq[Parada] =
  if itens.len == 0: return
  var restantes = itens
  var atual = inicio
  while restantes.len > 0:
    var melhor = 0
    var melhorDist = Inf
    for i, p in restantes:
      # Distância manda: mesmo nome de rua/lugar não puxa a parada distante
      # para frente da perto; a de mesmo nome mais perto entra primeiro.
      let d = if p.temCoord and atual.temCoord: distanciaKm(atual, p) else: float(i)
      if d < melhorDist:
        melhorDist = d; melhor = i
    atual = restantes[melhor]
    result.add atual
    restantes.delete(melhor)
proc coordValida(p: Parada): bool =
  p.temCoord and p.lat >= -90 and p.lat <= 90 and
    p.lon >= -180 and p.lon <= 180

proc otimizarTrecho(inicio, fim: Parada, rota: var seq[Parada],
                    prioritario, rotaCompleta: bool) =
  if rota.len == 0: return
  # Prioridade continua sendo um limite fixo entre os grupos.
  # O custo local usa as duas extremidades reais desse passo da rota.
  var semCoord = 0
  for p in rota:
    if not coordValida(p): inc semCoord
  let iaRota = novaMiniIaRota()
  let custoAntes = custoTrecho(inicio, fim, rota)
  let coordsValidas = coordValida(inicio) and
    coordValida(fim) and semCoord == 0 and
    custoAntes.classify notin {fcNan, fcInf, fcNegInf}
  let medidas = MedidasRota(
    numParadas: rota.len,
    fracaoSemCoordenada: semCoord.float / rota.len.float,
    distanciaMediaKm: if coordsValidas:
                        custoAntes / rota.len.float
                      else: 0.0)
  let ajuste = iaRota.ajustar(medidas)
  let voltas = doisOpt(inicio, fim, rota, ajuste.voltasOtimizacao)
  let custoDepois = custoTrecho(inicio, fim, rota)
  registrarObservacaoRota(medidas, prioritario, ajuste.voltasOtimizacao,
    voltas, rotaCompleta and coordsValidas, custoAntes, custoDepois)

proc ehPrioritaria*(p: Parada, codigosPrioritarios: seq[string]): bool =
  ## Configurável: código completo, prefixo do código (ex. AE, BW) ou AR.
  ## Nada é prioridade por padrão; só o que ele escrever no campo.
  let codigo = normalizarCodigo(p.codigo)
  for bruto in codigosPrioritarios:
    let regra = normalizarCodigo(bruto)
    if regra.len == 0: continue
    if regra == "AR" and p.ar: return true
    if codigo == regra: return true
    if regra.len >= 2 and codigo.startsWith(regra): return true
  false

proc ordenarRota*(inicio: Parada, paradas: seq[Parada], codigosPrioritarios: seq[string]): seq[Parada] =
  ## Prioritários primeiro (otimizados entre si), depois os demais; fim = início.
  var primeiros, demais: seq[Parada]
  for p in paradas:
    if ehPrioritaria(p, codigosPrioritarios): primeiros.add p
    else: demais.add p
  let completa = coordValida(inicio) and paradas.allIt(coordValida(it))
  var primeiraRota = vizinhoMaisProximo(inicio, primeiros)
  if completa:
    # Cria a rota inteira antes de otimizar. Trocar um trecho usa as
    # extremidades adjacentes fixas, nunca um retorno artificial.
    let partidaSegundo = if primeiraRota.len > 0: primeiraRota[^1] else: inicio
    var segundaRota = vizinhoMaisProximo(partidaSegundo, demais)
    let fimPrimeiro = if segundaRota.len > 0: segundaRota[0] else: inicio
    otimizarTrecho(inicio, fimPrimeiro, primeiraRota, true, true)
    let inicioSegundo = if primeiraRota.len > 0: primeiraRota[^1] else: inicio
    otimizarTrecho(inicioSegundo, inicio, segundaRota, false, true)
    result = primeiraRota & segundaRota
  else:
    # Sem coordenadas completas, preserva o algoritmo anterior. Esses
    # custos parciais não são uma observação de qualidade de rota.
    otimizarTrecho(inicio, inicio, primeiraRota, true, false)
    let partidaSegundo = if primeiraRota.len > 0: primeiraRota[^1] else: inicio
    var segundaRota = vizinhoMaisProximo(partidaSegundo, demais)
    otimizarTrecho(partidaSegundo, partidaSegundo, segundaRota, false, false)
    result = primeiraRota & segundaRota
