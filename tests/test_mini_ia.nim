import std/[unittest, os, strutils]
import ../src/mini_ia
import ../src/rota_core

suite "mini IA rota":
  test "empacotamento ternario sem erro":
    let bytes = novaMiniIaRota().pesosEmpacotados()
    check bytes.len == 3  # 12 pesos, 5 por byte
    check desempacotarTernario(bytes, 12) ==
      @[1, -1, 1, 1, 1, 1, 0, 0, 0, -1, 1, -1]
  test "sem dados mantem padrao 30 voltas e pausa 1100ms":
    let a = novaMiniIaRota().ajustar(MedidasRota())
    check a.voltasOtimizacao == 30
    check a.pausaGeocodeMs == 1_100
  test "rota grande otimiza mais, pausa nunca abaixo de 1100":
    let a = novaMiniIaRota().ajustar(MedidasRota(
      numParadas: 60, fracaoSemCoordenada: 0.5,
      fracaoPrioritaria: 0.5, distanciaMediaKm: 8.0))
    check a.voltasOtimizacao > 30
    check a.voltasOtimizacao <= 60
    check a.pausaGeocodeMs >= 1_100
    check a.pausaGeocodeMs <= 2_000
  test "aprendizado muda a saida":
    var ia = novaMiniIaRota()
    let m = MedidasRota(numParadas: 50, fracaoPrioritaria: 0.8,
                        distanciaMediaKm: 9.0)
    let antes = ia.ajustar(m).voltasOtimizacao
    ia.aprender(m, saida = 0, funcionou = false)
    ia.aprender(m, saida = 0, funcionou = false)
    check ia.ajustar(m).voltasOtimizacao != antes
  test "ordenar rota continua respeitando prioridade":
    let base = Parada(codigo: "BASE", lat: 0, lon: 0, temCoord: true)
    let perto = Parada(codigo: "A", lat: 0, lon: 0.01, temCoord: true)
    let urgente = Parada(codigo: "URG", lat: 0, lon: 0.50,
                         temCoord: true)
    let r = ordenarRota(base, @[perto, urgente], @["urg"])
    check r[0].codigo == "URG"
  test "log persistente: aprender grava e carregar retoma":
    let log = getTempDir() / "mini_ia_log_test_rota-entregas-nim.log"
    removeFile(log)
    var ia = carregarMiniIaRota(log)  # ausente = iniciais, sem crash
    check ia.pesos == novaMiniIaRota().pesos
    let m = MedidasRota(numParadas: 50, fracaoPrioritaria: 0.8, distanciaMediaKm: 9.0)
    ia.aprender(m, saida = 0, funcionou = false)
    ia.aprender(m, saida = 0, funcionou = false)
    let conteudo = readFile(log)
    check conteudo.contains("ts=")
    check conteudo.contains("entradas=")
    check conteudo.contains("ajuste=0")
    check conteudo.contains("resultado=ruim")
    check conteudo.contains("pesos=")
    let retomada = carregarMiniIaRota(log)
    check retomada.pesos == ia.pesos
    check retomada.ajustar(m).voltasOtimizacao == ia.ajustar(m).voltasOtimizacao
    writeFile(log, conteudo & "linha corrompida pesos=zz\n")
    check carregarMiniIaRota(log).pesos == ia.pesos
    removeFile(log)
  test "loop ligado: ordenarRota grava log no nucleo Nim":
    let dir = getTempDir() / "mini_ia_loop_rota"
    createDir(dir)
    removeFile(dir / "mini_ia.log")
    let cwd = getCurrentDir()
    setCurrentDir(dir)
    let base = Parada(codigo: "BASE", lat: 0, lon: 0, temCoord: true)
    var paradas: seq[Parada]
    for i in 1 .. 12:
      paradas.add(Parada(codigo: "P" & $i,
        lat: float(i mod 3) * 0.05, lon: float(i) * 0.02, temCoord: true))
    let r = ordenarRota(base, paradas, @[])
    setCurrentDir(cwd)
    check r.len == 12
    check fileExists(dir / "mini_ia.log")
    check readFile(dir / "mini_ia.log").contains("ajuste=0")
    removeFile(dir / "mini_ia.log")
