local _, A = ...
local events = CreateFrame("Frame")
local nextDue, started, queued, itemsDirty, recipesDirty

function A.Refresh()
    if not A.me then return end
    local rows = A.Rows(GetServerTime())
    if not started or InCombatLockdown() then
        A.Draw(rows, {})
        return
    end
    local cards, fresh
    cards, fresh, nextDue = A.UpdateAlerts(rows)
    A.Draw(rows, cards)
    A.Announce(fresh)
end

local function scan()
    queued = nil
    if not started or InCombatLockdown() then return end
    A.ResetInventoryCache()
    A.RecoverShaker()
    A.ScanStudy()
    if recipesDirty then A.ScanRecipes() end
    if itemsDirty or (recipesDirty and A.professionOpen) then A.ScanItems() end
    itemsDirty, recipesDirty = nil, nil
    A.Refresh()
end

local function schedule(items, recipes)
    itemsDirty = itemsDirty or items
    recipesDirty = recipesDirty or recipes
    if started and not queued and not InCombatLockdown() then
        queued = true
        C_Timer.After(0.4, scan)
    end
end

function A.ManualScan()
    if InCombatLockdown() then
        print("|cffffcf78Crafting|r  Scan deferred until combat ends.")
        return
    end
    itemsDirty, recipesDirty = true, true
    scan()
    A.Open("list")
    print("|cffffcf78Crafting|r  Checked bags, spellbook and known recipes"
        .. (A.bankOpen and ", including the personal bank." or ". Open the bank to include it."))
end

local function command(msg)
    local cmd = msg:lower():match("^%s*(%S*)")
    if cmd == "scan" then A.ManualScan()
    elseif cmd == "test" then A.Preview()
    elseif cmd == "settings" or cmd == "options" then A.Open("settings")
    elseif cmd == "characters" then A.Open("characters")
    elseif cmd == "shop" or cmd == "shopping" then A.Open("shopping")
    elseif cmd == "opportunities" or cmd == "opp" then A.Open("opportunities")
    elseif cmd == "clear" then
        A.active, A.preview = {}, nil
        A.Refresh()
    elseif cmd == "help" then
        print("|cffffcf78/fcd|r  timers  •  shop  •  opp  •  settings  •  characters  •  scan  •  test  •  clear")
    else A.Open("list") end
end

local function login()
    ForeverCraftingCDRemindersDB = ForeverCraftingCDRemindersDB or {}
    A.Initialize(ForeverCraftingCDRemindersDB, A.PlayerKey())
    A.UpdateMinimap(0)
    SLASH_FOREVERCRAFTINGCD1 = "/fcd"
    SLASH_FOREVERCRAFTINGCD2 = "/fccd"
    SlashCmdList.FOREVERCRAFTINGCD = command
    if Settings and Settings.RegisterCanvasLayoutCategory then
        local page = CreateFrame("Frame")
        page.name = "Forever Crafting CD Reminders"
        local open = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
        open:SetSize(250, 28)
        open:SetPoint("TOPLEFT", 20, -25)
        open:SetText("Configure crafting reminders")
        open:SetScript("OnClick", function()
            if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
            A.Open("settings")
        end)
        local category = Settings.RegisterCanvasLayoutCategory(page, page.name)
        Settings.RegisterAddOnCategory(category)
    end
    -- Give inventory and spell data a moment to settle after login or /reload.
    C_Timer.After(1.5, function()
        started = true
        itemsDirty, recipesDirty = true, true
        scan()
        if not next(A.me.timers) and not A.me.introduced and not A.me.muteHere then
            A.me.introduced = true
            print("|cffffcf78Crafting|r  Open your professions and bank to find cooldowns. /fcd for timers and settings.")
        end
    end)
    C_Timer.NewTicker(1, function()
        if started and not InCombatLockdown() and (A.Visible() or (nextDue and GetServerTime() >= nextDue)) then A.Refresh() end
    end)
    C_Timer.After(5, function() schedule(true, false) end)
end

events:SetScript("OnEvent", function(_, event, unit, castGUID, spellID)
    if event == "PLAYER_LOGIN" then
        login()
    elseif not A.me then
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        schedule(true, true)
    elseif event == "BANKFRAME_OPENED" then
        A.bankOpen = true
        if not InCombatLockdown() then A.ScanItems() end
        schedule(true, false)
    elseif event == "BANKFRAME_CLOSED" then
        A.bankOpen = nil
        schedule(true, false)
    elseif event == "TRADE_SKILL_SHOW" then
        A.professionOpen = true
        if not InCombatLockdown() then A.ScanRecipes() end
        schedule(false, true)
    elseif event == "TRADE_SKILL_CLOSE" then
        A.professionOpen = nil
    elseif event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
        schedule(false, false)
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if unit ~= "player" or (issecretvalue and issecretvalue(spellID)) then return end
        if (not InCombatLockdown() or spellID == A.STUDY_SPELL) and A.Crafted(spellID) then
            schedule(true, true)
            C_Timer.After(2, function() schedule(true, true) end)
        end
    elseif event == "PLAYER_LOGOUT" then
        if not InCombatLockdown() then
            if A.professionOpen then A.ScanRecipes() end
            A.ScanItems()
        end
    elseif A.bankOpen and (event == "BAG_UPDATE_DELAYED" or event == "PLAYERBANKSLOTS_CHANGED") then
        -- Capture transfers before a quick bank close can cancel the delayed scan.
        if not InCombatLockdown() then A.ScanItems() end
        schedule(true, false)
    elseif event == "BAG_UPDATE_DELAYED" or event == "BAG_UPDATE_COOLDOWN"
        or event == "BANK_TABS_CHANGED" or event == "PLAYERBANKSLOTS_CHANGED" then
        schedule(true, false)
    else
        schedule(false, true)
    end
end)

for _, event in ipairs({
    "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED", "PLAYER_LOGOUT",
    "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
    "BANK_TABS_CHANGED", "PLAYERBANKSLOTS_CHANGED", "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE",
    "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "TRADE_SKILL_ITEM_CRAFTED_RESULT",
    "SKILL_LINES_CHANGED", "SPELLS_CHANGED", "PLAYER_ENTERING_WORLD",
}) do
    if not C_EventUtils or C_EventUtils.IsEventValid(event) then events:RegisterEvent(event) end
end
events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
