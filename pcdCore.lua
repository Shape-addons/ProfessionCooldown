function GetCooldownLeftOnItem(start, duration)
    if issecretvalue and (issecretvalue(start) or issecretvalue(duration)) then
        return nil
    end

    -- Before restarting the GetTime() will always be greater than or equal to [start]
    -- After the restart, [start] is technically always bigger because of the 2^32 offset thing
    if start <= GetTime() then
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
    if C_Item and C_Item.GetItemCooldown then
        startTime, duration = C_Item.GetItemCooldown(itemID)
    elseif C_Container and C_Container.GetItemCooldown then
        startTime, duration = C_Container.GetItemCooldown(itemID)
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
    if leftOnSpell == nil then return nil end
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

function GetCharName()
    if IsForever and IsForever() then
        -- On WoW Forever, UnitName/UnitFullName return (firstName, surname)
        -- instead of (name, realm), while GetUnitName returns the full name.
        if GetUnitName then
            local fullName = GetUnitName("player")
            if fullName and fullName ~= "" then
                return fullName
            end
        end
        local firstName, surname
        if UnitFullName then
            firstName, surname = UnitFullName("player")
        elseif UnitName then
            firstName, surname = UnitName("player")
        end
        if firstName and surname and surname ~= "" then
            return firstName .. " " .. surname
        end
        return firstName or ""
    end

    local name
    if UnitFullName then
        name = UnitFullName("player")
    end
    if not name and UnitName then
        name = UnitName("player")
    end
    return name or ""
end

function GetForeverRulesetName()
    local isHardcore = false
    local isRP = false
    local isPvP = false

    if C_GameRules then
        if C_GameRules.IsHardcoreActive then
            isHardcore = C_GameRules.IsHardcoreActive() and true or false
        end
        if C_GameRules.IsGameRuleActive and Enum and Enum.GameRule then
            if not isHardcore and Enum.GameRule.HardcoreRuleset then
                isHardcore = C_GameRules.IsGameRuleActive(Enum.GameRule.HardcoreRuleset) and true or false
            end
            if Enum.GameRule.RPRuleset then
                isRP = C_GameRules.IsGameRuleActive(Enum.GameRule.RPRuleset) and true or false
            end
            if Enum.GameRule.PvPRuleset then
                isPvP = C_GameRules.IsGameRuleActive(Enum.GameRule.PvPRuleset) and true or false
            end
        end
    end

    local parts = {}
    if isHardcore then table.insert(parts, "hc") end
    if isRP then table.insert(parts, "rp") end
    if isPvP then table.insert(parts, "pvp") end
    if #parts == 0 then
        return "normal"
    end
    return table.concat(parts, "-")
end

function GetRealmOrRulesetName()
    if IsForever and IsForever() then
        return GetForeverRulesetName()
    end
    return GetRealmName and GetRealmName() or ""
end

function GetLegacyForeverCharKeys()
    if not (IsForever and IsForever()) then return {} end
    local keys = {}
    local fullName = GetCharName()
    local firstName, surname
    if UnitFullName then
        firstName, surname = UnitFullName("player")
    elseif UnitName then
        firstName, surname = UnitName("player")
    end
    if firstName and surname and surname ~= "" then
        table.insert(keys, firstName .. ":" .. surname)
    end
    if fullName and fullName ~= "" then
        table.insert(keys, fullName .. ":")
        local realm = GetRealmName and GetRealmName()
        if realm and realm ~= "" then
            table.insert(keys, fullName .. ":" .. realm)
        end
    end
    return keys
end

function GetCharAndRealm()
    if IsForever and IsForever() then
        return GetCharName() .. ":" .. GetForeverRulesetName()
    end

    local name, realm
    if UnitFullName then
        name, realm = UnitFullName("player")
    end
    if not name and UnitName then
        name = UnitName("player")
    end
    realm = realm or (GetRealmName and GetRealmName() or "")
    return (name or "") .. ":" .. realm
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
