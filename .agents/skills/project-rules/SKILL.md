---
name: project-rules
description: Regras do projeto L-Type. Lida com inputs, libs e código gerado (Tiled).
---

# Regras L-Type

Contexto do repo L-Type. Usar como base para próximos prompts.

## 1. Padrão de Inputs
- Tudo em `input.lua`.
- Orientado a eventos. Sistema de `input:set_callback('acao', func)`.
- `main.lua` escuta OS (`love.keypressed`, `love.gamepadpressed`) e passa pro `input.lua`.
- Estados (como `menu.lua`) e Entidades (como `player.lua`) registram e limpam seus callbacks.

## 2. Perfis de Input por Tipo de Build
- `build_type.lua` declara os globais `BUILD_TYPES` (constantes `PC`, `PORTABLE`, `SWITCH`, `STEAMDECK`, `ANDROID`) e `BUILD_TYPE` (tipo atual, detectado). `FORCED_BUILD_TYPE` no mesmo arquivo força um tipo.
- `input.lua` escolhe um perfil de comandos por `BUILD_TYPE`. Botão novo ou aparelho novo: mexer só no perfil.
- `portable` (referência: R36S) e `switch`: API de Joystick puro do LÖVE (`joystickpressed`, `joystickreleased`) com botões numéricos. Consoles portáteis Linux (ex: R36S, Anbernic) nem sempre detectam nativamente como gamepad.
- `pc`: teclado (mover), Espaço/clique esquerdo (tiro), mouse (direção do escudo) + gamepad (analógico direito vence o mouse). `steamdeck`: gamepad. Numeração crua muda por OS/driver, por isso API de Gamepad.
- `android`: toque na tela e gamepad pela API de Gamepad. Back do sistema chega como `escape`.
- Estados e Entidades NÃO leem `love.keyboard`/`love.joystick` nem comparam `BUILD_TYPE` para decidir comando ou texto de botão. Usar callbacks, `input:get_move_vector()`, `input:get_aim_vector()`, `input:get_label('acao')` e `input:get_control_hints()`.

## 3. Pasta `libs/`
- Código de terceiros (apis, frameworks).
- **NÃO MEXER**. Apenas consumir como dependência.

## 4. Pasta `animations/`
- Código gerado por software externo (Tiled).
- **NÃO MEXER**. Arquivos auto-gerados. Edição apenas via Tiled.
