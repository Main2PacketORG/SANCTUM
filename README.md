# SANCTUM

### Backrooms co-op horror · Godot 4.8 · Windows

![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478CBF?style=for-the-badge&logo=godotengine&logoColor=white)
![GDScript](https://img.shields.io/badge/GDScript-000000?style=for-the-badge&logo=godotengine&logoColor=F48C06)
![Windows](https://img.shields.io/badge/Windows-0078D6?style=for-the-badge&logo=windows&logoColor=white)
![Release](https://img.shields.io/github/v/release/Main2PacketORG/SANCTUM?style=for-the-badge&color=F97316)

Um jogo de terror em primeira pessoa ambientado no Nível 0 das Backrooms. Você acorda no
corredor leste com uma lanterna na mão e uma única missão: **restaurar a energia, abrir o
portão e sair do Nível 0** — antes que o que anda pelos corredores encontre você.

O SANCTUM foi **criado em 1 dia** com o modelo **DeepSeek V4.1 Flash 1214**, em **Godot 4.8
(Forward+)**, usando GDScript tipado e nenhuma dependência externa além do próprio engine.

![SANCTUM — menu principal](screenshots/menu.png)

![SANCTUM — gerador no Hall Leste](screenshots/gerador.png)

![SANCTUM — corredor leste](screenshots/corredor_leste.png)

---

## Download

O build jogável está na aba [**Releases**](https://github.com/Main2PacketORG/SANCTUM/releases/latest):

- **SANCTUM.exe** — Windows 64-bit, ~751 MB, com todos os assets embutidos no executável.
- Não precisa instalar Godot nem extrair nada. Baixou, deu dois cliques, entrou.

---

## Como jogar

| Ação | Teclas |
|---|---|
| Mover | `W A S D` |
| Olhar | Mouse |
| Correr | `Shift` |
| Pular | `Espaço` |
| Agachar | `Ctrl` / `C` |
| Interagir | `E` |
| Lanterna | `F` |
| Pausar | `Esc` |

### Missão (7 objetivos)

1. Encontre a **Chave do Cadeado** na Sala de Descanso.
2. Abra o **cadeado no armário** do Corredor Leste (rende o Fusível e a Chave da Manutenção).
3. Destrave o **painel de energia** no Galpão Oeste com a Chave da Manutenção.
4. Instale o **fusível** e ligue o **gerador** no Galpão Oeste.
5. Pegue a **Chave do Portão** ao lado do gerador.
6. Abra o **Portão Leste**.
7. Atravesse o portão e saia do Nível 0.

Pelo caminho: **pilhas** espalhadas para recarregar a lanterna, **bilhetes** de lore e
**armários** onde você pode se esconder do inimigo (pressione `E` para entrar e sair).

---

## Recursos

- **Terror em primeira pessoa** — lanterna com bateria, sombra dinâmica e viewmodel GLB; HUD de
  objetivo, bateria e stamina; batimento cardíaco por proximidade do inimigo.
- **Co-op online** — solo ou até 4 jogadores via ENet (host autoritativo, snapshots e ações
  sincronizadas).
- **Inimigo com IA** — *Creeping Shadow* com FSM (`Patrol → Investigate → Chase → Search → Attack`),
  A* sobre o grafo de navegação do mapa, visão por cone + raycast, audição de passos e ataques.
- **Puzzle de progressão em cadeia** — cadeado → armário → painel → fusível → gerador → energia
  → chave → portão → fuga.
- **Mapa com editor de layout** — a cena `scenes/map_editor.tscn` guarda o mapa, props (66 no
  total) e marcadores de itens/gameplay. O runtime lê a posição real dos objetos direto do
  editor: você arrasta um prop, item ou o gerador no editor e ele fica naquele lugar no jogo.
- **Iluminação** — 31 lâmpadas de emergência (vermelhas, piscando) e luzes principais (só com a
  energia ligada) + lanterna; pós-processo com vinheta, grão de filme, aberração cromática e
  pulso de perigo.

### Qualidade gráfica — Baixa / Média / Alta

Seletor no menu **Configurações → Gráficos**, aplicado ao vivo e salvo em `user://settings.cfg`:

| | Baixa | Média | Alta |
|---|---|---|---|
| Escala de renderização 3D | 0.6 | 0.8 | 1.0 |
| MSAA | off | off | 2x |
| FXAA | off | on | on |
| SSAO | off | off | on |
| Glow | off | on | on |
| Atlas de sombras | 512 | 1024 | 2048 |
| Sombra da lanterna | off | on | on |
| Pós-processo | simples (1 amostra, sem grão) | grão leve + aberração | completo |
| Alcance de props / itens / armários | 14 m / 10 m / 16 m | 21 m / 16 m / 23 m | 30 m / 30 m / 30 m |

### Otimização

- **LODs e culling por distância** — `visibility_range` com fade por categoria (props, itens,
  armários, interior dos armários); o mapa base usa `lod_bias` por preset. `GI_MODE_DISABLED`
  em todas as `GeometryInstance3D` do mundo.
- **Orçamento de sombras** — meshes pequenas não projetam sombra; nos presets baixos o corte
  sobe. Interior dos armários nunca projeta.
- **Orçamento de luzes** — `Light3D.distance_fade` (12 / 18 / 26 m) nas 31 lâmpadas + halos.
- **Malhas estáticas fundidas** — `StaticMeshMerger` junta modelos multi-mesh em uma `ArrayMesh`
  cacheada: o mundo tem 125 `MeshInstance3D` (era 617), 1,14 M triângulos e 115 materiais.
- **Colisão enxuta** — caixas orientadas por prop; trimesh só nos 3 modelos grandes; 116 formas
  de colisão (era 406).
- **MultiMesh** para os decalques de sangue (250 instâncias em 2 draw calls).
- **Benchmark reproduzível** — `tools/perf_bench.tscn` (modos `structure`, `windowed`, `startup`,
  `cold`) mede frame time, draw calls, primitivas, VRAM e pipelines ao trocar de preset ou vista.

---

## Estrutura

```
autoload/        Settings (presets de qualidade), GameState, AudioManager, NetManager, DiscordRPC
scripts/world/   hospital_map, gameplay_layout, world_optimizer, static_mesh_merger,
                 nav_graph, generator_node, padlock_cabinet, lock_panel, locker_node, gate_node,
                 pickup, props, flicker_light, material_library
scripts/player/  player (controlador FPS + viewmodel), character_visual, remote_player
scripts/enemy/   enemy (Creeping Shadow: FSM + A* + percepção)
scripts/ui/      ui_root (menu 3D ao vivo, HUD, pausa, morte, vitória, configurações, co-op)
scripts/fx/      post_process.gdshader
scenes/          map_editor.tscn (mapa + props + itens + pontos de gameplay)
tests/           suite headless (6 casos: layout, mission, catch, locker, nav, stamina)
tools/           build_nav_graph, _add_gameplay, perf_bench
assets/          texturas PBR, áudio, UI, modelos (créditos em assets/CREDITS.md)
docs/            design, plano e arte do Discord RPC
```

### Rodando do código-fonte

Requer **Godot 4.8** (Windows). Abra `project.godot` no editor e rode `main.tscn`, ou:

```powershell
godot --path . res://main.tscn
# build de release:
godot --headless --path . --export-release "Windows Desktop" "build/SANCTUM/SANCTUM.exe"
```

> **Nota sobre os assets:** os modelos 3D em `assets/models/` (~850 MB, assets de terceiros
> Sketchfab / Poly Haven, listados em [`assets/CREDITS.md`](assets/CREDITS.md)) **não estão
> versionados** neste repositório por causa do limite de tamanho do GitHub. O executável na
> Release já vai com tudo embutido. Para rodar a partir do código, coloque esses modelos em
> `assets/models/` (o grafo de navegação `assets/models/maps/nav_nodes.bin` já está no repo).

### Testes

```powershell
godot --headless --path . res://tests/test_runner.tscn -- --case=layout
# também: mission, catch, locker, nav, stamina
```

Também é possível rodar o benchmark de performance:

```powershell
godot --path . res://tools/perf_bench.tscn -- --mode=windowed --quality=alta
```

---

## Créditos

- **Jogo, código, design, UI, música/SFX sintetizados** — Main2Packet (`wreck`).
- **Modelo do mapa** — *Backrooms VR* por **carlcapu9** (Sketchfab, CC BY 4.0).
- **Modelos e texturas de props** — Sketchfab e Poly Haven (CC BY 4.0 / CC0). Lista completa
  de autores e links em [`assets/CREDITS.md`](assets/CREDITS.md).
- **Engine** — Godot 4.8 (MIT).
- **Feito em 1 dia com o modelo DeepSeek V4.1 Flash 1214.**
