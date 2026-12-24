local Timer = require 'libs.hump.timer'
local EnemyProjectile = require 'enemy_projectile'
local BossLaser = require 'boss_laser'

local SCREEN_WIDTH = 640
local SCREEN_HEIGHT = 480
-- O estágio destrói projéteis fora da tela, então um tiro nascido rente à borda sumiria no mesmo frame
local SPAWN_MARGIN = 12
-- Folga em volta do ponto de nascimento ao testar se o tiro encostaria no terreno
local TERRAIN_CLEARANCE = 12
local FIRE_POINT_SEARCH_STEP = 8

-- Tempo entre o boss aparecer na tela e o primeiro ataque
local FIRST_ATTACK_DELAY = 5
local ATTACK_DELAY_MIN = 2
local ATTACK_DELAY_MAX = 5
local WAVE_DELAY_MIN = 0.6
local WAVE_DELAY_MAX = 1.4

local FAN_SHOT_COUNT = 7
local FAN_ARC = math.rad(100)
local FAN_SPEED = 120

local AIMED_SHOT_COUNT = 5
local AIMED_SHOT_INTERVAL = 0.12
local AIMED_SPEED = 160

local SCATTER_SHOT_COUNT = 10
local SCATTER_SPEED_MIN = 60
local SCATTER_SPEED_MAX = 140
local SCATTER_SPAWN_ATTEMPTS = 8

-- Chance de o laser entrar em cada pausa entre duas ondas
local LASER_CHANCE = 0.35
-- Faixa do topo e da base da tela onde o centro do feixe nunca é sorteado
local LASER_EDGE_MARGIN = 0.1
-- A máscara do boss tem pontos soltos fora do corpo; peças mais estreitas que isso
-- não servem de origem, senão o feixe nasceria de um ponto flutuando no vazio
local LASER_MIN_PIECE_WIDTH = 24

local PATTERNS = {'fan', 'aimed', 'scatter'}

local function random_between(min, max)
    return min + love.math.random() * (max - min)
end

local function shuffled_patterns()
    local order = {}
    for index, pattern in ipairs(PATTERNS) do
        order[index] = pattern
    end
    for index = #order, 2, -1 do
        local swap_index = love.math.random(index)
        order[index], order[swap_index] = order[swap_index], order[index]
    end
    return order
end

local BossAttack = {}
BossAttack.__index = BossAttack

function BossAttack:new(world, pieces, on_player_hit)
    local obj = setmetatable({}, self)
    obj.world = world
    obj.pieces = pieces
    obj.laser = BossLaser:new(on_player_hit)
    obj.timer = Timer.new()
    obj.started = false
    obj.origin_x = 0
    obj.origin_y = 0

    obj.visible_region = {}
    obj.visible_area = 0

    for _, piece in ipairs(pieces) do
        local left = piece.local_cx - piece.width / 2
        if not obj.left_local_x or left < obj.left_local_x then
            obj.left_local_x = left
        end
    end

    return obj
end

-- O boss entra rolando pela direita, então no começo só uma faixa dele está na tela.
-- Recorta a silhueta pela área visível para que os tiros nasçam sempre dentro dela.
function BossAttack:refresh_visible_region()
    local min_x = SPAWN_MARGIN - self.origin_x
    local max_x = SCREEN_WIDTH - SPAWN_MARGIN - self.origin_x
    local min_y = SPAWN_MARGIN - self.origin_y
    local max_y = SCREEN_HEIGHT - SPAWN_MARGIN - self.origin_y

    local region = {}
    local total_area = 0
    local weighted_x, weighted_y = 0, 0
    for _, piece in ipairs(self.pieces) do
        local left = math.max(piece.local_cx - piece.width / 2, min_x)
        local right = math.min(piece.local_cx + piece.width / 2, max_x)
        local top = math.max(piece.local_cy - piece.height / 2, min_y)
        local bottom = math.min(piece.local_cy + piece.height / 2, max_y)
        if right > left and bottom > top then
            local area = (right - left) * (bottom - top)
            table.insert(region, {
                left = left,
                top = top,
                width = right - left,
                height = bottom - top,
                area = area
            })
            total_area = total_area + area
            weighted_x = weighted_x + (left + right) / 2 * area
            weighted_y = weighted_y + (top + bottom) / 2 * area
        end
    end

    self.visible_region = region
    self.visible_area = total_area
    self.fire_local_x = nil
    self.fire_local_y = nil
    if total_area > 0 then
        local x = self.origin_x + weighted_x / total_area
        local y = self:nearest_free_y(x, self.origin_y + weighted_y / total_area)
        if y then
            self.fire_local_x = x - self.origin_x
            self.fire_local_y = y - self.origin_y
        end
    end
end

-- O sprite do boss cobre parte do terreno, e todo tiro que nasce encostado no terreno
-- é destruído na hora; por isso cada ponto de nascimento é testado antes
function BossAttack:is_blocked(x, y)
    local blocked = false
    self.world:queryBoundingBox(
        x - TERRAIN_CLEARANCE, y - TERRAIN_CLEARANCE, x + TERRAIN_CLEARANCE, y + TERRAIN_CLEARANCE,
        function(fixture)
            local data = fixture:getUserData()
            if data and data.collision_class == 'Terrain' then
                blocked = true
                return false
            end
            return true
        end
    )
    return blocked
end

-- Procura na vertical, a partir de y, a altura livre de terreno mais próxima ainda dentro da tela
function BossAttack:nearest_free_y(x, y)
    local min_y = SPAWN_MARGIN
    local max_y = SCREEN_HEIGHT - SPAWN_MARGIN
    for offset = 0, SCREEN_HEIGHT, FIRE_POINT_SEARCH_STEP do
        local above = y - offset
        if above >= min_y and above <= max_y and not self:is_blocked(x, above) then
            return above
        end
        local below = y + offset
        if below >= min_y and below <= max_y and not self:is_blocked(x, below) then
            return below
        end
    end
    return nil
end

function BossAttack:get_fire_point()
    return self.origin_x + self.fire_local_x, self.origin_y + self.fire_local_y
end

function BossAttack:spawn(x, y, angle, speed)
    local projectile = EnemyProjectile:new(
        self.world, x, y, math.cos(angle) * speed, math.sin(angle) * speed
    )
    table.insert(self.projectiles, projectile)
end

function BossAttack:angle_to_player(x, y)
    local player = self.player
    if not player or not player.collider or player.collider:isDestroyed() then
        return math.pi
    end
    local px, py = player.collider:getPosition()
    return math.atan2(py - y, px - x)
end

-- As peças são faixas de tamanhos muito diferentes; sortear por área evita
-- concentrar os tiros nas faixas pequenas das bordas da silhueta
function BossAttack:random_visible_point()
    local region = self.visible_region
    local chosen = region[#region]
    local target = love.math.random() * self.visible_area
    for _, rect in ipairs(region) do
        target = target - rect.area
        if target <= 0 then
            chosen = rect
            break
        end
    end
    return self.origin_x + chosen.left + love.math.random() * chosen.width,
        self.origin_y + chosen.top + love.math.random() * chosen.height
end

function BossAttack:random_silhouette_point()
    for _ = 1, SCATTER_SPAWN_ATTEMPTS do
        local x, y = self:random_visible_point()
        if not self:is_blocked(x, y) then
            return x, y
        end
    end
    return self:get_fire_point()
end

function BossAttack:fire_fan()
    local x, y = self:get_fire_point()
    local first_angle = math.pi - FAN_ARC / 2
    local angle_step = FAN_ARC / (FAN_SHOT_COUNT - 1)
    for shot = 0, FAN_SHOT_COUNT - 1 do
        self:spawn(x, y, first_angle + angle_step * shot, FAN_SPEED)
    end
end

function BossAttack:fire_aimed(wait)
    for shot = 1, AIMED_SHOT_COUNT do
        local x, y = self:get_fire_point()
        self:spawn(x, y, self:angle_to_player(x, y), AIMED_SPEED)
        if shot < AIMED_SHOT_COUNT then
            wait(AIMED_SHOT_INTERVAL)
        end
    end
end

function BossAttack:fire_scatter()
    for _ = 1, SCATTER_SHOT_COUNT do
        local x, y = self:random_silhouette_point()
        local angle = love.math.random() * 2 * math.pi
        self:spawn(x, y, angle, random_between(SCATTER_SPEED_MIN, SCATTER_SPEED_MAX))
    end
end

function BossAttack:fire_wave(pattern, wait)
    self:refresh_visible_region()
    if not self.fire_local_x then
        return
    end

    if pattern == 'fan' then
        self:fire_fan()
    elseif pattern == 'aimed' then
        self:fire_aimed(wait)
    else
        self:fire_scatter()
    end
end

-- Borda esquerda, em coordenada local do boss, da parte da silhueta que está na tela.
-- Prefere as peças que cruzam a altura y; se nenhuma cruza, vale a borda de toda a silhueta.
function BossAttack:laser_local_x(y)
    local min_x = SPAWN_MARGIN - self.origin_x
    local max_x = SCREEN_WIDTH - SPAWN_MARGIN - self.origin_x
    local local_y = y - self.origin_y
    local row_left, silhouette_left
    for _, piece in ipairs(self.pieces) do
        local left = math.max(piece.local_cx - piece.width / 2, min_x)
        local right = math.min(piece.local_cx + piece.width / 2, max_x)
        if piece.width >= LASER_MIN_PIECE_WIDTH and right > left then
            if not silhouette_left or left < silhouette_left then
                silhouette_left = left
            end
            local crosses_row = math.abs(local_y - piece.local_cy) <= piece.height / 2
            if crosses_row and (not row_left or left < row_left) then
                row_left = left
            end
        end
    end
    return row_left or silhouette_left
end

-- Devolve false quando o boss ainda não tem de onde disparar
function BossAttack:fire_laser(wait)
    local y = random_between(SCREEN_HEIGHT * LASER_EDGE_MARGIN, SCREEN_HEIGHT * (1 - LASER_EDGE_MARGIN))
    local local_x = self:laser_local_x(y)
    if not local_x then
        return false
    end

    self.laser:start_charge(local_x, y)
    wait(BossLaser.CHARGE_DURATION)
    self.laser:start_beam()
    wait(BossLaser.BEAM_DURATION)
    self.laser:end_beam()
    return true
end

function BossAttack:start_cycle()
    self.timer:script(function(wait)
        wait(FIRST_ATTACK_DELAY)
        while true do
            local patterns = shuffled_patterns()
            local laser_fired = false
            for index, pattern in ipairs(patterns) do
                self:fire_wave(pattern, wait)
                if index < #patterns then
                    wait(random_between(WAVE_DELAY_MIN, WAVE_DELAY_MAX))
                    if not laser_fired and love.math.random() < LASER_CHANCE then
                        laser_fired = self:fire_laser(wait)
                        if laser_fired then
                            wait(random_between(WAVE_DELAY_MIN, WAVE_DELAY_MAX))
                        end
                    end
                end
            end
            wait(random_between(ATTACK_DELAY_MIN, ATTACK_DELAY_MAX))
        end
    end)
end

function BossAttack:update(dt, origin_x, origin_y, player, projectiles)
    if not self.timer or not self.left_local_x then
        return
    end

    self.origin_x = origin_x
    self.origin_y = origin_y
    self.player = player
    self.projectiles = projectiles

    if not self.started then
        -- A contagem para o primeiro ataque começa quando a silhueta cruza a borda direita da tela
        if origin_x + self.left_local_x >= SCREEN_WIDTH then
            return
        end
        self.started = true
        self:start_cycle()
    end

    self.timer:update(dt)
    self.laser:update(dt, origin_x, player)
end

function BossAttack:draw()
    if self.laser then
        self.laser:draw()
    end
end

function BossAttack:pause()
    if self.laser then
        self.laser:pause()
    end
end

function BossAttack:resume()
    if self.laser then
        self.laser:resume()
    end
end

function BossAttack:stop()
    if self.timer then
        self.timer:clear()
    end
    if self.laser then
        self.laser:stop()
    end
    self.laser = nil
    self.timer = nil
    self.world = nil
    self.pieces = nil
    self.visible_region = nil
    self.player = nil
    self.projectiles = nil
end

return BossAttack
