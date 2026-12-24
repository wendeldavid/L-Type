local Player = require 'player'
local options = require 'options'

local SAMPLE_RATE = 44100
-- Rampa curta nas pontas de cada som: cortar a onda no meio do ciclo gera um estalo
local SOUND_FADE = 0.01

local CHARGE_DURATION = 3
local BEAM_DURATION = 2
-- Regra de design: o feixe tem o dobro da altura da hitbox do player
local BEAM_HEIGHT = Player.HITBOX_HEIGHT * 2
local BEAM_OPEN_DURATION = 0.08
-- O feixe é contínuo: quem permanece dentro dele volta a ser atingido a cada intervalo
local HIT_INTERVAL = 0.5

local CHARGE_SOUND_FREQ_START = 2600
local CHARGE_SOUND_FREQ_END = 3400
local CHARGE_SOUND_TREMOLO_FREQ = 18
local CHARGE_SOUND_AMPLITUDE_START = 0.16
local CHARGE_SOUND_AMPLITUDE_END = 0.26

local FIRE_SOUND_FREQ_START = 55
local FIRE_SOUND_FREQ_END = 110
local FIRE_SOUND_AMPLITUDE_START = 0.12
local ECHO_SLICE = 0.09
local ECHO_INTERVAL = 0.1
local ECHO_COUNT = 3
local ECHO_DECAY = 0.5
local ECHO_ATTACK = 0.05

local BUBBLE_SPAWN_RADIUS_MIN = 40
local BUBBLE_SPAWN_RADIUS_MAX = 90
local BUBBLE_INTERVAL_START = 0.09
local BUBBLE_INTERVAL_END = 0.02
local BUBBLE_START_SPEED = 20
local BUBBLE_ACCELERATION = 260
local BUBBLE_ABSORB_DISTANCE = 4
local BUBBLE_RADIUS_MIN = 4
local BUBBLE_RADIUS_MAX = 8

local CORE_RADIUS_MIN = 6
local CORE_RADIUS_MAX = 18

local charge_sound_data
local fire_sound_data

local function edge_fade(index, sample_count)
    local fade_samples = SOUND_FADE * SAMPLE_RATE
    return math.min(1, index / fade_samples, (sample_count - 1 - index) / fade_samples)
end

local function get_charge_sound_data()
    if charge_sound_data then
        return charge_sound_data
    end

    local duration = CHARGE_DURATION
    local sample_count = math.floor(SAMPLE_RATE * duration)
    local f0 = CHARGE_SOUND_FREQ_START
    local f1 = CHARGE_SOUND_FREQ_END
    local sound_data = love.sound.newSoundData(sample_count, SAMPLE_RATE, 16, 1)

    for i = 0, sample_count - 1 do
        local t = i / SAMPLE_RATE
        local progress = t / duration
        local phase = 2 * math.pi * (f0 * t + (f1 - f0) / (2 * duration) * t * t)
        local tremolo = 0.8 + 0.2 * math.sin(2 * math.pi * CHARGE_SOUND_TREMOLO_FREQ * t)
        local amplitude = CHARGE_SOUND_AMPLITUDE_START
            + (CHARGE_SOUND_AMPLITUDE_END - CHARGE_SOUND_AMPLITUDE_START) * progress
        sound_data:setSample(i, math.sin(phase) * tremolo * amplitude * edge_fade(i, sample_count))
    end

    charge_sound_data = sound_data
    return charge_sound_data
end

local function fire_body_sample(index)
    local duration = BEAM_DURATION
    local f0 = FIRE_SOUND_FREQ_START
    local f1 = FIRE_SOUND_FREQ_END
    local t = index / SAMPLE_RATE
    local progress = t / duration
    local phase = 2 * math.pi * (f0 * t + (f1 - f0) / (2 * duration) * t * t)
    -- Alto-falantes pequenos (portáteis) não reproduzem a fundamental grave;
    -- os harmônicos mantêm o som audível neles
    local wave = (
        math.sin(phase)
        + 0.6 * math.sin(phase * 2)
        + 0.4 * math.sin(phase * 3)
        + 0.25 * math.sin(phase * 4)
    ) / 2.25
    local amplitude = FIRE_SOUND_AMPLITUDE_START
        + (1 - FIRE_SOUND_AMPLITUDE_START) * progress * progress
    return wave * amplitude
end

-- Corpo grave crescente com a duração do feixe, seguido da cauda de eco:
-- o trecho final do corpo repetido em pulsos cada vez mais fracos
local function get_fire_sound_data()
    if fire_sound_data then
        return fire_sound_data
    end

    local body_count = math.floor(SAMPLE_RATE * BEAM_DURATION)
    local slice_count = math.floor(SAMPLE_RATE * ECHO_SLICE)
    local interval_count = math.floor(SAMPLE_RATE * ECHO_INTERVAL)
    local sample_count = body_count + ECHO_COUNT * interval_count
    local sound_data = love.sound.newSoundData(sample_count, SAMPLE_RATE, 16, 1)

    for i = 0, body_count - 1 do
        sound_data:setSample(i, fire_body_sample(i) * edge_fade(i, body_count))
    end
    for i = body_count, sample_count - 1 do
        sound_data:setSample(i, 0)
    end

    local slice_start = body_count - slice_count
    local gain = 1
    for echo = 1, ECHO_COUNT do
        gain = gain * ECHO_DECAY
        local echo_start = body_count + echo * interval_count - slice_count
        for j = 0, slice_count - 1 do
            local u = j / slice_count
            local envelope = math.min(1, u / ECHO_ATTACK) * (1 - u) * (1 - u)
            sound_data:setSample(echo_start + j, fire_body_sample(slice_start + j) * gain * envelope)
        end
    end

    fire_sound_data = sound_data
    return fire_sound_data
end

local function random_between(min, max)
    return min + love.math.random() * (max - min)
end

local function restart(sound)
    sound:stop()
    sound:play()
end

local BossLaser = {}
BossLaser.__index = BossLaser

BossLaser.CHARGE_DURATION = CHARGE_DURATION
BossLaser.BEAM_DURATION = BEAM_DURATION
BossLaser.BEAM_HEIGHT = BEAM_HEIGHT

function BossLaser:new(on_player_hit)
    local obj = setmetatable({}, self)
    obj.on_player_hit = on_player_hit
    obj.charge_sound = love.audio.newSource(get_charge_sound_data(), 'static')
    obj.charge_sound:setVolume(options.sfx_volume)
    obj.fire_sound = love.audio.newSource(get_fire_sound_data(), 'static')
    obj.fire_sound:setVolume(options.sfx_volume)
    obj.paused_sounds = {}
    -- 'idle', 'charging' ou 'firing'
    obj.state = 'idle'
    obj.state_time = 0
    -- Origem em x relativa ao boss: ele ainda pode estar rolando com o mapa durante o ataque
    obj.local_x = 0
    obj.x = 0
    obj.y = 0
    obj.bubbles = {}
    obj.bubble_timer = 0
    obj.hit_cooldown = 0
    return obj
end

function BossLaser:start_charge(local_x, y)
    self.state = 'charging'
    self.state_time = 0
    self.local_x = local_x
    self.y = y
    self.bubbles = {}
    self.bubble_timer = 0
    restart(self.charge_sound)
end

function BossLaser:start_beam()
    self.state = 'firing'
    self.state_time = 0
    self.bubbles = {}
    self.hit_cooldown = 0
    self.charge_sound:stop()
    restart(self.fire_sound)
end

function BossLaser:end_beam()
    -- O som do disparo não é interrompido: a cauda de eco toca depois que o feixe some
    self.state = 'idle'
    self.state_time = 0
end

function BossLaser:charge_progress()
    return math.min(1, self.state_time / CHARGE_DURATION)
end

-- Usada tanto pelo desenho quanto pelo teste de acerto, para a área de dano
-- ser sempre exatamente a que está visível
function BossLaser:beam_height()
    return BEAM_HEIGHT * math.min(1, self.state_time / BEAM_OPEN_DURATION)
end

function BossLaser:spawn_bubble()
    local distance = random_between(BUBBLE_SPAWN_RADIUS_MIN, BUBBLE_SPAWN_RADIUS_MAX)
    table.insert(self.bubbles, {
        angle = love.math.random() * 2 * math.pi,
        distance = distance,
        start_distance = distance,
        speed = BUBBLE_START_SPEED,
        radius = random_between(BUBBLE_RADIUS_MIN, BUBBLE_RADIUS_MAX)
    })
end

function BossLaser:update_bubbles(dt)
    local interval = BUBBLE_INTERVAL_START
        + (BUBBLE_INTERVAL_END - BUBBLE_INTERVAL_START) * self:charge_progress()
    self.bubble_timer = self.bubble_timer - dt
    while self.bubble_timer <= 0 do
        self:spawn_bubble()
        self.bubble_timer = self.bubble_timer + interval
    end

    for index = #self.bubbles, 1, -1 do
        local bubble = self.bubbles[index]
        bubble.speed = bubble.speed + BUBBLE_ACCELERATION * dt
        bubble.distance = bubble.distance - bubble.speed * dt
        if bubble.distance <= BUBBLE_ABSORB_DISTANCE then
            table.remove(self.bubbles, index)
        end
    end
end

-- Teste manual em vez de collider: beginContact só dispara uma vez, na entrada,
-- e o feixe precisa continuar atingindo quem fica parado dentro dele
function BossLaser:update_hit(dt, player)
    self.hit_cooldown = math.max(0, self.hit_cooldown - dt)
    if self.hit_cooldown > 0 or not self.on_player_hit then
        return
    end
    if not player or not player.collider or player.collider:isDestroyed() then
        return
    end

    local px, py = player.collider:getPosition()
    local half_beam = self:beam_height() / 2
    local overlaps_x = px - Player.HITBOX_WIDTH / 2 < self.x
    local overlaps_y = math.abs(py - self.y) < half_beam + Player.HITBOX_HEIGHT / 2
    if overlaps_x and overlaps_y then
        self.hit_cooldown = HIT_INTERVAL
        self.on_player_hit()
    end
end

function BossLaser:update(dt, origin_x, player)
    if self.state == 'idle' then
        return
    end

    self.x = origin_x + self.local_x
    self.state_time = self.state_time + dt
    if self.state == 'charging' then
        self:update_bubbles(dt)
    else
        self:update_hit(dt, player)
    end
end

function BossLaser:draw_charge()
    local x, y = self.x, self.y
    local progress = self:charge_progress()

    love.graphics.setLineWidth(1)
    for _, bubble in ipairs(self.bubbles) do
        local closeness = 1 - bubble.distance / bubble.start_distance
        local alpha = math.min(1, 0.55 + closeness)
        local radius = bubble.radius * (1 - 0.35 * closeness)
        local bx = x + math.cos(bubble.angle) * bubble.distance
        local by = y + math.sin(bubble.angle) * bubble.distance
        love.graphics.setColor(1, 0.45, 0.2, alpha * 0.45)
        love.graphics.circle('fill', bx, by, radius)
        love.graphics.setColor(1, 0.85, 0.55, alpha)
        love.graphics.circle('line', bx, by, radius)
    end

    local pulse = 1 + 0.15 * math.sin(self.state_time * (10 + 30 * progress))
    local core_radius = (CORE_RADIUS_MIN + (CORE_RADIUS_MAX - CORE_RADIUS_MIN) * progress) * pulse
    love.graphics.setColor(1, 0.25, 0.1, 0.3)
    love.graphics.circle('fill', x, y, core_radius * 1.8)
    love.graphics.setColor(1, 0.6, 0.3, 0.8)
    love.graphics.circle('fill', x, y, core_radius)
    love.graphics.setColor(1, 1, 1, 0.9)
    love.graphics.circle('fill', x, y, core_radius * 0.5)
end

function BossLaser:draw_beam()
    local x, y = self.x, self.y
    local height = self:beam_height()
    local time = self.state_time
    local body_height = height * (0.72 + 0.06 * math.sin(time * 40))
    local core_height = height * (0.32 + 0.05 * math.sin(time * 55))

    love.graphics.setColor(1, 0.15, 0.1, 0.6)
    love.graphics.rectangle('fill', 0, y - height / 2, x, height)
    love.graphics.circle('fill', x, y, height / 2)
    love.graphics.setColor(1, 0.5, 0.2, 0.9)
    love.graphics.rectangle('fill', 0, y - body_height / 2, x, body_height)
    love.graphics.circle('fill', x, y, body_height / 2)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.rectangle('fill', 0, y - core_height / 2, x, core_height)
    love.graphics.circle('fill', x, y, core_height / 2)
end

function BossLaser:draw()
    if self.state == 'charging' then
        self:draw_charge()
    elseif self.state == 'firing' then
        self:draw_beam()
    end
    love.graphics.setColor(1, 1, 1, 1)
end

function BossLaser:pause()
    for _, sound in ipairs({self.charge_sound, self.fire_sound}) do
        if sound:isPlaying() then
            sound:pause()
            table.insert(self.paused_sounds, sound)
        end
    end
end

function BossLaser:resume()
    for _, sound in ipairs(self.paused_sounds) do
        sound:play()
    end
    self.paused_sounds = {}
end

function BossLaser:stop()
    self.charge_sound:stop()
    self.fire_sound:stop()
    self.paused_sounds = {}
    self.state = 'idle'
    self.bubbles = {}
    self.on_player_hit = nil
end

return BossLaser
