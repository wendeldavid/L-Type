local Gamestate = require 'libs.hump.gamestate'
local wf = require 'libs.windfield.windfield'
local Player = require 'player'
local paused = require 'paused'
local game_over = require 'game_over'
local finished = require 'finished'
local options = require 'options'
local input = require 'input'
local display = require 'display'

local stage_01 = require 'stage-01'

local game = {
    current_stage = stage_01
}
local music
local music_files = {
    'assets/st/Metal Storm.mp3',
    'assets/st/Infernal Machinery.mp3',
    'assets/st/Infernal Machinery (1).mp3',
    'assets/st/Sepultura - Dead Embryonic Cells (Instrumental).mp3'
}

game.score = 0

-- Variáveis para efeito de flash
game.flash_active = false
game.flash_timer = 0
game.flash_count = 0
game.flash_max = 3
game.flash_interval = 0.15 -- 3 flashes em ~0.45s
game.flash_on = false
game.flash_color = {1, 1, 1}

function game.start_flash(r, g, b)
    if game.flash_active then
        return
    end
    game.flash_active = true
    game.flash_timer = 0
    game.flash_count = 0
    game.flash_on = false
    game.flash_color = {r, g, b}
end

-- Resposta única a qualquer dano no player, seja por contato físico ou por ataques
-- sem collider (como o laser do boss)
function game.hit_player()
    game.start_flash(1, 1, 1)
    input:vibrate(0.5)
end

-- O windfield cria duas fixtures por collider: a principal guarda a tabela do jogo
-- e o sensor interno guarda o próprio collider. Devolve sempre a tabela do jogo.
local function game_data(user_data)
    if user_data and type(user_data.getUserData) == 'function' then
        return user_data:getUserData()
    end
    return user_data
end

function game:enter()
    self.fpsFont = love.graphics.newFont(28)
    if music and music:isPlaying() then
        music:stop()
    end
    local idx = love.math.random(1, #music_files)
    music = love.audio.newSource(music_files[idx], 'stream')
    music:setVolume(options.master_volume)
    music:setLooping(true)
    music:play()

    self.world = wf.newWorld(0, 0, true)
    self.world:setQueryDebugDrawing(false)

    -- Definir classes de colisão
    self.world:addCollisionClass('Player')
    self.world:addCollisionClass('Enemy', {ignores = {'Enemy'}})
    self.world:addCollisionClass('PlayerProjectile', {ignores = {'Player'}})
    self.world:addCollisionClass('EnemyProjectile', {ignores = {'Enemy', 'EnemyProjectile', 'PlayerProjectile'}})
    self.world:addCollisionClass('ReflectedEnemyProjectile', {ignores = {'EnemyProjectile', 'PlayerProjectile', 'ReflectedEnemyProjectile'}})
    self.world:addCollisionClass('Repeller', {ignores = {'Player', 'PlayerProjectile'}})
    self.world:addCollisionClass('Terrain')
    self.world:addCollisionClass('Boss', {ignores = {'Enemy', 'EnemyProjectile', 'Player', 'Terrain'}})

    self.player = Player:new(self.world, 50, 480/2 - 15)

    -- Callback de colisão seguro
    self.world:setCallbacks(game.beginContact)

    -- Carregar fonte do FPS uma vez

    self.current_stage:enter(self.world, game.hit_player)

    -- Configurar callbacks de input
    self:setup_input_callbacks()
end

game.beginContact = function(a, b, coll)
    local aUserData = a and type(a.getUserData) == 'function' and a:getUserData() or nil
    local bUserData = b and type(b.getUserData) == 'function' and b:getUserData() or nil

    local aClass = aUserData and aUserData.collision_class
    local bClass = bUserData and bUserData.collision_class

    if (aClass == 'EnemyProjectile' and bClass == 'Player') or
        (aClass == 'Player' and bClass == 'EnemyProjectile') then
        -- Lógica de colisão entre jogador e projétil inimigo
        if aClass == 'EnemyProjectile' and a and type(a.getUserData) == 'function' then
            local ud = a:getUserData() or {}
            ud._to_destroy = true
            a:setUserData(ud)
        elseif bClass == 'EnemyProjectile' and b and type(b.getUserData) == 'function' then
            local ud = b:getUserData() or {}
            ud._to_destroy = true
            b:setUserData(ud)
        end

        game.hit_player()
        return
    end

    -- Exemplo: detectar colisão entre projétil do jogador e inimigo
    if (aClass == 'PlayerProjectile' and bClass == 'Enemy') or
        (aClass == 'Enemy' and bClass == 'PlayerProjectile') then
        -- O tiro carregado completo atravessa: destrói o inimigo e segue em frente
        local projectile_data = game_data((aClass == 'PlayerProjectile') and aUserData or bUserData)
        if projectile_data and projectile_data.charged then
            local enemy_data = game_data((aClass == 'Enemy') and aUserData or bUserData)
            if enemy_data and not enemy_data._to_destroy then
                enemy_data._to_destroy = true
                game.score = game.score + 1
            end
            return
        end

        -- Marcar ambos para destruição, ou lidar com lógica de dano
        aUserData:destroy()
        bUserData:destroy()

        game.score = game.score + 1
        return
    end

    local a_is_enemy_projectile = aClass == 'EnemyProjectile' or aClass == 'ReflectedEnemyProjectile'
    local b_is_enemy_projectile = bClass == 'EnemyProjectile' or bClass == 'ReflectedEnemyProjectile'
    if (a_is_enemy_projectile and bClass == 'Enemy') or
        (aClass == 'Enemy' and b_is_enemy_projectile) then
        local projectile_ud = a_is_enemy_projectile and aUserData or bUserData
        if not (projectile_ud and projectile_ud.rebounded) then
            return
        end

        if aUserData then
            aUserData._to_destroy = true
            a:setUserData(aUserData)
        end
        if bUserData then
            bUserData._to_destroy = true
            b:setUserData(bUserData)
        end

        game.score = game.score + 1
        return
    end

    if (aClass == 'PlayerProjectile' and bClass == 'Boss') or
        (aClass == 'Boss' and bClass == 'PlayerProjectile') then
        local boss_ud = (aClass == 'Boss') and aUserData or bUserData
        local projectile = (aClass == 'PlayerProjectile') and a or b
        local projectile_ud = (aClass == 'PlayerProjectile') and aUserData or bUserData
        local damage = (projectile_ud and projectile_ud.damage) or 2

        -- O tiro carregado completo atravessa a silhueta, que tem muitas peças:
        -- o dano vale uma única vez por tiro e o projétil não é destruído
        local projectile_data = game_data(projectile_ud)
        if projectile_data and projectile_data.charged then
            if not projectile_data.hit_boss then
                projectile_data.hit_boss = true
                game.apply_boss_damage(game_data(boss_ud), projectile_data.damage or damage)
            end
            return
        end

        game.apply_boss_damage(boss_ud, damage, projectile, projectile_ud)
        return
    end

    if (aClass == 'ReflectedEnemyProjectile' and bClass == 'Boss') or
        (aClass == 'Boss' and bClass == 'ReflectedEnemyProjectile') then
        local boss_ud = (aClass == 'Boss') and aUserData or bUserData
        local projectile = (aClass == 'ReflectedEnemyProjectile') and a or b
        local projectile_ud = (aClass == 'ReflectedEnemyProjectile') and aUserData or bUserData
        game.apply_boss_damage(boss_ud, 1, projectile, projectile_ud)
        return
    end

    local a_is_projectile = a_is_enemy_projectile or aClass == 'PlayerProjectile'
    local b_is_projectile = b_is_enemy_projectile or bClass == 'PlayerProjectile'
    if (a_is_projectile and bClass == 'Terrain') or (aClass == 'Terrain' and b_is_projectile) then
        local projectile = a_is_projectile and a or b
        if projectile and type(projectile.getUserData) == 'function' then
            local ud = projectile:getUserData() or {}
            ud._to_destroy = true
            projectile:setUserData(ud)
        end
        return
    end

    -- Detectar colisão entre projétil inimigo e repeller
    if (aClass == 'EnemyProjectile' and bClass == 'Repeller') or (aClass == 'Repeller' and bClass == 'EnemyProjectile') then
        -- Encontrar o player associado ao repeller
        local repellerUserData = (aClass == 'Repeller') and aUserData or bUserData
        local projectileCollider = (aClass == 'EnemyProjectile') and a or b

        if repellerUserData and repellerUserData.parent and repellerUserData.parent.showRepellerOnCollision then
            repellerUserData.parent:showRepellerOnCollision()
        end

        local projectile_ud = projectileCollider and type(projectileCollider.getUserData) == 'function'
            and (projectileCollider:getUserData() or {})
            or nil
        if projectile_ud then
            projectile_ud.rebounded = true
            projectile_ud.collision_class = 'ReflectedEnemyProjectile'
            if projectile_ud.collider and projectile_ud.collider.setCollisionClass then
                projectile_ud.collider:setCollisionClass('ReflectedEnemyProjectile')
            end
            projectileCollider:setUserData(projectile_ud)
        end

        -- Aplicar força de repulsão ao projétil
        if projectileCollider and projectileCollider.getPosition and repellerUserData.parent and repellerUserData.parent.collider then
            local px, py = projectileCollider:getPosition()
            local rx, ry = repellerUserData.parent.collider:getPosition()

            -- Calcular direção de repulsão (do repeller para o projétil)
            local dx, dy = px - rx, py - ry
            local dist = math.sqrt(dx*dx + dy*dy)
            if dist > 0 then
                -- Normalizar direção
                local nx, ny = dx/dist, dy/dist

                -- Calcular força baseada na distância (mais próximo = mais força)
                local min_dist = 20 -- distância mínima para força máxima
                local max_dist = 60 -- distância máxima para força mínima
                local force_multiplier = math.max(0, math.min(1, (max_dist - dist) / (max_dist - min_dist)))

                -- Aplicar força de repulsão
                local base_force = 300
                local force = base_force * force_multiplier
                local fx, fy = nx * force, ny * force

                -- Aplicar impulso linear
                projectileCollider:applyLinearImpulse(fx, fy)

                -- Adicionar um pouco de rotação para efeito visual
                local angular_impulse = (math.random() - 0.5) * 1000
                projectileCollider:applyAngularImpulse(angular_impulse)
            end
        end

        return
    end

    -- print(aClass, bClass)
end

function game.apply_boss_damage(boss_ud, damage, projectile, projectile_ud)
    if not boss_ud or boss_ud.defeated then
        return
    end

    boss_ud.health = math.max(0, (boss_ud.health or 0) - damage)
    game.start_flash(1, 0, 0)
    if projectile and projectile_ud and type(projectile.setUserData) == 'function' then
        projectile_ud._to_destroy = true
        projectile:setUserData(projectile_ud)
    end

    if boss_ud.health <= 0 then
        boss_ud.defeated = true
        local boss_stage = boss_ud.stage
        if boss_stage then
            boss_stage.boss_defeated = true
        end
    end
end

-- Configurar callbacks de input para o jogo
function game:setup_input_callbacks()
    -- Callbacks de controle do jogo (pausa e menu)
    input:set_callback('pause', function()
        Gamestate.push(paused)
    end)

    input:set_callback('cancel', function()
        Gamestate.switch(require('menu'))
    end)
end

-- Chamado quando o Gamestate.pop() é acionado no estado de pause e volta para cá
function game:resume()
    self:setup_input_callbacks()
    if self.player then
        self.player:setup_input_callbacks()
        self.player:resume_charge_sound()
    end
    self.current_stage:resume()
end

function game:update(dt)
    input:update(dt)

    self.world:update(dt) -- Atualizar o mundo de física
    self.player:update(dt)
    self.current_stage:update(dt, self.player, self.world)

    -- Proteger contra update após leave
    if not self.player or not self.world then return end

    -- Controle do efeito de flash
    if self.flash_active then
        self.flash_timer = self.flash_timer + dt
        if self.flash_timer >= self.flash_interval then
            self.flash_timer = self.flash_timer - self.flash_interval
            self.flash_on = not self.flash_on
            if self.flash_on then
                self.flash_count = self.flash_count + 1
                if self.flash_count >= self.flash_max then
                    self.flash_active = false
                    self.flash_on = false
                end
            end
        end
    end

    -- Verifica se o jogador perdeu todas as vidas
    if game.player.lives <= 0 then
        Gamestate.switch(game_over)
        return
    end

    if self.current_stage and self.current_stage.endgame_ready then
        Gamestate.switch(finished)
    end

end


function game:draw()
    -- Efeito de flash na tela
    if self.flash_on then
        love.graphics.clear(unpack(self.flash_color))
    else
        love.graphics.clear(0, 0, 0) -- Preto padrão
    end

    self.current_stage:draw()

    -- Exibir score e vida do boss no topo direito
    love.graphics.setColor(1, 1, 1)
    local scoreText = 'Score: ' .. tostring(self.score)
    local sw = display.WIDTH
    local fw = love.graphics.getFont():getWidth(scoreText)
    local score_x = sw - fw - 10
    love.graphics.print(scoreText, score_x, 10)

    local boss_health = self.current_stage and self.current_stage.boss_health
    if boss_health ~= nil then
        local bossText = 'Boss: ' .. tostring(boss_health)
        local boss_w = love.graphics.getFont():getWidth(bossText)
        love.graphics.print(bossText, score_x - boss_w - 16, 10)
    end

    self.player:draw()

    self:drawFPS()

    if DEBUG_MODE then
        self.world:draw()
    end
end

function game:drawFPS()
    local fps = love.timer.getFPS()
    local sh = display.HEIGHT
    local oldFont = love.graphics.getFont()
    local fpsFont = self.fpsFont
    love.graphics.setFont(fpsFont)
    local ffh = fpsFont:getHeight()
    love.graphics.setColor(1, 0, 0)
    love.graphics.print("FPS: " .. tostring(fps), 10, sh - ffh - 10)
    love.graphics.setColor(1, 1, 1)
    love.graphics.setFont(oldFont)
end

function game:leave()
    if music and music:isPlaying() then
        music:stop()
    end
    if self.player then
        self.player:stop_charge_sound()
    end
    -- Limpar callbacks de input
    input:clear_callbacks()
    -- Limpar referências para liberar memória
    self.current_stage:leave()
    if self.world then
        self.world:destroy()
    end
    self.world = nil
    self.player = nil
    self.score = 0
    self.flash_active = false
    self.flash_timer = 0
    self.flash_count = 0
    self.flash_on = false
    self.flash_color = {1, 1, 1}
end

return game
