-- Globais de propósito: input.lua e as telas consultam o tipo sem precisar de require
BUILD_TYPES = {
    PC = 'pc',
    PORTABLE = 'portable',
    SWITCH = 'switch',
    STEAMDECK = 'steamdeck',
    ANDROID = 'android'
}

-- Troque por um valor de BUILD_TYPES (ex.: BUILD_TYPES.PORTABLE) para ignorar a detecção automática
local FORCED_BUILD_TYPE = nil

local STEAMDECK_PRODUCT_NAMES = {
    Jupiter = true, -- Steam Deck LCD
    Galileo = true -- Steam Deck OLED
}

local function read_first_line(path)
    local file = io.open(path, 'r')
    if not file then return nil end

    local line = file:read('*l')
    file:close()
    return line
end

local function is_steamdeck()
    -- A Steam define SteamDeck=1 no modo jogo; o DMI cobre o modo desktop
    if os.getenv('SteamDeck') == '1' then return true end

    local product_name = read_first_line('/sys/devices/virtual/dmi/id/product_name')
    return product_name ~= nil and STEAMDECK_PRODUCT_NAMES[product_name] == true
end

local function is_arm()
    local arch = jit and jit.arch
    if not arch then
        -- Sem LuaJIT não há jit.arch; io.popen pode não existir em toda plataforma
        local ok, handle = pcall(io.popen, 'uname -m')
        if ok and handle then
            arch = handle:read('*l')
            handle:close()
        end
    end

    arch = (arch or ''):lower()
    return arch:find('arm', 1, true) ~= nil or arch:find('aarch64', 1, true) ~= nil
end

local function detect()
    local os_name = love.system.getOS()

    if os_name == 'NX' then
        return BUILD_TYPES.SWITCH
    end

    if os_name == 'Android' then
        return BUILD_TYPES.ANDROID
    end

    if os_name == 'Linux' then
        if is_steamdeck() then
            return BUILD_TYPES.STEAMDECK
        end
        -- Portáteis como o R36S rodam Linux em ARM; sem isso cairiam em pc
        if is_arm() then
            return BUILD_TYPES.PORTABLE
        end
        return BUILD_TYPES.PC
    end

    if os_name == 'Windows' or os_name == 'OS X' then
        return BUILD_TYPES.PC
    end

    return BUILD_TYPES.PORTABLE
end

BUILD_TYPE = FORCED_BUILD_TYPE or detect()

return BUILD_TYPE
