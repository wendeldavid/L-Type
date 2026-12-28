function love.conf(t)
    t.identity = 'L-Type'
    t.window.title = 'L-Type'
    t.window.width = 640
    t.window.height = 480
    -- No Android, resizable permite girar entre retrato e paisagem
    t.window.resizable = false
    -- Evita que o acelerômetro do celular apareça como joystick em love.joystick.getJoysticks()
    t.accelerometerjoystick = false
end
