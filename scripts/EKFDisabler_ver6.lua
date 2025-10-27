local UPDATE_TICK_MS = 300

---@class EKFDisabler
---@field _ahrsGPSMinSatsParam Parameter_ud #AHRS_GPS_MINSATS
---@field _disableAllParam Parameter_ud #SCR_USER6
---@field _gpsPrimary integer?
---@field _isDisabled boolean
---@field _enableDelayCounter integer
---@field _initialGPSBaroDiff number?
local EKFDisabler = 
{
    ENABLE_DELAY_COUNT = 37, -- 37*300ms = 11.1s delay
    MAX_ALTITUDE_DIFF = 17, -- in meters
    EKF_SOURCE_SET_WITH_GPS = 0,
    EKF_SOURCE_SET_NO_GPS = 1,
    MODE_AUTO = 10,
    MIN_BARO_HEIGHT = 11,
    DISABLE_ALL_PARAM = "SCR_USER6",
    ADDITIONAL_BARO_DIFF_PARAM = "SCR_USER5",
    _isDisabled = false,
    _enableDelayCounter = 0
}

function EKFDisabler:tryToGetInitialGPSBaroDiff()
    if self._initialGPSBaroDiff ~= nil then
        return
    end
    if not arming:is_armed() then
        return
    end
    local mode = vehicle:get_mode()
    if mode ~= self.MODE_AUTO then
        return
    end
    local baroAltitude = baro:get_altitude()
    if baroAltitude < self.MIN_BARO_HEIGHT then
        return
    end
    self._initialGPSBaroDiff = self:getBaroGPSDiff()
    gcs:send_text(6, "[EKFDisabler] initial diff: "..self._initialGPSBaroDiff)
end

---@return number
function EKFDisabler:getBaroGPSDiff()
    local gpsLocation = gps:location(self._gpsPrimary)
    local baroHeight = baro:get_altitude()
    local gpsAltInMeters = gpsLocation:alt() * 0.01
    return (gpsAltInMeters - baroHeight)
end

---@return string?
function EKFDisabler:getDisableReason()
    local curNumStats = gps:num_sats(self._gpsPrimary)
    local gpsMinSats = math.floor(self._ahrsGPSMinSatsParam:get() or 0)
    if curNumStats < gpsMinSats then
        return "sats"
    end

    self:tryToGetInitialGPSBaroDiff()
    if self._initialGPSBaroDiff == nil then
        return nil
    end

    local currentDiff = self:getBaroGPSDiff()

    --[[
    if not self._logCounter then
        self._logCounter = 0
    end
    self._logCounter = self._logCounter + 1
    if self._logCounter >= self.ENABLE_DELAY_COUNT * 2 then
        self._logCounter = 0
        gcs:send_text(6, string.format("[EKFDisabler] d: %.1f init d: %.1f", currentDiff, self._initialGPSBaroDiff))
    end
    --]]--

    local resultDiff = math.abs(currentDiff - self._initialGPSBaroDiff)
    local addBaroDiff = self:getAddBaroDiff()
    if resultDiff > (self.MAX_ALTITUDE_DIFF + addBaroDiff) then
        return "spoof"
    end
    return nil
end

function EKFDisabler:switchToGPS()
    self._isDisabled = false
    ahrs:set_posvelyaw_source_set(self.EKF_SOURCE_SET_WITH_GPS)
    self._enableDelayCounter = 0
    gcs:send_text(6, "[EKFDisabler] switch to GPS")
end

---@return integer
function EKFDisabler:getAddBaroDiff()
    return math.floor(self._additionalBaroDiffParam:get() or 0)
end

function EKFDisabler:Init()
    self._ahrsGPSMinSatsParam = Parameter("AHRS_GPS_MINSATS")
    self._disableAllParam = Parameter(self.DISABLE_ALL_PARAM)
    ahrs:set_posvelyaw_source_set(self.EKF_SOURCE_SET_WITH_GPS)
    gcs:send_text(6, "[EKFDisabler] ver 0.0.6")
    
    self._additionalBaroDiffParam = Parameter(self.ADDITIONAL_BARO_DIFF_PARAM)
    gcs:send_text(6, "[EKFDisabler] add baro diff: "..self:getAddBaroDiff())
end

function EKFDisabler:Update()
    if self._disableAllParam:get() > 0 then
        if self._isDisabled then
            self:switchToGPS()
        end
        return
    end

    local numSensors = gps:num_sensors()
    self._gpsPrimary = gps:primary_sensor()
    if numSensors <= self._gpsPrimary then
        return
    end
    local disableReason = self:getDisableReason()
    local needToDisable = disableReason ~= nil
    
    if needToDisable == self._isDisabled then
        if self._enableDelayCounter > 0 then
            self._enableDelayCounter = 0
            if needToDisable then
                gcs:send_text(6, "[EKFDisabler] switch to NO_GPS: "..disableReason)
            end
        end
        return
    end

    if needToDisable then
        self._isDisabled = true
        ahrs:set_posvelyaw_source_set(self.EKF_SOURCE_SET_NO_GPS)
        self._enableDelayCounter = 0
        gcs:send_text(6, "[EKFDisabler] switch to NO_GPS: "..disableReason)
        return
    end

    if self._enableDelayCounter == 0 then
        gcs:send_text(6, "[EKFDisabler] switch to GPS delay")
    end
    self._enableDelayCounter = self._enableDelayCounter + 1
    if self._enableDelayCounter < self.ENABLE_DELAY_COUNT then
        return
    end

    self:switchToGPS()
end

local function Update()
    EKFDisabler:Update()
    return Update, UPDATE_TICK_MS
end

local function Init()
    EKFDisabler:Init()
    return Update, UPDATE_TICK_MS
end

if _G and _G["IS_UNITTEST"] then
    return EKFDisabler
else
    return Init, UPDATE_TICK_MS * 3
end