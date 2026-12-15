# Strike Go

Tiro tático top-down 2.5D para celular (Godot 4.8, renderer Mobile): **Polícia x Terroristas** no modo Bomba estilo CS.

## Como jogar

- **Lado esquerdo da tela:** encoste e arraste para andar (joystick invisível).
- **Lado direito da tela:** encoste e arraste para mirar. Quando você solta, a mira acompanha a direção em que você anda.
- **Tiro automático:** o personagem atira sozinho quando um inimigo entra na **zona vermelha** do cone de mira, está no alcance e não há parede no caminho.
- **Cone claro:** é a sua lanterna/visão. Inimigos só aparecem quando você ou um aliado os enxerga. Inimigo atirando fora da visão aparece como um anel vermelho no chão.
- **Botão R:** recarrega. **COMPRAR:** abre a loja no início da rodada (congelamento + 12 s).
- **PLANTAR / DESARMAR:** aparece no bombsite (atacante com a bomba) ou perto da bomba (defensor). Fique parado até a barra encher (3 s para plantar, 5 s para desarmar).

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

Os pontos táticos (reunião, controle, recuo, ângulos alternativos) ficam em `map_data.gd`.

**Precisão (como no CS):** parado ou andando devagar, o tiro é certeiro. Correndo, ele espalha, e cada arma tem a sua penalidade (`move_inacc` em `game.gd`). Correr também faz barulho de passos, que os bots inimigos ouvem.

## Multiplayer local (Wi-Fi)

Um jogador toca em **CRIAR SALA**. Os outros, na mesma rede, veem a sala na lista (descoberta automática por broadcast UDP) ou digitam o IP mostrado no lobby. O anfitrião escolhe o tamanho dos times, a dificuldade dos bots e o número de rodadas, e então inicia a partida. Se alguém sair durante a partida, um bot assume o personagem.

Portas usadas: **24680** (jogo, ENet/UDP) e **24681** (descoberta de salas, UDP).

## Exportar para Android

1. No Godot: Editor > Gerenciar Modelos de Exportação (instale os templates 4.8) e configure o Android SDK.
2. Projeto > Exportar > Adicionar > Android.
3. Em **Permissions**, marque: `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE` e `CHANGE_WIFI_MULTICAST_STATE`. Sem elas o multiplayer local não funciona.
4. A orientação já vem configurada como paisagem (sensor) e o ícone é `assets/ui/icon.png`.

## Estrutura

```
scenes/menu.tscn, scenes/match.tscn
scripts/autoload/  game.gd (dados, armas, tema), net.gd (LAN), sfx.gd (som)
scripts/game/      match.gd (rodadas, combate, rede, câmera), character.gd, bot_brain.gd,
                   map_data.gd (mapa ASCII + A*), map_builder.gd, aim_cone.gd, fx.gd, defs.gd
scripts/ui/        menu.gd, hud.gd, joystick.gd
assets/ui/         logo e ícone
assets/sfx/        sons gerados por tools/gen_sfx.py
```

O mapa "Porto Neon" é um grid ASCII em `map_data.gd`: dá para editar o layout, as rotas dos bots e as posições de defesa ali mesmo.

## Teste automático

`Godot --path . -- --autotest [--shots=3,10,22,40]` inicia uma partida 5x5 em que o jogador também é controlado por bot, salva screenshots em `user://autotest/` e fecha sozinho.

## Texturas do mapa

Geradas por `tools/gen_textures.py` (originais): concreto com juntas e rachaduras, chapa xadrez nos bombsites, asfalto nos spawns, paineis de concreto nas paredes, grade metalica no topo, faixa de perigo e linhas pintadas. Todas repetem sem emenda e tem normal map. Sombras de contato junto a paredes e caixas sao faixas em degrade (sem custo de luz).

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
