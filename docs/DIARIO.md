# Diário do AllController

Anotações pro projeto aberto. Regra desta página: nada de IP, MAC, chave, conta ou nome de pessoa da casa. Exemplos usam `192.0.2.x`.

## O que é
Um controle só pra casa: TVs LG, Samsung e Roku/AOC e ar-condicionado Tuya, em Flutter, pra Android. As TVs vão direto pelo Wi-Fi, sem conta e sem nuvem. O ar vai direto pelo Wi-Fi com a chave do aparelho, ou pela conta do Google Home sem ela.

## Aprendizados (24/12/2026)

### LG (webOS)
- Conexão por WebSocket seguro na porta 3001. Na primeira vez a TV pergunta se aceita; a chave que ela devolve fica no cofre do Android.
- Setas e botões não vão pelo canal principal: a TV entrega um segundo endereço (`getPointerInputSocket`) só pra isso. Conferir que ele aponta pra mesma TV antes de conectar.
- Volume respondeu em cerca de 50 ms numa NanoCell de 2020.
- Pra ligar: Wake-on-LAN. Do zero, a TV leva até uns 45 s pra atender; desistir em 10 s parece defeito do app.
- Identidade fixa vem do SSDP (`webos-second-screen`), não do IP, que muda. Outros anúncios da mesma TV também citam webOS e geram aparelho repetido.

### "Desligada" que está ligada
- Sintoma: TV ligada, internet normal, mesmo Wi-Fi, e tanto o app oficial quanto qualquer outro mostram "desligado".
- Causa provada numa das TVs: atalho Wi-Fi direto (TDLS) entre celular e TV que ficou aberto só do lado da TV. Ela respondia por ele e o celular não recebia. Religar o Wi-Fi do celular não resolveu.
- Como descobrir: o celular não alcança a TV, mas um PC na mesma rede alcança. Numa TV com root, `wpa_cli -i wlan0 tdls_link_status <MAC do celular>` mostra `connected`.
- Conserto com root: `wpa_cli -i wlan0 tdls_teardown <MAC do celular>`. Sem root, o esperado é que tirar a TV da tomada por alguns segundos resolva (ainda não testado).
- Segundo caso, ainda sem causa provada: TV atrás de um repetidor não chega no celular, mas chega no PC.

### Android
- Release abria em tela preta com `NoSuchMethodError ... SharedPreferencesApiRegistrar.getAll`. O R8 cortava um método chamado por JNI. Aconteceu com `shared_preferences_android` 2.5.0 e `jni` 1.1.0; subimos pra 2.5.5 e 1.3.0. Só aparece em release: testar sempre o APK final, não o de desenvolvimento.
- Trocar a chave de assinatura sem desinstalar: `apksigner rotate` cria a linhagem da chave antiga pra nova e `apksigner sign --lineage` assina com as duas (Android 9 ou mais novo).

### Telas
- A lista de aparelhos chega antes do controle de cada um. A tela só pode desenhar os que já têm controle (`Casa.aVista`), senão pisca um erro a cada abertura.

## O que já foi provado em aparelho de verdade
| O quê | Onde | Resultado |
|---|---|---|
| Atualizar da 1.0 pra 2.0 por cima | emulador Android | 6 aparelhos e a permissão da TV vieram junto |
| Conectar, ler apps com ícone, entradas e volume | LG NanoCell 2020 | ok |
| Setas | LG NanoCell 2020 | ok, conferido na tela da TV |
| Volume pela barra (14, 20, 14) | LG NanoCell 2020 | ok, com o número voltando da TV |
| Teclado ao vivo, apagar e ponteiro (página de teste) | LG NanoCell 2020 | ok; os mesmos comandos do app, mandados por script |
| Busca no YouTube pelo app, com espaço e `&` | LG NanoCell 2020 | ok |
| Achar TV nova, adicionar, aceitar na tela e controlar, pelo celular | LG LED 2019 + Android 16 | ok, feito pelo dono |
| Ligar, temperatura, modo e velocidade do vento do ar, pelo Google Home | ar split Tuya de marca + Android 16 | ok, confirmado pelo dono |
| Procurar aparelhos na rede | 2 LGs | cada uma uma vez só, em 1,7 s; varredura completa em 3,5 s |

**Ainda sem prova real:** ligar TV desligada, entradas, cenas, Samsung, Roku na versão nova e timer do ar.

### Teclado que abre sozinho (LG)
- Assinar `com.webos.service.ime/registerRemoteKeyboard`. A primeira resposta é só `subscribed: true`; quando um campo abre chega `currentWidget.focus: true`, e `contentType`/`hiddenText` dizem se é senha.
- `insertText` e `deleteCharacters` escrevem ao vivo. Eles respondem "certo" mesmo sem campo aberto, então o retorno não prova nada: quem prova é o aviso de foco.
- O app manda só a diferença entre o texto antigo e o novo, uma remessa por vez, senão as letras chegam trocadas.
- O YouTube tem teclado próprio e ignora tudo isso. Saída: abrir `youtube.leanback.v4` com `contentTarget: https://www.youtube.com/tv?q=<busca>`, que cai direto nos resultados. É por isso que o app mostra "Buscar no YouTube".
- Netflix, Prime e outros que desenham o próprio teclado continuam sem solução conhecida.

### "Desligada" só quando for verdade
- Sem permissão salva, a 2.0 escrevia "Desligada" sem checar. Agora ela testa a porta da TV e diz "Está ligada, falta conectar".
- Sem permissão, nunca tentar de novo sozinho: a TV abriria o pedido na tela a cada 8 segundos.
- Aparelho novo na rede aparece no Início com "Adicionar".

### Chave do ar Tuya
- O login por QR (o mesmo do Home Assistant) só aceita Smart Life e Tuya Smart. App de marca, como o da Philco, abre a tela de confirmação mas recebe "Please use the designated APP to scan the code to log in".

- Sem a chave, o ar entra no Google Home pelo próprio app da marca ("Funciona com o Google") e o Gemini manda nele, sem recadastrar.

### Ar pelo Google Home
- Ar-condicionado pelo Google Home: provado em aparelho real. O app pede autorização da casa e manda pela conta da pessoa, sem chave. Só passam as funções que o Google conhece (ligar, temperatura, modo, vento); funções próprias da marca ficam de fora. Quem for compilar precisa baixar o SDK do Google Home com a própria conta e criar o próprio cadastro OAuth.
- Timer do ar pelo Google Home: automação com início manual + espera (5 segundos a 24 horas), contada na nuvem. Falta provar em aparelho.
- Pegadinha: método Kotlin chamado pelo Flutter tem que devolver `null`, nunca `Unit`. Senão o comando funciona e o app mostra erro.
