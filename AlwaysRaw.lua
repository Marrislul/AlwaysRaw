local AlwaysRaw = LibStub("AceAddon-3.0"):NewAddon("AlwaysRaw", "AceConsole-3.0", "AceEvent-3.0")
local AceConfig = LibStub("AceConfig-3.0")
local AceConfigDialog = LibStub("AceConfigDialog-3.0")
local AceDB = LibStub("AceDB-3.0")

-- Default settings
local defaults = {
    profile = {
        RawMouseEnabled = true,
        RawMouseAccelerationDisabled = true,
        PrintEnabled = true,
        CameraSpeedEnabled = false,
        CameraPitchSeparate = false,
        -- CameraYawSpeed and CameraPitchSpeed start empty and are taken from the game when the option is turned on
    },
}

-- The game's own Mouse Look Speed slider only goes from 90 to 270 (default 180) and always sets pitch to half the yaw.
local function GetCVarNumber(name)
    return tonumber(C_CVar.GetCVar(name))
end

local function CameraDisabled()
    return not AlwaysRaw.db.profile.CameraSpeedEnabled
end

-- Options table for AceConfig
local options = {
    name = "AlwaysRaw",
    handler = AlwaysRaw,
    type = "group",
    args = {
        RawMouseEnabled = {
            type = "toggle",
            name = "Enable Raw Mouse Input",
            desc = "Enable or disable raw mouse input.",
            get = function(info) return AlwaysRaw.db.profile.RawMouseEnabled end,
            set = function(info, value) 
                AlwaysRaw.db.profile.RawMouseEnabled = value 
                AlwaysRaw:ApplySettings()
            end,
            order = 1,  -- Ensure this is the lowest number to appear first
        },
        RawMouseAccelerationDisabled = {
            type = "toggle",
            name = "Disable Mouse Acceleration",
            desc = "Enable or disable mouse acceleration.",
            get = function(info) return AlwaysRaw.db.profile.RawMouseAccelerationDisabled end,
            set = function(info, value) 
                AlwaysRaw.db.profile.RawMouseAccelerationDisabled = value 
                AlwaysRaw:ApplySettings()
            end,
            order = 2,
        },
        PrintEnabled = {
            type = "toggle",
            name = "Enable Print Output",
            desc = "Enable or disable print output.",
            get = function(info) return AlwaysRaw.db.profile.PrintEnabled end,
            set = function(info, value) 
                AlwaysRaw.db.profile.PrintEnabled = value 
                AlwaysRaw:ApplySettings()
            end,
            order = 3,
        },
        CameraHeader = {
            type = "header",
            name = "Camera Turn Speed",
            order = 10,
        },
        CameraDescription = {
            type = "description",
            name = "For speeds outside the game's Mouse Look Speed slider (90 to 270). Applied at every login.",
            order = 11,
        },
        CameraSpeedEnabled = {
            type = "toggle",
            name = "Set Camera Turn Speed",
            desc = "Let AlwaysRaw set how fast the camera turns when you look around with the mouse. Turning this off puts back the speed you had before.",
            width = "full",
            get = function(info) return AlwaysRaw.db.profile.CameraSpeedEnabled end,
            set = function(info, value)
                AlwaysRaw:SetCameraSpeedEnabled(value)
            end,
            order = 12,
        },
        CameraYawSpeed = {
            type = "range",
            name = "Turn Speed",
            desc = "Left/right turn speed (cameraYawMoveSpeed). Game default: 180, the game's slider goes from 90 to 270.",
            min = 1, max = 1000, softMin = 10, softMax = 360, step = 1, bigStep = 5,
            disabled = CameraDisabled,
            get = function(info) return AlwaysRaw.db.profile.CameraYawSpeed or GetCVarNumber("cameraYawMoveSpeed") end,
            set = function(info, value)
                AlwaysRaw.db.profile.CameraYawSpeed = value
                AlwaysRaw:ApplyCameraSpeed()
            end,
            order = 13,
        },
        CameraPitchSeparate = {
            type = "toggle",
            name = "Set Up/Down Speed Separately",
            desc = "Otherwise the up/down speed is half the turn speed, the same as the game's slider does it.",
            width = "full",
            disabled = CameraDisabled,
            get = function(info) return AlwaysRaw.db.profile.CameraPitchSeparate end,
            set = function(info, value)
                local settings = AlwaysRaw.db.profile
                settings.CameraPitchSeparate = value
                if value and not settings.CameraPitchSpeed and settings.CameraYawSpeed then
                    settings.CameraPitchSpeed = settings.CameraYawSpeed / 2
                end
                AlwaysRaw:ApplyCameraSpeed()
            end,
            order = 14,
        },
        CameraPitchSpeed = {
            type = "range",
            name = "Up/Down Speed",
            desc = "Up/down turn speed (cameraPitchMoveSpeed). Game default: 90.",
            min = 1, max = 1000, softMin = 5, softMax = 360, step = 0.5, bigStep = 5,
            disabled = function() return CameraDisabled() or not AlwaysRaw.db.profile.CameraPitchSeparate end,
            get = function(info)
                local settings = AlwaysRaw.db.profile
                if settings.CameraPitchSeparate and settings.CameraPitchSpeed then return settings.CameraPitchSpeed end
                if settings.CameraYawSpeed then return settings.CameraYawSpeed / 2 end
                return GetCVarNumber("cameraPitchMoveSpeed")
            end,
            set = function(info, value)
                AlwaysRaw.db.profile.CameraPitchSpeed = value
                AlwaysRaw:ApplyCameraSpeed()
            end,
            order = 15,
        },
    },
}

function AlwaysRaw:OnInitialize()
    self.db = AceDB:New("AlwaysRaw_Settings", defaults, true)
    AceConfig:RegisterOptionsTable("AlwaysRaw", options)
    self.optionsFrame = AceConfigDialog:AddToBlizOptions("AlwaysRaw", "AlwaysRaw")
end

function AlwaysRaw:OnEnable()
    self:RegisterEvent("PLAYER_LOGIN", "ApplySettings")
    self:RegisterEvent("LOADING_SCREEN_DISABLED")
end

-- At login it can be too early: players still had to turn raw input off and on by hand
-- to make it work. So set the mouse CVars again a few seconds after the first loading screen.
function AlwaysRaw:LOADING_SCREEN_DISABLED()
    self:UnregisterEvent("LOADING_SCREEN_DISABLED")
    C_Timer.After(3, function() self:ApplyMouseSettings() end)
end

-- The game can load a mouse CVar from its config without using it: rawMouseEnable reads 1
-- but acts like 0 until the value changes. So set another value first.
local function ForceCVar(name, value, otherValue)
    SetCVar(name, otherValue)
    SetCVar(name, value)
end

function AlwaysRaw:ApplySettings()
    self:ApplyMouseSettings()
    self:ApplyCameraSpeed()

    -- Print confirmation if enabled
    if self.db.profile.PrintEnabled then
        self:Print("Settings applied.")
    end
end

function AlwaysRaw:ApplyMouseSettings()
    if self.db.profile.RawMouseEnabled then
        ForceCVar("rawMouseEnable", 1, 0)
    else
        SetCVar("rawMouseEnable", 0)
    end
    self:ApplyMouseAcceleration()
end

-- rawMouseAccelerationEnable was removed in 2024; mouseAcceleration replaced it
-- (-1 follows the Windows setting, 0 off, 1 on). Older clients still get the old CVar.
function AlwaysRaw:ApplyMouseAcceleration()
    local disable = self.db.profile.RawMouseAccelerationDisabled
    if C_CVar.GetCVar("mouseAcceleration") then
        if disable then
            ForceCVar("mouseAcceleration", 0, -1)
        else
            SetCVar("mouseAcceleration", C_CVar.GetCVarDefault("mouseAcceleration"))
        end
    else
        SetCVar("rawMouseAccelerationEnable", disable and 0 or 1)
    end
end

function AlwaysRaw:ApplyCameraSpeed()
    local settings = self.db.profile
    if not settings.CameraSpeedEnabled or not settings.CameraYawSpeed then return end

    local pitch = settings.CameraPitchSeparate and settings.CameraPitchSpeed or settings.CameraYawSpeed / 2
    SetCVar("cameraYawMoveSpeed", settings.CameraYawSpeed)
    SetCVar("cameraPitchMoveSpeed", pitch)
end

-- Remembers the speed from before turning it on, so turning it off puts that back.
function AlwaysRaw:SetCameraSpeedEnabled(value)
    local settings = self.db.profile
    if value == settings.CameraSpeedEnabled then return end
    settings.CameraSpeedEnabled = value

    if value then
        settings.CameraRestoreYaw = GetCVarNumber("cameraYawMoveSpeed")
        settings.CameraRestorePitch = GetCVarNumber("cameraPitchMoveSpeed")
        settings.CameraYawSpeed = settings.CameraYawSpeed or settings.CameraRestoreYaw
        self:ApplyCameraSpeed()
    else
        if settings.CameraRestoreYaw then SetCVar("cameraYawMoveSpeed", settings.CameraRestoreYaw) end
        if settings.CameraRestorePitch then SetCVar("cameraPitchMoveSpeed", settings.CameraRestorePitch) end
    end
end