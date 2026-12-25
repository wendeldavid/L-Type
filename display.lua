-- Garante BUILD_TYPE e BUILD_TYPES antes de decidir o modo inicial da janela
require('build_type')

local WIDTH, HEIGHT = 640, 480

local MODES = {
    {id = 'windowed', label = 'Janela'},
    {id = 'borderless', label = 'Janela sem borda'},
    {id = 'fullscreen', label = 'Tela cheia'}
}

local canvas
local scale = 1
local offset_x, offset_y = 0, 0

local display = {
    WIDTH = WIDTH,
    HEIGHT = HEIGHT,
    mode = 'windowed'
}

local function mode_index(mode_id)
    for i, mode in ipairs(MODES) do
        if mode.id == mode_id then
            return i
        end
    end
    return 1
end

local function recompute_scale()
    local win_w, win_h = love.graphics.getDimensions()
    scale = math.min(win_w / WIDTH, win_h / HEIGHT)
    offset_x = (win_w - WIDTH * scale) / 2
    offset_y = (win_h - HEIGHT * scale) / 2
end

function display.supports_window_modes()
    return BUILD_TYPE == BUILD_TYPES.PC or BUILD_TYPE == BUILD_TYPES.STEAMDECK
end

function display.is_valid_mode(mode_id)
    for _, mode in ipairs(MODES) do
        if mode.id == mode_id then
            return true
        end
    end
    return false
end

function display.get_mode_label()
    return MODES[mode_index(display.mode)].label
end

function display.apply(mode_id)
    display.mode = mode_id

    local flags = {
        resizable = false,
        vsync = true,
        centered = true
    }

    if mode_id == 'fullscreen' then
        local desktop_w, desktop_h = love.window.getDesktopDimensions()
        flags.fullscreen = true
        flags.fullscreentype = 'desktop'
        flags.borderless = false
        love.window.setMode(desktop_w, desktop_h, flags)
    elseif mode_id == 'borderless' then
        local desktop_w, desktop_h = love.window.getDesktopDimensions()
        flags.fullscreen = false
        flags.borderless = true
        love.window.setMode(desktop_w, desktop_h, flags)
    else
        display.mode = 'windowed'
        flags.fullscreen = false
        flags.borderless = false
        love.window.setMode(WIDTH, HEIGHT, flags)
    end

    love.mouse.setVisible(false)
    recompute_scale()
end

function display.cycle(delta)
    if not display.supports_window_modes() then
        return
    end

    local index = mode_index(display.mode) + (delta or 1)
    if index < 1 then
        index = #MODES
    elseif index > #MODES then
        index = 1
    end
    display.apply(MODES[index].id)
end

function display.resize()
    recompute_scale()
end

function display.init(mode_id)
    if display.supports_window_modes() then
        if display.is_valid_mode(mode_id) then
            display.apply(mode_id)
        else
            display.apply('windowed')
        end
    else
        display.apply('fullscreen')
    end

    -- Canvas depois do setMode: em alguns drivers o contexto grafico e recriado
    canvas = love.graphics.newCanvas(WIDTH, HEIGHT)
    canvas:setFilter('nearest', 'nearest')
end

function display.begin_frame()
    love.graphics.setCanvas(canvas)
    love.graphics.clear(0, 0, 0)
end

function display.end_frame()
    love.graphics.setCanvas()
    love.graphics.clear(0, 0, 0)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(canvas, offset_x, offset_y, 0, scale, scale)
end

function display.to_game(x, y)
    return (x - offset_x) / scale, (y - offset_y) / scale
end

return display
