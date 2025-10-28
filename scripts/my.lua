local log_file = io.open("logs/lua_console.txt", "a")
local update_time_ms = 1000

function log(msg)
    if log_file then
        log_file:write(string.format("[%d] %s\n", millis():toint(), tostring(msg)))
        log_file:flush()
    end
end

local function deg(x)
    return x * 1.0e-7
end

function get_distance_and_side(lat, lon, lat1, lon1, lat2, lon2)
    local K = 111320
    local x1, y1 = lon1, lat1
    local x2, y2 = lon2, lat2
    local x, y = lon, lat

    local num = ((x2 - x1)*(y1 - y) - (y2 - y1)*(x1 - x))
    local den = math.sqrt((x2 - x1)^2 + (y2 - y1)^2)
    if den == 0 then return 0, 0 end
    local d = math.abs(num) / den * K

    local side = 0
    if num > 0 then side = 1 elseif num < 0 then side = -1 end

    return d, side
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

    local d, side = get_distance_and_side(
        deg(loc:lat()), deg(loc:lng()),
        deg(wp1:x()), deg(wp1:y()),
        deg(wp2:x()), deg(wp2:y())
    )

    local side_str = "на лінії"
    if side < 0 then side_str = "ліворуч від маршруту" end
    if side > 0 then side_str = "праворуч від маршруту" end


-- Speed start
local vel = ahrs:get_velocity_NED()
local speed, v_speed = 0, 0
if vel then
    speed = math.sqrt(vel:x()^2 + vel:y()^2)  -- горизонтальна
    v_speed = -vel:z()                        -- вертикальна, + вгору
end

-- Airspeed
local airspeed = ahrs:airspeed_estimate() or 0

local vertical_str = ""
if v_speed > 0.1 then vertical_str = "⬆️  " .. string.format("%.1f", v_speed)
elseif v_speed < -0.1 then vertical_str = "⬇️  " .. string.format("%.1f", -v_speed)
else vertical_str = "→0" end

log(string.format("Відхилення: %.1f м (%s), Швидкість (AirSpeed): %.1f, Швидкість (GPS Speed): %.1f, м/с %s", d, side_str, airspeed, speed, vertical_str))

    return update, update_time_ms
end

return update, update_time_ms