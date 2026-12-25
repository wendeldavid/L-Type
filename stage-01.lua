-- Stage-01 herda comportamentos de game.lua e adiciona o mapa
local sti = require("libs.Simple-Tiled-Implementation.sti.init")

local Enemy = require 'enemy'
local BossHitbox = require 'boss_hitbox'
local BossAttack = require 'boss_attack'
local display = require 'display'
local alpha_mask_code = require 'shaders.alpha_mask'

local ENDGAME_DELAY = 4

local stage = {}

function stage:enter(world, on_player_hit)
	self.map = sti("assets/stages/stg-01.lua")
    -- STI dimensiona o canvas interno pela janela; o jogo desenha sempre em 640x480
    self.map:resize(display.WIDTH, display.HEIGHT)
    self.colliders = {}

    self.map_offset = 0

    -- Calcular largura do mapa em pixels
    self.map_width_pixels = self.map.width * self.map.tilewidth
    self.screen_width = display.WIDTH
    self.stage_finished = false
    self.endgame_timer = 0
    self.endgame_ready = false

    -- Carregar imagem do planeta
    self.planet_img = love.graphics.newImage('assets/sprites/planet_1.png')

    -- Inicializar posição do planeta
    local screen_w = display.WIDTH
    self.planet_x = screen_w - 50
    self.planet_y = 240

    -- Inicializar variáveis de partículas
    self.particle_timer = 0
    self.particle_interval = 0.2
    self.particles = {}

    -- Inicializar variáveis de inimigos
    self.enemies = {}
    self.enemy_projectiles = {}
    self.max_enemies = 5
    self.spawn_points = {} -- Pontos de spawn definidos no mapa

    for _, obj in ipairs(self.map.layers["terrain_layer"].objects) do
        if obj.type == "Terrain" then
            if obj.shape == "polygon" then
                local vertices = {}
                for _, vertex in ipairs(obj.polygon) do
                    table.insert(vertices, vertex.x)
                    table.insert(vertices, vertex.y)
                end
                local collider = world:newPolygonCollider(vertices)
                collider:setType("static")
                collider:setCollisionClass(obj.type)
                collider:setUserData({collision_class = obj.type})
                table.insert(self.colliders, collider)
            end
            if obj.shape == "rectangle" then
                local collider = world:newRectangleCollider(obj.x, obj.y, obj.width, obj.height)
                collider:setType("static")
                collider:setCollisionClass(obj.type)
                collider:setUserData({collision_class = obj.type})
                table.insert(self.colliders, collider)
            end
        end
        if obj.type == "enemy_spawn" then
            -- Coletar pontos de spawn do mapa com flag para rastrear se já foi usado
            table.insert(self.spawn_points, {x = obj.x, y = obj.y, spawned = false})
        end
    end

    self:load_boss(world, on_player_hit)
end

function stage:load_boss(world, on_player_hit)
    local files = love.filesystem.getDirectoryItems("assets/boss")
    local images = {}
    for _, name in ipairs(files) do
        local base = name:match("^(.+)%.[jJ][pP][eE]?[gG]$")
        if base and not base:match("_mask$") then
            table.insert(images, {
                color = "assets/boss/" .. name,
                mask = "assets/boss/" .. base .. "_mask.png"
            })
        end
    end
    if #images == 0 then return end

    local chosen = images[math.random(#images)]
    self.boss_image_path = chosen.color
    self.boss_img = love.graphics.newImage(chosen.color)

    local mask_data = love.image.newImageData(chosen.mask)
    self.boss_mask = love.graphics.newImage(mask_data)
    self.boss_shader = love.graphics.newShader(alpha_mask_code)
    self.boss_shader:send('mask', self.boss_mask)

    local map_height = self.map.height * self.map.tileheight
    local anchor_x = nil
    for _, obj in ipairs(self.map.layers["terrain_layer"].objects) do
        if obj.type == "Terrain" and obj.shape == "rectangle" and obj.height >= map_height * 0.8 then
            if not anchor_x or obj.x > anchor_x then
                anchor_x = obj.x
            end
        end
    end
    if not anchor_x then
        mask_data:release()
        return
    end

    local image_height = self.boss_img:getHeight()
    local image_width = self.boss_img:getWidth()
    self.boss_scale = 1
    if image_height > map_height then
        self.boss_scale = map_height / image_height
    end
    local drawn_width = image_width * self.boss_scale
    local drawn_height = image_height * self.boss_scale
    self.boss_x = anchor_x - drawn_width
    self.boss_y = 0
    self.boss_w = drawn_width
    self.boss_h = drawn_height
    self.boss_health = 300
    self.boss_defeated = false

    if not world then
        mask_data:release()
        return
    end

    self.boss_user_data = {
        collision_class = 'Boss',
        health = self.boss_health,
        defeated = false,
        stage = self
    }
    self.boss_colliders = BossHitbox.build(
        world,
        mask_data,
        self.boss_x,
        self.boss_y,
        self.boss_scale,
        self.boss_user_data
    )
    mask_data:release()

    self.boss_attack = BossAttack:new(world, self.boss_colliders, on_player_hit)
end

-- Os sons do ataque do boss são sincronizados com o tempo de jogo, então param junto com ele
function stage:pause()
    if self.boss_attack then
        self.boss_attack:pause()
    end
end

function stage:resume()
    if self.boss_attack then
        self.boss_attack:resume()
    end
end

function stage:update(dt, player, world)
	if self.map then self.map:update(dt) end

	-- Verificar se o estágio chegou ao fim
	-- O estágio termina quando todo o mapa já passou pela tela
	-- map_offset negativo = mapa rolando para a esquerda
	-- Quando -map_offset >= (largura_do_mapa - largura_da_tela), o estágio terminou
	local max_offset = -(self.map_width_pixels - self.screen_width)
	if not self.stage_finished and self.map_offset <= max_offset then
		self.stage_finished = true
		self.map_offset = max_offset -- Garantir que não passe do limite
	end

	if self.stage_finished and not self.endgame_ready then
		self.endgame_timer = self.endgame_timer + dt
		if self.endgame_timer >= ENDGAME_DELAY then
			self.endgame_ready = true
		end
	end

	-- Move o mapa da direita para a esquerda apenas se o estágio não terminou
	if not self.stage_finished then
		self.map_offset = self.map_offset - (dt * 10) -- velocidade 10px/s
	end

    -- Atualizar posição do planeta (mais devagar)
    if not self.stage_finished then
        self.planet_x = self.planet_x - dt * 2 -- velocidade de 2px/s para a esquerda
    end

    -- Atualizar partículas
    self.particle_timer = self.particle_timer + dt
    if self.particle_timer >= self.particle_interval then
        self.particle_timer = 0
        local particle = {
            x = 640,
            y = math.random(0, 480),
            size = math.random(1, 3),
            speed = math.random(30, 60)
        }
        table.insert(self.particles, particle)
    end

    for particle_idx = #self.particles, 1, -1 do
        local p = self.particles[particle_idx]
        p.x = p.x - p.speed * dt
        if p.x + p.size < 0 then
            table.remove(self.particles, particle_idx)
        end
    end

    -- Mover colliders apenas se o estágio não terminou
    if not self.stage_finished then
        for _, collider in ipairs(self.colliders) do
            local x, y = collider:getPosition()
            collider:setPosition(x - (dt * 10), y)
        end
    end

    if self.boss_colliders then
        local boss_ud = self.boss_user_data
        if boss_ud and boss_ud.defeated then
            self.boss_defeated = true
            self.boss_health = 0
            for _, piece in ipairs(self.boss_colliders) do
                if piece.collider and not piece.collider:isDestroyed() then
                    piece.collider:destroy()
                end
            end
            self.boss_colliders = nil
            if self.boss_attack then
                self.boss_attack:stop()
                self.boss_attack = nil
            end
        else
            local origin_x = self.boss_x + self.map_offset
            for _, piece in ipairs(self.boss_colliders) do
                if piece.collider and not piece.collider:isDestroyed() then
                    piece.collider:setPosition(origin_x + piece.local_cx, self.boss_y + piece.local_cy)
                end
            end
            if boss_ud then
                self.boss_health = boss_ud.health
            end
            if self.boss_attack then
                self.boss_attack:update(dt, origin_x, self.boss_y, player, self.enemy_projectiles)
            end
        end
    end

    -- Atualizar inimigos
    if player then
        local enemy_idx = 1
        while enemy_idx <= #self.enemies do
            local enemy = self.enemies[enemy_idx]
            if enemy.collider and not enemy.collider:isDestroyed() then
                local enemy_ud = enemy.collider:getUserData()
                if enemy_ud and enemy_ud._to_destroy then
                    enemy.collider:destroy()
                end
            end
            if not enemy.collider or enemy.collider:isDestroyed() then
                table.remove(self.enemies, enemy_idx)
            else
                enemy.shoot_timer = (enemy.shoot_timer or 0) + dt
                -- Apenas mover o inimigo, não atualizar projéteis aqui
                enemy.collider:setX(enemy.collider:getX() - enemy.speed * dt)
                if enemy.shoot_timer >= 2 then
                    enemy.shoot_timer = 0
                    local projectile = enemy:shootAtPlayer(player)
                    table.insert(self.enemy_projectiles, projectile)
                end
                enemy_idx = enemy_idx + 1
            end
        end

        -- Atualizar todos os projéteis inimigos independentemente do inimigo estar vivo
        for projectile_idx = #self.enemy_projectiles, 1, -1 do
            local proj = self.enemy_projectiles[projectile_idx]
            if proj.collider and not proj.collider:isDestroyed() then
                -- Verificar se o projétil foi marcado para destruição
                local ud = proj.collider:getUserData()
                if ud and ud._to_destroy then
                    proj.collider:destroy()
                    table.remove(self.enemy_projectiles, projectile_idx)
                else
                    proj:update(dt)
                    -- projectile out of screen
                    if proj.collider:getX() < 0 or proj.collider:getX() > 640 or proj.collider:getY() < 0 or proj.collider:getY() > 480 then
                        proj.collider:destroy()
                        table.remove(self.enemy_projectiles, projectile_idx)
                    end
                end
            else
                table.remove(self.enemy_projectiles, projectile_idx)
            end
        end

        -- Spawn de enemies quando pontos de inimigos aparecem na tela
        if not self.stage_finished and #self.enemies < self.max_enemies then
            -- Verificar cada ponto de spawn para ver se entrou na área visível
            for _, spawn_point in ipairs(self.spawn_points) do
                if not spawn_point.spawned then
                    -- Calcular posição do ponto na tela considerando o scroll do mapa
                    -- map_offset negativo = mapa rolando para a esquerda
                    -- Quando map_offset = -100, o que estava em x=100 no mapa agora está em x=0 na tela
                    -- Então: posição_na_tela = posição_no_mapa + map_offset
                    local screen_x = spawn_point.x + self.map_offset

                    -- Verificar se o ponto está prestes a entrar na tela ou já está visível
                    -- Spawnar quando o ponto está próximo do lado direito da tela
                    -- Como o mapa rola da direita para a esquerda, queremos spawnar quando o ponto
                    -- está prestes a aparecer pela direita (screen_x próximo de screen_width)
                    local spawn_trigger_x = self.screen_width + 50 -- Spawnar quando ponto está 50px à direita da tela
                    if screen_x <= spawn_trigger_x and screen_x >= self.screen_width - 200 then
                        -- Marcar ponto como usado e spawnar inimigo
                        spawn_point.spawned = true
                        -- Spawnar na posição Y do ponto, do lado direito da tela
                        local spawn_x = self.screen_width - 40 -- Lado direito da tela (com margem)
                        local spawn_y = spawn_point.y
                        table.insert(self.enemies, Enemy:new(world, spawn_x, spawn_y))

                        -- Parar após spawnar um inimigo por frame para evitar múltiplos spawns
                        break
                    end
                end
            end
        end
    end
end

function stage:draw()
    -- Desenhar planeta atrás do mapa, do boss e da nave
    if self.planet_img and self.planet_x and self.planet_y then
        local pw, ph = self.planet_img:getWidth(), self.planet_img:getHeight()
        local px, py = self.planet_x, self.planet_y
        local max_w = 128
        local scale = max_w / pw
        love.graphics.setColor(1,1,1,0.8)
        love.graphics.draw(self.planet_img, px, py, 0, scale, scale, pw/2, ph/2)
        love.graphics.setColor(1,1,1,1)
    end

    -- Partículas maiores na frente do planeta e atrás do cenário
    love.graphics.setColor(1, 1, 1)
    for _, p in ipairs(self.particles) do
        if p.size > 2 then
            love.graphics.circle('fill', p.x, p.y, p.size)
        end
    end

    -- Desenhar o mapa com offset
    self.map:draw(self.map_offset, 0)

    if self.boss_img and self.boss_x and not self.boss_defeated then
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.setShader(self.boss_shader)
        love.graphics.draw(
            self.boss_img,
            self.boss_x + self.map_offset,
            self.boss_y,
            0,
            self.boss_scale,
            self.boss_scale
        )
        love.graphics.setShader()
    end

    -- Desenhar inimigos
    for _, e in ipairs(self.enemies) do
        e:draw()
    end

    -- Desenhar projéteis inimigos
    for _, proj in ipairs(self.enemy_projectiles) do
        if proj.collider and not proj.collider:isDestroyed() then
            proj:draw()
        end
    end

    if self.boss_attack then
        self.boss_attack:draw()
    end

    -- Partículas menores por cima do cenário, do boss e dos inimigos
    love.graphics.setColor(1, 1, 1)
    for _, p in ipairs(self.particles) do
        if p.size <= 2 then
            love.graphics.circle('fill', p.x, p.y, p.size)
        end
    end

    love.graphics.push()
    love.graphics.translate(self.map_offset, 0)
    love.graphics.pop()
end

local function destroy_collider(collider)
    if collider and not collider:isDestroyed() then
        collider:destroy()
    end
end

function stage:leave()
    -- Liberar texturas e shader imediatamente: o GC do Lua não enxerga a memória da GPU
    for _, key in ipairs({'planet_img', 'boss_img', 'boss_mask', 'boss_shader'}) do
        if self[key] then
            self[key]:release()
            self[key] = nil
        end
    end

    if self.boss_attack then
        self.boss_attack:stop()
        self.boss_attack = nil
    end

    for _, collider in ipairs(self.colliders or {}) do
        destroy_collider(collider)
    end
    for _, piece in ipairs(self.boss_colliders or {}) do
        destroy_collider(piece.collider)
    end
    for _, enemy in ipairs(self.enemies or {}) do
        destroy_collider(enemy.collider)
    end
    for _, proj in ipairs(self.enemy_projectiles or {}) do
        destroy_collider(proj.collider)
    end

    self.colliders = {}
    self.boss_colliders = nil
    self.boss_user_data = nil
    self.enemies = {}
    self.enemy_projectiles = {}
    self.particles = {}
    self.spawn_points = {}
    self.map = nil
    self.stage_finished = false
    self.endgame_timer = 0
    self.endgame_ready = false
end

return stage
