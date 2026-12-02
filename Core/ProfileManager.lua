-------------------------------------------------------------------------------
-- Project: AscensionFactory
-- Author: Aka-DoctorCode
-- File: Core/ProfileManager.lua
-------------------------------------------------------------------------------
---@diagnostic disable: undefined-global, undefined-field, inject-field

local lib = LibStub("AscensionFactory")
if not lib then return end

local Context = lib.Context
local ProfileManager = lib.ProfileManager or {}
lib.ProfileManager = ProfileManager

-------------------------------------------------------------------------------
-- 1. INTERNAL HELPERS (DEEP COPY, DEFAULTS, BASE64, SERIALIZER)
-------------------------------------------------------------------------------

local function deepCopy(src)
    if type(src) ~= "table" then return src end
    local copy = {}
    for k, v in pairs(src) do
        copy[deepCopy(k)] = deepCopy(v)
    end
    return copy
end

local function applyDefaults(target, defaults)
    if type(defaults) ~= "table" then return target end
    if type(target) ~= "table" then target = {} end
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then
                target[k] = {}
            end
            applyDefaults(target[k], v)
        elseif target[k] == nil then
            target[k] = v
        end
    end
    return target
end

local function removeDefaults(target, defaults)
    if type(target) ~= "table" or type(defaults) ~= "table" then return end
    for k, v in pairs(defaults) do
        if type(v) == "table" and type(target[k]) == "table" then
            removeDefaults(target[k], v)
            if next(target[k]) == nil then
                target[k] = nil
            end
        elseif target[k] == v then
            target[k] = nil
        end
    end
end

-- Pure-Lua Base64 encoder/decoder
local B64_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_LOOKUP = {}
for i = 1, #B64_CHARS do
    B64_LOOKUP[B64_CHARS:sub(i, i)] = i - 1
end

local function base64Encode(data)
    local out = {}
    local len = #data
    for i = 1, len, 3 do
        local b1 = data:byte(i) or 0
        local b2 = data:byte(i + 1) or 0
        local b3 = data:byte(i + 2) or 0
        local n = b1 * 65536 + b2 * 256 + b3
        local c1 = math.floor(n / 262144) % 64 + 1
        local c2 = math.floor(n / 4096) % 64 + 1
        local c3 = math.floor(n / 64) % 64 + 1
        local c4 = n % 64 + 1
        out[#out + 1] = B64_CHARS:sub(c1, c1)
        out[#out + 1] = B64_CHARS:sub(c2, c2)
        out[#out + 1] = (i + 1 <= len) and B64_CHARS:sub(c3, c3) or "="
        out[#out + 1] = (i + 2 <= len) and B64_CHARS:sub(c4, c4) or "="
    end
    return table.concat(out)
end

local function base64Decode(data)
    data = data:gsub("%s+", "")
    if #data % 4 ~= 0 then return nil, "Invalid Base64 length" end
    local out = {}
    for i = 1, #data, 4 do
        local s1, s2, s3, s4 = data:sub(i, i), data:sub(i + 1, i + 1), data:sub(i + 2, i + 2), data:sub(i + 3, i + 3)
        local c1, c2 = B64_LOOKUP[s1], B64_LOOKUP[s2]
        local c3 = (s3 == "=") and 0 or B64_LOOKUP[s3]
        local c4 = (s4 == "=") and 0 or B64_LOOKUP[s4]
        if not c1 or not c2 or (s3 ~= "=" and not c3) or (s4 ~= "=" and not c4) then
            return nil, "Invalid Base64 character"
        end
        local n = c1 * 262144 + c2 * 4096 + c3 * 64 + c4
        out[#out + 1] = string.char(math.floor(n / 65536) % 256)
        if s3 ~= "=" then
            out[#out + 1] = string.char(math.floor(n / 256) % 256)
        end
        if s4 ~= "=" then
            out[#out + 1] = string.char(n % 256)
        end
    end
    return table.concat(out)
end

-- Pure-Lua table serializer (safe subset: string, number, boolean, table)
local function serializeValue(val, out)
    local t = type(val)
    if t == "number" or t == "boolean" then
        out[#out + 1] = tostring(val)
    elseif t == "string" then
        out[#out + 1] = string.format("%q", val)
    elseif t == "table" then
        out[#out + 1] = "{"
        local first = true
        for k, v in pairs(val) do
            local kt = type(k)
            local vt = type(v)
            if (kt == "string" or kt == "number") and (vt == "string" or vt == "number" or vt == "boolean" or vt == "table") then
                if not first then out[#out + 1] = "," end
                first = false
                out[#out + 1] = "["
                serializeValue(k, out)
                out[#out + 1] = "]="
                serializeValue(v, out)
            end
        end
        out[#out + 1] = "}"
    else
        out[#out + 1] = "nil"
    end
end

local function serializeTable(tbl)
    local out = { "return " }
    serializeValue(tbl, out)
    return table.concat(out)
end

local function deserializeTable(str)
    local loader = loadstring or load
    if not loader then return nil, "Lua loader unavailable" end
    local fn, err = loader(str)
    if not fn then return nil, err or "Parse error" end
    if setfenv then
        setfenv(fn, {})
    end
    local ok, result = pcall(fn)
    if not ok or type(result) ~= "table" then
        return nil, "Invalid profile payload"
    end
    return result
end

local function getCharacterKey()
    local name = UnitName and UnitName("player") or "Player"
    local realm = GetRealmName and GetRealmName() or "Realm"
    return name .. " - " .. realm
end

-------------------------------------------------------------------------------
-- 2. PROFILE DATABASE INSTANCE
-------------------------------------------------------------------------------

local DBMethods = {}
DBMethods.__index = DBMethods

function DBMethods:RegisterCallback(event, fn)
    if type(event) ~= "string" or type(fn) ~= "function" then return end
    self._callbacks[event] = self._callbacks[event] or {}
    table.insert(self._callbacks[event], fn)
end

function DBMethods:UnregisterCallback(event, fn)
    local list = self._callbacks[event]
    if not list then return end
    for i = #list, 1, -1 do
        if list[i] == fn then
            table.remove(list, i)
        end
    end
end

function DBMethods:_fire(event, ...)
    local list = self._callbacks[event]
    if not list then return end
    for _, fn in ipairs(list) do
        pcall(fn, self, ...)
    end
end

function DBMethods:GetCurrentProfile()
    return self._currentProfile
end

function DBMethods:GetProfiles(tbl)
    local list = tbl or {}
    wipe(list)
    for name in pairs(self._sv.profiles) do
        table.insert(list, name)
    end
    table.sort(list)
    return list
end

function DBMethods:SetProfile(name)
    if type(name) ~= "string" or name == "" then return false end
    if self._currentProfile == name and self._sv.profiles[name] then
        return true
    end

    -- Clean defaults from outgoing profile
    if self._currentProfile and self._sv.profiles[self._currentProfile] and self._defaults.profile then
        removeDefaults(self._sv.profiles[self._currentProfile], self._defaults.profile)
    end

    if not self._sv.profiles[name] then
        self._sv.profiles[name] = {}
    end

    self._currentProfile = name
    self._sv.profileKeys[self._charKey] = name
    self.profile = applyDefaults(self._sv.profiles[name], self._defaults.profile)

    self:_fire("OnProfileChanged", name)
    return true
end

function DBMethods:ResetProfile()
    local name = self._currentProfile
    self._sv.profiles[name] = {}
    self.profile = applyDefaults(self._sv.profiles[name], self._defaults.profile)
    self:_fire("OnProfileReset", name)
    return true
end

function DBMethods:CopyProfile(sourceName)
    if type(sourceName) ~= "string" or not self._sv.profiles[sourceName] then
        return false, "Source profile does not exist"
    end
    if sourceName == self._currentProfile then
        return false, "Cannot copy active profile onto itself"
    end

    local copied = deepCopy(self._sv.profiles[sourceName])
    self._sv.profiles[self._currentProfile] = copied
    self.profile = applyDefaults(copied, self._defaults.profile)
    self:_fire("OnProfileCopied", sourceName, self._currentProfile)
    return true
end

function DBMethods:DeleteProfile(name)
    if type(name) ~= "string" or not self._sv.profiles[name] then
        return false, "Profile does not exist"
    end
    if name == self._currentProfile then
        return false, "Cannot delete active profile"
    end

    self._sv.profiles[name] = nil
    for charKey, mapped in pairs(self._sv.profileKeys) do
        if mapped == name then
            self._sv.profileKeys[charKey] = nil
        end
    end
    if self._sv.specProfiles and self._sv.specProfiles[self._charKey] then
        for specIdx, mapped in pairs(self._sv.specProfiles[self._charKey]) do
            if type(specIdx) == "number" and mapped == name then
                self._sv.specProfiles[self._charKey][specIdx] = nil
            end
        end
    end

    self:_fire("OnProfileDeleted", name)
    return true
end

function DBMethods:IsSpecProfilesEnabled()
    local charSpecs = self._sv.specProfiles and self._sv.specProfiles[self._charKey]
    return charSpecs and charSpecs.enabled == true or false
end

function DBMethods:SetSpecProfilesEnabled(enabled)
    self._sv.specProfiles = self._sv.specProfiles or {}
    self._sv.specProfiles[self._charKey] = self._sv.specProfiles[self._charKey] or {}
    self._sv.specProfiles[self._charKey].enabled = enabled and true or false
    if enabled then
        self:_applyCurrentSpecProfile()
    end
end

function DBMethods:GetSpecProfile(specIndex)
    local charSpecs = self._sv.specProfiles and self._sv.specProfiles[self._charKey]
    return charSpecs and charSpecs[specIndex] or nil
end

function DBMethods:SetSpecProfile(specIndex, profileName)
    if type(specIndex) ~= "number" or type(profileName) ~= "string" then return end
    self._sv.specProfiles = self._sv.specProfiles or {}
    self._sv.specProfiles[self._charKey] = self._sv.specProfiles[self._charKey] or {}
    self._sv.specProfiles[self._charKey][specIndex] = profileName

    if self:IsSpecProfilesEnabled() and GetSpecialization and GetSpecialization() == specIndex then
        self:SetProfile(profileName)
    end
end

function DBMethods:_applyCurrentSpecProfile()
    if not self:IsSpecProfilesEnabled() then return end
    if not GetSpecialization then return end
    local specIndex = GetSpecialization()
    if not specIndex then return end
    local targetProfile = self:GetSpecProfile(specIndex)
    if targetProfile and targetProfile ~= "" then
        self:SetProfile(targetProfile)
    end
end

function DBMethods:ExportProfile(profileName)
    local name = profileName or self._currentProfile
    local data = self._sv.profiles[name]
    if not data then return nil, "Profile not found" end
    local serialized = serializeTable(data)
    return "AF1:" .. base64Encode(serialized)
end

function DBMethods:ImportProfile(encodedStr, targetProfileName)
    if type(encodedStr) ~= "string" then return false, "Invalid import string" end
    local trimmed = encodedStr:gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed:sub(1, 4) ~= "AF1:" then
        return false, "Invalid format (expected AF1: header)"
    end
    local decoded, b64Err = base64Decode(trimmed:sub(5))
    if not decoded then
        return false, b64Err or "Base64 decode failed"
    end
    local tbl, parseErr = deserializeTable(decoded)
    if not tbl then
        return false, parseErr or "Deserialization failed"
    end

    local targetName = (type(targetProfileName) == "string" and targetProfileName ~= "") and targetProfileName or self._currentProfile
    self._sv.profiles[targetName] = tbl
    if targetName == self._currentProfile then
        self.profile = applyDefaults(tbl, self._defaults.profile)
        self:_fire("OnProfileChanged", targetName)
    else
        self:SetProfile(targetName)
    end
    return true, targetName
end

-------------------------------------------------------------------------------
-- 3. CONSTRUCTOR & EVENT LIFECYCLE
-------------------------------------------------------------------------------

function ProfileManager:new(dbOrName, defaults, defaultProfileName)
    local sv
    if type(dbOrName) == "string" then
        _G[dbOrName] = _G[dbOrName] or {}
        sv = _G[dbOrName]
    elseif type(dbOrName) == "table" then
        sv = dbOrName
    else
        error("AscensionFactory:createProfileManager requires a SavedVariables name or table", 2)
    end

    sv.profiles = sv.profiles or {}
    sv.profileKeys = sv.profileKeys or {}
    sv.global = sv.global or {}
    sv.char = sv.char or {}
    sv.specProfiles = sv.specProfiles or {}

    local charKey = getCharacterKey()
    local defProfile = defaultProfileName or "Default"
    local activeProfile = sv.profileKeys[charKey] or defProfile
    sv.profileKeys[charKey] = activeProfile
    sv.profiles[activeProfile] = sv.profiles[activeProfile] or {}
    sv.char[charKey] = sv.char[charKey] or {}

    local defs = defaults or {}
    local instance = setmetatable({
        _sv = sv,
        _defaults = defs,
        _charKey = charKey,
        _currentProfile = activeProfile,
        _callbacks = {},
        profile = applyDefaults(sv.profiles[activeProfile], defs.profile),
        global = applyDefaults(sv.global, defs.global),
        char = applyDefaults(sv.char[charKey], defs.char),
    }, DBMethods)

    local eventFrame = CreateFrame("Frame")
    eventFrame:RegisterEvent("PLAYER_LOGOUT")
    eventFrame:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")
    eventFrame:SetScript("OnEvent", function(_, event, unit)
        if event == "PLAYER_LOGOUT" then
            if instance._defaults.profile and instance._sv.profiles[instance._currentProfile] then
                removeDefaults(instance._sv.profiles[instance._currentProfile], instance._defaults.profile)
            end
            if instance._defaults.global then
                removeDefaults(instance._sv.global, instance._defaults.global)
            end
            if instance._defaults.char and instance._sv.char[instance._charKey] then
                removeDefaults(instance._sv.char[instance._charKey], instance._defaults.char)
            end
        elseif event == "PLAYER_SPECIALIZATION_CHANGED" and (unit == "player" or unit == nil) then
            instance:_applyCurrentSpecProfile()
        end
    end)

    return instance
end

function lib:createProfileManager(dbOrName, defaults, defaultProfileName)
    return ProfileManager:new(dbOrName, defaults, defaultProfileName)
end

if Context then
    function Context:createProfileManager(dbOrName, defaults, defaultProfileName)
        return ProfileManager:new(dbOrName, defaults, defaultProfileName)
    end
end
