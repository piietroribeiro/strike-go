# Strike Go

Tiro tático top-down 2.5D para celular (Godot 4.8, renderer Mobile): **Polícia x Terroristas** no modo Bomba estilo CS.

## Como jogar

- **Lado esquerdo da tela:** encoste e arraste para andar (joystick invisível).
- **Lado direito da tela:** encoste e arraste para mirar. Quando você solta, a mira acompanha a direção em que você anda.
- **Tiro automático:** o personagem atira sozinho quando um inimigo entra na **zona vermelha** do cone de mira, está no alcance e não há parede no caminho.
- **Cone claro:** é a sua lanterna/visão. Inimigos só aparecem quando você ou um aliado os enxerga. Inimigo atirando fora da visão aparece como um anel vermelho no chão.
- **Botão R:** recarrega. **COMPRAR:** abre a loja no início da rodada (congelamento + 12 s).
- **PLANTAR / DESARMAR:** aparece no bombsite (atacante com a bomba) ou perto da bomba (defensor). Fique parado até a barra encher (3 s para plantar, 5 s para desarmar).

- **Minimapa** (canto de cima à direita): você é a seta verde, seus aliados são pontos da cor do time, e inimigos aparecem em vermelho só enquanto alguém do seu time os vê. A bomba plantada pisca; os terroristas também veem a bomba caída.

No PC também dá para jogar com WASD + mouse (mirar apontando), R recarrega, B loja, E/Espaço plantar/desarmar, Tab placar e Esc menu.

## Modo Bomba

- Terroristas (atacam com a C4) x Polícia (defende), 3x3 ou 5x5, completando as vagas com bots.
- Atacantes vencem eliminando a defesa ou explodindo a bomba (35 s). Defensores vencem eliminando o ataque antes do plantio, desarmando ou se o tempo acabar.
- Economia: $800 inicial, vitória $3250, derrota $1900 (+$500 por derrota seguida), recompensa por abate de acordo com a arma, +$300 ao plantar. Quem morre perde a arma comprada.
- Armas: Pistola (grátis), SMG, Escopeta, Fuzil, Sniper e Colete.

## Assets

Armas, props e sons vêm de pacotes gratuitos do itch.io; autores e licenças estão em [CREDITS.md](CREDITS.md).

O policial e o terrorista são do próprio projeto: o script `tools/blender/build_characters.py` modela, cria o esqueleto e as animações (`idle`, `walk`, `run`) e exporta `assets/characters/police.glb` e `terror.glb`. Para gerar de novo:

```
blender -b -P tools/blender/build_characters.py -- assets/characters
```

No jogo, `scripts/game/char_model.gd` mistura as animações pela velocidade e usa IK nos braços para segurar a arma.

## Bots

Os bots usam as mesmas regras de mira e tiro automático do jogador. Eles têm tempo de reação, velocidade de giro e erro de mira conforme a dificuldade.

Cada bot (`bot_brain.gd`) para para atirar e dá um passo lateral entre as rajadas (counter-strafe). Ele volta para a cobertura para recarregar, troca a kill de um aliado e segura o ângulo sem sair correndo.

O coordenador de time (`team_ai.gd`) funciona como o IGL. Ele escolhe a economia (pistol, eco, force, full) e a tática de cada rodada, e anuncia as chamadas no rádio do time:
- **Terroristas:** rush, execute, padrão (espalha, pega informação e decide o site), split, finta, lurk e troca de site no meio da rodada.
- **Polícia:** 2-1-2, stack (lendo os últimos sites atacados), push agressivo por informação e retake. Quando está em desvantagem, segura e recua (delay).

Os pontos táticos (reunião, controle, recuo, ângulos alternativos) ficam no json de cada mapa (`assets/maps/`).

**Precisão (como no CS):** parado ou andando devagar, o tiro é certeiro. Correndo, ele espalha, e cada arma tem a sua penalidade (`move_inacc` em `game.gd`). Correr também faz barulho de passos, que os bots inimigos ouvem.

## Multiplayer local (Wi-Fi)

Um jogador toca em **CRIAR SALA**. Os outros, na mesma rede, veem a sala na lista (descoberta automática por broadcast UDP) ou digitam o IP mostrado no lobby. O anfitrião escolhe o tamanho dos times, a dificuldade dos bots e o número de rodadas, e então inicia a partida. Se alguém sair durante a partida, um bot assume o personagem.

Portas usadas: **24680** (jogo, ENet/UDP) e **24681** (descoberta de salas, UDP).

## Exportar para Android

O APK sai junto com o IPA: cada push na `main` roda o workflow `Build IPA e APK` no GitHub Actions e publica os dois arquivos na página de Releases.
O preset "Android" (`export_presets.cfg`) já traz as permissões do multiplayer local (`INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE`), arm64, tela cheia e os ícones.

Assinatura: se o repositório tiver o secret `ANDROID_KEYSTORE_B64` (keystore em base64, alias `strikego`, senha `android`), todo APK sai com a mesma chave e instala por cima do anterior. Sem ele, cada build gera uma chave nova e é preciso desinstalar o jogo antes de instalar a versão nova.

## Estrutura

```
scenes/splash.tscn (abertura), scenes/menu.tscn, scenes/match.tscn
scripts/autoload/  game.gd (dados, armas, tema), net.gd (LAN), sfx.gd (som)
scripts/game/      match.gd (rodadas, combate, rede, câmera), character.gd, bot_brain.gd,
                   map_data.gd (lê assets/maps/*.json + A*), map_builder.gd, aim_cone.gd, fx.gd, defs.gd
scripts/ui/        splash.gd (tela de carregamento), menu.gd, hud.gd, minimap.gd, joystick.gd, map_thumbs.gd
assets/ui/         logo, ícone, arte da abertura, imagens dos mapas (maps/<id>.jpg)
assets/sfx/        sons gerados por tools/gen_sfx.py
```

## Mapas

Escolha o mapa em CONTRA BOTS ou, no multiplayer, na sala (quem cria a sala decide).

| Mapa | Tamanho | Rotas |
|---|---|---|
| Porto Neon | 36 x 28 tiles (médio) | porto industrial à noite, luzes neon |
| Vila | 48 x 40 (grande) | vilarejo no deserto: A longo com portões, passarela do meio até o A, portas do meio, túneis sinuosos até o B |
| Medina | 50 x 40 (grande) | cidade caiada com telhados de barro: rua do mercado e rampa do A, palacete, praça do meio com a janela da polícia, apartamentos até o B |
| Depósito | 46 x 36 (grande) | porto de carga: galpão fechado com pilares no A, pátio de contêineres no B, cais comprido na beira d'água |
| Metrô | 44 x 32 (médio) | estação: dois trilhos com vagões e vãos em zigue-zague, plataforma no A, bilheteria com catracas no B |

Os mapas novos seguem o que faz um mapa de tiro tático funcionar: três rotas (longa, meio e curta), portas e estrangulamentos, conectores entre as rotas, polícia chegando aos sites antes dos terroristas, e contorno irregular. Nenhum copia mapa de outro jogo.

Cada mapa é um json em `assets/maps/<id>.json`: layout ASCII (1 tile = 2 m), pontos táticos dos bots, luzes e tema (texturas, cores, luz ambiente, tipo de objeto nas caixas, telhados).
Legenda do layout: `#` parede, `/` parede em diagonal (o lado sólido sai dos vizinhos), `c` caixa, `k` contêiner (bloqueia a visão), `r` vagão de metrô (bloqueia a visão), `v` carro abandonado (cobertura baixa), `A`/`B` bombsites, `T`/`D` spawns, `.` chão.
Com `"roofs": true` no tema, o miolo dos blocos de parede sobe como telhado, em alturas diferentes (parece um casario visto de cima).
Todos seguem a mesma orientação, que a IA usa: polícia em cima, terroristas embaixo, A à esquerda, B à direita.

- `tools/maps/canvas.py` é a ferramenta de desenho: começa tudo sólido e escava ruas (retângulos, polígonos e ruas com largura, inclusive na diagonal); no fim chanfra os cantos com paredes em diagonal.
- `tools/maps/designs.py` desenha Vila, Medina, Depósito e Metrô e grava os json (`designs.py preview <pasta>` gera prévias com grade numerada).
- `tools/maps/check_maps.py` confere cada mapa (linhas do mesmo tamanho, borda fechada, diagonais válidas, todos os pontos táticos em chão alcançável) e gera uma prévia PNG com os pontos.
- Imagem de cada mapa (aparece na escolha de mapa): `Godot --path . -- --mapthumbs` monta os mapas e salva as vistas em `user://mapthumbs/`; depois `python tools/maps/import_thumbs.py` copia para `assets/ui/maps/`. Refaça sempre que mudar um mapa.
- Para testar um mapa: `-- --autotest --map=medina`.

## Teste automático

A tela de carregamento abre primeiro (arte, logo animado e barra; carrega menu, personagens e partida em segundo plano). `-- --splashshot` salva uma captura dela.

`Godot --path . -- --autotest [--shots=3,10,22,40]` inicia uma partida 5x5 em que o jogador também é controlado por bot, salva screenshots em `user://autotest/` e fecha sozinho.

## Texturas do mapa

Geradas por `tools/gen_textures.py` (originais): concreto com juntas e rachaduras, chapa xadrez nos bombsites, asfalto nos spawns, paineis de concreto nas paredes, grade metalica no topo, faixa de perigo e linhas pintadas. Todas repetem sem emenda e tem normal map.
Os mapas novos usam as de `tools/gen_textures_maps.py`: pátio de concreto com óleo, chapa ondulada com ferrugem, azulejo e piso de estação, areia com pedrinhas, blocos de arenito, reboco caiado com barra azul, paralelepípedos, praça de pedras, telhas de barro e laje com piche.

Objetos próprios (`assets/props/custom/*.glb`, low-poly, modelados por `tools/blender/build_props.py`): vagão de metrô, máquinas de refrigerante e de bilhete, banco, lixeira, barraca de feira, potes de barro, carro abandonado, pallet com tambores, palmeira em canteiro e carroça.
```
blender -b -P tools/blender/build_props.py -- assets/props/custom
``` Sombras de contato junto a paredes e caixas sao faixas em degrade (sem custo de luz).

## Armas e granadas

8 armas: Pistola, Pistola Pesada, SMG .45, SMG, Escopeta, Fuzil, DMR e Sniper. O alcance e curto de proposito (5,5 m na escopeta ate 15,5 m na sniper); a visao acompanha o alcance da arma.

Granadas (ate 4 por jogador, perdidas ao morrer):
- **Granada (HE)**: ate 90 de dano num raio de 4,2 m (so inimigos).
- **Flash**: cega por ate 3,4 s quem estiver olhando para ela; quem jogou nao e cegado.
- **Fumaca**: nuvem de 2,7 m de raio por 15 s que bloqueia visao e tiro automatico.
- **Molotov**: fogo de 2,3 m por 7 s (20 de dano/s em inimigos). A fumaca apaga o fogo.

Para lancar, encoste no botao da granada (a direita) e arraste o dedo ate onde ela deve cair: aparecem o arco, o raio do efeito e o alcance maximo (11 m). Soltar lanca; voltar o dedo ao botao cancela. A granada passa por cima dos muros; se o ponto cair dentro de parede ou caixa, ela para no chao livre mais proximo no caminho. No PC: segure G, F, C ou V (ou clique no botao), mire com o mouse e solte ou clique; botao direito cancela.
Os bots compram granadas conforme a economia: na entrada do site jogam fumaca no lado da policia, flash e molotov; a policia joga flash no retake e fumaca na bomba para desarmar; o TR queima quem desarma.

Efeitos (scripts/game/fx.gd): sangue no acerto (gotas na direcao do tiro e manchas no chao), poca de sangue sob o corpo (o corpo fica caido ate o fim da rodada), clarao em estrela com luz no cano, cartuchos ejetados, faisca e poeira na parede, explosoes com bola de fogo, destrocos, fumaca subindo e marca de queimado. As marcas no chao sao limitadas a 70 e somem a cada rodada; as texturas sao geradas no jogo. Teste: `--autotest --fxtest`.

Vozes em portugues (assets/voice): "vamos" no inicio da rodada, bomba plantada/desarmada, inimigo abatido, "so falta um", granada, cego pela flash, pegando fogo, dor, tempo acabando, fim de rodada e algumas ordens de radio dos bots. Toca uma fala por vez. Para trocar as falas: `python tools/import_voices.py <pasta sound>`.

Teste visual: `--autotest --nadetest` faz o jogador automatico jogar as 4 granadas na frente da camera; `--autotest --nadeaim` mostra a previa da mira por cima de um muro e lanca uma fumaca.
