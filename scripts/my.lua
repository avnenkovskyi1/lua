local log_file = io.open("logs/lua_console.txt", "a")
local update_time_ms = 1000 -- період оновлення (мс)

function log(msg)
    if log_file then
        log_file:write(string.format("[%d] %s\n", millis():toint(), tostring(msg)))
        log_file:flush()
    end
end

local function deg(x)
    return x * 1.0e-7
end

function get_distance_from_line(lat, lon, lat1, lon1, lat2, lon2)
    local K = 111320 -- градус у метри
    local x1, y1 = lon1, lat1
    local x2, y2 = lon2, lat2
    local x, y   = lon, lat

    local num = math.abs((x2 - x1)*(y1 - y) - (y2 - y1)*(x1 - x))
    local den = math.sqrt((x2 - x1)^2 + (y2 - y1)^2)
    if den == 0 then return 0 end
    local d = num / den * K
    return d
end

function update()
    local loc = ahrs:get_location()
    if not loc then
        return update, update_time_ms
    end

    local idx = mission:get_current_nav_index()
    if idx < 1 then
        return update, update_time_ms
    end

    local wp1 = mission:get_item(idx - 1)
    local wp2 = mission:get_item(idx)

    if not wp1 or not wp2 then
        return update, update_time_ms
    end

    local d = get_distance_from_line(
        deg(loc:lat()), deg(loc:lng()),
        deg(wp1:x()), deg(wp1:y()),
        deg(wp2:x()), deg(wp2:y())
    )

    log(string.format("Відхилення від лінії: %.1f м", d))

    return update, update_time_ms
end

return update, update_time_ms