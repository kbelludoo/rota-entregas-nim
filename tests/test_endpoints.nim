import std/[unittest, algorithm, sequtils, math]
import ../src/rota_core

proc pt(c: string, x, y: float): Parada =
  Parada(codigo: c, lat: y/100, lon: x/100, temCoord:true)

suite "real route endpoint":
  test "ordinary leg returns to base, not last priority parcel":
    let base = pt("BASE",0,0)
    let urg = pt("URG",7,6)
    let normal = @[pt("A",3,1),pt("B",7,3),pt("C",4,4),pt("D",2,1)]
    let found = ordenarRota(base, @[urg] & normal, @["URG"])
    var indices = @[0,1,2,3]
    var best = Inf
    while true:
      best = min(best, custoRota(base, @[urg] & indices.mapIt(normal[it])))
      if not nextPermutation(indices): break
    echo "fixture km=", custoRota(base,found), " oracle=", best
    check found[0].codigo == "URG"
    check found.mapIt(it.codigo).sorted == @["A","B","C","D","URG"]
    check abs(custoRota(base,found)-best) < 1e-7
  test "both priorities and ordinary stops remain constrained; cost never worsens from greedy seed":
    proc greedy(start: Parada, items: seq[Parada]): seq[Parada] =
      var todo = items
      var current = start
      while todo.len > 0:
        var best = 0
        for i in 1..<todo.len:
          if distanciaKm(current,todo[i]) < distanciaKm(current,todo[best]):
            best = i
        current = todo[best]
        result.add current
        todo.delete(best)
    let base = pt("BASE",0,0)
    var state = 3523'u32
    proc sample(): float =
      state = (state * 1664525'u32 + 1013904223'u32)
      float(state mod 1000) / 100
    for n in [8,16,32,64]:
      for k in 0..<12:
        var items: seq[Parada]
        for i in 0..<n:
          let code = (if i mod 2 == 0: "URG" else: "REG") & $i
          items.add pt(code,sample(),sample())
        let priority = items.filterIt(it.codigo[0]=='U')
        let normal = items.filterIt(it.codigo[0]=='R')
        let a = greedy(base,priority)
        let initial = a & greedy(a[^1],normal)
        let found = ordenarRota(base,items,@["URG"])
        check found.mapIt(it.codigo).sorted == items.mapIt(it.codigo).sorted
        check found[0..<priority.len].allIt(it.codigo[0]=='U')
        check found[priority.len..^1].allIt(it.codigo[0]=='R')
        check custoRota(base,found) <= custoRota(base,initial) + 1e-7
  test "empty route and missing coordinates remain present":
    let base = pt("BASE",0,0)
    check ordenarRota(base,@[],@["URG"]).len == 0
    let found = ordenarRota(base,@[pt("URG",7,6),Parada(codigo:"X"),pt("A",3,1)],@["URG"])
    check found[0].codigo == "URG"
    check found.mapIt(it.codigo).sorted == @["A","URG","X"]
