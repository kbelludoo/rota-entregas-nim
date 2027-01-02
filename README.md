# Rota de Entregas (Nim)

Programa para entregador usar pelo celular por link, sem instalar aplicativo.

**Link público:** https://rota-entregas-nim.vercel.app/

## Como usa
1. Informe o lugar de início; a rota termina no mesmo lugar. O campo fica salvo só no celular do usuário — nenhum endereço de base fica no código ou neste repositório.
2. Informe a prioridade separada por vírgula, quando souber: `AR`, começo do código (ex. `AE`, `BW`) ou código completo. Nada é prioridade por padrão.
3. Toque em **📷 Tirar foto** para abrir a câmera ou **🖼️ Escolher da galeria** para mandar várias telas de uma vez (os botões são separados porque no Android um campo só com seleção múltipla esconde a câmera; as fotos se acumulam com prévia e dá para tirar uma a uma ou limpar). Ou cole o texto. O formato real em blocos é reconhecido: código, `LOEC`/`Ordem Tms`, `AR` opcional, endereço e `Prazo`. Também aceita `CODIGO - endereço`, uma entrega por linha; códigos diferentes no mesmo endereço são preservados como entregas distintas.
4. Confira o texto lido da foto (o programa diz quantas entregas reconheceu) e toque em **Montar rota**.
5. Abra cada parada no mapa pelo botão da lista ordenada.

## Como funciona
- Lógica de rota em Nim puro (`src/rota_core.nim`), compilada para JavaScript (`src/web_app.nim` -> `public/app.js`) para a página pública na Vercel; servidor local Nim em `src/rota_entregas.nim`.
- Foto lida no próprio celular com Tesseract.js gratuito, sem chave e sem enviar a foto. Foto de tela é lida em três tentativas no celular (recorte colorido da tela ampliado, foto inteira e recorte com contraste leve) e fica a que reconhecer mais entregas; contraste forte apagava texto azul. O parser tolera código com dígito trocado pelo OCR, código parcial ou sumido pelo reflexo (ancora no LOEC/Ordem e marca para conferir) e rua cortada. Se tocar em Montar rota com foto escolhida e lista vazia, ele lê a foto antes. A revisão manual continua necessária.
- Prazo e marca `AR` da lista são mostrados em cada parada; `AR` só vira prioridade se ele escrever `AR` no campo.
- Endereços localizados pelo Nominatim/OpenStreetMap gratuito, sem chave; por isso a localização é pausada entre endereços e pode falhar sem cidade/UF.
- A cidade vem escrita no próprio endereço da foto/lista (ex.: `Rua X, 100, Cidade - UF`); nenhuma cidade fixa é assumida. Ao localizar a base padrão/editada sem cidade, o programa usa a cidade/UF lida da lista; se a lista não disser, não inventa.
- Entrega é normalmente em caixa (📦 na lista); só marca envelope se a lista disser envelope.
- Mesmo nome de rua/lugar em mais de um ponto: a localização escolhe o candidato mais perto da base e, na ordem, a parada de mesmo nome mais perto entra antes da distante.
- Ordenação: prioritários primeiro, depois vizinho mais próximo com melhoria 2-opt; distância mostrada é estimativa em linha reta, não tempo de trânsito.
- Base, prioridades e lista ficam salvos no navegador do celular.

## Publicar na Vercel
Página estática em `public/` (PWA para salvar na tela inicial do celular).
Reconstruir o JavaScript a partir do Nim: `nim js -d:danger --opt:size -o:public/app.js src/web_app.nim` e minificar o resultado (ex. `terser public/app.js -c -m -o public/app.js`) para caber no deploy direto.
Na Vercel, importar este repositório; `vercel.json` já aponta a saída para `public/`.

## Rodar local
```sh
nim c -d:release -o:rota-entregas src/rota_entregas.nim
PORT=8090 ./rota-entregas
```

## Testes
```sh
nim c -r tests/test_rota.nim
nim c -r tests/test_mini_ia.nim
node tests/test_observation_browser.cjs
nim c -r tests/test_endpoints.nim
node tests/test_endpoints_browser.cjs
node tests/test_line_codes_browser.cjs
```

## Limitações honestas
- OCR de foto depende de luz/foco e precisa de revisão humana.
- Geocodificação gratuita pode não achar endereço incompleto; confira a cidade escrita na lista.
- Formato real da lista testado com texto equivalente anonimizado; nenhum dado de foto real fica no projeto ou no site. Falta ele informar o que tem prioridade.

## Mini IA especialista (1,58 bit)

`src/mini_ia.nim` é uma mini IA que entende somente deste programa de rota: não conversa, não guarda endereço nenhum e não decide prioridade (prioridade continua sendo só o que o usuário escreve). A partir de número de paradas, fração sem coordenada, fração prioritária e distância média, ela ajusta as voltas de otimização da ordem (limite 10–60; padrão atual 30), a pausa entre buscas de endereço (limite 1.100–2.000 ms, nunca abaixo dos 1.100 ms) e o peso de prazo (0–100%). Pesos ternários -1/0/+1 empacotados 5 por byte; sem dados, mantém o padrão atual.

**Coleta real:** cada trecho não vazio da ordenação Nim gera uma observação
JSONL schema 1 (também no JavaScript da página pública). O log inclui apenas
tempo, quantidade de paradas, fração sem coordenada, grupo de prioridade,
distância média normalizada quando válida, teto proposto, voltas efetivamente
executadas e razão do custo depois/antes quando calculável. A distância é uma
estimativa em linha reta do trecho, não medição do trajeto real. Com todas as
coordenadas, a otimização usa as extremidades adjacentes reais a cada passo: a
última parada prioritária é ligada às demais e o fim é a base original. A razão
mede a mudança condicional desse trecho, não o efeito de outro teto. O campo
`cost_objective=fixed_adjacent_endpoints` distingue esse custo do legado. Sem coordenadas
completas a razão não é registrada; trechos pequenos sem 2-opt não são ações
aplicadas. A prioridade continua definida pelo usuário.

No navegador, o log fica no armazenamento local do aparelho (até 256 KiB,
sem envio automático), e o botão **Baixar log técnico da mini IA** exporta
JSONL. No núcleo nativo, escreve `mini_ia.observations.jsonl` no diretório de
trabalho, até 16 MiB. Não guarda endereços, IDs de entregas, fotos, horários
de prazo ou coordenadas; falhas de armazenamento não impedem a ordenação.
Limite atingido preserva histórico; use um único processo/aba por log.

Encurtar uma rota frente ao vizinho mais próximo não prova que o teto de voltas
venceu outro teto. Por isso `reward=null` e não se treinam pesos automaticamente.
O log legado `mini_ia.log` fica intacto; o caminho real usa pesos padrão.
A API de aprendizado explícito continua disponível para experimentos rotulados.
A pausa de geocodificação e o peso de prazo não são aplicados pela mini IA.
O servidor local de HTML embutido mantém a implementação antiga, sem essa coleta.

O teste de regressão usa apenas coordenadas sintéticas: no caso com uma
prioridade e quatro entregas, a estimativa do núcleo cai de 29,97 km para
24,22 km, igual à enumeração das 24 ordens possíveis nesse caso. Outros 48
casos verificam as restrições e que o custo não supera a semente gulosa.
Não é garantia de ótimo global nem de distância real na rua.
