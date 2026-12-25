# L-Type — orientações para agentes

L-Type é um jogo em Lua/LÖVE 2D. Preserve as convenções abaixo ao alterar o projeto.

## Bibliotecas

- `libs/` contém dependências de terceiros. Consuma-as, mas não altere seu código diretamente.
- `anim8`: animações de sprites.
- `hump`: gamestates e utilitários como timer, câmera e vetores.
- `Simple-Tiled-Implementation` (STI): carrega e renderiza mapas exportados pelo Tiled.
- `windfield`: integração simplificada com a física Box2D do LÖVE.
- Antes de criar uma solução própria, verifique se uma dessas bibliotecas já oferece o recurso.

## Assets

- `assets/` contém os recursos carregados em tempo de execução: sprites, áudio, fontes e mapas.
- Use caminhos relativos à raiz do jogo, como `assets/sprites/...`.
- Não mova nem renomeie assets sem atualizar todas as referências no código e nos mapas.
- `animations/` contém módulos de animação usados pelo jogo; não trate essa pasta como saída do Tiled.

## Estágios e Tiled

- Os mapas dos estágios são criados e editados no Tiled.
- Arquivos `.tmx`, `.tsx`, `.world` e projetos do Tiled são as fontes dos mapas em `assets/stages/`.
- Exporte cada mapa como Lua para `assets/stages/`; por exemplo, `stg-01.tmx` gera `stg-01.lua`.
- Nunca edite manualmente o `.lua` exportado pelo Tiled, pois uma nova exportação sobrescreverá as mudanças.
- O código de comportamento do estágio fica fora do export, por exemplo em `stages/stage-01.lua`, e carrega o mapa com STI.

## Inputs por plataforma

- `main.lua` carrega `build_type.lua` antes dos estados e encaminha eventos do LÖVE para `input.lua`.
- `build_type.lua` define `BUILD_TYPES` e detecta `BUILD_TYPE`. `FORCED_BUILD_TYPE` serve apenas para forçar um perfil durante desenvolvimento/testes.
- Tipos suportados: `PC`, `STEAMDECK`, `PORTABLE`, `SWITCH` e `ANDROID`.
- PC usa teclado/mouse e aceita gamepad; Steam Deck usa a API de gamepad.
- Portáteis Linux como R36S e Switch usam a API de joystick com botões/eixos numéricos, pois o mapeamento de gamepad pode não existir nessas plataformas.
- Android usa toque (primeiro dedo move, segundo atira, swipe/toque nos menus) e gamepad Bluetooth/USB pela API de gamepad. O Back do sistema chega como `escape`.
- Todo mapeamento específico de plataforma, incluindo botões, eixos e labels, pertence aos perfis de `input.lua`.
- Estados e entidades devem ser agnósticos ao dispositivo: não leia `love.keyboard`/`love.joystick` diretamente e não compare `BUILD_TYPE` para decidir comandos ou textos.
- Registre ações com `input:set_callback(...)`, limpe-as ao sair do estado e consulte `input:get_move_vector()`, `input:get_aim_vector()`, `input:get_label(...)` e `input:get_control_hints()`.
- Para adicionar um botão ou plataforma, altere o perfil em `input.lua`, não os estados nem as entidades.
