local Gamestate = require 'libs.hump.gamestate'
local input = require 'input'
local display = require 'display'

local options = {
    master_volume = 0.8,
    music_volume = 1.0,
    sfx_volume = 1.0,
    selected = 1,
    menu_items = {}
}

local font = love.graphics.newFont('assets/fonts/starkwalker_classic/StarkwalkerClassic.otf', 32)
local font_controls = love.graphics.newFont(14)
-- Starkwalker PERSONAL troca dígitos por marca d'água; o percentual precisa de uma fonte com números
local font_volume = love.graphics.newFont(18)
local VOLUME_STEP = 0.01
local VOLUME_HOLD_DELAY = 0.30
local VOLUME_HOLD_INTERVAL = 0.04
local MENU_Y = 204
local MENU_SPACING = 42
local MENU_LEFT = 40
local MENU_RIGHT = 600
local SLIDER_W = 150
local SLIDER_H = 8
local HANDLE_RADIUS = 7
local PERCENT_W = 52
local SLIDER_X = MENU_RIGHT - PERCENT_W - 12 - SLIDER_W

local function display_item_label()
    return 'Modo de tela: ' .. display.get_mode_label()
end

function options:adjust_volume(key, delta)
    self[key] = math.max(0, math.min(1, (self[key] or 0) + delta))
    if key == 'master_volume' then
        love.audio.setVolume(self.master_volume)
    end
end

function options:adjust_selected_volume(delta)
    local item = self:selected_item()
    if not item or item.type ~= 'slider' then
        return
    end
    self:adjust_volume(item.key, delta)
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
        self:adjust_selected_volume(dir * VOLUME_STEP)
        self.volume_hold_timer = self.volume_hold_timer + VOLUME_HOLD_INTERVAL
    end
end

function options:build_menu_items()
    local items = {}
    if display.supports_window_modes() then
        table.insert(items, {label = display_item_label(), type = 'display'})
    end
    table.insert(items, {label = 'Master Volume', type = 'slider', key = 'master_volume'})
    table.insert(items, {label = 'FX Volume', type = 'slider', key = 'sfx_volume'})
    table.insert(items, {label = 'Music Volume', type = 'slider', key = 'music_volume'})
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
    local row_h = font:getHeight()
    for i, item in ipairs(self.menu_items) do
        local item_y = MENU_Y + (i-1) * MENU_SPACING
        if self.selected == i then
            love.graphics.setColor(1, 0.8, 0.2)
        else
            love.graphics.setColor(1,1,1)
        end
        love.graphics.printf(item.label, MENU_LEFT, item_y, MENU_RIGHT - MENU_LEFT, 'left')
        if item.type == 'slider' then
            self:drawVolumeSlider(item, item_y, row_h, self.selected == i)
            love.graphics.setFont(font)
        end
    end

    love.graphics.setFont(previous_font)
end

function options:drawVolumeSlider(item, item_y, row_h, selected)
    local value = self[item.key] or 0
    local slider_y = item_y + (row_h - SLIDER_H) / 2
    local handle_x = SLIDER_X + value * SLIDER_W
    local handle_y = slider_y + SLIDER_H / 2

    love.graphics.setColor(0.1, 0.8, 0.8)
    love.graphics.rectangle('fill', SLIDER_X, slider_y, SLIDER_W, SLIDER_H, 4, 4)
    love.graphics.setColor(1, 0.8, 0.1)
    love.graphics.circle('fill', handle_x, handle_y, HANDLE_RADIUS)

    if selected then
        love.graphics.setColor(1, 0.8, 0.2, 0.6)
        love.graphics.circle('line', handle_x, handle_y, HANDLE_RADIUS + 3)
    end

    love.graphics.setColor(1, 1, 1)
    love.graphics.setFont(font_volume)
    local percent = math.floor(value * 100 + 0.5)
    local percent_y = item_y + (row_h - font_volume:getHeight()) / 2
    love.graphics.printf(string.format('%d%%', percent), MENU_RIGHT - PERCENT_W, percent_y, PERCENT_W, 'right')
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
            self:adjust_selected_volume(-VOLUME_STEP)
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
            self:adjust_selected_volume(VOLUME_STEP)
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
