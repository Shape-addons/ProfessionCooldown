function GetCooldownLeftOnItem(start, duration)
    -- Before restarting the GetTime() will always be greater than [start]
    -- After the restart, [start] is technically always bigger because of the 2^32 offset thing
    if start < GetTime() then
        local cdEndTime = start + duration
        local cdLeftDuration = cdEndTime - GetTime()
        
        return cdLeftDuration
    end

    local time = time()
    local startupTime = time - GetTime()
    -- just a simplification of: ((2^32) - (start * 1000)) / 1000
    local cdTime = (2 ^ 32) / 1000 - start
    local cdStartTime = startupTime - cdTime
    local cdEndTime = cdStartTime + duration
    local cdLeftDuration = cdEndTime - time
    
    return cdLeftDuration
end

function GetSecondsLeftOnItemCd(itemID)
    local startTime, duration
    -- C_Container exposes per-bag-slot cooldown queries, not item-ID queries.
    -- Use the arbitrary-item API here (6948 for the development tracker).
    if C_Item and C_Item.GetItemCooldown then
        startTime, duration = C_Item.GetItemCooldown(itemID)
    elseif GetItemCooldown then
        -- Legacy clients expose the same item-ID lookup as a global.
        startTime, duration = GetItemCooldown(itemID)
    else
        return nil
    end
    if (startTime == nil or duration == nil) then return nil end
    local secondsLeft = GetCooldownLeftOnItem(startTime, duration)
    return secondsLeft
end

local function GetSpellCooldownInfo(spellId)
    if GetSpellCooldown then
        return GetSpellCooldown(spellId)
    end

    if C_Spell and C_Spell.GetSpellCooldown then
        local info = C_Spell.GetSpellCooldown(spellId)
        if info then
            return info.startTime, info.duration, info.isEnabled
        end
    end
end

local function UsesDirectItemCooldown(spellId)
    return spellId == saltShakerItemId
        or (ShouldTrackDevHearthstone() and spellId == hearthstoneItemId)
end

function GetCooldownTimestamp(spellId)
    if UsesDirectItemCooldown(spellId) then
        local x = GetSecondsLeftOnItemCd(spellId)
        if not x or x < 0 then return nil end
        return x + GetServerTime()
    end
    local start, duration = GetSpellCooldownInfo(spellId)
    if start == nil or duration == nil then return nil end
    local leftOnSpell = GetCooldownLeftOnItem(start, duration)
    local doneAt = leftOnSpell + GetServerTime()
    
    return doneAt
end

function HasCurrentCooldown(spellId)
    -- /script print(GetItemInfo(29376))
    -- if item is not null, call item cd function
    if UsesDirectItemCooldown(spellId) then
        local secondsLeft = GetSecondsLeftOnItemCd(spellId)
        return secondsLeft ~= nil and secondsLeft > 0
    end

    -- else call spell cd function
    local start = GetSpellCooldownInfo(spellId)
    return start ~= nil and start > 0
end

function GetCharAndRealm()
    local name, realm
    if UnitFullName then
        name, realm = UnitFullName("player")
    end
    if not name and UnitName then
        name = UnitName("player")
    end
    realm = realm or GetRealmName()
    return name .. ":" .. realm
end

function SetCooldownForSpellId(spellId)
    local charAndRealm = GetCharAndRealm()

    if not ListContains(charAndRealm, PcdDb) then
        PcdDb[charAndRealm] = {}
    end
    if (ListContains(charAndRealm, PcdDb)) then

        -- pcd db - chars, settings, filters
        -- table insert cooldowns spellId = doneAt
        --PcdDb[charAndRealm]["cooldowns"] 
    end
end

function GetTextBefore(msg, str)
    if msg and str and string.len(msg) >= string.len(str) then
        local index = string.find(msg, str)
        if index and index > 0 then
            return string.sub(msg, 0, index - 1)
        end
    end
end

function GetTextAfter(msg, str)
    if msg and str and string.len(msg) >= string.len(str) then
        return string.sub(msg, string.len(str) + 1, string.len(msg))
    end
end
