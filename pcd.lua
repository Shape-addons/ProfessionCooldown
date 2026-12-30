-- PCD start
local pcdVersion = 138
pcdShowMinimapButton = nil
pcdShowOnLogin = nil
local pcdIsLoaded = nil
-- local pcdShowOldCds = nil

local LDB = LibStub:GetLibrary("LibDataBroker-1.1");
local PCDLDBIcon = LibStub:GetLibrary("LibDBIcon-1.0")
local userLocale = GetLocale()
local mainFrameBordersEnabled = false

pcdSettings = {}
pcdDefaults = {}
pcdDefaults.spacing = 14
pcdDefaults.entrySize = 11
pcdDefaults.titleSize = 20

function LoadPcdSettings()
    pcdSettings.spacing = pcdDefaults.spacing
    pcdSettings.entrySize = pcdDefaults.entrySize
    pcdSettings.titleSize = pcdDefaults.titleSize
end

local profCdTrackerFrame = CreateFrame("Frame")
local function RegisterEventIfAvailable(frame, eventName)
    -- Some client flavors do not expose every event. RegisterEvent throws for
    -- unknown events, which would otherwise stop this file from loading.
    return pcall(frame.RegisterEvent, frame, eventName)
end

RegisterEventIfAvailable(profCdTrackerFrame, "TRADE_SKILL_SHOW")
RegisterEventIfAvailable(profCdTrackerFrame, "TRADE_SKILL_UPDATE")
RegisterEventIfAvailable(profCdTrackerFrame, "TRADE_SKILL_LIST_UPDATE")
RegisterEventIfAvailable(profCdTrackerFrame, "TRADE_SKILL_CLOSE")
RegisterEventIfAvailable(profCdTrackerFrame, "BAG_UPDATE_COOLDOWN")
RegisterEventIfAvailable(profCdTrackerFrame, "ADDON_LOADED")
if IsForever() then
    RegisterEventIfAvailable(profCdTrackerFrame, "SPELL_UPDATE_COOLDOWN")
end

local mmapData = nil
function UpdateColorOfIconAndLDBString()
    local color = GetColorOfLowestCd()
    if not color then color = NOT_READY end

    if mmapData then
        mmapData.label = RGBATableToColorString(color, "PCD")
        mmapData.text = PCD_CdCountLabelStrings()
    end
    if pcdShowMinimapButton then
        local mmapButton = PCDLDBIcon:GetMinimapButton("PCD")
        if mmapButton then
            mmapButton.icon:SetVertexColor(color[1], color[2], color[3])
            mmapButton:Show()
        end
    end
end

profCdTrackerFrame:SetScript("OnEvent", function(self, event, arg1, ...)
    if (event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE" or event == "TRADE_SKILL_LIST_UPDATE" or event == "TRADE_SKILL_CLOSE" or event == "SPELL_UPDATE_COOLDOWN" or event == "BAG_UPDATE_COOLDOWN") then
        if pcdIsLoaded then
            UpdateAndRepaintIfOpen()
        end
    elseif not pcdIsLoaded and ((event == "ADDON_LOADED" and arg1 == "ProfessionCooldown") or event == "PLAYER_LOGIN") then
        pcdIsLoaded = true
        InitDbTable()
        UpdateDataFormatVersion()
        LoadPcdSettings()
        if PcdDb and PcdDb["settings"] and not (PcdDb["settings"]["ShowMinimapButton"] == "n") then
            pcdShowMinimapButton = true
            logIfLevel(2, "show mini map button set to true")
        end
        UpdateAndRepaintIfOpen()
        mmapData = CreateBroker()
        UpdateColorOfIconAndLDBString()
        if PcdDb and PcdDb["settings"] and not (PcdDb["settings"]["ShowOnLogin"] == "n") then
            pcdShowOnLogin = true
            CreatePCDFrame()
            logIfLevel(2, "show on login set to true")
        end
    end
end)

function RGBAtoColorString(r, g, b, a, text)
    -- Convert each component to hexadecimal
    local hexA = string.format("%02X", a * 255)
    local hexR = string.format("%02X", r * 255)
    local hexG = string.format("%02X", g * 255)
    local hexB = string.format("%02X", b * 255)

    -- Concatenate into the |c string
    local colorString = "|c" .. hexA .. hexR .. hexG .. hexB .. text .. "|r"

    return colorString
end

function RGBATableToColorString(t, text) 
    local hexR = string.format("%02X", t[1] * 255)
    local hexG = string.format("%02X", t[2] * 255)
    local hexB = string.format("%02X", t[3] * 255)
    local hexA = string.format("%02X", t[4] * 255)
    local colorString = "|c" .. hexA .. hexR .. hexG .. hexB .. text .. "|r"

    return colorString
end

function GetProfessionCdsOrderedByTimeLeft()
    charNameSpellIdRemaining = GetAllNamesAndCdsOnAccount(true)
    table.sort(charNameSpellIdRemaining, function (lhs, rhs) return lhs[3] < rhs[3] end)
    return charNameSpellIdRemaining
end

function GetColorOfLowestCd()
    local charNameSpellIdRemaining = GetProfessionCdsOrderedByTimeLeft()
    for k, v in pairs(charNameSpellIdRemaining) do
        if ShouldShowProf(v[1], v[2]) then
            local cdTextTable = GetCooldownText(v[3])
            return cdTextTable.color
        end
    end
end

function GetCdCountsInTimeCategories()
    local charNameSpellIdRemaining = GetProfessionCdsOrderedByTimeLeft()
    cdCategoryCounts = {
        [1] = 0,
        [2] = 0,
        [3] = 0,
        [4] = 0,
        [5] = 0,
    }
    for k, v in pairs(charNameSpellIdRemaining) do
        if ShouldShowProf(v[1], v[2]) then
            local category = GetCdTimeCategory(v[3])
            cdCategoryCounts[category] = cdCategoryCounts[category] + 1
        end
    end
    return cdCategoryCounts
end

function PCD_CdCountLabelStrings()
    text = nil
    local map = GetCdCountsInTimeCategories()
    for i= 1,5,1 do 
        if map[i] > 0 then 
            color = TimeCategoryToColorMap[i]
            coloredCount = RGBATableToColorString(color, map[i])
            if text then text = text .. "/" .. coloredCount
            else text = coloredCount end
        end
    end
    return text
end

function NotifyCdsAsText()
    local charNameSpellIdRemaining = GetProfessionCdsOrderedByTimeLeft()
    for k, v in pairs(charNameSpellIdRemaining) do
        if ShouldShowProf(v[1], v[2]) then
            local charSpellText = CreateCharSpellText(v[1], GetCdNameFromSpellId(v[2]))
            local cdTextTable = GetCooldownText(v[3])
            local cdText = RGBATableToColorString(cdTextTable.color, cdTextTable.text)
            local tt = CreateCharSpellText(v[1], GetCdNameFromSpellId(v[2])) .. " - " .. cdText
            print (tt)
        end
    end
end

function UpdateAndRepaintIfOpen()
    UpdateCds()
    UpdateColorOfIconAndLDBString()
    RepaintIfOpen()
end

function RepaintIfOpen()
    if pcdFrame and pcdFrame:IsShown() then
        pcdFrame:Hide()
        CreatePCDFrame()
    end
end

function UpdateCds()
    logIfLevel(2, "Called update cds")
    GetCooldownsFromSpellIds()
end

local lootMsgFrame = CreateFrame("Frame")
RegisterEventIfAvailable(lootMsgFrame, "CHAT_MSG_LOOT")
RegisterEventIfAvailable(lootMsgFrame, "CHAT_MSG_SYSTEM")
lootMsgFrame:SetScript("OnEvent", function(self, event, arg1, arg2)
    if event == "CHAT_MSG_LOOT" then
        local createMessage = PCDL[userLocale][pcdLootCreated]
        local receivedMessage = PCDL[userLocale][pcdReceiveItem]
        if (arg1:find(createMessage) ~= nil or arg1:find(receivedMessage) ~= nil) then
            logIfLevel(2, "Creation message event fired. Calling update at: ")
            logIfLevel(1, GetTime())
            UpdateAndRepaintIfOpen()
        else
            local msg
            if arg1 then msg = arg1 else msg = "nil" end
            logIfLevel(2, "Creation message event fired. Update not called with " .. msg)
        end
    elseif event == "CHAT_MSG_SYSTEM" then
        if issecretvalue and issecretvalue(arg1) then return end
        local learnedMessage = PCDL[userLocale][pcdLearnedRecipe]
        if arg1:find(learnedMessage) ~= nil then
            UpdateAndRepaintIfOpen()
        end
    end
end)

local STD_WHITE = "|cffffffff"
local classColors = {
    [1] = "|cffC69B6D", -- warrior
    [2] = "|cfff48cba", -- paladin
    [3] = "|cffaad372", -- hunter
    [4] = "|cfffff468", -- rogue
    [5] = "|cffffffff", -- priest
    [6] = "|cffc41e3a", -- death knight
    [7] = "|cff0070DD", -- shaman
    [8] = "|cff3fc7eb", -- mage
    [9] = "|cff8788ee", -- lock
    [11]= "|cffff7c0a", -- druid
    [10]= "|cff00ff98", -- monk
    -- [12] = "|cffa330c9", -- demon hunter
}

local debugLevel = 3
function logIfLevel(dbLevel, text)
    if debugLevel <= dbLevel then
        print (text)
    end
end

-- /script GetCooldownsFromSpellIds()
function GetCooldownsFromSpellIds()
    logIfLevel(2, "updating from spell id")
    logIfLevel(1, GetTime())
    InitDbTable()
    local charName = GetCharAndRealm()

    if PcdDb and PcdDb[charName] and PcdDb[charName]["professions"] then
        if PcdDb[charName]["professions"]["alchemy"] then
            logIfLevel(1, "alchemy found")
            local alchemySkill = PcdDb[charName]["professions"]["alchemy"]["skill"]
            if alchemySkill >= 225 then
                local transmuteCd = GetTransmuteCd()
                if transmuteCd > 0 then
                    SetCooldownTo(transmuteId, "alchemy", transmuteCd)
                end
                logIfLevel(2, "highest transmute cd: " .. transmuteCd)
            end
            if alchemySkill >= 400 then
                SetCooldownForSpell("northrend alchemy research", "alchemy", northrendAlchemyId)
            end
        end
        if PcdDb[charName]["professions"]["tailoring"] then
            logIfLevel(1, "Tailoring found")
            local tailoringSkill = PcdDb[charName]["professions"]["tailoring"]["skill"]
            if tailoringSkill >= 230 then
                SetCooldownForSpell("mooncloth", "tailoring", moonclothId)
            end
            if tailoringSkill >= 350 then -- tbc only
                SetCooldownForSpell("primal mooncloth", "tailoring", primalMoonclothId)
                SetCooldownForSpell("spellcloth", "tailoring", spellclothId)
                SetCooldownForSpell("shadowcloth", "tailoring", shadowclothId)
            end
            if tailoringSkill >= 415 then -- wrath only
                SetCooldownForSpell("moonshroud", "tailoring", moonshroudId)
                SetCooldownForSpell("spellweave", "tailoring", spellweaveId)
                SetCooldownForSpell("ebonweave", "tailoring", ebonweaveId)
            end
            if tailoringSkill >= 445 then
                SetCooldownForSpell("glacial bag", "tailoring", glacialBagId)
            end
            if tailoringSkill >= 500 then
                SetCooldownForSpell("dream of azshara", "tailoring", dreamOfAzsharaId)
                SetCooldownForSpell("dream of skywall", "tailoring", dreamOfSkywallId)
                SetCooldownForSpell("dream of ragnaros", "tailoring", dreamOfRagnarosId)
                SetCooldownForSpell("dream of deepholm", "tailoring", dreamOfDeepholmId)
                SetCooldownForSpell("dream of hyjal", "tailoring", dreamOfHyjalId)
            end
            if tailoringSkill >= 525 then
                SetCooldownForSpell("imperial silk", "tailoring", imperialSilkId)
            end
        end
        if PcdDb[charName]["professions"]["jewelcrafting"] then
            logIfLevel(1, "Jewelcrafting found")
            local jcSkill = PcdDb[charName]["professions"]["jewelcrafting"]["skill"]
            if jcSkill >= 350 then
                SetCooldownForSpell("brilliant glass", "jewelcrafting", brilliantGlassId)
            end
            if jcSkill >= 425 then -- wotlk only
                SetCooldownForSpell("icy prism", "jewelcrafting", icyPrismId)
            end
            if jcSkill >= 500 then
                SetCooldownForSpell("fire prism", "jewelcrafting", firePrismId)
            end
            if jcSkill >= 600 then
                SetCooldownForSpell("river's heart", "jewelcrafting", riversHeartId)
                SetCooldownForSpell("primordial ruby", "jewelcrafting", primordialRubyId)
                SetCooldownForSpell("sun's radiance", "jewelcrafting", sunsRadianceId)
                SetCooldownForSpell("vermilion onyx", "jewelcrafting", vermilionOnyxId)
                SetCooldownForSpell("imperial amethyst", "jewelcrafting", imperialAmethystId)
                SetCooldownForSpell("wild jade", "jewelcrafting", wildJadeId)
                SetCooldownForSpell("serpent's heart", "jewelcrafting", serpentsHeartId)
            end
        end
        if PcdDb[charName]["professions"]["enchanting"] then
            logIfLevel(1, "Enchanting found")
            local enchantingSkill = PcdDb[charName]["professions"]["enchanting"]["skill"]
            if enchantingSkill >= 350 then
                SetCooldownForSpell("void sphere", "enchanting", voidSphereId)
            end
            if enchantingSkill >= 485 then
                SetCooldownForSpell("sha crystal", "enchanting", shaCrystalId)
            end
        end
        if PcdDb[charName]["professions"]["leatherworking"] then
            logIfLevel(1, "leatherworking found")
            local leatherworkingSkill = PcdDb[charName]["professions"]["leatherworking"]["skill"]
            if leatherworkingSkill >= 250 then
                SetCooldownForSpell("salt shaker", "leatherworking", saltShakerItemId)
            end
            local magnificentHideCd = GetLargestCd({magnificenceOfLeatherId, magnificenceOfScalesId})
            if leatherworkingSkill >= 500 then
                SetCooldownTo(magnificenceOfLeatherId, "leatherworking", magnificentHideCd)
            end
        end
        if PcdDb[charName]["professions"]["inscription"] then
            logIfLevel(1, "Inscription found")
            local inscriptionSkill = PcdDb[charName]["professions"]["inscription"]["skill"]
            if inscriptionSkill >= 75 then
                SetCooldownForSpell("minor inscription research", "inscription", minorInscriptionResearchId)
            end
            if inscriptionSkill >= 385 then
                SetCooldownForSpell("northrend inscription research", "inscription", northrendInscriptionResearchId)
            end
            if inscriptionSkill >= 500 then
                local forgedDocsCd = GetLargestCd({forgedDocumentsHordeId, forgedDocumentsAllianceId})
                if forgedDocsCd > 0 then
                    SetCooldownTo(forgedDocumentsId, "inscription", forgedDocsCd)
                end
            end
            if inscriptionSkill >= 540 then
                SetCooldownForSpell("scroll of wisdom", "inscription", scrollOfWisdomId)
            end
        end
        if PcdDb[charName]["professions"]["mining"] then
            logIfLevel(1, "Mining found")
            local miningSkill = PcdDb[charName]["professions"]["mining"]["skill"]
            if miningSkill >= 450 then -- wotlk only
                SetCooldownForSpell("smelt titansteel", "mining", titanSteelId)
            end
        end
        if PcdDb[charName]["professions"]["blacksmithing"] then
            logIfLevel(1, "Blacksmithing found")
            local blacksmithSkill = PcdDb[charName]["professions"]["blacksmithing"]["skill"]
            if blacksmithSkill >= 605 then
                SetCooldownForSpell("balanced trillium ingot", "blacksmithing", balancedTrilliumIngotId)
            end
            if blacksmithSkill >= 500 then
                SetCooldownForSpell("lightning steel ingot", "blacksmithing", lightningSteelIngotId)
            end
        end
        if PcdDb[charName]["professions"]["engineering"] then
            logIfLevel(1, "Engineering found")
            local engineeringSkill = PcdDb[charName]["professions"]["engineering"]["skill"]
            if engineeringSkill >= 600 then
                SetCooldownForSpell("jard's peculiar energy source", "engineering", jardsPeculiarEnergySourceId)
            end
        end
    end

    if ShouldTrackDevHearthstone() then
        local professions = PcdDb[charName]["professions"]
        if not professions["hearthstone"] then
            professions["hearthstone"] = { cooldowns = {} }
        end
        SetCooldownForSpell("hearthstone", "hearthstone", hearthstoneItemId)
    end
end

function GetLargestCd(idList)
    local best = -1
    local bestId = -1
    for i = 1, #idList do
        local timestamp = GetCooldownTimestamp(idList[i])
        if timestamp and timestamp > best and idList[i] > 0 then
            best = timestamp
            bestId = idList[i]
        end
    end
    logIfLevel(2, "should set to" .. (best - GetServerTime()) .. " secs from now")
    return best
end

function GetTransmuteCd()
    local best = -1
    local bestId = -1
    for i = 1, #allTransmuteIds do
        local timestamp = GetCooldownTimestamp(allTransmuteIds[i])
        if timestamp and timestamp > best then
            best = timestamp
            bestId = allTransmuteIds[i]
        end
    end
    logIfLevel(2, "should set transmute to " .. (best - GetServerTime()) .. " secs from now")
    return best
end

function SetCooldownForSpell(cdName, professionName, spellId)
    local timestamp = GetCooldownTimestamp(spellId)
    SetCooldownTo(spellId, professionName, timestamp)
end

function SetCooldownTo(spellId, professionName, timestamp)
    if not timestamp then
        logIfLevel(2, "did not set timestamp for " .. spellId .. " because the timestamp was nil")
        return
    end
    if timestamp < GetServerTime() then
        logIfLevel(2, "did not set timestamp for " .. spellId .. " because the timestamp was in the past")
        return
    end

    local charName = GetCharAndRealm()
    if not PcdDb[charName]["professions"][professionName]["cooldowns"] or not type(PcdDb[charName]["professions"][professionName]["cooldowns"]) == "table" then
        PcdDb[charName]["professions"][professionName]["cooldowns"] = {}
    end
    if IsCataOrLater() and spellId ~= hearthstoneItemId then
        -- since cata cds always reset at server reset, round down to nearest server reset
        local timeDiff = timestamp - GetServerTime()
        local dayDiffFloored = math.floor(timeDiff / 86400)
        local resetTime = dayDiffFloored * 86400 + GetQuestResetTime() + GetServerTime()

        PcdDb[charName]["professions"][professionName]["cooldowns"][spellId] = resetTime
        logIfLevel(2, "setting " .. spellId .. " to " .. GetCooldownText(resetTime).text .. " (cata)")
    else
        PcdDb[charName]["professions"][professionName]["cooldowns"][spellId] = timestamp
        logIfLevel(2, "setting " .. spellId .. " to " .. GetCooldownText(timestamp).text)
    end
    logIfLevel(1, "set cooldown timestamp of " .. spellId .. " to " .. PcdDb[charName]["professions"][professionName]["cooldowns"][spellId])
end

function UpdateCharacterProfessionDb()
    local charName = GetCharAndRealm()
    local profs = {}
    local localizedSkillNames = PCDL[userLocale]

    local function AddProfession(skillName, skillRank)
        if not skillName then return end
        local professionName = localizedSkillNames[skillName:lower()]
        if not professionName then return end

        for _, profession in ipairs(profs) do
            if profession.profName == professionName then
                if skillRank and (not profession.skillLevel or skillRank > profession.skillLevel) then
                    profession.skillLevel = skillRank
                end
                return
            end
        end

        if #profs >= 2 then return end
        table.insert(profs, { profName = professionName, skillLevel = skillRank })
        logIfLevel(2, "added " .. skillName .. " to PCD database.")
    end

    if GetNumSkillLines and GetSkillLineInfo then
        local inTradeSkills = false
        for i = 1, GetNumSkillLines() do
            local skillName, isHeader, _, skillRank = GetSkillLineInfo(i)
            if isHeader and skillName == TRADE_SKILLS then
                inTradeSkills = true
            elseif skillName and not isHeader and inTradeSkills then
                AddProfession(skillName, skillRank)
            end
        end
    elseif C_TradeSkillUI and C_TradeSkillUI.GetAllProfessionTradeSkillLines and C_TradeSkillUI.GetProfessionInfoBySkillLineID then
        -- WoW Forever uses the modern C_TradeSkillUI profession API instead
        -- of the legacy skill-line list.
        local skillLineIDs = C_TradeSkillUI.GetAllProfessionTradeSkillLines()
        for _, skillLineID in ipairs(skillLineIDs) do
            local info = C_TradeSkillUI.GetProfessionInfoBySkillLineID(skillLineID)
            if info and info.isPrimaryProfession and ((info.maxSkillLevel and info.maxSkillLevel > 0) or (info.skillLevel and info.skillLevel > 0)) then
                local skillName = (info.parentProfessionName and info.parentProfessionName ~= "") and info.parentProfessionName or info.professionName
                AddProfession(skillName, info.skillLevel)
            end
        end
    end

    for _, profession in ipairs(profs) do
        if not PcdDb[charName]["professions"][profession.profName] then
            PcdDb[charName]["professions"][profession.profName] = {}
            logIfLevel(2, "added/cleared " .. profession.profName)
        end
        PcdDb[charName]["professions"][profession.profName]["skill"] = profession.skillLevel
        logIfLevel(2, "Updated prof for " .. charName .. ": " .. profession.profName .. ", " .. profession.skillLevel)
    end
end

function InitFilterIfUndefined(charName, spellId, initValue)
    if PcdDb[charName]["filters"][spellId] == nil then
        PcdDb[charName]["filters"][spellId] = initValue
    end
end

function InitGlobalFilterIfUndefined(spellId)
    if PcdDb["settings"]["filters"][spellId] == nil then
        PcdDb["settings"]["filters"][spellId] = "x"
    end
end

function InitDbTable()
    local charName = GetCharAndRealm()

    if (not PcdDb) then
        logIfLevel (1, "created outer level PcdDb")
        PcdDb = {}
    end
    if (not PcdDb[charName]) then
        PcdDb[charName] = {}
        logIfLevel (1, "created PcdDb[char]")
    end
    if not PcdDb[charName]["class"] and UnitClass then
        PcdDb[charName]["class"] = select(3, UnitClass("Player"))
    end
    for dbCharName, charOptions in pairs(PcdDb) do
        logIfLevel(1, "settings for " .. dbCharName)
        if not PcdDb[dbCharName]["filters"] then
            PcdDb[dbCharName]["filters"] = {}
        end
        local initVal = "y"
        if dbCharName == "settings" then 
            initVal = "x" 
        else 
            InitFilterIfUndefined(dbCharName, "global", "x")
        end
        local cdNamesToConsider = PcdCdsToConsider
        for cdName in pairs(cdNamesToConsider) do
            InitFilterIfUndefined(dbCharName, cdName, initVal)
        end
    end
    if not PcdDb[charName]["professions"] then
        PcdDb[charName]["professions"] = {}
        logIfLevel (1, "created PcdDb[char][professions]")
    end
    if (not PcdDb["settings"]) then
        PcdDb["settings"] = {}
        PcdDb["settings"]["version"] = pcdVersion
    end
    if (not PcdDb["settings"]["CloseOnEscape"]) then
        PcdDb["settings"]["CloseOnEscape"] = "y"
    end
    if not PcdDb["settings"]["positions"] then
        PcdDb["settings"]["positions"] = {}
    end
    if (not PcdDb["settings"]["filters"]) then
        PcdDb["settings"]["filters"] = {}
    end
    for cdName in pairs(PcdCdsToConsider) do
        InitGlobalFilterIfUndefined(cdName)
    end
    if (not PcdDb[charName]["professions"] or #PcdDb[charName]["professions"] < 2) then
        UpdateCharacterProfessionDb()
        logIfLevel(1, "Updated character prof db for " .. charName)
    end
    if not PcdDb["settings"]["ShowMinimapButton"] then
        PcdDb["settings"]["ShowMinimapButton"] = "y"
    end
end

function RegisterFrameForDrag(theFrame, savePos, name)
    theFrame:SetMovable(true)
    theFrame:EnableMouse(true)

    theFrame:RegisterForDrag("LeftButton")
    theFrame:SetScript("OnDragStart", function(self)
        self:StartMoving()
        
        -- if IsControlKeyDown() or IsShiftKeyDown() or IsAltKeyDown() then
        --     self:StartMoving()
        -- end
    end)
    if (not theFrame.StopMovingFunc) then
        if (savePos) then
            theFrame.StopMovingFunc = function (self)
                self:StopMovingOrSizing()
                local point, relativeTo, relativePoint, xOfs, yOfs = self:GetPoint(1)
                if not PcdDb["settings"] then
                    PcdDb["settings"] = {}
                end
                if not PcdDb["settings"]["positions"] then
                    PcdDb["settings"]["positions"] = {}
                end
                PcdDb["settings"]["positions"][name] = {
                    ["Point"] = point,
                    ["RelativePoint"] = relativePoint,
                    ["XOfs"] = xOfs,
                    ["YOfs"] = yOfs
                }
            end
        else
            theFrame.StopMovingFunc = theFrame.StopMovingOrSizing
        end
    end
    theFrame:SetScript("OnDragStop", theFrame.StopMovingFunc)
end

function SavePositionAndStopMoving(self)
    self:StopMovingOrSizing()
    local point, relativeTo, relativePoint, xOfs, yOfs = self:GetPoint(1)
    if not PcdDb["settings"] then
        PcdDb["settings"] = {}
    end
    if not PcdDb["settings"]["positions"] then
        PcdDb["settings"]["positions"] = {}
    end
    PcdDb["settings"]["positions"] = {
        ["Point"] = point,
        ["RelativePoint"] = relativePoint,
        ["XOfs"] = xOfs,
        ["YOfs"] = yOfs
    }
end

function SetFrameTitle(theFrame, titleText)
    local title = theFrame:CreateFontString(nil, "OVERLAY")
    title:SetFontObject("GameFontHighlight")
    title:SetPoint("CENTER", theFrame, "TOP", 0 ,-pcdSettings.titleSize)
    title:SetText(titleText)
    title:SetFont("Fonts\\FRIZQT__.ttf", pcdSettings.titleSize, "OUTLINE")
    theFrame.title = title
end

function AddTextToFrame(theFrame, text, firstPosition, x, y)
    local font = theFrame:CreateFontString(nil, "OVERLAY")
    font:SetFontObject("GameFontHighlight")
    font:SetPoint(firstPosition, x, y)
    font:SetText(text)
    font:SetFont("Fonts\\FRIZQT__.ttf", pcdSettings.entrySize, "OUTLINE")
    return font
end

function AddTextWithCDToFrame(theFrame, charAndRealm, cdText, rightText, position, cdColor)
    if (not theFrame.fontStrings) then
        theFrame.fontStrings = {}
    end
    local charName = GetTextBefore(charAndRealm, ":")
    local nameFont
    local cdNameFont
    local cdFont
    if not theFrame.fontStrings[position] then
        theFrame.fontStrings[position] = { 
            ["L"] = theFrame:CreateFontString(nil, "Overlay"), 
            ["R"] = theFrame:CreateFontString(nil, "Overlay")
        }
    end
    nameFont = theFrame.fontStrings[position]["L"]
    cdFont = theFrame.fontStrings[position]["R"]

    local topSpacing = -6
    local actualPosition = topSpacing - pcdSettings.spacing * (position + 1)
    nameFont:SetFontObject("GameFontHighlight")
    nameFont:SetPoint("TOPLEFT", 10, actualPosition)
    nameFont:SetFont("Fonts\\FRIZQT__.ttf", pcdSettings.entrySize, "OUTLINE")
    local cColorString = GetClassColorString(charAndRealm)
    nameFont:SetText(cColorString .. charName .. STD_WHITE .. " - " .. RGBATableToColorString(cdColor, CamelCase(cdText)))

    cdFont:SetFontObject("GameFontHighlight")
    cdFont:SetText(rightText)
    cdFont:SetPoint("TOPRIGHT", -10, actualPosition)
    cdFont:SetFont("Fonts\\FRIZQT__.ttf", pcdSettings.entrySize, "OUTLINE")
    cdFont:SetTextColor(cdColor[1], cdColor[2], cdColor[3], cdColor[4])

    nameFont:Show()
    cdFont:Show()

    local nameWidth = nameFont:GetStringWidth() or 0
    local cdWidth = cdFont:GetStringWidth() or 0
    return math.ceil(nameWidth + cdWidth + 35)
end

function GetAllNamesAndCdsOnAccount(excludeNotShown)
    local charSpellAndCd = {}
    local allOnAccount = PcdDb
    if (not allOnAccount) then
        return
    end
    local cdIdsToConsider = PcdCdsToConsider
    for charName, charData in pairs(PcdDb) do
        if not (charName == "settings") and IsNotNullTable(charData) and IsNotNullTable(charData["professions"]) then
            for profName, pcdProfData in pairs(charData["professions"]) do
                if IsNotNullTable(pcdProfData) and IsNotNullTable(pcdProfData["cooldowns"]) then
                    for spellId, doneAt in pairs(pcdProfData["cooldowns"]) do
                        if (cdIdsToConsider[spellId]) then
                            logIfLevel(1, "considering " .. spellId .. " for " .. charName .. " - done at " .. doneAt)
                            table.insert(charSpellAndCd, {charName, spellId, doneAt} )
                        end
                        if not (cdIdsToConsider[spellId]) then
                            logIfLevel(1, "did not consider " .. spellId .. " for " .. charName)
                        end
                    end
                else
                    logIfLevel(1, "Cooldown data not found for character " .. charName)
                    logIfLevel(1, "pcd prof data: " .. tostring(pcdProfData))
                    logIfLevel(1, "is type " .. type(pcdProfData))
                end
            end
        end
    end

    if excludeNotShown then
        local charNameSpellIdRemaining = {}
        for k, v in pairs(charSpellAndCd) do
            if ShouldShowProf(v[1], v[2]) then
                table.insert(charNameSpellIdRemaining, v)
            end
        end
        return charNameSpellIdRemaining
    else
        return charSpellAndCd
    end
end

pcdOptionsFrame = CreateFrame("Frame", "PcdOptionsFrame", UIParent)
pcdOptionsFrame:Hide()
function CreatePcdOptionsFrame()
    if not pcdOptionsFrame.close then 
        pcdOptionsFrame.close = CreateFrame("Button", "$parentClose", pcdOptionsFrame, "UIPanelCloseButton")
    end
    pcdOptionsFrame.close:SetSize(24, 24)
    pcdOptionsFrame.close:ClearAllPoints()
    pcdOptionsFrame.close:SetPoint("TOPRIGHT")
    pcdOptionsFrame.close:SetScript("OnClick", function(self) self:GetParent():Hide(); end)

    if PcdDb and PcdDb["settings"] then
        if PcdDb["settings"]["CloseOnEscape"] == "y" then
            EnableCloseOnEscape(false, true)
        end
        if PcdDb["settings"]["ShowMinimapButton"] == "y" then
            EnableMinimapButton(false)
        end
        if PcdDb["settings"]["ShowOnLogin"] == "y" then
            EnableShowOnLogin(false, true)
        end
        -- if PcdDb["settings"]["ShowOldCds"] == "y" then
        --     EnableShowOldCdsInFilters(false) 
        -- end
    end

    if not (pcdOptionsFrame.CloseOnEscape) then
        pcdOptionsFrame.CloseOnEscape = CreateFrame("CheckButton", "CloseOnEscape_CheckButton", pcdOptionsFrame, "UICheckButtonTemplate")
    end
    if not (pcdOptionsFrame.CloseOnEscapeText) then
        pcdOptionsFrame.CloseOnEscapeText = pcdOptionsFrame:CreateFontString(nil, "OVERLAY")
    end
    if not (pcdOptionsFrame.ShowMinimapButton) then
        pcdOptionsFrame.ShowMinimapButton = CreateFrame("CheckButton", "UpdateMiniMap_CheckButton", pcdOptionsFrame, "UICheckButtonTemplate")
    end
    if not (pcdOptionsFrame.ShowMinimapButtonText) then
        pcdOptionsFrame.ShowMinimapButtonText = pcdOptionsFrame:CreateFontString(nil, "OVERLAY")
    end

    if not (pcdOptionsFrame.ShowOnLogin) then
        pcdOptionsFrame.ShowOnLogin = CreateFrame("CheckButton", "ShowOnLogin_CheckButton", pcdOptionsFrame, "UICheckButtonTemplate")
    end
    if not (pcdOptionsFrame.ShowOnLoginText) then
        pcdOptionsFrame.ShowOnLoginText = pcdOptionsFrame:CreateFontString(nil, "OVERLAY")
    end

    pcdOptionsFrame.CloseOnEscapeText:SetFontObject("GameFontHighlight")
    pcdOptionsFrame.CloseOnEscapeText:ClearAllPoints()
    pcdOptionsFrame.CloseOnEscapeText:SetPoint("TOPLEFT", 40, -40)
    pcdOptionsFrame.CloseOnEscapeText:SetText("Close on escape (disable requires reload)")
    pcdOptionsFrame.CloseOnEscapeText:SetFont("Fonts\\FRIZQT__.ttf", 11, "OUTLINE")

    pcdOptionsFrame.ShowMinimapButtonText:SetFontObject("GameFontHighlight")
    pcdOptionsFrame.ShowMinimapButtonText:ClearAllPoints()
    pcdOptionsFrame.ShowMinimapButtonText:SetPoint("TOPLEFT", 40, -60)
    pcdOptionsFrame.ShowMinimapButtonText:SetText("Show mini map button")
    pcdOptionsFrame.ShowMinimapButtonText:SetFont("Fonts\\FRIZQT__.ttf", 11, "OUTLINE")
    
    pcdOptionsFrame.ShowOnLoginText:SetFontObject("GameFontHighlight")
    pcdOptionsFrame.ShowOnLoginText:ClearAllPoints()
    pcdOptionsFrame.ShowOnLoginText:SetPoint("TOPLEFT", 40, -80)
    pcdOptionsFrame.ShowOnLoginText:SetText("Show on login")
    pcdOptionsFrame.ShowOnLoginText:SetFont("Fonts\\FRIZQT__.ttf", 11, "OUTLINE")

    if PcdDb["settings"]["CloseOnEscape"] == "y" then
        pcdOptionsFrame.CloseOnEscape:SetChecked(PcdDb["settings"]["CloseOnEscape"])
    else
        pcdOptionsFrame.CloseOnEscape:SetChecked(nil)
    end

    if PcdDb["settings"]["ShowMinimapButton"] == "y" then
        pcdOptionsFrame.ShowMinimapButton:SetChecked(PcdDb["settings"]["ShowMinimapButton"])
    else
        pcdOptionsFrame.ShowMinimapButton:SetChecked(nil)
    end

    if PcdDb["settings"]["ShowOnLogin"] == "y" then
        pcdOptionsFrame.ShowOnLogin:SetChecked(PcdDb["settings"]["ShowOnLogin"])
    else
        pcdOptionsFrame.ShowOnLogin:SetChecked(nil)
    end

    pcdOptionsFrame.CloseOnEscape:ClearAllPoints()
    pcdOptionsFrame.CloseOnEscape:SetPoint("TOPLEFT", 350, -34)
    pcdOptionsFrame.CloseOnEscape:SetScript("OnClick", 
        function()
            local isChecked = pcdOptionsFrame.CloseOnEscape:GetChecked()
            if (isChecked) then
                pcdOptionsFrame.CloseOnEscape:SetChecked(true)
                PcdDb["settings"]["CloseOnEscape"] = "y"
                EnableCloseOnEscape(true, true)
                pcdOptionsFrame.ShowOnLogin:SetChecked(nil)
            else
                pcdOptionsFrame.CloseOnEscape:SetChecked(nil)
                PcdDb["settings"]["CloseOnEscape"] = "n"
                DisableCloseOnEscape(true)
            end
        end)

    pcdOptionsFrame.ShowMinimapButton:ClearAllPoints()
    pcdOptionsFrame.ShowMinimapButton:SetPoint("TOPLEFT", 350, -54)
    pcdOptionsFrame.ShowMinimapButton:SetScript("OnClick",
        function()
            local isChecked = pcdOptionsFrame.ShowMinimapButton:GetChecked()
            if (isChecked) then
                pcdOptionsFrame.ShowMinimapButton:SetChecked(true)
                PcdDb["settings"]["ShowMinimapButton"] = "y"
                EnableMinimapButton(true)
            else
                pcdOptionsFrame.ShowMinimapButton:SetChecked(nil)
                PcdDb["settings"]["ShowMinimapButton"] = "n"
                DisableMinimapButton(true)
            end
        end)

    pcdOptionsFrame.ShowOnLogin:ClearAllPoints()
    pcdOptionsFrame.ShowOnLogin:SetPoint("TOPLEFT", 350, -74)
    pcdOptionsFrame.ShowOnLogin:SetScript("OnClick", 
        function()
            local isChecked = pcdOptionsFrame.ShowOnLogin:GetChecked()
            if (isChecked) then
                pcdOptionsFrame.ShowOnLogin:SetChecked(true)
                PcdDb["settings"]["ShowOnLogin"] = "y"
                EnableShowOnLogin(true, true)
                pcdOptionsFrame.CloseOnEscape:SetChecked(nil)
            else
                pcdOptionsFrame.ShowOnLogin:SetChecked(nil)
                PcdDb["settings"]["ShowOnLogin"] = "n"
                DisableShowOnLogin(true)
            end
        end)
    
    pcdOptionsFrame.CloseOnEscape:Show()
    pcdOptionsFrame.ShowMinimapButton:Show()
    pcdOptionsFrame.ShowOnLogin:Show()
    pcdOptionsFrame.CloseOnEscape.tooltip = "If checked, Pcd frames will close when hitting the escape key"
    pcdOptionsFrame.ShowOnLogin.tooltip = "Does not work with close on escape"
    SetFrameTitle(pcdOptionsFrame, "PCD options")
    RegisterFrameForDrag(pcdOptionsFrame, false, "options")
    AddBorderToFrame(pcdOptionsFrame)

    pcdOptionsFrame:SetSize(400, 110)
    pcdOptionsFrame:ClearAllPoints()
    -- Use the parent-relative anchor to avoid mixing anchor families.
    pcdOptionsFrame:SetPoint("CENTER")
    pcdOptionsFrame:Show()
end

function SetSavedPositionOrCenter(frame, frameName)
    local pos = PcdDb["settings"]["positions"][frameName]
    if pos and pos then 
        local pos = PcdDb["settings"]["positions"][frameName]
        frame:SetPoint(pos["Point"], UIParent, pos["RelativePoint"], pos["XOfs"], pos["YOfs"])
    else
        frame:SetPoint("CENTER", UIParent, "CENTER")
    end
end

pcdFrame = CreateFrame("Frame", "PCDOverviewFrame", UIParent)
pcdFrame:Hide()
function CreatePCDFrame()
    pcdFrame:ClearAllPoints()
    pcdFrame:Hide()
    if not pcdFrame.close then
        pcdFrame.close = CreateFrame("Button", "$parentClose", pcdFrame, "UIPanelCloseButton")
    end
    pcdFrame.close:SetSize(24, 24)
    pcdFrame.close:SetPoint("TOPRIGHT")
    pcdFrame.close:SetScript("OnClick", function(self) self:GetParent():Hide(); end)
    
    SetSavedPositionOrCenter(pcdFrame, "overview")

    if PcdDb and PcdDb["settings"] and PcdDb["settings"]["CloseOnEscape"] == "y" then
        EnableCloseOnEscape(false, true)
    end
    SetFrameTitle(pcdFrame, "PCD Overview")
    RegisterFrameForDrag(pcdFrame, true, "overview")
    local charSpellAndCd = GetAllNamesAndCdsOnAccount()
    local sortedProfData = {}
    for i = 1, #charSpellAndCd do
        sortedProfData[i] = charSpellAndCd[i]
    end
    table.sort(sortedProfData, function (lhs, rhs) return lhs[3] < rhs[3] end)
    
    ClearFontStrings(pcdFrame)
    local printedItemCount = 0
    local maxWidth = 250
    for i = 1, #sortedProfData do
        if sortedProfData[i] then
            local line = sortedProfData[i]
            local charAndRealm = line[1]
            local charName = GetTextBefore(line[1], ":")
            local spellId = line[2]
            local spellName = GetCdNameFromSpellId(spellId)
            if ShouldShowProf(charAndRealm, spellId) then
                local cooldownText = GetCooldownText(line[3])
                local rowWidth = AddTextWithCDToFrame(pcdFrame, charAndRealm, spellName, "" .. cooldownText.text, printedItemCount + 1, cooldownText.color)
                if rowWidth and rowWidth > maxWidth then
                    maxWidth = rowWidth
                end
                printedItemCount = printedItemCount + 1
            else 
                logIfLevel(1, "skipped " .. charName .. " - " .. spellName)
            end
        end
    end
    local frameHeight = 50 + 17 * printedItemCount
    pcdFrame:SetSize(maxWidth, frameHeight)
    AddBorderToFrame(pcdFrame)
    pcdFrame:Show()
    logIfLevel (1, "PCD frame created")
end


local pcdFiltersNameOffset = 0

pcdFiltersFrame = CreateFrame("Frame", "PCDFiltersFrame", UIParent)
pcdFiltersFrame:Hide()
function CreatePcdFiltersFrame() 
    -- char
    pcdFiltersFrame:ClearAllPoints()
    pcdFiltersFrame:Hide()
    InitDbTable()
    if not pcdFiltersFrame.close then
        pcdFiltersFrame.close = CreateFrame("Button", "$parentClose", pcdFiltersFrame, "UIPanelCloseButton")
    end
    pcdFiltersFrame.close:SetSize(24, 24)
    pcdFiltersFrame.close:SetPoint("TOPRIGHT")
    pcdFiltersFrame.close:SetScript("OnClick", function(self) self:GetParent():Hide(); end)
    
    if not (pcdFiltersFrame.CheckButtons) then
        pcdFiltersFrame.CheckButtons = {}
    end

    if not pcdFiltersFrame.CharNames then
        pcdFiltersFrame.CharNames = {}
    end

    if not pcdFiltersFrame.Header then
        pcdFiltersFrame.Header = {}
    end

    if not pcdFiltersFrame.CharIndices then
        pcdFiltersFrame.CharIndices = {}
    end

    pcdFiltersNameOffset = 0
    CreateNameTextForFilter(1, pcdFiltersFrame, "global")
    local maxNameWidth = pcdFiltersFrame.CharNames[1]:GetStringWidth() or 0
    local chars = GetAllChars(false)
    local nameIndex = 2
    for charName in pairs(chars) do
        CreateNameTextForFilter(nameIndex, pcdFiltersFrame, charName)
        local width = pcdFiltersFrame.CharNames[nameIndex]:GetStringWidth() or 0
        if width > maxNameWidth then
            maxNameWidth = width
        end
        nameIndex = nameIndex + 1
    end
    pcdFiltersNameOffset = math.max(0, math.ceil(maxNameWidth - 85))

    AddFiltersHeader(pcdFiltersFrame)
    CreateGlobalCheckButtonForCds()
    local heightMod = addPcdFilterData()
    local widthMod = GetFilterIndexPosX(NumberOfActivePcdCds + 1)

    if PcdDb and PcdDb["settings"] and PcdDb["settings"]["CloseOnEscape"] == "y" then
        EnableCloseOnEscape(false, true)
    end
    SetFrameTitle(pcdFiltersFrame, "Profession CD Filters")
    RegisterFrameForDrag(pcdFiltersFrame, false, "filters")
    AddBorderToFrame(pcdFiltersFrame)
    pcdFiltersFrame:Show()
    pcdFiltersFrame:SetPoint("CENTER")
    pcdFiltersFrame:SetSize(widthMod + 50, 45 + heightMod * 30)
end

function GetFilterIndexFromSpellId(spellId)
    if spellId == "global" then return 1 end
    for x, id in pairs(GetSortedProfessions()) do
        if spellId == id then
            return x + 1
        end
    end
end

function GetCharNameFromIndex(index)
    for name, charIndex in pairs(pcdFiltersFrame.CharIndices) do
        if index == charIndex then
            return name
        end
    end
end

function GetSpellIdFromIndex(index)
    if index == 1 then return "global"
    else 
        local counter = 2
        for n,v in pairs(PcdProfessionSortKey) do
            if n + 1 == index then
                return v
            else
                counter = counter + 1
            end
        end
    end
end

function addHeader(index, frame)
    local spellId = GetSpellIdFromIndex(index)

    if spellId == "global" then return end
    local itemId = GetItemIconFromSpellId(spellId)
    if not frame.Header[index] then
        frame.Header[index] = AddIconToFiltersFrame(index, itemId, spellId)
    else
        frame.Header[index]:ClearAllPoints()
        frame.Header[index]:SetPoint("TOPLEFT", GetFilterIndexPosX(index), -50)
    end
end

function AddFiltersHeader(frame)
    local globalIndex = GetFilterIndexFromSpellId("global")
    local globalX = GetFilterIndexPosX(globalIndex)
    if not frame.Header[globalIndex] then
        frame.Header[globalIndex] = AddTextToFrame(frame, "Global", "TOPLEFT", globalX, -60)
    else
        frame.Header[globalIndex]:ClearAllPoints()
        frame.Header[globalIndex]:SetPoint("TOPLEFT", globalX, -60)
    end
    local numItems = NumberOfActivePcdCds + 1
    for i = 1, numItems do
        addHeader(i, frame)
    end
end

function GetFilterIndexPosX(index)
    if index == 1 then return 110 + pcdFiltersNameOffset end
    if index == 2 then return 170 + pcdFiltersNameOffset end
    -- prev max: 310
    return (index - 2) * 35 + 170 + pcdFiltersNameOffset
end

function AddIconToFiltersFrame(index, itemId, spellId)
    local posX = GetFilterIndexPosX(index)
    logIfLevel(1, "getting icon for index " .. index .. " item id " .. tostring(itemId))
    local myIcon
    if itemId and C_Item and C_Item.GetItemIconByID then
        myIcon = C_Item.GetItemIconByID(itemId)
    elseif itemId and GetItemIcon then
        myIcon = GetItemIcon(itemId)
    end

    return AddIconToFrame(pcdFiltersFrame, "TOPLEFT", posX, -50, 28, 28, myIcon, spellId)
end

local createBorderFromSpellId = function(self, spellId, point, size)
    local r, g, b = GetSpellColorFromSpellId(spellId)
    if not r then
        return nil
    end
    return createBorder(self, r, g, b, point, size)
end

function createBorder(self, r, g, b, point, size)
    local bc = self.pcdGlow
    if(not bc) then
		if(not self:IsObjectType'Frame') then
			bc = self:GetParent():CreateTexture(nil, 'BACKGROUND')
		else
			bc = self:CreateTexture(nil, "BACKGROUND")
		end
        
		bc:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
		bc:SetBlendMode"ADD"
		-- bc:SetAlpha(.8)
        bc:SetColorTexture(r,g,b,1)
		bc:SetWidth(size)
		bc:SetHeight(size)

		bc:SetPoint("CENTER", point or self)
		self.pcdGlow = bc
	end
end

function AddIconToFrame(frame, pos, posX, posY, width, height, icon, spellId, iconFrame) 
    -- local iconFrame = frame:CreateTexture(icon, "BORDER")
    -- add in spell id
    -- todo: reuse frames.
    if not iconFrame then iconFrame = CreateFrame("Frame", nil, frame) end
    if not icon then icon = "Interface\\Icons\\INV_Misc_QuestionMark" end
    
    createBorderFromSpellId(iconFrame, spellId, nil, 33)
    -- BorderFrameIconLolBg:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0), CreateColor(1, 1, 1, 0))
    iconFrame:SetWidth(width)
    iconFrame:SetHeight(height)
    iconFrame:ClearAllPoints()
    iconFrame:SetPoint(pos, posX, posY)
    if not iconFrame.texture then
        iconFrame.texture = iconFrame:CreateTexture(nil, "ARTWORK")
    end
    iconFrame.texture:ClearAllPoints()
    iconFrame.texture:SetAllPoints(iconFrame)
    iconFrame.texture:SetTexture(icon)
    iconFrame.texture.tooltip = GetCdNameFromSpellId(spellId)
    -- iconFrame:SetTexture(iconTexture)
    -- AddBorderToFrame(iconFrame)
    logIfLevel (1, "icon added")
    return iconFrame
end

function AddBorderToFrame(f)
    if mainFrameBordersEnabled then
        local frameborder=CreateFrame("Frame", "Border_Frame", f)
        frameborder:SetAllPoints(f)
        frameborder:SetFrameStrata("BACKGROUND")
        frameborder:SetFrameLevel(1)
        frameborder.left=frameborder:CreateTexture(nil,"BORDER")
        frameborder.left:SetPoint("BOTTOMLEFT",frameborder,"BOTTOMLEFT",-2,-1)
        frameborder.left:SetPoint("TOPRIGHT",frameborder,"TOPLEFT",-1,1)
        frameborder.left:SetColorTexture(0,0,0,1)
        frameborder.right=frameborder:CreateTexture(nil,"BORDER")
        frameborder.right:SetPoint("BOTTOMLEFT",frameborder,"BOTTOMRIGHT",1,-1)
        frameborder.right:SetPoint("TOPRIGHT",frameborder,"TOPRIGHT",2,1)
        frameborder.right:SetColorTexture(0,0,0,1)
        frameborder.top=frameborder:CreateTexture(nil,"BORDER")
        frameborder.top:SetPoint("BOTTOMLEFT",frameborder,"TOPLEFT",-1,1)
        frameborder.top:SetPoint("TOPRIGHT",frameborder,"TOPRIGHT",1,2)
        frameborder.top:SetColorTexture(0,0,0,1)
        frameborder.bottom=frameborder:CreateTexture(nil,"BORDER")
        frameborder.bottom:SetPoint("BOTTOMLEFT",frameborder,"BOTTOMLEFT",-1,-1)
        frameborder.bottom:SetPoint("TOPRIGHT",frameborder,"BOTTOMRIGHT",1,-2)
        frameborder.bottom:SetColorTexture(0,0,0,1)
    end
end

function addPcdFilterData()
    pcdFiltersFrame.CharIndices = {
        ["global"] = 1,
    }
    local chars = GetAllChars(false)
    local counter = 2
    for charName, charData in pairs(chars) do
        pcdFiltersFrame.CharIndices[charName] = counter
        CreateNameTextForFilter(counter, pcdFiltersFrame, charName)
        for i = 1, NumberOfActivePcdCds + 1 do
            CreateCheckButtonForCharacterFilter(counter, pcdFiltersFrame, charName, GetSpellIdFromIndex(i), i)
        end
        counter = counter + 1
    end
    return counter
end

function GetClassColorString(charName)
    if PcdDb[charName] and PcdDb[charName]["class"] then 
        return classColors[PcdDb[charName]["class"]] 
    else
        return STD_WHITE
    end
end

function CreateNameTextForFilter(index, frame, charAndRealm)
    if not frame.CharNames then
        frame.CharNames = {}
    end
    local cColorString = GetClassColorString(charAndRealm)
    local charName = nil
    if charAndRealm == "global" then charName = "global" else charName = GetTextBefore(charAndRealm, ":") end
    if not frame.CharNames[index] then
        frame.CharNames[index] = AddTextToFrame(frame, cColorString .. CamelCase(charName), "TOPLEFT", 20, (index - 1) * -20 - 90)
    else
        frame.CharNames[index]:SetText(cColorString .. CamelCase(charName))
    end
end

function GetFiltersForCharacter(charName)
    return PcdDb[charName]["filters"]["global"]
end

function CreateGlobalCheckButtonForCds()
    CreateNameTextForFilter(1, pcdFiltersFrame, "global")
    for x, cdName in pairs(GetSortedProfessions()) do
        local checkedValue = "x"
        if PcdDb["settings"]["filters"][cdName] == "y" then checkedValue = "y" else checkedValue = nil end
        local spellIndex = x + 1
        if spellIndex then
            CreateCheckButton(1, pcdFiltersFrame, spellIndex)
            pcdFiltersFrame.CheckButtons[1][spellIndex]:SetChecked(checkedValue)
            pcdFiltersFrame.CheckButtons[1][spellIndex]:SetScript("OnClick", 
                function()
                    local isChecked = pcdFiltersFrame.CheckButtons[1][spellIndex]:GetChecked()
                    local newValue
                    if isChecked then newValue = "y" else newValue = "n" end
                    if (isChecked) then
                        pcdFiltersFrame.CheckButtons[1][spellIndex]:SetChecked(true)
                        SetShouldShowGlobalSpell(cdName, "y")
                    else
                        pcdFiltersFrame.CheckButtons[1][spellIndex]:SetChecked(nil)
                        SetShouldShowGlobalSpell(cdName, "n")
                    end
                    HandleGlobalCdClick(cdName, newValue)
                    UpdateAndRepaintIfOpen()
                end)
        end
    end
end


function CharacterHasCooldownWithId(charName, cdName)
    local charData = PcdDb[charName]["professions"]
    if IsNotNullTable(charData) then
        for profName, cds in pairs(charData) do
            logIfLevel(1, "CharacterHasCooldownWithId: " .. charName .. " : " .. profName)
            if not PcdDb[charName]["professions"][profName] then PcdDb[charName]["professions"][profName] = {} end
            if not PcdDb[charName]["professions"][profName]["cooldowns"] then PcdDb[charName]["professions"][profName]["cooldowns"] = {} end
            if PcdDb[charName]["professions"][profName]["cooldowns"][cdName] ~= nil then
                return true
            end
        end 
    else
        logIfLevel(1, 'table was null for ' .. charName .. " and " .. cdName)
    end 
    return false
end

function CharacterHasProfessionsCooldowns(charName)
    local charData = PcdDb[charName]["professions"]
    if IsNotNullTable(charData) then
        for profName, cds in pairs(charData) do
            local cdTable = PcdDb[charName]["professions"][profName]["cooldowns"]
            if not cdTable then PcdDb[charName]["professions"][profName]["cooldowns"] = {} end
            cdTable = PcdDb[charName]["professions"][profName]["cooldowns"]
            for cdName, x in pairs(PcdCdsToConsider) do
                if PcdDb[charName]["professions"][profName]["cooldowns"][cdName] then
                    return true
                end
            end
            logIfLevel(1, "CharacterHasCooldownWithId: " .. charName .. " : " .. profName .. " num cds: " .. #cdTable)
        end
    else
        logIfLevel(1, 'CharacterHasProfessionsCooldowns: charData table was null for ' .. charName)
    end 
    return false
end

function GetAllChars(filterWithCds)
    local dbData = {}
    for charName, charData in pairs(PcdDb) do
        if not (charName == "settings") then
            if (not filterWithCds) or CharacterHasProfessionsCooldowns(charName) then
                logIfLevel(1, "added " .. charName .. " to dbData")
                dbData[charName] = charData
            end
        end
    end
    return dbData
end

function CreateCheckButton(index, frame, spellIndex)
    if not frame.CheckButtons[index] then
        frame.CheckButtons[index] = {}
    end
    if not frame.CheckButtons[index][spellIndex] then
        frame.CheckButtons[index][spellIndex] = CreateFrame("CheckButton", "Filter_CheckButton_" .. index .. "_" .. spellIndex, pcdFiltersFrame, "UICheckButtonTemplate")
    end
    frame.CheckButtons[index][spellIndex]:ClearAllPoints()
    frame.CheckButtons[index][spellIndex]:SetPoint("TOPLEFT", 100 + pcdFiltersNameOffset + spellIndex * 35, (index - 1) * -20 - 80)
    frame.CheckButtons[index][spellIndex]:SetSize(30, 30)
end

function CreateCheckButtonForCharacterFilter(index, frame, charName, spellId, spellIndex)
    CreateCheckButton(index, frame, spellIndex)
    if PcdDb[charName]["filters"][spellId] == "y" then
        frame.CheckButtons[index][spellIndex]:SetChecked(true)
    else
        frame.CheckButtons[index][spellIndex]:SetChecked(nil)
    end
    if spellIndex > 1 and not (CharacterHasCooldownWithId(charName, spellId)) then
        logIfLevel(1, charName .. " does not have " .. spellId .. " so disabling: [" .. index .. "][" .. spellIndex .. "]")
    elseif spellIndex > 1 then
        frame.CheckButtons[index][spellIndex]:Enable()
    end
    frame.CheckButtons[index][spellIndex]:SetScript("OnClick", 
        function()
            local isChecked = frame.CheckButtons[index][spellIndex]:GetChecked()
            local shouldCheckValue
            if isChecked then shouldCheckValue = "y" else shouldCheckValue = "n" end
            if (isChecked) then
                frame.CheckButtons[index][spellIndex]:SetChecked(true)
                SetShouldShowCdForChar(charName, spellId, "y")
            else
                frame.CheckButtons[index][spellIndex]:SetChecked(nil)
                SetShouldShowCdForChar(charName, spellId, "n")
            end
            if spellIndex == 1 then HandleGlobalCharacterClick(charName, isChecked)
            else HandleSpecificClick(charName, spellId, shouldCheckValue) end

            logIfLevel(2, "index: " .. index .. ", char: " .. charName .. ", spell: " .. spellId .. " spellindex: " .. spellIndex)
            UpdateAndRepaintIfOpen()
        end)
end

function HandleSpecificClick(charName, spellId, shouldCheck)
    local charIndex = pcdFiltersFrame.CharIndices[charName]
    pcdFiltersFrame.CheckButtons[charIndex][1]:SetChecked(nil)
    pcdFiltersFrame.CheckButtons[1][GetFilterIndexFromSpellId(spellId)]:SetChecked(nil)
    logIfLevel(2, "resetting globals for " .. spellId .. " and " .. charName)
    PcdDb[charName]["filters"][spellId] = shouldCheck
    PcdDb[charName]["filters"]["global"] = "x"
    PcdDb["settings"]["filters"][spellId] = "x"
end

function HandleGlobalCdClick(spellId, shouldCheck)
    local spellIndex = GetFilterIndexFromSpellId(spellId)
    PcdDb["settings"]["filters"][spellId] = shouldCheck
    for charName in pairs(PcdDb) do
        if not charName == "settings" then  
            PcdDb[charName]["filters"][spellId] = shouldShow
        end
    end
    local checkValue
    if shouldCheck == "n" then checkValue = nil else checkValue = true end
    local targetValue
    for i = 2, #pcdFiltersFrame.CheckButtons do
        -- don't overwrite value if global filter is defined on character level
        local charName = GetCharNameFromIndex(i)
        if PcdDb[charName]["filters"]["global"] ~= "y" then
            local button = pcdFiltersFrame.CheckButtons[i][spellIndex]
            button:SetChecked(checkValue)
            PcdDb[charName]["filters"][spellId] = shouldCheck
        else
            logIfLevel(2, "did not set " .. spellId .. " to " .. shouldCheck .. " because char index " .. i .. " was not y")
        end
    end
end

function HandleGlobalCharacterClick(charName, shouldCheck)
    local charIndex = pcdFiltersFrame.CharIndices[charName]
    local targetValue
    local checkedValue
    if shouldCheck then targetValue = "y" else targetValue = "n" end
    if shouldCheck then checkedValue = true else checkedValue = nil end
    PcdDb[charName]["filters"]["global"] = targetValue
    for i = 2, #pcdFiltersFrame.CheckButtons[charIndex] do
        -- don't overwrite value if global filter is defined on spell level
        local spellId = GetSpellIdFromIndex(i)
        if PcdDb["settings"]["filters"][spellId] ~= "y" then
            local button = pcdFiltersFrame.CheckButtons[charIndex][i]
            button:SetChecked(checkedValue)
            PcdDb[charName]["filters"][spellId] = targetValue
        else
            logIfLevel(2, "did not set " .. spellId .. " to " .. targetValue .. " because global spellId filter " .. i .. " was not y")
        end
    end
end

function CamelCase(str)
    -- TODO: remove hack avoiding index error for non string.
    if str == nil then str = " " end
    local function tchelper(first, rest)
        return first:upper()..rest:lower()
     end
     str = str:gsub("(%a)([%w_']*)", tchelper)
     return str
end

function SetShouldShowGlobalSpell(spellId, shouldShow)
    PcdDb["settings"]["filters"][spellId] = shouldShow

    for charName in pairs(PcdDb) do
        if not charName == "settings" 
            and PcdDb[charName]["filters"] 
            and IsNotNullTable(PcdDb[charName]["filters"]) then

            if not PcdDb[charName]["filters"]["global"] == "y" then
                PcdDb[charName]["filters"][spellId] = shouldShow
            end
        end
    end
end

function SetShouldShowCdForChar(charName, spellId, shouldShow)
    if spellId == "global" then
        PcdDb[charName]["filters"][spellId] = shouldShow
        if PcdDb[charName]["filters"] and IsNotNullTable(PcdDb[charName]["filters"]) then
            for k, v in pairs(PcdDb[charName]["filters"]) do
                if not PcdDb[charName]["filters"][spellId] then
                    PcdDb[charName]["filters"][k] = shouldShow
                end
            end
        end
    else
        PcdDb[charName]["filters"][spellId] = shouldShow
        PcdDb[charName]["filters"]["global"] = "x"
        PcdDb["settings"]["filters"][spellId] = "x"
    end
end

function ShouldShowProf(charName, spellId)
    local globalVal = PcdDb["settings"]["filters"][spellId]
    local charGlobalVal = PcdDb[charName]["filters"]["global"]
    local specificVal = PcdDb[charName]["filters"][spellId]
    -- todo: Rework. Has to return true if:
    -- global filter is not no
    -- char filter is not no
    -- char specific filter is not no
    -- char has profession
    if (globalVal == "y" or charGlobalVal == "y") then return true
    elseif globalVal == "n" or charGlobalVal == "n" then return false
    else return specificVal == "y" end
end

-- /script ClearFontStrings(pcdFrame)
function ClearFontStrings(f)
    if f.fontStrings and type(f.fontStrings) == "table" then
        for i = 1, #f.fontStrings do
            if f.fontStrings[i] then
                if f.fontStrings[i]["R"] then
                    f.fontStrings[i]["R"]:Hide()
                end
                if f.fontStrings[i]["L"] then
                    f.fontStrings[i]["L"]:Hide()
                end
            end
        end
    end
end

function EnableCloseOnEscape(shouldPrint, disableShowOnLogin)
    if PcdDb and PcdDb["settings"] then
        PcdDb["settings"]["CloseOnEscape"] = "y"
        if (shouldPrint) then
            print ("Enabled 'Close on escape' for PCD.")
        end
        if disableShowOnLogin then
            DisableShowOnLogin(shouldPrint, false)
        end
    end
    tinsert(UISpecialFrames, pcdFrame:GetName())
    tinsert(UISpecialFrames, pcdOptionsFrame:GetName())
    tinsert(UISpecialFrames, pcdFiltersFrame:GetName())
end

function DisableCloseOnEscape(shouldPrint, disableShowOnLogin)
    if PcdDb and PcdDb["settings"] then
        PcdDb["settings"]["CloseOnEscape"] = "n"
    end
    if shouldPrint then
        print ("Disabled 'Close On Escape' for PCD. Reload UI (/reload) for this to take effect.")
    end
    if disableShowOnLogin then
        DisableShowOnLogin(shouldPrint, false)
    end
end

-- function EnableShowOldCdsInFilters(shouldPrint)
--     if PcdDb and PcdDb["settings"] then
--         pcdShowOldCdsInFilters = true
--         PcdDb["settings"]["ShowOldCds"] = "y"
--         PCDLDBIcon:Show("PCD")
--     end
--     if shouldPrint then
--         print ("Enabled visibility of old CDs in filters for PCD.")
--     end
-- end

-- function DisableShowOldCdsInFilters(shouldPrint)
--     if PcdDb and PcdDb["settings"] then
--         pcdShowOldCdsInFilters = nil
--         PcdDb["settings"]["ShowOldCds"] = "n"
--         PCDLDBIcon:Show("PCD")
--     end
--     if shouldPrint then
--         print ("Disabled visibility of old CDs in filters for PCD.")
--     end
-- end

function EnableMinimapButton(shouldPrint)
    if PcdDb and PcdDb["settings"] then
        pcdShowMinimapButton = true
        PcdDb["settings"]["ShowMinimapButton"] = "y"
        PCDLDBIcon:Show("PCD")
    end
    if shouldPrint then
        print ("Minimap button visibility enabled for PCD.")
    end
end

function DisableMinimapButton(shouldPrint)
    if PcdDb and PcdDb["settings"] then
        pcdShowMinimapButton = nil
        PcdDb["settings"]["ShowMinimapButton"] = "n"
        PCDLDBIcon:Hide("PCD")
    end
    if shouldPrint then
        print ("Minimap button visibility disabled for PCD.")
    end
end

function EnableShowOnLogin(shouldPrint, disableCloseOnEscape)
    if PcdDb and PcdDb["settings"] then
        pcdShowOnLogin = true
        PcdDb["settings"]["ShowOnLogin"] = "y"
    end
    if shouldPrint then
        print ("PCD overview will be shown on login.")
    end
    if disableCloseOnEscape then
        DisableCloseOnEscape(shouldPrint, false)
    end
end

function DisableShowOnLogin(shouldPrint)
    if PcdDb and PcdDb["settings"] then
        pcdShowOnLogin = false
        PcdDb["settings"]["ShowOnLogin"] = "n"
    end
    if shouldPrint then
        print ("PCD overview will be hidden login.")
    end
end

function ResetPosition()
    if PcdDb["settings"] and PcdDb["settings"]["positions"]["overview"] then
        PcdDb["settings"]["positions"] = {}
    end
    UpdateAndRepaintIfOpen();
end

function PrintHelp()
    print("Profession Cooldown (PCD) tracks your profession cooldowns. type /pcd to toggle the main frame visibility.")
    print("Cooldowns are updated when you open or close the given profession. Cooldowns are only added to the list once they are on cooldown, but will show up after that.")
    print("Drag the window to change its position. Close it by clicking 'X' button or press the Escape key")
    print("/pcd update, triggers a manual update.")
    print("Type /pcd options to open options menu.")
    print("Type /pcd filters to set up filters")
end

function StartsWith(msg, pattern)
    return msg:find("^" .. pattern) ~= nil
end

function Capitalize(str)
    return str:gsub("(%a)([%w_']*)", function(first, rest) return first:upper()..rest:lower() end)
end

function ResetCharacter(message)
    local rawInput = GetTextAfter(message, "reset ")
    local target = rawInput and rawInput:match("^%s*(.-)%s*$")
    if not target or target == "" then
        print("PCD: Please specify a character name to reset.")
        return
    end

    if PcdDb then
        local targetLower = target:lower()
        local currentRealm = GetRealmOrRulesetName and GetRealmOrRulesetName() or (GetRealmName and GetRealmName() or "")
        local currentRealmKey = (target .. ":" .. currentRealm):lower()
        local matchedKey = nil

        for key in pairs(PcdDb) do
            if key ~= "settings" then
                local keyLower = key:lower()
                if keyLower == targetLower or keyLower == currentRealmKey then
                    matchedKey = key
                    break
                end
                local nameOnly = GetTextBefore(key, ":")
                if nameOnly and nameOnly:lower() == targetLower and not matchedKey then
                    matchedKey = key
                end
            end
        end

        if matchedKey then
            PcdDb[matchedKey] = {}
            print("PCD: Data for '" .. matchedKey .. "' has been reset.")
            return
        end
    end
    print("Could not find data for '" .. target .. "'.")
end

function FreshInit()
    PcdDb = {}
    InitDbTable()
    UpdateCharacterProfessionDb()
    InitDbTable()
    UpdateCds()
end

function HasVersionData()
    return PcdDb and PcdDb["settings"] and PcdDb["settings"]["version"]
end

function VersionMatchesAddonVersion()
    return pcdVersion == PcdDb["settings"]["version"]
end

function ShouldPcdUpdate()
    return not HasVersionData() or not VersionMatchesAddonVersion()
end

function UpdateVersionInDb(versionNumber)
    PcdDb["settings"]["version"] = versionNumber
end

function UpdateDataFormatVersion()
    if ShouldPcdUpdate() then
        UpdateVersionInDb(pcdVersion)
        FreshInit()
    end
end

local PCDLDB, doUpdateMinimapButton;
function CreateBroker()
    pcdLdbData = {
        type = "data source",
		label = "PCD",
		icon = "Interface\\Icons\\inv_misc_pocketwatch_01",
        OnLoad = function(self)
            self.registry = {
                id = "PCD",
                category = "Profession",
                controlVariables = {
                    ShowIcon = true,
                    ShowLabelText = true,
                    ShowRegularText = true,
                    ShowColoredText = true,
                    DisplayOnRightSide = true
                },
            };
        end,
		OnClick = function(self, button)
			if (button == "LeftButton" and IsShiftKeyDown()) then
				CreatePcdFiltersFrame()
			elseif (button == "LeftButton") then
				UpdateDataFormatVersion()
                if pcdFrame and pcdFrame:IsShown() then
                    pcdFrame:Hide()
                else
                    UpdateCds()
                    CreatePCDFrame()
                end
			elseif (button == "RightButton" and IsShiftKeyDown()) then
				FreshInit()
			elseif (button == "RightButton") then
				InitDbTable()
                if pcdOptionsFrame and pcdOptionsFrame:IsShown() then
                    pcdOptionsFrame:Hide()
                else 
                    CreatePcdOptionsFrame()
                end
			end
		end,
		OnLeave = function(self, button)
			doUpdateMinimapButton = nil;
		end,
		OnTooltipShow = function(tooltip)
            logIfLevel(1, "Update triggered from OnTooltipShow")
            UpdateAndRepaintIfOpen()
			doUpdateMinimapButton = true;
			UpdateMinimapButton(tooltip, doUpdateMinimapButton);
		end,
		OnEnter = function(self, button)
            logIfLevel(1, "Update triggered from OnEnter")
            UpdateAndRepaintIfOpen()
			GameTooltip:SetOwner(self, "ANCHOR_NONE")
			GameTooltip:SetPoint("TOPLEFT", self, "BOTTOMLEFT")
			doUpdateMinimapButton = true;
			UpdateMinimapButton(GameTooltip, true);
			GameTooltip:Show()
		end,
	};
	PCDLDB = LDB:NewDataObject("PCD", pcdLdbData);
    if LDB and PCDLDBIcon and PCDLDB then
        PCDLDBIcon:Register("PCD", pcdLdbData, PcdDb["settings"])
        if not pcdShowMinimapButton then
            logIfLevel(2, "called hide on minimap button from create broker.")
            C_Timer.After(0.5, function()
                PCDLDBIcon:Hide("PCD")
            end)
        end
    end
    return pcdLdbData
end

function UpdateMinimapButton(tooltip, usingPanel)
	local _, relativeTo = tooltip:GetPoint();
	if (doUpdateMinimapButton and (usingPanel or relativeTo and relativeTo:GetName() == "LibDBIcon10_PCD")) then
        tooltip:ClearLines()
        local colors = GetColorOfLowestCd()
        local header = "PCD"
        if colors then
            header = RGBATableToColorString(colors, "PCD")
        end
		tooltip:AddLine(header);
        tooltip:AddLine(" ");
        AddCooldownsToTooltip(tooltip)
        tooltip:AddLine(" ");
		tooltip:AddLine("|cFF9CD6DELeft-Click|r Show Cooldowns");
		tooltip:AddLine("|cFF9CD6DERight-Click|r Show Options");
		tooltip:AddLine("|cFF9CD6DEShift Left-Click|r Show filters");
		tooltip:AddLine("|cFF9CD6DEShift Right-Click|r Reset All Data");
        tooltip:AddLine(DescribeCdColors())
		C_Timer.After(1, function()
			UpdateMinimapButton(tooltip, usingPanel);
		end)
	end
end

function CreateCharSpellText(charAndRealm, spellName, cooldownText)
    local charName = GetTextBefore(charAndRealm, ":")
    local classColorString = GetClassColorString(charAndRealm)

    local result = classColorString .. charName .. STD_WHITE .. " - " .. spellName
    if cooldownText then return result .. cooldownText
    else return result end
end

function AddCooldownsToTooltip(tooltip)
    local charSpellAndCd = GetAllNamesAndCdsOnAccount()
    local sortedProfData = {}
    for i = 1, #charSpellAndCd do
        sortedProfData[i] = charSpellAndCd[i]
    end
    table.sort(sortedProfData, function (lhs, rhs) return lhs[3] < rhs[3] end)
    for i = 1, #sortedProfData do
        if sortedProfData[i] then
            local line = sortedProfData[i]

            local cooldownText = GetCooldownText(line[3])
            local spellId = line[2]
            local charAndRealm = line[1]
            local charName = GetTextBefore(line[1], ":")
            if ShouldShowProf(charAndRealm, spellId) then
                local cColorString = GetClassColorString(charAndRealm)
                local spellName = RGBATableToColorString(cooldownText.color, CamelCase(GetCdNameFromSpellId(spellId)))
                tooltip:AddDoubleLine(CreateCharSpellText(charAndRealm, spellName), "" .. cooldownText.text, 1, 1, 1, cooldownText.color[1], cooldownText.color[2], cooldownText.color[3])
            else
                logIfLevel(1, "skipped " .. charName .. " - " .. spellId)
            end
        end
    end
end


NOT_READY =   { 0.9,  0,    0,    1} -- red
LONG_TIME =   { 0.97, 0.43, 0.13, 1} -- orange
MEDIUM_TIME = { 1,    1,    0.03, 1} -- yellow
SOON_READY  = { 0,    0.76, 0.95, 1} -- blue
READY =       { 0,    0.9,  0,    1} -- green

TimeCategoryToColorMap = {
    [1] = READY,
    [2] = SOON_READY,
    [3] = MEDIUM_TIME,
    [4] = LONG_TIME,
    [5] = NOT_READY
}

TimeLimits = {
    [1] = 0,
    [2] = 4,
    [3] = 8,
    [4] = 24
}

function GetCdTimeCategory(cooldown)
    local secondsLeft = cooldown - GetServerTime()
    local hoursLeft = secondsLeft / 3600
    return GetHoursLeftTimeCategory(hoursLeft)
end

function GetHoursLeftTimeCategory(hoursLeft)
    local max = 0
    local sortedTimeLimits = SortByKey(TimeLimits)
    for k, v in pairs(sortedTimeLimits) do
        if (hoursLeft <= v) then
            return k
        end
        max = k
    end
    return max + 1
end

function GetCdColor(cooldown)
    local category = GetCdTimeCategory(cooldown)
    color = TimeCategoryToColorMap[category]
    return color
end

function GetHoursLeftColor(hoursLeft)
    return TimeCategoryToColorMap[GetHoursLeftTimeCategory(hoursLeft)]
end

-- /script print(DescribeCdColors())
function DescribeCdColors()
    text = ""
    local max = 0
    local sortedTimeLimits = SortByKey(TimeLimits)
    for k, v in pairs(sortedTimeLimits) do
        local t
        if v == 0 then t = "Ready  " else t = v .. "h  " end
        max = v
        text = text .. RGBATableToColorString(GetHoursLeftColor(v), t)
    end
    return text .. RGBATableToColorString(GetHoursLeftColor(max + 1), ">" .. max .. "h")
end

function GetCdAsText(cooldown)
    local secondsLeft = cooldown - GetServerTime()
    local hoursLeft = secondsLeft / 3600
    if hoursLeft <= 0 then return "Ready"
    else
        cdText = ""
        if hoursLeft >= 24 then cdText = cdText .. math.floor(hoursLeft / 24) .. " d " end
        if math.floor(hoursLeft % 24) ~= 0 then
            cdText = cdText .. math.floor(hoursLeft % 24) .. " h "
        end
        cdText = cdText .. math.floor((hoursLeft % 1) * 60) .. " m "
        return cdText
    end
end

function GetCooldownText(cooldown)
    cd = {}
    cd.text  = GetCdAsText(cooldown)
    cd.color = GetCdColor(cooldown)
    return cd
end

SLASH_PCD1 = "/pcd"
SlashCmdList["PCD"] = function(msg)
    if msg == "update" then
        UpdateCds()
        -- GetCooldownsFromSpellIds()
        if pcdFrame and pcdFrame:IsShown() then
            CreatePCDFrame()
        end
    elseif msg == "filters" or msg == "filter" then
        if pcdFiltersFrame and pcdFiltersFrame:IsShown() then
            pcdFiltersFrame:Hide()
        else
            UpdateCds()
            CreatePcdFiltersFrame()
        end
    elseif msg == nil or msg == "" then
        UpdateDataFormatVersion()
        if pcdFrame and pcdFrame:IsShown() then
            pcdFrame:Hide()
        else
            UpdateCds()
            CreatePCDFrame()
        end
    elseif msg == "options" or msg == "option" then
        InitDbTable()
        if pcdOptionsFrame and pcdOptionsFrame:IsShown() then
            pcdOptionsFrame:Hide()
        else
            CreatePcdOptionsFrame()
        end
    elseif msg == "reset" then
        ResetPosition()
    elseif msg == "resetalldata" then
        FreshInit()
    elseif StartsWith(msg, "reset") then
        ResetCharacter(msg)
    elseif msg == "db 1" then
        debugLevel = 1
    elseif msg == "db 2" then
        debugLevel = 2
    elseif msg == "db 3" then
        debugLevel = 3
    elseif msg == "help" then
        PrintHelp()
    else
        print ("'/pcd " .. msg .. "' is not a valid pcd command")
    end
end

C_Timer.NewTicker(4, UpdateColorOfIconAndLDBString)
