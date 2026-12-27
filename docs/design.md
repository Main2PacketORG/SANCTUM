# SANCTUM — Um hospital onde ninguém deveria entrar

## Design (aprovado por wreck em 26/12/2026)

**Objetivo:** jogo de terror 3D realista em primeira pessoa, estilo Granny, dentro de um hospital
abandonado gigante. Uma criatura (Creeping Shadow) caça o jogador sem descanso enquanto ele resolve
uma missão em cadeia: pegar itens, abrir cadeado, destravar painel, ligar o gerador e fugir.

**Engine:** Godot 4.8 (Forward+), GDScript tipado, 3D.

**Plataforma:** Windows desktop (executável pelo editor/CLI do Godot 4.8).

## Pilares

- **Hospital gigante:** mapa jogável montado a partir do GLB Sketchfab "Abandoned Hospital: part two"
  (Veterock, CC BY 4.0): `assets/models/maps/hospital_part2.glb` (os GLBs part one/three continuam no
  disco como referência/cenário, mas não são carregados para evitar sobreposição de colisão). Nós de porta
  (`door*_SM`, `Gate_SM`) são removidos no carregamento. O gameplay acontece no piso principal em
  `y ≈ 6.44 m` (Enfermaria/spawn, corredor, Farmácia, Manutenção, Morgue) e no corredor oeste em `y = 5.95 m`.
- **Realismo:** PBR (Poly Haven CC0), névoa volumétrica, SSAO, glow, film grain, vinheta, lanterna
  com sombra e viewmodel GLB (Small Plastic Torch, Poly Haven CC0) + mão em primeira pessoa holding rig (Godot XR Tools right.glb, CC0), luzes fluorescentes piscando, sangue e sujeira.
- **Inimigo sempre atrás:** IA com FSM (Patrulha → Investiga → Persegue → Procura → Ataque), A* no
  `NavGraph`, visão por cone + raycast, audição de ruídos, perseguição viciada na região do jogador.
  Modelo Creeping Shadow Creature (Purple.Point, CC BY 4.0; GLB com clipe Mixamo de caminhada em loop,
  root motion removido em runtime, velocidade escalada por movimento/estado).
- **Missão em cadeia:** 7 objetivos com chave, cadeado, painel da Manutenção, gerador e portão.
- **Tensão:** esconderijos em armários (câmera olhando para frente pelas frestas), bateria da lanterna,
  batimento cardíaco por proximidade, jumpscare de morte em tela cheia (`assets/ui/death_jumpscare.png`)
  antes da tela de game over, e tela de vitória.

## Fluxo de missão

O jogador já começa com a **Lanterna** (viewmodel Sketchfab).

1. Pegar a **Chave do Cadeado** na Morgue.
2. Abrir o **armário com cadeado** na Farmácia → ganha **Chave da Manutenção** + **Fusível**.
3. Destravar o **painel da Manutenção** com a **Chave da Manutenção** (`LockPanel`; não há mais porta
   trancada na Manutenção).
4. Instalar o **Fusível** e ligar o **gerador** na Manutenção → energia restaurada.
5. Pegar a **Chave do Portão** na Manutenção.
6. Abrir o **Portão da Saída**.
7. Atravessar o portão → vitória.

Extras: baterias espalhadas, bilhetes de lore, armários para se esconder.

## Controles

WASD mover · Mouse olhar · Shift correr · Ctrl/C agachar · E interagir · F lanterna · Esc pausar.

## Estrutura técnica

- `autoload/game_state.gd` — estado global, inventário, flags, objetivos, sinais, input map.
- `autoload/audio_manager.gd` — toca WAVs sintetizados (2D e 3D), ambiência.
- `autoload/net_manager.gd` — co-op até 4 jogadores via ENet (host autoritativo), snapshots e ações sincronizadas.
- `scripts/world/hospital_map.gd` — monta o mundo a partir dos 3 GLBs, remove portas, gera colisão,
  luzes, props, armários, itens e portão.
- `scripts/world/hospital_data.gd` — coordenadas de spawn, itens, props, salas e zona de fuga da ala jogável.
- `scripts/world/nav_graph.gd` (`NavGraph`) — carrega `assets/models/maps/nav_nodes.bin` e restringe o
  A* à componente da ala jogável (`snap`, `random_near`, `find_path`).
- `tools/build_nav_graph.gd` — ferramenta offline que gera `nav_nodes.bin` (29505 nós, 96661 arestas)
  por ray/raster sobre os GLBs do mapa.
- `scripts/world/lock_panel.gd` — painel da Manutenção destravado com a Chave da Manutenção.
- `scripts/world/door.gd`, `pickup.gd`, `padlock_cabinet.gd`, `generator_node.gd`, `gate_node.gd`,
  `locker_node.gd`, `props.gd`, `flicker_light.gd`.
- `scripts/player/player.gd` — CharacterBody3D FPS, lanterna (SpotLight + viewmodel
  `assets/models/sketchfab/flashlight/flashlight.glb`), bateria, esconderijo, ruído.
- `scripts/player/character_visual.gd`, `remote_player.gd` — visual do co-op/menu (Security Guard, Sketchfab CC BY 4.0).
- `scripts/enemy/enemy.gd` — FSM + A* no `NavGraph` + percepção; modelo animado
  `assets/models/sketchfab/creeping_shadow/creeping_shadow.glb`.
- `scripts/ui/*` — menu, HUD, pausa, telas de morte/vitória.
- `scripts/fx/post_process.gdshader` — grain, vinheta, pulso de perigo.
- `assets/` — texturas PBR (Poly Haven CC0), modelos Sketchfab (CC BY 4.0; créditos em `assets/CREDITS.md`),
  personagens three.js (MIT), áudio, arte.
- `scripts/world/hospital_layout.gd` e `hospital_builder.gd` — mapa/geometria procedurais antigos,
  não usados pelo fluxo atual.

## Fora de escopo (por enquanto)

Save persistente, export Android/console.
