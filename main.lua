if os.getenv("LOCAL_LUA_DEBUGGER_VSCODE") then
    require("lldebugger").start()
end

-- Antes dos estados: declara os globais BUILD_TYPE e BUILD_TYPES que eles consultam
require('build_type')

local display = require('display')
local Gamestate = require 'libs.hump.gamestate'
local credits = require('credits')
local options = require('options')
local input = require('input')
local game = require('game')
local menu = require('menu')

-- Sistema de rastreamento de inputs
local input_history = {}
local max_inputs = 10

-- Função para adicionar input ao histórico
local function addInput(entry)
    table.insert(input_history, 1, entry)
    if #input_history > max_inputs then
        table.remove(input_history, max_inputs + 1)
    end
end

-- Função para exibir histórico de inputs
local function drawInputHistory()
    if #input_history > 0 then
        love.graphics.setColor(1, 1, 1, 0.7)
        local y = display.HEIGHT - 20
        local text = "Inputs: "
        for i, entry in ipairs(input_history) do
            if i > 1 then
                text = text .. ", "
            end
            text = text .. entry
        end
        love.graphics.print(text, 10, y)
        love.graphics.setColor(1, 1, 1, 1)
    end
end

-- Register the options, credits, game, and menu states
Gamestate.registerState('options', options)
Gamestate.registerState('credits', credits)
Gamestate.registerState('game', game)
Gamestate.registerState('menu', menu)

local gp = {
    button = nil,
    pressed = false,
    vibrating = false
}

function love.load()
    options:load()
    love.audio.setVolume(options.master_volume)
    display.init(options.display_mode)
    Gamestate.registerEvents()
    -- registerEvents chama o draw original e depois o estado; o canvas precisa
    -- envolver os dois para o letterbox valer no frame inteiro
    local chained_draw = love.draw
    love.draw = function()
        display.begin_frame()
        chained_draw()
        display.end_frame()
    end
    Gamestate.switch(menu)
end

function love.resize()
    display.resize()
end

function love.draw()
    Gamestate.draw()
    input:draw_overlay()
    drawInputHistory()
    local joystick_print_index = 100
    if love.joystick.getJoystickCount() > 0 then
        for i = 1, love.joystick.getJoystickCount() do
            local joystick = love.joystick.getJoysticks()[i]
            local info = joystick:getName()
                .. " - Gamepad: " .. tostring(joystick:isGamepad())
                .. " - A/B/H: " .. joystick:getAxisCount() .. "/" .. joystick:getButtonCount() .. "/" .. joystick:getHatCount()
                .. " - Vibration: " .. tostring(joystick:isVibrationSupported())
            love.graphics.print(info, 10, joystick_print_index)
            joystick_print_index = joystick_print_index + 20
            local axes_text = "Axes:"
            for axis = 1, joystick:getAxisCount() do
                axes_text = axes_text .. string.format(" %d=%.2f", axis, joystick:getAxis(axis))
            end
            love.graphics.print(axes_text, 10, joystick_print_index)
            joystick_print_index = joystick_print_index + 20
            if joystick:isGamepad() then
                local rx_t, rx_i = joystick:getGamepadMapping('rightx')
                local ry_t, ry_i = joystick:getGamepadMapping('righty')
                local map_text = "Map RX/RY: " .. tostring(rx_t) .. ":" .. tostring(rx_i)
                    .. " / " .. tostring(ry_t) .. ":" .. tostring(ry_i)
                love.graphics.print(map_text, 10, joystick_print_index)
                joystick_print_index = joystick_print_index + 20
            end
        end
        love.graphics.print("pressed: " .. (gp.button or "none"), 10, 60)
    else
        love.graphics.print("No joysticks found", 10, 50)
    end
end

function love.keypressed(key)
    addInput(key)
    input:keypressed(key)
end

function love.keyreleased(key)
    input:keyreleased(key)
end

function love.joystickpressed(joystick, button)
    addInput('joystick '..button)
    input:joystickpressed(joystick, button)

    gp.button = button
    gp.pressed = true
end

function love.joystickreleased(joystick, button)
    addInput('joystick released '..button)
    input:joystickreleased(joystick, button)

    gp.button = button
    gp.pressed = false
end

function love.gamepadpressed(joystick, button)
    addInput('gamepad '..button)
    input:gamepadpressed(joystick, button)
end

function love.gamepadreleased(joystick, button)
    addInput('gamepad released '..button)
    input:gamepadreleased(joystick, button)
end

function love.mousepressed(x, y, button, istouch)
    addInput('mouse '..button)
    input:mousepressed(x, y, button, istouch)
end

function love.mousereleased(x, y, button, istouch)
    input:mousereleased(x, y, button, istouch)
end

function love.touchpressed(id, x, y)
    addInput('touch')
    local game_x, game_y = display.to_game(x, y)
    input:touchpressed(id, game_x, game_y)
end

function love.touchmoved(id, x, y)
    local game_x, game_y = display.to_game(x, y)
    input:touchmoved(id, game_x, game_y)
end

function love.touchreleased(id)
    input:touchreleased(id)
end

function love.quit()
    options:save()
end



DEBUG_MODE = false