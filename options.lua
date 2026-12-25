local Gamestate = require 'libs.hump.gamestate'
local input = require 'input'
local display = require 'display'

local options = {
    master_volume = 0.2,
    music_volume = 0.1,
    sfx_volume = 0.1,
    selected = 1,
    menu_items = {}
}

local font = love.graphics.newFont('assets/fonts/starkwalker_classic/StarkwalkerClassic.otf', 32)
local font_controls = love.graphics.newFont(14)
-- Starkwalker PERSONAL troca dígitos por marca d'água; o percentual precisa de uma fonte com números
local font_volume = love.graphics.newFont(32)
local VOLUME_STEP = 0.01
local VOLUME_HOLD_DELAY = 0.30
local VOLUME_HOLD_INTERVAL = 0.04

local function display_item_label()
    return 'Modo de tela: ' .. display.get_mode_label()
end

function options:adjust_master_volume(delta)
    self.master_volume = math.max(0, math.min(1, (self.master_volume or 0) + delta))
    love.audio.setVolume(self.master_volume)
end

function options:reset_volume_hold()
    self.volume_hold_dir = 0
    self.volume_hold_timer = 0
end

function options:update_volume_hold(dt)
    local item = self:selected_item()
    if not item or item.type ~= 'slider' then
        self:reset_volume_hold()
        return
    end

    local hold_x = input:get_nav_hold()
    local dir = 0
    if hold_x < 0 then
        dir = -1
    elseif hold_x > 0 then
        dir = 1
    end

    if dir == 0 then
        self:reset_volume_hold()
        return
    end

    -- O toque inicial já alterou o volume no callback; o hold só repete depois do atraso
    if dir ~= self.volume_hold_dir then
        self.volume_hold_dir = dir
        self.volume_hold_timer = VOLUME_HOLD_DELAY
        return
    end

    self.volume_hold_timer = self.volume_hold_timer - dt
    while self.volume_hold_timer <= 0 do
        self:adjust_master_volume(dir * VOLUME_STEP)
        self.volume_hold_timer = self.volume_hold_timer + VOLUME_HOLD_INTERVAL
    end
end

function options:build_menu_items()
    local items = {
        {label = 'Master Volume', type = 'slider'}
    }
    if display.supports_window_modes() then
        table.insert(items, {label = display_item_label(), type = 'display'})
    end
    table.insert(items, {label = 'Voltar', type = 'action'})
    self.menu_items = items
    if self.selected > #self.menu_items then
        self.selected = #self.menu_items
    end
end

function options:selected_item()
    return self.menu_items[self.selected]
end

function options:refresh_display_label()
    for _, item in ipairs(self.menu_items) do
        if item.type == 'display' then
            item.label = display_item_label()
        end
    end
end

function options:enter()
    self.selected = 1
    self:build_menu_items()
    self:reset_volume_hold()
    -- Configurar callbacks de input
    self:setup_input_callbacks()
end

function options:update(dt)
    input:update(dt)
    self:update_volume_hold(dt)
end

function options:leave()
    self:reset_volume_hold()
    -- Limpar callbacks de input
    input:clear_callbacks()
end

function options:draw()
    local previous_font = love.graphics.getFont()
    love.graphics.setFont(font)
    love.graphics.setColor(1,1,1)
    love.graphics.printf("Opções", 0, 12, 640, 'center')
    love.graphics.printf("easy mode", 0, 48, 640, 'center')

    -- Instruções dos controles do jogo (alinhamento justificado)
    local controls = input:get_control_hints()
    love.graphics.setFont(font_controls)
    love.graphics.setColor(1,1,0.7)
    love.graphics.printf("Controles:", 0, 84, 640, 'center')
    love.graphics.setColor(1,1,1)
    local x1, x2 = 50, 400
    for i, c in ipairs(controls) do
        local y = 102 + (i-1) * 16
        love.graphics.printf(c.key, x1, y, 380, 'left')
        love.graphics.printf(c.action, x2, y, 460, 'left')
    end

    love.graphics.setFont(font)
    local menu_y = 210
    for i, item in ipairs(self.menu_items) do
        if self.selected == i then
            love.graphics.setColor(1, 0.8, 0.2)
        else
            love.graphics.setColor(1,1,1)
        end
        love.graphics.printf(item.label, 0, menu_y + (i-1) * 36, 640, 'center')
    end

    self:drawVolumeSlider()
    love.graphics.setFont(previous_font)
end

function options:drawVolumeSlider()
    -- Slider de volume
    local slider_x = 120
    local slider_y = 400
    local slider_w = 400
    local slider_h = 12
    local handle_radius = 12
    local value = options.master_volume or 0
    -- Desenhar trilho
    love.graphics.setColor(0.1, 0.8, 0.8)
    love.graphics.rectangle('fill', slider_x, slider_y, slider_w, slider_h, 6, 6)
    -- Desenhar handle
    local handle_x = slider_x + value * slider_w
    love.graphics.setColor(1 ,0.8, 0.1)
    love.graphics.circle('fill', handle_x, slider_y + slider_h/2, handle_radius)

    local selected = self:selected_item()
    if selected and selected.type == 'slider' then
        love.graphics.setColor(1, 0.8, 0.2, 0.6)
        love.graphics.circle('line', handle_x, slider_y + slider_h/2, handle_radius + 4)
    end

    -- Texto do valor
    love.graphics.setColor(1,1,1)
    love.graphics.setFont(font_volume)
    local percent = math.floor(value * 100 + 0.5)
    love.graphics.printf(string.format("Volume: %d%%", percent), 0, slider_y - 36, 640, 'center')
end

-- Configurar callbacks de input
function options:setup_input_callbacks()
    -- Callback de cancelamento (voltar ao menu)
    input:set_callback('cancel', function()
        Gamestate.switch(require('menu'))
    end)

    -- Callbacks de navegação para seleção de item
    input:set_callback('navigate_up', function()
        self.selected = self.selected - 1
        if self.selected < 1 then
            self.selected = #self.menu_items
        end
    end)

    input:set_callback('navigate_down', function()
        self.selected = self.selected + 1
        if self.selected > #self.menu_items then
            self.selected = 1
        end
    end)

    input:set_callback('navigate_left', function()
        local item = self:selected_item()
        if not item then
            return
        end
        if item.type == 'slider' then
            self:adjust_master_volume(-VOLUME_STEP)
        elseif item.type == 'display' then
            display.cycle(-1)
            self:refresh_display_label()
        end
    end)

    input:set_callback('navigate_right', function()
        local item = self:selected_item()
        if not item then
            return
        end
        if item.type == 'slider' then
            self:adjust_master_volume(VOLUME_STEP)
        elseif item.type == 'display' then
            display.cycle(1)
            self:refresh_display_label()
        end
    end)

    input:set_callback('confirm', function()
        local item = self:selected_item()
        if not item then
            return
        end
        if item.type == 'action' then
            Gamestate.switch(require('menu'))
        elseif item.type == 'display' then
            display.cycle(1)
            self:refresh_display_label()
        end
    end)
end

return options
