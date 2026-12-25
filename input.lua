-- Garante BUILD_TYPE e BUILD_TYPES declarados antes de escolher o perfil
require('build_type')

local display = require('display')

local MOVE_DEADZONE = 0.2
local NAVIGATE_DEADZONE = 0.3
local NAVIGATE_THRESHOLD = 0.5 -- Threshold para considerar movimento significativo
local NAV_REPEAT_DELAY = 0.35
local NAV_REPEAT_INTERVAL = 0.12
local TOUCH_SWIPE_THRESHOLD = 40
local PAUSE_ZONE_SIZE = 56

local KEYBOARD = {
    up = {'up', 'w'},
    down = {'down', 's'},
    left = {'left', 'a'},
    right = {'right', 'd'},
    confirm = {'return', 'kpenter', 'space'},
    cancel = {'escape'},
    pause = {'p'},
    quit = {'q'},
    fire = {'space'}
}

-- pc e steamdeck usam a API de gamepad: a numeração crua de botões e eixos muda conforme OS e driver
local GAMEPAD = {
    kind = 'gamepad',
    move = {'leftx', 'lefty'},
    aim = {'rightx', 'righty'},
    buttons = {
        up = {'dpup'},
        down = {'dpdown'},
        left = {'dpleft'},
        right = {'dpright'},
        confirm = {'a'},
        cancel = {'back'},
        pause = {'start'},
        fire = {'a', 'b', 'x', 'y', 'rightshoulder'}
    }
}

-- Um perfil por tipo de build. Eventos de fontes que o perfil não declara são ignorados.
local PROFILES = {
    [BUILD_TYPES.PC] = {
        keyboard = KEYBOARD,
        mouse = {
            fire = {1} -- botão esquerdo
        },
        mouse_aim = true,
        pad = GAMEPAD,
        labels = {
            move = 'Setas/WASD',
            fire = 'Espaço/Clique esquerdo',
            aim = 'Mouse',
            pause = 'P',
            cancel = 'ESC',
            confirm = 'ENTER'
        }
    },

    [BUILD_TYPES.STEAMDECK] = {
        pad = GAMEPAD,
        labels = {
            move = 'Direcional ou Analógico esquerdo',
            fire = 'A/B/X/Y/R1',
            aim = 'Analógico direito',
            pause = 'START',
            cancel = 'SELECT',
            confirm = 'A'
        }
    },

    -- Referência: R36S (B=1, A=2, X=3, Y=4, L1=5, R1=6, L2=7, R2=8, direcional 9-12, Select=13, Start=14)
    [BUILD_TYPES.PORTABLE] = {
        pad = {
            kind = 'joystick',
            use_hat = true,
            move = {1, 2},
            aim = {3, 4},
            buttons = {
                up = {9},
                down = {10},
                left = {11},
                right = {12},
                confirm = {1, 2},
                cancel = {13},
                pause = {14},
                fire = {1, 2, 3, 4, 6, 8}
            }
        },
        labels = {
            move = 'Direcional ou Analógico esquerdo',
            fire = 'Y/R2',
            aim = 'Analógico direito',
            pause = 'START',
            cancel = 'SELECT',
            confirm = 'A'
        }
    },

    -- Numeração do love-nx (ver joycon.jpg): A=1, B=2, X=3, Y=4, R=8, ZR=10, +=11, -=12, direcional 13-16
    [BUILD_TYPES.SWITCH] = {
        pad = {
            kind = 'joystick',
            use_hat = true,
            move = {1, 2},
            aim = {3, 4},
            buttons = {
                up = {14},
                down = {16},
                left = {13},
                right = {15},
                confirm = {1},
                cancel = {12},
                pause = {11},
                fire = {1, 2, 3, 4, 8, 10}
            }
        },
        labels = {
            move = 'Direcional ou Analógico esquerdo',
            fire = 'Y/ZR',
            aim = 'Analógico direito',
            pause = '+',
            cancel = '-',
            confirm = 'A'
        }
    },

    -- Celular: toque na tela; controles Bluetooth/USB entram pela API de gamepad
    [BUILD_TYPES.ANDROID] = {
        touch = true,
        system_back = true,
        pad = GAMEPAD,
        labels = {
            move = 'Toque na tela',
            fire = 'Segundo toque',
            aim = 'Analógico direito',
            pause = 'Voltar / canto superior esquerdo',
            cancel = 'Voltar',
            confirm = 'Toque'
        }
    }
}

local profile = assert(PROFILES[BUILD_TYPE], 'BUILD_TYPE sem perfil de input: ' .. tostring(BUILD_TYPE))

-- Ordem fixa: quando o mesmo botão serve a mais de um controle (ex.: confirmar e atirar),
-- executa o primeiro que tiver callback registrado pelo estado atual.
local PRESS_ACTIONS = {
    {control = 'up', action = 'navigate_up', navigates = true},
    {control = 'down', action = 'navigate_down', navigates = true},
    {control = 'left', action = 'navigate_left', navigates = true},
    {control = 'right', action = 'navigate_right', navigates = true},
    {control = 'confirm', action = 'confirm'},
    {control = 'cancel', action = 'cancel'},
    {control = 'pause', action = 'pause'},
    {control = 'quit', action = 'quit'},
    {control = 'fire', action = 'fire_start'}
}

local RELEASE_ACTIONS = {
    {control = 'fire', action = 'fire_end'}
}

local HAT_DIRECTIONS = {
    up = {u = true, lu = true, ru = true},
    down = {d = true, ld = true, rd = true},
    left = {l = true, lu = true, ld = true},
    right = {r = true, ru = true, rd = true}
}

local CONTROL_HINTS = {
    {label = 'move', action = 'Mover a nave'},
    {label = 'fire', action = 'Atirar'},
    {label = 'aim', action = 'Direção do escudo defletor'},
    {label = 'pause', action = 'Pausar o jogo'},
    {label = 'cancel', action = 'Voltar ao menu/Sair'},
    {label = 'confirm', action = 'Selecionar no menu'}
}

local function build_control_hints()
    local hints = {}
    for _, hint in ipairs(CONTROL_HINTS) do
        local key = profile.labels[hint.label]
        if key then
            table.insert(hints, {key = key, action = hint.action})
        end
    end
    return hints
end

local control_hints = build_control_hints()

local function contains(values, value)
    if not values then return false end
    for _, candidate in ipairs(values) do
        if candidate == value then
            return true
        end
    end
    return false
end

-- Bindings do controle do perfil, apenas se o evento veio da API que o perfil usa
local function pad_bindings(kind)
    local pad = profile.pad
    if pad and pad.kind == kind then
        return pad.buttons
    end
    return nil
end

-- Primeiro controle conectado que o perfil consegue ler
local function get_pad()
    local pad = profile.pad
    if not pad then return nil end

    for _, joystick in ipairs(love.joystick.getJoysticks()) do
        if pad.kind ~= 'gamepad' or joystick:isGamepad() then
            return joystick
        end
    end
    return nil
end

local function read_axes(joystick, axes)
    if profile.pad.kind == 'gamepad' then
        return joystick:getGamepadAxis(axes[1]), joystick:getGamepadAxis(axes[2])
    end
    return joystick:getAxis(axes[1]), joystick:getAxis(axes[2])
end

local function is_control_down(joystick, control)
    local keys = profile.keyboard and profile.keyboard[control]
    if keys then
        for _, key in ipairs(keys) do
            if love.keyboard.isDown(key) then
                return true
            end
        end
    end

    if not joystick then return false end

    local pad = profile.pad
    local buttons = pad.buttons[control]
    if buttons then
        for _, button in ipairs(buttons) do
            if pad.kind == 'gamepad' then
                if joystick:isGamepadDown(button) then return true end
            elseif joystick:isDown(button) then
                return true
            end
        end
    end

    local hat_values = HAT_DIRECTIONS[control]
    if pad.use_hat and hat_values and joystick:getHatCount() > 0 then
        return hat_values[joystick:getHat(1)] == true
    end

    return false
end

local input = {
    direction = 'idle',
    fire = false,
    collider_direction = '',

    -- Callbacks para diferentes ações
    callbacks = {
        -- Navegação de menu
        navigate_up = nil,
        navigate_down = nil,
        navigate_left = nil,
        navigate_right = nil,
        confirm = nil,
        cancel = nil,
        pause = nil,
        quit = nil,

        -- Controles de jogo
        fire_start = nil,
        fire_end = nil
    },

    -- Controle do direcional analógico
    analog_last_state = {x = 0, y = 0},
    analog_cooldown = 0,
    analog_cooldown_duration = 0.2, -- 200ms entre movimentos
    hat_last = 'c',
    menu_repeat_action = nil,
    menu_repeat_timer = 0,

    -- O LÖVE não informa se há touchscreen; liga no primeiro toque recebido
    touch_enabled = false,
    -- Só o primeiro dedo na tela guia a nave: {id, x, y}
    active_touch = nil,
    fire_touch_id = nil,
    pause_touch_id = nil,
    menu_touch = nil
}

-- Função para verificar movimento do direcional analógico esquerdo
function input:check_analog_stick(joystick)
    local left_x, left_y = read_axes(joystick, profile.pad.move)

    -- Verificar se há movimento significativo
    local has_movement = math.abs(left_x) > NAVIGATE_DEADZONE or math.abs(left_y) > NAVIGATE_DEADZONE

    -- Se não há movimento, resetar o estado
    if not has_movement then
        self.analog_last_state.x = 0
        self.analog_last_state.y = 0
        return
    end

    -- Verificar cooldown
    if self.analog_cooldown > 0 then
        return
    end

    -- Verificar movimento vertical (navegação up/down)
    if math.abs(left_y) > NAVIGATE_DEADZONE then
        if left_y < -NAVIGATE_THRESHOLD and self.analog_last_state.y >= -NAVIGATE_THRESHOLD then
            -- Movimento para cima (transição de não-cima para cima)
            if self.callbacks.navigate_up then
                self:execute_callback('navigate_up')
                self.analog_cooldown = self.analog_cooldown_duration
            end
        elseif left_y > NAVIGATE_THRESHOLD and self.analog_last_state.y <= NAVIGATE_THRESHOLD then
            -- Movimento para baixo (transição de não-baixo para baixo)
            if self.callbacks.navigate_down then
                self:execute_callback('navigate_down')
                self.analog_cooldown = self.analog_cooldown_duration
            end
        end
    end

    -- Verificar movimento horizontal (navegação left/right)
    if math.abs(left_x) > NAVIGATE_DEADZONE then
        if left_x < -NAVIGATE_THRESHOLD and self.analog_last_state.x >= -NAVIGATE_THRESHOLD then
            -- Movimento para esquerda (transição de não-esquerda para esquerda)
            if self.callbacks.navigate_left then
                self:execute_callback('navigate_left')
                self.analog_cooldown = self.analog_cooldown_duration
            end
        elseif left_x > NAVIGATE_THRESHOLD and self.analog_last_state.x <= NAVIGATE_THRESHOLD then
            -- Movimento para direita (transição de não-direita para direita)
            if self.callbacks.navigate_right then
                self:execute_callback('navigate_right')
                self.analog_cooldown = self.analog_cooldown_duration
            end
        end
    end

    -- Atualizar estado anterior
    self.analog_last_state.x = left_x
    self.analog_last_state.y = left_y
end

-- Função para verificar o D-Pad quando o aparelho o reporta como hat
function input:check_hat(joystick)
    -- Perfis de gamepad já recebem o D-Pad como botão; ler o hat duplicaria a navegação
    if not profile.pad.use_hat or joystick:getHatCount() == 0 then return end

    local hat = joystick:getHat(1)
    local previous = self.hat_last or 'c'
    self.hat_last = hat

    -- Só a borda de subida navega; o hold fica a cargo do repeat / da barra de volume
    if hat == previous or hat == 'c' or self.analog_cooldown > 0 then
        return
    end

    local fired = false
    if HAT_DIRECTIONS.up[hat] and not HAT_DIRECTIONS.up[previous] then
        self:execute_callback('navigate_up')
        fired = true
    elseif HAT_DIRECTIONS.down[hat] and not HAT_DIRECTIONS.down[previous] then
        self:execute_callback('navigate_down')
        fired = true
    end

    if HAT_DIRECTIONS.left[hat] and not HAT_DIRECTIONS.left[previous] then
        self:execute_callback('navigate_left')
        fired = true
    elseif HAT_DIRECTIONS.right[hat] and not HAT_DIRECTIONS.right[previous] then
        self:execute_callback('navigate_right')
        fired = true
    end

    if fired then
        self.analog_cooldown = self.analog_cooldown_duration
    end
end

function input:check_trigger_stick()
    local joystick = love.joystick.getJoysticks()[1] -- Primeiro joystick conectado
    if not joystick then return end

    local trigger_x = joystick:getAxis(3) -- Eixo X do trigger esquerdo
    local trigger_y = joystick:getAxis(4) -- Eixo Y do trigger esquerdo
    -- TODO: Implementar trigger stick para tiro
end

-- Executa a primeira ação da lista que esteja ligada ao botão/tecla e tenha callback registrado
function input:dispatch(bindings, value, actions)
    if not bindings then return end

    for _, entry in ipairs(actions) do
        if self.callbacks[entry.action] and contains(bindings[entry.control], value) then
            if entry.navigates then
                -- Aparelhos que reportam o D-Pad como botão e como hat navegariam duas vezes por toque
                self.analog_cooldown = self.analog_cooldown_duration
            end
            self:execute_callback(entry.action)
            return
        end
    end
end

-- Função para executar callback se existir
function input:execute_callback(action)
    if self.callbacks[action] and type(self.callbacks[action]) == 'function' then
        self.callbacks[action]()
    end
end

-- Função para configurar callbacks
function input:set_callback(action, callback_func)
    self.callbacks[action] = callback_func
end

-- Função para limpar todos os callbacks
function input:clear_callbacks()
    -- Solta o tiro antes de apagar o callback, senão a carga fica presa ao pausar
    if self.fire_touch_id then
        self:execute_callback('fire_end')
    end
    for action, _ in pairs(self.callbacks) do
        self.callbacks[action] = nil
    end
    self.fire_touch_id = nil
    self.pause_touch_id = nil
    self.menu_touch = nil
end

-- Direção de navegação atualmente pressionada, em {-1, 0, 1}. Digital tem prioridade sobre o analógico.
function input.get_nav_hold(_)
    local joystick = get_pad()
    local x, y = 0, 0

    if joystick then
        local left_x, left_y = read_axes(joystick, profile.pad.move)
        if left_x < -NAVIGATE_THRESHOLD then
            x = -1
        elseif left_x > NAVIGATE_THRESHOLD then
            x = 1
        end
        if left_y < -NAVIGATE_THRESHOLD then
            y = -1
        elseif left_y > NAVIGATE_THRESHOLD then
            y = 1
        end
    end

    if is_control_down(joystick, 'left') then
        x = -1
    elseif is_control_down(joystick, 'right') then
        x = 1
    end
    if is_control_down(joystick, 'up') then
        y = -1
    elseif is_control_down(joystick, 'down') then
        y = 1
    end

    return x, y
end

-- Repete a navegação vertical enquanto o controle continua pressionado, para o menu não depender de toques
function input:update_menu_repeat(dt)
    local _, y = self:get_nav_hold()
    local action = nil
    if y < 0 and self.callbacks.navigate_up then
        action = 'navigate_up'
    elseif y > 0 and self.callbacks.navigate_down then
        action = 'navigate_down'
    end

    if not action then
        self.menu_repeat_action = nil
        self.menu_repeat_timer = 0
        return
    end

    if action ~= self.menu_repeat_action then
        self.menu_repeat_action = action
        self.menu_repeat_timer = NAV_REPEAT_DELAY
        return
    end

    self.menu_repeat_timer = self.menu_repeat_timer - dt
    while self.menu_repeat_timer <= 0 do
        self:execute_callback(action)
        self.menu_repeat_timer = self.menu_repeat_timer + NAV_REPEAT_INTERVAL
    end
end

-- Direção de movimento em [-1, 1] por eixo. O digital (teclas, D-Pad) tem prioridade sobre o analógico.
function input.get_move_vector(_)
    local joystick = get_pad()
    local x, y = 0, 0

    if joystick then
        local left_x, left_y = read_axes(joystick, profile.pad.move)
        if math.abs(left_x) > MOVE_DEADZONE then x = left_x end
        if math.abs(left_y) > MOVE_DEADZONE then y = left_y end
    end

    if is_control_down(joystick, 'up') then y = -1 end
    if is_control_down(joystick, 'down') then y = 1 end
    if is_control_down(joystick, 'left') then x = -1 end
    if is_control_down(joystick, 'right') then x = 1 end

    return x, y
end

-- Direção para onde o escudo aponta, ou nil para manter o ângulo atual.
-- O analógico direito tem prioridade; em perfis com mouse_aim, sem analógico deslocado, aponta da origem (nave) para o mouse.
function input:get_aim_vector(origin_x, origin_y)
    local joystick = get_pad()
    if joystick then
        local right_x, right_y = read_axes(joystick, profile.pad.aim)
        if math.abs(right_x) > MOVE_DEADZONE or math.abs(right_y) > MOVE_DEADZONE then
            return right_x, right_y
        end
    end

    -- Sem foco, getPosition devolve a última posição conhecida (ou 0, 0) e o escudo apontaria para lá.
    -- Durante um toque o LÖVE move o cursor junto com o dedo, e o escudo seguiria o alvo de movimento.
    if profile.mouse_aim and origin_x and not self.active_touch and love.window.hasMouseFocus() then
        local mouse_x, mouse_y = display.to_game(love.mouse.getPosition())
        local dx, dy = mouse_x - origin_x, mouse_y - origin_y
        if dx * dx + dy * dy >= 1 then
            return dx, dy
        end
    end

    return nil
end

-- Ponto da tela que a nave deve alcançar, ou nil quando não há toque ativo
function input:get_move_target()
    local touch = self.active_touch
    if touch then
        return touch.x, touch.y
    end
    return nil
end

-- Nome do botão/tecla que o tipo de build atual usa para a ação (confirm, cancel, pause, fire, move, aim)
function input.get_label(_, action)
    return profile.labels[action]
end

-- Lista de {key, action} para a tela de opções exibir os controles do tipo de build atual
function input.get_control_hints()
    return control_hints
end

-- Função para fazer o controle vibrar
function input.vibrate(_, duration, left, right)
    local joystick = get_pad()
    if joystick and joystick:isVibrationSupported() then
        joystick:setVibration(left or 1, right or 1, duration or 0.1)
    end
end

-- Função para parar a vibração do controle
function input.stop_vibration()
    local joystick = get_pad()
    if joystick and joystick:isVibrationSupported() then
        joystick:setVibration(0, 0, 0)
    end
end

function input:update(dt)
    -- Atualizar cooldown do direcional analógico
    if self.analog_cooldown > 0 then
        self.analog_cooldown = self.analog_cooldown - dt
    end

    local joystick = get_pad()
    if joystick then
        self:check_analog_stick(joystick)
        self:check_hat(joystick)
    else
        self.hat_last = 'c'
    end
    self:update_menu_repeat(dt)
    self:check_trigger_stick()
end

function input:keypressed(key)
    -- Back do Android chega como escape: pausa na partida, senão volta/cancela
    if profile.system_back and key == 'escape' then
        if self.callbacks.pause then
            self:execute_callback('pause')
        elseif self.callbacks.cancel then
            self:execute_callback('cancel')
        end
        return
    end
    self:dispatch(profile.keyboard, key, PRESS_ACTIONS)
end

function input:keyreleased(key)
    self:dispatch(profile.keyboard, key, RELEASE_ACTIONS)
end

function input:joystickpressed(_, button)
    self:dispatch(pad_bindings('joystick'), button, PRESS_ACTIONS)
end

function input:joystickreleased(_, button)
    self:dispatch(pad_bindings('joystick'), button, RELEASE_ACTIONS)
end

function input:gamepadpressed(_, button)
    self:dispatch(pad_bindings('gamepad'), button, PRESS_ACTIONS)
end

function input:gamepadreleased(_, button)
    self:dispatch(pad_bindings('gamepad'), button, RELEASE_ACTIONS)
end

-- Toques também geram eventos de mouse; ignorá-los evita que tocar a tela dispare o tiro
function input:mousepressed(_, _, button, istouch)
    if istouch then return end
    self:dispatch(profile.mouse, button, PRESS_ACTIONS)
end

function input:mousereleased(_, _, button, istouch)
    if istouch then return end
    self:dispatch(profile.mouse, button, RELEASE_ACTIONS)
end

local function in_pause_zone(x, y)
    return x >= 0 and y >= 0 and x <= PAUSE_ZONE_SIZE and y <= PAUSE_ZONE_SIZE
end

function input:touchpressed(id, x, y)
    self.touch_enabled = true

    if profile.touch then
        if self.callbacks.pause and self.callbacks.fire_start and in_pause_zone(x, y) then
            self.pause_touch_id = id
            return
        end

        if self.callbacks.fire_start then
            if not self.active_touch then
                self.active_touch = {id = id, x = x, y = y}
            elseif not self.fire_touch_id then
                self.fire_touch_id = id
                self:execute_callback('fire_start')
            end
            return
        end

        if not self.menu_touch then
            self.menu_touch = {id = id, start_x = x, start_y = y, x = x, y = y}
        end
        return
    end

    if not self.active_touch then
        self.active_touch = {id = id, x = x, y = y}
    end
end

function input:touchmoved(id, x, y)
    local touch = self.active_touch
    if touch and touch.id == id then
        touch.x, touch.y = x, y
    end

    local menu_touch = self.menu_touch
    if menu_touch and menu_touch.id == id then
        menu_touch.x, menu_touch.y = x, y
    end
end

function input:touchreleased(id)
    if self.pause_touch_id == id then
        self.pause_touch_id = nil
        self:execute_callback('pause')
        return
    end

    if self.fire_touch_id == id then
        self.fire_touch_id = nil
        self:execute_callback('fire_end')
        return
    end

    local touch = self.active_touch
    if touch and touch.id == id then
        self.active_touch = nil
    end

    local menu_touch = self.menu_touch
    if not menu_touch or menu_touch.id ~= id then
        return
    end

    local dx = menu_touch.x - menu_touch.start_x
    local dy = menu_touch.y - menu_touch.start_y
    self.menu_touch = nil

    if math.abs(dx) < TOUCH_SWIPE_THRESHOLD and math.abs(dy) < TOUCH_SWIPE_THRESHOLD then
        self:execute_callback('confirm')
        return
    end

    if math.abs(dy) >= math.abs(dx) then
        if dy < 0 then
            self:execute_callback('navigate_up')
        else
            self:execute_callback('navigate_down')
        end
    elseif dx < 0 then
        self:execute_callback('navigate_left')
    else
        self:execute_callback('navigate_right')
    end
end

function input:draw_overlay()
    if not profile.touch then return end
    if not (self.callbacks.pause and self.callbacks.fire_start) then return end

    love.graphics.setColor(1, 1, 1, 0.7)
    love.graphics.rectangle('line', 8, 8, 28, 28)
    love.graphics.rectangle('fill', 14, 14, 5, 16)
    love.graphics.rectangle('fill', 25, 14, 5, 16)
    love.graphics.setColor(1, 1, 1, 1)
end

return input
