local BossHitbox = {}

local SAMPLE_STEP = 8
local SOLID_ALPHA = 0.1

local function is_solid(image_data, x, y)
    local _, _, _, a = image_data:getPixel(x, y)
    return a > SOLID_ALPHA
end

local function row_runs(row_mask, column_count)
    local runs = {}
    local run_start = nil
    for col = 0, column_count - 1 do
        if row_mask[col] then
            if not run_start then
                run_start = col
            end
        elseif run_start then
            table.insert(runs, {run_start, col - 1})
            run_start = nil
        end
    end
    if run_start then
        table.insert(runs, {run_start, column_count - 1})
    end
    return runs
end

local function build_rectangles(image_data)
    local width = image_data:getWidth()
    local height = image_data:getHeight()
    local column_count = math.ceil(width / SAMPLE_STEP)
    local row_count = math.ceil(height / SAMPLE_STEP)
    local rectangles = {}
    local active = {}

    for row = 0, row_count - 1 do
        local sample_y = math.min(row * SAMPLE_STEP, height - 1)
        local row_mask = {}
        for col = 0, column_count - 1 do
            local sample_x = math.min(col * SAMPLE_STEP, width - 1)
            row_mask[col] = is_solid(image_data, sample_x, sample_y)
        end

        local used = {}
        for _, run in ipairs(row_runs(row_mask, column_count)) do
            local key = run[1] .. '-' .. run[2]
            used[key] = true
            local rect = active[key]
            if rect then
                rect.row_end = row
            else
                active[key] = {
                    col_start = run[1],
                    col_end = run[2],
                    row_start = row,
                    row_end = row
                }
            end
        end

        local finished_keys = {}
        for key, _ in pairs(active) do
            if not used[key] then
                table.insert(finished_keys, key)
            end
        end
        for _, key in ipairs(finished_keys) do
            table.insert(rectangles, active[key])
            active[key] = nil
        end
    end

    for _, rect in pairs(active) do
        table.insert(rectangles, rect)
    end

    return rectangles, width, height
end

function BossHitbox.build(world, image_path, origin_x, origin_y, scale, user_data)
    local image_data = love.image.newImageData(image_path)
    local rectangles, width, height = build_rectangles(image_data)
    image_data:release()

    local pieces = {}
    for _, rect in ipairs(rectangles) do
        local pixel_x = rect.col_start * SAMPLE_STEP
        local pixel_y = rect.row_start * SAMPLE_STEP
        local pixel_w = math.min((rect.col_end - rect.col_start + 1) * SAMPLE_STEP, width - pixel_x)
        local pixel_h = math.min((rect.row_end - rect.row_start + 1) * SAMPLE_STEP, height - pixel_y)
        local draw_x = origin_x + pixel_x * scale
        local draw_y = origin_y + pixel_y * scale
        local draw_w = pixel_w * scale
        local draw_h = pixel_h * scale

        local collider = world:newRectangleCollider(draw_x, draw_y, draw_w, draw_h)
        collider:setType('static')
        collider:setCollisionClass('Boss')
        collider:setUserData(user_data)

        table.insert(pieces, {
            collider = collider,
            local_cx = pixel_x * scale + draw_w / 2,
            local_cy = pixel_y * scale + draw_h / 2
        })
    end

    return pieces
end

return BossHitbox
