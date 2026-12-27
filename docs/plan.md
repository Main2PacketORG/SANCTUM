# Plano — SANCTUM

Spec: `docs/design.md`

## Tarefas

1. **Scaffold** — `project.godot`, `main.tscn`, autoloads `GameState`, `AudioManager` e `NetManager`, input map em runtime, menu/co-op.
2. **Mapa** — `scripts/world/hospital_map.gd`: GLB `hospital_part2.glb` do Sketchfab "Abandoned Hospital" (Veterock, CC BY 4.0); remove nós de porta; piso jogável em `y ≈ 6.44 m` (Enfermaria/spawn, corredor, Farmácia, Manutenção, Morgue) + corredor oeste em `y = 5.95 m`; coordenadas em `hospital_data.gd`.
3. **Navegação** — `tools/build_nav_graph.gd` gera offline `assets/models/maps/nav_nodes.bin` com grid 0.25 m e clearance radial de corpo (0.36 m); `scripts/world/nav_graph.gd` (`NavGraph`) carrega o grafo e faz A* restrito à componente da ala jogável.
4. **Interativos** — DoorNode (tranca/chave), PickupNode, PadlockCabinet, LockPanel (painel da Manutenção), GeneratorNode, GateNode, LockerNode.
5. **Player** — FPS, lanterna SpotLight + viewmodel Small Plastic Torch (Poly Haven, CC0) segurada por mão em primeira pessoa (`right.glb`, Godot XR Tools, CC0), bateria, agachar/correr, ruído, interação, esconderijo.
6. **Inimigo** — Creeping Shadow Creature animado (Purple.Point, CC BY 4.0; clipe Mixamo de caminhada em loop, root motion removido, velocidade escalada por movimento/estado) + FSM + A* no `NavGraph` + visão/audição + captura; jumpscare de morte em tela cheia (`assets/ui/death_jumpscare.png`) antes do game over.
7. **Missões/UI** — 7 objetivos: Chave do Cadeado (Morgue) → cadeado da Farmácia (Chave da Manutenção + Fusível) → LockPanel da Manutenção → gerador → Chave do Portão → portão → fuga. HUD, menu, pausa, game over com jumpscare, vitória, pós-processamento.
8. **Assets** — texturas/modelos (Poly Haven CC0, Sketchfab CC BY 4.0), áudio sintetizado, arte gerada (key art + jumpscare); créditos em `assets/CREDITS.md`.
9. **Testes** — runner headless (`tests/test_runner.tscn`), compile check, smoke run.
10. **Visual** — capturar frames com `--write-movie`, revisar e ajustar.

## Critérios de aceite

- `godot --headless --path . res://tests/test_runner.tscn` passa (exit 0).
- Cadeia completa de missão executável em teste headless → WON.
- Captura de tela do menu e do jogo renderizada.
- Nenhum `SCRIPT ERROR` no log do smoke run.
