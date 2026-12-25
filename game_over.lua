local Gamestate = require 'libs.hump.gamestate'
local input = require 'input'

local game_over = {}

local font = love.graphics.newFont('assets/fonts/starkwalker_classic/StarkwalkerClassic.otf', 32)

function game_over.enter(_)
    input:clear_callbacks()
    local to_menu = function()
        Gamestate.switch(require('menu'))
    end
    input:set_callback('confirm', to_menu)
    input:set_callback('cancel', to_menu)
    input:set_callback('pause', to_menu)
end

function game_over.update(dt)
    input:update(dt)
end

function game_over.draw()
    love.graphics.setFont(font)
    love.graphics.setColor(1, 0.2, 0.2)
    local key_name = input:get_label('confirm')
    love.graphics.printf("Fim de Jogo\nPressione '" .. key_name .. "' para voltar ao menu", 0, 480 / 2 - 20, 640, 'center')
end


function game_over.leave()
    input:clear_callbacks()
end

return game_over
