local animation = require('animations/player_ship')
local options = require 'options'
local input = require 'input'

local CHARGE_NOSE_OFFSET = 24
local CHARGE_PARTICLE_INTERVAL = 0.04
local CHARGE_PARTICLE_SPAWN_RADIUS_MIN = 20
local CHARGE_PARTICLE_SPAWN_RADIUS_MAX = 40
local CHARGE_PARTICLE_SPEED = 90
local CHARGE_READY_PARTICLE_SPAWN_RADIUS_MIN = 70
local CHARGE_READY_PARTICLE_SPAWN_RADIUS_MAX = 130
local CHARGE_READY_PARTICLE_SPEED = 160
local CHARGE_PARTICLE_ABSORB_DISTANCE = 2
local CHARGE_DURATION = 3
local CHARGE_MID_MIN_DURATION = 0.5
local CHARGE_SOUND_FREQ_START = 160
local CHARGE_SOUND_FREQ_END = 880
local CHARGE_READY_SOUND_FREQ = 1100
local CHARGE_READY_SOUND_DURATION = 0.25
local CHARGE_SOUND_SAMPLE_RATE = 44100
local MID_SHOT_WIDTH = 52
local MID_SHOT_HEIGHT = 12
local MID_SHOT_SPEED = 400
local MID_SHOT_SOUND_DURATION = 0.18
local MID_SHOT_SOUND_FREQ_START = 700
local MID_SHOT_SOUND_FREQ_END = 300
local MAX_NORMAL_SHOTS = 3
local SHOT_DAMAGE = {
    normal = 2,
    mid = 5,
    charged = 10
}

local charge_sound_data
local charge_ready_sound_data
local mid_shoot_sound_data

local function get_charge_sound_data()
    if charge_sound_data then
        return charge_sound_data
    end

    local sample_rate = CHARGE_SOUND_SAMPLE_RATE
    local duration = CHARGE_DURATION
    local sample_count = math.floor(sample_rate * duration)
    local f0 = CHARGE_SOUND_FREQ_START
    local f1 = CHARGE_SOUND_FREQ_END
    local sound_data = love.sound.newSoundData(sample_count, sample_rate, 16, 1)

    for i = 0, sample_count - 1 do
        local t = i / sample_rate
        local progress = t / duration
        local phase = 2 * math.pi * (f0 * t + (f1 - f0) / (2 * duration) * t * t)
        local wave = (
            math.sin(phase)
            + 0.35 * math.sin(phase * 2)
            + 0.15 * math.sin(phase * 3)
        ) / 1.5
        local amplitude = 0.25 + 0.7 * progress
        sound_data:setSample(i, wave * amplitude)
    end

    charge_sound_data = sound_data
    return charge_sound_data
end

local function get_charge_ready_sound_data()
    if charge_ready_sound_data then
        return charge_ready_sound_data
    end

    local sample_rate = CHARGE_SOUND_SAMPLE_RATE
    local duration = CHARGE_READY_SOUND_DURATION
    local sample_count = math.floor(sample_rate * duration)
    local frequency = CHARGE_READY_SOUND_FREQ
    local sound_data = love.sound.newSoundData(sample_count, sample_rate, 16, 1)

    for i = 0, sample_count - 1 do
        local t = i / sample_rate
        local phase = 2 * math.pi * frequency * t
        local wave = (
            math.sin(phase)
            + 0.55 * math.sin(phase * 2)
            + 0.35 * math.sin(phase * 3)
        ) / 1.9
        sound_data:setSample(i, wave * 0.95)
    end

    charge_ready_sound_data = sound_data
    return charge_ready_sound_data
end

local function get_mid_shoot_sound_data()
    if mid_shoot_sound_data then
        return mid_shoot_sound_data
    end

    local sample_rate = CHARGE_SOUND_SAMPLE_RATE
    local duration = MID_SHOT_SOUND_DURATION
    local sample_count = math.floor(sample_rate * duration)
    local f0 = MID_SHOT_SOUND_FREQ_START
    local f1 = MID_SHOT_SOUND_FREQ_END
    local sound_data = love.sound.newSoundData(sample_count, sample_rate, 16, 1)

    for i = 0, sample_count - 1 do
        local t = i / sample_rate
        local phase = 2 * math.pi * (f0 * t + (f1 - f0) / (2 * duration) * t * t)
        local amplitude = 0.8 * (1 - t / duration)
        sound_data:setSample(i, math.sin(phase) * amplitude)
    end

    mid_shoot_sound_data = sound_data
    return mid_shoot_sound_data
end

local Player = {}
Player.__index = Player

-- Públicas porque outros ataques são dimensionados em relação à hitbox da nave
Player.HITBOX_WIDTH = 48
Player.HITBOX_HEIGHT = 48

function Player:new(world, x, y)
    local obj = setmetatable({}, self)

    obj.shoot_sound = love.audio.newSource('assets/sound/retro-laser-1-236669.mp3', 'static')
    obj.shoot_sound:setVolume(options.sfx_volume)
    obj.charged_shoot_sound = love.audio.newSource('assets/sound/laser-zap-90575.mp3', 'static')
    obj.charged_shoot_sound:setVolume(options.sfx_volume)
    obj.mid_shoot_sound = love.audio.newSource(get_mid_shoot_sound_data(), 'static')
    obj.mid_shoot_sound:setVolume(options.sfx_volume)
    obj.charge_sound = love.audio.newSource(get_charge_sound_data(), 'static')
    obj.charge_sound:setVolume(options.sfx_volume)
    obj.charge_ready_sound = love.audio.newSource(get_charge_ready_sound_data(), 'static')
    obj.charge_ready_sound:setVolume(options.sfx_volume)
    obj.charge_ready_sound:setLooping(true)
    obj.lives = 3
    obj.collider = world:newBSGRectangleCollider(x, y, Player.HITBOX_WIDTH, Player.HITBOX_HEIGHT, 10)
    obj.collider:setType('dynamic')
    obj.collider:setFixedRotation(true)
    obj.collider:setCollisionClass('Player')
    obj.speed = 200
    obj.touch_speed = 600
    obj.projectiles = {}
    obj.world = world
    obj.repeller_orbital_angle = 0
    obj.repeller_length = 50
    obj.repeller_width = 10
    obj.repeller_collider = world:newRectangleCollider(x, y, obj.repeller_width, obj.repeller_length)
    obj.repeller_collider:setType('kinematic')
    obj.repeller_collider:setCollisionClass('Repeller')
    obj.repeller_collider:setAngle(obj.repeller_orbital_angle)
    obj.repeller_collider:setUserData({collision_class = 'Repeller', parent = obj})
    obj.repeller_visible = false
    obj.repeller_timer = 0
    obj._last_angle = 0
    obj.charging = false
    obj.charge_timer = 0
    obj.charge_ready = false
    obj.charge_vibration_timer = 0
    obj.charge_vibration_delay = 0.5
    obj.charge_particles = {}
    obj.charge_particle_timer = 0

    -- Configurar callbacks de input
    obj:setup_input_callbacks()

    return obj
end

function Player:count_normal_shots()
    local count = 0
    for _, proj in ipairs(self.projectiles) do
        local is_normal = not proj.charged and not proj.mid
        if is_normal and proj.collider and not proj.collider:isDestroyed() then
            count = count + 1
        end
    end
    return count
end

-- shot_type: 'normal', 'mid' ou 'charged'
function Player:shoot(shot_type)
    -- O limite vale só para o tiro padrão: meia carga e carga completa
    -- precisam continuar disponíveis mesmo com a tela cheia de tiros padrão
    local is_normal = shot_type ~= 'charged' and shot_type ~= 'mid'
    if is_normal and self:count_normal_shots() >= MAX_NORMAL_SHOTS then
        return
    end

    local sound = self.shoot_sound
    if shot_type == 'charged' then
        sound = self.charged_shoot_sound
    elseif shot_type == 'mid' then
        sound = self.mid_shoot_sound
    end
    if sound then
        sound:stop()
        sound:play()
    end

    local px, py = self.collider:getPosition()
    local projectile
    if shot_type == 'charged' then
        projectile = {
            x = px + 15,
            y = py,
            speed = 500,
            charged = true,
            radius = 18
        }
        projectile.collider = self.world:newCircleCollider(px + 15, py, projectile.radius)
        -- Sensor: registra o contato sem ser desviado nem empurrar o que atravessa
        projectile.collider:setSensor(true)
        -- O tiro é movido por setX e fica com velocidade zero; o Box2D o faria dormir
        -- em meio segundo e, sendo sensor, nenhum contato novo o acordaria
        projectile.collider:setSleepingAllowed(false)
    elseif shot_type == 'mid' then
        projectile = {
            x = px + 15,
            y = py,
            speed = MID_SHOT_SPEED,
            mid = true
        }
        projectile.collider = self.world:newRectangleCollider(
            px + 15, py - MID_SHOT_HEIGHT / 2, MID_SHOT_WIDTH, MID_SHOT_HEIGHT
        )
    else
        projectile = {
            x = px + 15,
            y = py,
            speed = 300
        }
        projectile.collider = self.world:newRectangleCollider(px + 15, py, 10, 4)
    end
    projectile.collider:setType('dynamic')
    projectile.collider:setCollisionClass('PlayerProjectile')
    projectile.collider:setUserData({
        collision_class = 'PlayerProjectile',
        charged = shot_type == 'charged',
        damage = SHOT_DAMAGE[shot_type] or SHOT_DAMAGE.normal
    })
    table.insert(self.projectiles, projectile)
end

function Player:update(dt)
    local target_x, target_y = input:get_move_target()
    if target_x then
        self:moveTowards(target_x, target_y, dt)
    else
        local move_x, move_y = input:get_move_vector()
        self.collider:setLinearVelocity(move_x * self.speed, move_y * self.speed)
    end

    local px, py = self.collider:getPosition()
    if px < 15 then self.collider:setX(15)
    elseif px > 640 - 15 then self.collider:setX(640 - 15) end
    if py < 15 then self.collider:setY(15)
    elseif py > 480 - 15 then self.collider:setY(480 - 15) end

    self:updatePlayerProjectiles(dt)

    self:updateCharging(dt)

    self:updateRepeller(dt, px, py)
end

function Player:moveTowards(target_x, target_y, dt)
    local px, py = self.collider:getPosition()
    local dx, dy = target_x - px, target_y - py
    local dist = math.sqrt(dx * dx + dy * dy)
    if dist <= 0.5 or dt <= 0 then
        self.collider:setLinearVelocity(0, 0)
        return
    end

    -- Sem limitar por dist/dt a nave passaria do ponto e oscilaria em volta do dedo
    local speed = math.min(self.touch_speed, dist / dt)
    self.collider:setLinearVelocity(dx / dist * speed, dy / dist * speed)
end

function Player:updatePlayerProjectiles(dt)
    for i = #self.projectiles, 1, -1 do
        local proj = self.projectiles[i]
        if proj.collider and not proj.collider:isDestroyed() then
            local ud = proj.collider:getUserData()
            if ud and ud._to_destroy then
                proj.collider:destroy()
                table.remove(self.projectiles, i)
            else
                proj.collider:setX(proj.collider:getX() + proj.speed * dt)
                if proj.collider:getX() > 640 then
                    proj.collider:destroy()
                    table.remove(self.projectiles, i)
                end
            end
        else
            table.remove(self.projectiles, i)
        end
    end
end

function Player:updateCharging(dt)
    -- Controle de carregamento do tiro
    if self.charging then
        self.charge_timer = self.charge_timer + dt
        self.charge_vibration_delay = self.charge_vibration_delay - dt

        if self.charge_timer >= CHARGE_DURATION and not self.charge_ready then
            self.charge_ready = true
            self:start_charge_ready_sound()
        end

        self:updateChargeParticles(dt)

        if self.charge_timer >= CHARGE_MID_MIN_DURATION then
            self.charge_vibration_timer = self.charge_vibration_timer - dt
            if self.charge_vibration_timer <= 0 then
                input:vibrate(0.15, 0.5, 0.5)
                self.charge_vibration_timer = 0.15
            end
        end
    end
end

function Player:spawnChargeParticle()
    local angle = (love.math.random() - 0.5) * math.pi
    local radius_min = CHARGE_PARTICLE_SPAWN_RADIUS_MIN
    local radius_max = CHARGE_PARTICLE_SPAWN_RADIUS_MAX
    local speed = CHARGE_PARTICLE_SPEED
    if self.charge_ready then
        radius_min = CHARGE_READY_PARTICLE_SPAWN_RADIUS_MIN
        radius_max = CHARGE_READY_PARTICLE_SPAWN_RADIUS_MAX
        speed = CHARGE_READY_PARTICLE_SPEED
    end
    local distance = radius_min + love.math.random() * (radius_max - radius_min)
    table.insert(self.charge_particles, {
        ox = math.cos(angle) * distance,
        oy = math.sin(angle) * distance,
        start_distance = distance,
        radius = 1.5 + love.math.random() * 1.5,
        speed = speed
    })
end

function Player:updateChargeParticles(dt)
    self.charge_particle_timer = self.charge_particle_timer - dt
    while self.charge_particle_timer <= 0 do
        self:spawnChargeParticle()
        self.charge_particle_timer = self.charge_particle_timer + CHARGE_PARTICLE_INTERVAL
    end

    for i = #self.charge_particles, 1, -1 do
        local particle = self.charge_particles[i]
        local distance = math.sqrt(particle.ox * particle.ox + particle.oy * particle.oy)
        local speed = particle.speed or CHARGE_PARTICLE_SPEED
        local new_distance = distance - speed * dt
        if new_distance <= CHARGE_PARTICLE_ABSORB_DISTANCE then
            table.remove(self.charge_particles, i)
        else
            local scale = new_distance / distance
            particle.ox = particle.ox * scale
            particle.oy = particle.oy * scale
        end
    end
end

function Player:clearChargeParticles()
    self.charge_particles = {}
    self.charge_particle_timer = 0
end

function Player:updateRepeller(dt, px, py)
    local new_angle = self.repeller_orbital_angle -- Manter a posição atual por padrão

    local aim_x, aim_y = input:get_aim_vector(px, py)
    if aim_x then
        new_angle = math.atan2(aim_y, aim_x)
    end

    -- Detectar movimento do ângulo
    if math.abs(new_angle - (self._last_angle or 0)) > 0.01 then
        self.repeller_visible = true
        self.repeller_timer = 2
    end
    self.repeller_orbital_angle = new_angle
    self._last_angle = new_angle

    -- Atualizar posição e rotação do repeller collider
    if self.repeller_collider then
        local angle = self.repeller_orbital_angle or 0
        local dist = 50
        local cx = px + math.cos(angle) * dist
        local cy = py + math.sin(angle) * dist
        self.repeller_collider:setPosition(cx, cy)
        self.repeller_collider:setAngle(angle)
    end

    -- Timer para ocultar o repeller
    if self.repeller_visible then
        self.repeller_timer = self.repeller_timer - dt
        if self.repeller_timer <= 0 then
            self.repeller_visible = false
            self.repeller_timer = 0
        end
    end
end


function Player:draw()
    local px, py = self.collider:getPosition()

    -- Desenhar a imagem da nave centralizada e ajustada sobre o player
    love.graphics.setColor(1, 1, 1)

    local ship_img = animation.sprite
    local img_w, img_h = ship_img:getWidth(), ship_img:getHeight()
    -- Ajustar para 48x48 (tamanho do player)
    love.graphics.draw(ship_img, px, py, 0, 48/img_w, 48/img_h, img_w/2, img_h/2)

    local nose_x = px + CHARGE_NOSE_OFFSET
    for _, particle in ipairs(self.charge_particles) do
        local distance = math.sqrt(particle.ox * particle.ox + particle.oy * particle.oy)
        local alpha = math.max(0.3, 1 - distance / particle.start_distance)
        love.graphics.setColor(0, 1, 1, alpha)
        love.graphics.circle('fill', nose_x + particle.ox, py + particle.oy, particle.radius)
    end
    love.graphics.setColor(1, 1, 1)

    -- Desenhar projéteis
    for _, proj in ipairs(self.projectiles) do
        if proj.collider and not proj.collider:isDestroyed() then
            local x, y = proj.collider:getPosition()
            if proj.charged then
                local r = proj.radius or 18
                -- Círculo principal
                love.graphics.setColor(0, 1, 1)
                love.graphics.circle('fill', x, y, r)
                -- Arco à esquerda (semicírculo)
                love.graphics.setColor(0, 0.2, 1)
                love.graphics.arc('fill', x - r * 0.7, y, r * 0.7, math.pi/2, math.pi*3/2)
                -- Contorno do círculo
                love.graphics.setColor(1, 0.2, 0.2)
                love.graphics.setLineWidth(2)
                love.graphics.circle('line', x, y, r)
                love.graphics.setLineWidth(1)
            elseif proj.mid then
                local rx, ry = MID_SHOT_WIDTH / 2, MID_SHOT_HEIGHT / 2
                love.graphics.setColor(0, 1, 1)
                love.graphics.ellipse('fill', x, y, rx, ry)
                love.graphics.setColor(1, 1, 1)
                love.graphics.ellipse('fill', x + rx * 0.2, y, rx * 0.55, ry * 0.45)
            else
                love.graphics.setColor(1, 0.7, 0)
                love.graphics.rectangle('fill', x, y - 2, 10, 4)
            end
        end
    end

    -- Exibir vidas
    love.graphics.setColor(1, 1, 1)
    love.graphics.print('Vidas: ' .. tostring(self.lives), 10, 10)

    -- Desenhar repeller apenas se visível
    if self.repeller_visible then
        local angle = self.repeller_orbital_angle or 0
        local rect_w, rect_h = 10, 50
        local dist = 50
        love.graphics.push()
        love.graphics.translate(px, py)
        love.graphics.rotate(angle)
        love.graphics.translate(dist, 0)
        love.graphics.setColor(0.2, 0.4, 1, 1)
        love.graphics.rectangle('fill', -rect_w/2, -rect_h/2, rect_w, rect_h)
        love.graphics.pop()
        love.graphics.setColor(0.4, 0.7, 1)
    end
end
-- Chame este método quando ocorrer uma colisão com o repeller
function Player:showRepellerOnCollision()
    self.repeller_visible = true
    self.repeller_timer = 2
end

function Player:start_charge_sound()
    if self.charge_ready_sound then
        self.charge_ready_sound:stop()
    end
    if not self.charge_sound then
        return
    end
    self.charge_sound:stop()
    self.charge_sound:seek(0)
    self.charge_sound:play()
end

function Player:start_charge_ready_sound()
    if self.charge_sound then
        self.charge_sound:stop()
    end
    if not self.charge_ready_sound then
        return
    end
    self.charge_ready_sound:stop()
    self.charge_ready_sound:seek(0)
    self.charge_ready_sound:play()
end

function Player:stop_charge_sound()
    if self.charge_sound then
        self.charge_sound:stop()
    end
    if self.charge_ready_sound then
        self.charge_ready_sound:stop()
    end
end

function Player:pause_charge_sound()
    if self.charge_sound and self.charge_sound:isPlaying() then
        self.charge_sound:pause()
    end
    if self.charge_ready_sound and self.charge_ready_sound:isPlaying() then
        self.charge_ready_sound:pause()
    end
end

function Player:resume_charge_sound()
    if not self.charging then
        return
    end
    if self.charge_ready and self.charge_ready_sound then
        self.charge_ready_sound:play()
    elseif self.charge_sound then
        self.charge_sound:play()
    end
end

function Player:fireDown()
    self.charging = true
    self.charge_timer = 0
    self.charge_ready = false
    self:start_charge_sound()
end

function Player:fireUp()
    self:stop_charge_sound()
    if self.charging then
        local shot_type = 'normal'
        if self.charge_ready or self.charge_timer >= CHARGE_DURATION then
            shot_type = 'charged'
        elseif self.charge_timer >= CHARGE_MID_MIN_DURATION then
            shot_type = 'mid'
        end
        self:shoot(shot_type)
    end
    input:stop_vibration()
    self.charging = false
    self.charge_timer = 0
    self.charge_ready = false
    self.charge_vibration_timer = 0
    self.charge_vibration_delay = 0.5
    self:clearChargeParticles()
end

-- Configurar callbacks de input centralizado
function Player:setup_input_callbacks()
    -- Callbacks de tiro (usar sistema centralizado)
    input:set_callback('fire_start', function()
        self:fireDown()
    end)

    input:set_callback('fire_end', function()
        self:fireUp()
    end)
end

-- Função para limpar callbacks quando o player for destruído
function Player:clear_input_callbacks()
    input:clear_callbacks()
end

return Player
