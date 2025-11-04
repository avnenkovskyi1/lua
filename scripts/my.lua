local log_file = io.open("logs/lua_console.txt", "a")
local update_time_ms = 1000
local last_wp = -1

local interval_ms = 1000      -- перевірка кожну секунду
local tolerance_deg = 10      -- допустиме відхилення в градусах
local TOLERANCE_DEG = 10

-- константа для переведення градусів у радіани
local RAD = math.pi / 180
local DEG = 180 / math.pi

function log(msg)
    if log_file then
        log_file:write(string.format("[%d] %s\n", millis():toint(), tostring(msg)))
        log_file:flush()
    end
end

-- обчислення азимуту (bearing) між двома GPS точками
local function bearing_to(lat1, lon1, lat2, lon2)
    local dLon = (lon2 - lon1) * RAD
    lat1 = lat1 * RAD
    lat2 = lat2 * RAD

    local y = math.sin(dLon) * math.cos(lat2)
    local x = math.cos(lat1) * math.sin(lat2) - 
              math.sin(lat1) * math.cos(lat2) * math.cos(dLon)
    local brng = atan2(y, x) * DEG
    if brng < 0 then brng = brng + 360 end
    return brng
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

-- if d > 100 then
--     ahrs:set_posvelyaw_source_set(1)
-- end

-- Airspeed
local airspeed = ahrs:airspeed_estimate() or 0

local vertical_str = ""
if v_speed > 0.1 then vertical_str = "⬆️  " .. string.format("%.1f", v_speed)
elseif v_speed < -0.1 then vertical_str = "⬇️  " .. string.format("%.1f", -v_speed)
else vertical_str = "→0" end

local wp = mission:get_current_nav_index()

if wp ~= last_wp then
    if last_wp ~= -1 then  -- не показуємо при старті скрипта

        if last_wp == 3 then
            log("========== GPS DISABLED ==========")
            ahrs:set_posvelyaw_source_set(1)
        end
    
        log(string.format("Досягнуто waypoint #%d", last_wp))
    end
    last_wp = wp
end

-- local yaw = ahrs:get_yaw()
-- if yaw ~= nil then
--     -- yaw у [-π, π]; переводимо в градуси [0, 360)
--     local deg = math.deg(yaw)
--     if deg < 0 then
--         deg = deg + 360
--     end

--     log(string.format("Heading: %.1f°", deg))
-- else
--     log("Heading: немає даних (ahrs:get_yaw() = nil)")
-- end



-- ==========================================



-- is_waypoint_diration()

is_waypoint_diration_v2()

log(string.format("Відхилення: %.1f м (%s), Швидкість (AirSpeed): %.1f, Швидкість (GPS Speed): %.1f, м/с %s", d, side_str, airspeed, speed, vertical_str))

    return update, update_time_ms
end



function angle_diff(a, b)
    local d = math.abs(a - b) % 360
    return d > 180 and 360 - d or d
end

-- function atan2(y, x)
--     if x > 0 then
--         return math.atan(y / x)
--     elseif x < 0 and y >= 0 then
--         return math.atan(y / x) + math.pi
--     elseif x < 0 and y < 0 then
--         return math.atan(y / x) - math.pi
--     elseif x == 0 and y > 0 then
--         return math.pi / 2
--     elseif x == 0 and y < 0 then
--         return -math.pi / 2
--     else
--         return 0
--     end
-- end

function bearing_to(target, origin)
    local lat1 = math.rad(origin:lat())
    local lon1 = math.rad(origin:lng())
    local lat2 = math.rad(target:lat())
    local lon2 = math.rad(target:lng())
    local dLon = lon2 - lon1

    local y = math.sin(dLon) * math.cos(lat2)
    local x = math.cos(lat1)*math.sin(lat2) - math.sin(lat1)*math.cos(lat2)*math.cos(dLon)
    local brng = math.deg(atan2(y, x))
    return (brng + 360) % 360
end

function make_location(item)
    local loc = Location()
    loc:lat(item:x())
    loc:lng(item:y())
    loc:alt(item:z())
    return loc
end

function is_waypoint_diration()
    local current_index = mission:get_current_nav_index()
    local total = mission:num_commands()

    if total < 2 or current_index == 0 then
        log("Mission not active or too short")
        return update, 1000
    end

    local next_index = current_index + 1
    if next_index >= total then
        log("No next waypoint (end of mission)")
        return update, 1000
    end

    local wp_item = mission:get_item(next_index)
    if not wp_item then
        log("Next waypoint invalid")
        return update, 1000
    end

    local wp_loc = make_location(wp_item)
    local my_loc = ahrs:get_location()
    if not my_loc then
        log("No AHRS location yet")
        return update, 1000
    end

    local heading = ahrs:get_yaw() * 57.2958  -- radians to degrees
    heading = (heading + 360) % 360

    local brg = bearing_to(wp_loc, my_loc)
    local diff = angle_diff(heading, brg)

    if diff < 100 then
        log(string.format("✅ Heading %.1f° → WP%d (%.1f°)", heading, next_index, brg))
    else
        log(string.format("Heading %.1f° vs WP%d %.1f° (Δ=%.1f°)", heading, next_index, brg, diff))
    end
end

local function atan2(y, x)
    if x > 0 then
        return math.atan(y / x)
    elseif x < 0 and y >= 0 then
        return math.atan(y / x) + math.pi
    elseif x < 0 and y < 0 then
        return math.atan(y / x) - math.pi
    elseif x == 0 and y > 0 then
        return math.pi / 2
    elseif x == 0 and y < 0 then
        return -math.pi / 2
    else
        return 0
    end
end

local function bearing_between(lat1, lon1, lat2, lon2)
    local dLon = math.rad(lon2 - lon1)
    lat1 = math.rad(lat1)
    lat2 = math.rad(lat2)

    local y = math.sin(dLon) * math.cos(lat2)
    local x = math.cos(lat1) * math.sin(lat2) -
              math.sin(lat1) * math.cos(lat2) * math.cos(dLon)
    local brng = math.deg(atan2(y, x))
    if brng < 0 then brng = brng + 360 end
    return brng
end

function is_waypoint_diration_v2 ()
    local pos = ahrs:get_position()
    if not pos then
        log("Position not available")
        return
    end

    local wp_index = mission:get_current_nav_index()
    if wp_index == nil then
        log("No active mission or waypoint index")
        return
    end

    local cmd = mission:get_item(wp_index)
    if not cmd then
        log(string.format("Cannot get WP %d", wp_index))
        return
    end

    -- Поточна позиція літака
    local lat = pos:lat() * 1.0e-7
    local lon = pos:lng() * 1.0e-7

    -- Позиція waypoint
    local wp_lat = cmd:x() * 1.0e-7
    local wp_lon = cmd:y() * 1.0e-7

    -- Heading літака
    local heading = math.deg(ahrs:get_yaw())
    if heading < 0 then heading = heading + 360 end

    -- Азимут до waypoint
    local bearing = bearing_between(lat, lon, wp_lat, wp_lon)

    -- Різниця між курсом і напрямом
    local diff = math.abs((heading - bearing + 180) % 360 - 180)

    if diff < TOLERANCE_DEG then
        log(string.format("✅ Facing WP %d: diff=%.1f° (HDG=%.1f, BRG=%.1f)", wp_index, diff, heading, bearing))
    else
        log(string.format("❌ Not facing WP %d: diff=%.1f° (HDG=%.1f, BRG=%.1f)", wp_index, diff, heading, bearing))
    end
end

return update, update_time_ms