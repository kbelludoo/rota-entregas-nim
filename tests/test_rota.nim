import std/[unittest, strutils]
import ../src/rota_core

proc p(cod: string, lat, lon: float): Parada =
  Parada(codigo: cod, endereco: "Rua " & cod, lat: lat, lon: lon, temCoord: true)

suite "rota entregas":
  test "extrai codigo e endereco com hifen":
    let r = extrairParadas("ABC123 - Rua das Flores, 100")
    check r.len == 1 and r[0].codigo == "ABC123" and "Flores" in r[0].endereco
  test "extrai com barra vertical e ponto e virgula":
    let r = extrairParadas("X1 | Av Central, 10\nY2; Rua B, 20")
    check r.len == 2
  test "ignora linha curta":
    check extrairParadas("oi\n\n").len == 0
  test "normaliza codigo prioridade":
    check normalizarCodigo(" abc-123 ") == "ABC123"
  test "prioridade vem antes mesmo longe":
    let base = p("BASE", 0, 0)
    let r = ordenarRota(base, @[p("A", 0, 0.01), p("URG", 0, 0.50), p("B", 0, 0.02)], @["urg"])
    check r[0].codigo == "URG"
  test "sem prioridade ordena perto primeiro":
    let base = p("BASE", 0, 0)
    let r = ordenarRota(base, @[p("LONGE", 0, 0.50), p("PERTO", 0, 0.01)], @[])
    check r[0].codigo == "PERTO"
  test "custo inclui volta ao inicio":
    let base = p("BASE", 0, 0)
    check custoRota(base, @[p("A", 0, 0.01)]) > 2.0
  test "seis paradas todas presentes":
    let base = p("BASE", 0, 0)
    var itens: seq[Parada]
    for i in 1..6: itens.add p("P" & $i, 0, float(i) * 0.01)
    check ordenarRota(base, itens, @["P6"]).len == 6
  test "distancia zero sem coordenada nao quebra":
    check distanciaKm(Parada(), Parada()) == 0.0
  test "cidade vem escrita no endereco, sem cidade fixa":
    let r = extrairParadas("A1 - Rua das Flores, 100, Centro, Belo Horizonte - MG\n" &
                           "B2 - Av Central, 10, Contagem/MG")
    check r.len == 2
    check r[0].cidade == "Belo Horizonte"
    check r[1].cidade == "Contagem"
  test "entrega normalmente em caixa":
    let r = extrairParadas("A1 - Rua X, 1, Cidade - MG\nB2 - Rua Y, 2 envelope, Cidade - MG")
    check r[0].caixa and not r[1].caixa
  test "mesmo nome: perto antes do distante na rota":
    let base = Parada(codigo: "BASE", endereco: "Base", lat: 0, lon: 0, temCoord: true)
    let perto = Parada(codigo: "PERTO", endereco: "Rua das Flores, 100, Cidade - MG",
                       lat: 0, lon: 0.01, temCoord: true)
    let longe = Parada(codigo: "LONGE", endereco: "Rua das Flores, 900, Outra - MG",
                       lat: 0, lon: 0.50, temCoord: true)
    check nomeLugar(perto.endereco) == nomeLugar(longe.endereco)
    let r = ordenarRota(base, @[longe, perto], @[])
    check r[0].codigo == "PERTO" and r[1].codigo == "LONGE"
  test "2-opt nao piora a rota do vizinho mais proximo":
    let base = p("BASE", 0, 0)
    let itens = @[p("A", 0.01, 0.03), p("B", 0.03, 0.01), p("C", 0.03, 0.03),
                  p("D", 0.01, 0.01), p("E", 0.02, 0.04), p("F", 0.04, 0.02)]
    let r = ordenarRota(base, itens, @[])
    check r.len == 6
    check custoRota(base, r) <= custoRota(base, itens)
  test "formato real em blocos anonimizado":
    let texto = "AA111111111BR\nLOEC: 1234567890123, Ordem Tms: 1\nAR\n" &
      "Rua Exemplo Um, 100, Bairro Modelo, Cidade Teste - MG, Brasil\nPrazo: 01/01/2027\n" &
      "BW222222222BR\nLOEC: 1234567890123, Ordem Tms: 2\n" &
      "Rua Exemplo Dois, N200, Bairro Modelo, Cidade Teste -\nMG, Brasil\nPrazo: 02/01/2027"
    let r = extrairParadas(texto)
    check r.len == 2
    check r[0].codigo == "AA111111111BR" and r[0].ar and r[0].prazo == "01/01/2027"
    check r[0].cidade == "Cidade Teste" and "LOEC" notin r[0].endereco
    check not r[1].ar and r[1].prazo == "02/01/2027" and r[1].cidade == "Cidade Teste"
  test "OCR de foto de tela com codigo trocado parcial e sumido":
    # Texto equivalente ao OCR real, anonimizado: 8 vira S, prefixo some
    # pelo reflexo e um bloco só tem LOEC/Ordem + endereço.
    let texto = "AA1SS111111BR\nLOFC: 1234567890123, Ordem Tms: 1\nAR E\n" &
      "Rua Exemplo Um, 100, Bairro Modelo, Cidade Teste - MG, Brasil\n" &
      "PrazoX1S/12/2026\n— 11111111BR\n— :1234567890123, Ordem Tms: 2\n" &
      "— Professora Exemplo, 459, Bairro Modelo, Cidade Teste - MG, Brasil\n" &
      "2C: 1234567890123, Ordem Tms: 3\n" &
      "tua Exemplo Dois, 140, Bairro Modelo, Cidade Teste - MG, Brasil"
    let r = extrairParadas(texto)
    check r.len == 3
    check r[0].codigo == "AA188111111BR" and r[0].ar
    check r[0].prazo == "18/12/2026"
    check r[1].codigo == "11111111BR"
    check "459" in r[1].endereco and r[1].cidade == "Cidade Teste"
    check "ordem 3" in r[2].codigo and "140" in r[2].endereco
  test "AR e prefixo so sao prioridade se configurar":
    let comAr = Parada(codigo: "AA111111111BR", ar: true)
    let bw = Parada(codigo: "BW222222222BR")
    check not ehPrioritaria(comAr, @[])
    check ehPrioritaria(comAr, @["AR"])
    check ehPrioritaria(bw, @["BW"])
    check not ehPrioritaria(bw, @["AE"])
  test "base do usuario usa cidade lida da lista; vazia continua vazia":
    let paradas = extrairParadas(
      "A1 - Rua Exemplo, 100, Bairro Modelo, Cidade Teste - MG, Brasil")
    check consultaBase("Rua da Base, 100", paradas) ==
      "Rua da Base, 100, Cidade Teste - MG"
    check consultaBase("", paradas) == ""
  test "base editada e sem cidade na lista nao inventa cidade":
    check consultaBase("Outra base, Contagem - MG",
      extrairParadas("A1 - Rua Exemplo, 100, Cidade Teste - MG")) ==
      "Outra base, Contagem - MG"
    check consultaBase("Rua da Base, 100", @[]) == "Rua da Base, 100"
    check consultaBase("Base manual", extrairParadas("A1 - Rua Exemplo, 100")) ==
      "Base manual"
  test "mesmo nome: geocodificacao escolhe candidato mais perto":
    let base = Parada(codigo: "BASE", lat: 0, lon: 0, temCoord: true)
    let longe = Parada(codigo: "LONGE", endereco: "Rua das Flores, 900", lat: 0, lon: 0.50, temCoord: true)
    let perto = Parada(codigo: "PERTO", endereco: "Rua das Flores, 100", lat: 0, lon: 0.01, temCoord: true)
    check escolherMaisPerto(base, @[longe, perto]).codigo == "PERTO"
  test "telas sobrepostas preservam numeros diferentes e completam dados":
    let texto = "11111111BR\nAR\nRua Modelo, 100, Cidade Teste - MG\n" &
      "AA111111111BR\nRUA  MODELO 100, Cidade Teste - MG\nPrazo: 01/01/2027\n" &
      "AA111111111BR\nRua Modeto, 100, Cidade Teste - MG\n" &
      "11111111BR\nRua Modelo, 101, Cidade Teste - MG"
    let r = extrairParadas(texto & "\n" & texto)
    check r.len == 2
    check r[0].codigo == "AA111111111BR" and r[0].ar
    check r[0].prazo == "01/01/2027"
    check "101" in r[1].endereco
  test "dois pacotes na mesma casa nao juntam":
    let r = extrairParadas(
      "AA111111111BR\nRua Modelo, 100, Cidade Teste - MG\n" &
      "BW222222222BR\nRua Modelo, 100, Cidade Teste - MG")
    check r.len == 2

  test "dois pacotes no mesmo endereco com ordens distintas e codigo faltando":
    let a = "AA111111111BR\nLOEC: 1234567890123, Ordem Tms: 1\n" &
      "Rua Modelo, 100, Cidade Teste - MG\n"
    let b = "LOEC: 1234567890123, Ordem Tms: 2\n" &
      "Rua Modelo, 100, Cidade Teste - MG\n"
    let r = extrairParadas(a & b & a & b)
    check r.len == 2
    if r.len == 2:
      check r[0].codigo == "AA111111111BR"
      check "ordem 2" in r[1].codigo
  test "ordem igual em LOECs distintos nao funde pacotes sem codigo":
    let a = "LOEC: 1234567890123, Ordem Tms: 1\nRua Modelo, 100, Cidade Teste - MG\n"
    let b = "LOEC: 1234567890124, Ordem Tms: 1\nRua Modelo, 100, Cidade Teste - MG\n"
    check extrairParadas(a & b & a).len == 2
  test "sobreposicao da mesma ordem completa codigo e dados":
    let a = "LOEC: 1234567890123, Ordem Tms: 1\nAR\nRua Modelo, 100, Cidade Teste - MG\n"
    let b = "AA111111111BR\nLOEC: 1234567890123, Ordem Tms: 1\nRua Modelo, 100, Cidade Teste - MG\nPrazo: 01/01/2027\n"
    let r = extrairParadas(a & b)
    check r.len == 1
    if r.len == 1:
      check r[0].codigo == "AA111111111BR" and r[0].ar
      check r[0].prazo == "01/01/2027"

  test "codigos explicitos diferentes na mesma casa nao devem fundir":
    let a = "A1 - Rua Modelo, 100, Cidade Teste - MG\n"
    let b = "B2 - Rua Modelo, 100, Cidade Teste - MG\n"
    let r = extrairParadas(a & b & a & b)
    check r.len == 2
    if r.len == 2:
      check r[0].codigo == "A1"
      check r[1].codigo == "B2"
  test "codigo explicito normalizado permite deduplicar a mesma linha":
    let a = "a-1 - Rua Modelo, 100, Cidade Teste - MG\n"
    let b = "A1 - Rua Modelo, 100, Cidade Teste - MG\n"
    check extrairParadas(a & b).len == 1
