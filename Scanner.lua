local _, A = ...
local shaker = 15846

local function readable(value)
    if not issecretvalue or not issecretvalue(value) then return value end
end

-- A cooldown may be unavailable, including while the client changes
-- profession data sources. Never persist secret or disabled readings.
local function query(fn, ...)
    if not fn then return end
    local ok, a, b, c = pcall(fn, ...)
    if ok then return readable(a), readable(b), readable(c) end
end

local function remaining(start, duration, enabled)
    if type(start) ~= "number" or type(duration) ~= "number" then return end
    if enabled == false or enabled == 0 then return end
    if duration == 0 then return 0 end
    if duration < 3 then return end -- global cooldown
    -- A start before system boot can be returned as unsigned milliseconds.
    local elapsed = GetTime() - start
    if elapsed < -(2^31 / 1000) then elapsed = elapsed + 2^32 / 1000 end
    local left = duration - elapsed
    if left > duration + 1 or left < 0 then return end
    return left
end

local function spellTime(id)
    if C_Secrets and query(C_Secrets.ShouldSpellCooldownBeSecret, id) then return end
    local cd = query(C_Spell.GetSpellCooldown, id)
    if cd then
        return remaining(readable(cd.startTime), readable(cd.duration), readable(cd.isEnabled))
    end
end

local function longest(a, b)
    if a and b then return math.max(a, b) end
    return a or b
end

function A.ScanItems()
    local C, index = C_Container, Enum.BagIndex
    local found, best, location, pouchFound, pouchLeft
    local function scan(bag, where, counts)
        if not bag then return 0 end
        local size = query(C.GetContainerNumSlots, bag) or 0
        for slot = 1, size do
            local id = readable(C.GetContainerItemID(bag, slot))
            if counts[id] then
                local info = query(C.GetContainerItemInfo, bag, slot)
                local n = info and readable(info.stackCount)
                if type(n) == "number" and n > 0 then
                    counts[id] = counts[id] + n
                else
                    counts[id] = nil
                end
            end
            if id == shaker then
                found = true
                local left = remaining(query(C.GetContainerItemCooldown, bag, slot))
                if not location or (left and (not best or left > best)) then
                    location, best = where, left
                end
            elseif id == A.POUCH_ITEM and where == "Bags" then
                pouchFound = true
                pouchLeft = remaining(query(C.GetContainerItemCooldown, bag, slot))
            end
        end
        return size
    end

    local bags = A.NewCounts()
    local slots = scan(index.Backpack, "Bags", bags)
    for i = 1, 4 do scan(index["Bag_" .. i], "Bags", bags) end
    scan(index.ReagentBag, "Bags", bags)
    if slots > 0 then
        bags.checked = GetServerTime()
        A.me.bags = bags
    end
    if pouchFound then
        A.pouchInBags = true
        local byID = remaining(query(C_Item.GetItemCooldown, A.POUCH_ITEM))
        if byID and byID > 0 then pouchLeft = longest(pouchLeft, byID) end
        A.Record("pouch", pouchLeft, "Bags", query(C_Item.GetItemIconByID, A.POUCH_ITEM))
    elseif slots > 0 then
        A.pouchInBags, A.me.confirmed.pouch = nil, nil
    end
    if A.bankOpen then
        local bank, complete = A.NewCounts(), true
        local tabs = query(C_Bank.FetchPurchasedBankTabIDs, Enum.BankType.Character)
        if not tabs or #tabs == 0 then
            tabs = {}
            for i = 1, 9 do
                local bag = index["CharacterBankTab_" .. i]
                if bag and (query(C.GetContainerNumSlots, bag) or 0) > 0 then
                    tabs[#tabs + 1] = bag
                end
            end
        end
        for _, bag in ipairs(tabs) do
            if scan(bag, "Bank", bank) == 0 then complete = false end
        end
        if complete and #tabs > 0 then
            bank.checked = GetServerTime()
            A.me.bank = bank
        end
    end

    if not found then A.saltZero = nil end
    if found then
        local byID = remaining(query(C_Item.GetItemCooldown, shaker))
        -- A generic zero for an inaccessible bank item is not evidence
        -- of readiness. A running item cooldown is useful in either place.
        if byID and byID > 0 then best = longest(best, byID) end
        if best ~= 0 then A.saltZero = nil end
        -- An initial 0 can precede the real cooldown. Require a stable
        -- reading after inventory initialization. A positive time wins.
        if best == 0 and not A.me.confirmed.salt then
            if not A.saltZero then
                A.saltZero = GetTime()
                C_Timer.After(2.2, function()
                    if A.saltZero and not InCombatLockdown() then A.ScanItems(); A.Refresh() end
                end)
            end
            if GetTime() - A.saltZero < 2 then best = nil end
        end
        A.Record("salt", best, location, query(C_Item.GetItemIconByID, shaker))
        A.me.timers.salt.location = location
    elseif A.me.bank and A.me.bank[shaker] == 0 then
        A.me.confirmed.salt = nil
    end
end

local function known(id)
    return query(C_SpellBook.IsSpellKnown, id) or query(IsPlayerSpell, id)
end

function A.ScanStudy()
    local id = A.STUDY_SPELL
    local inBook = query(C_SpellBook.IsSpellKnown, id)
    local playerSpell = query(IsPlayerSpell, id)
    if not (inBook or playerSpell) then
        if inBook == false or playerSpell == false then
            A.me.learned[id], A.me.confirmed.study = false, nil
            local row = A.player .. "/study"
            A.seen[row], A.active[row], A.pending[row], A.lastLeft[row] = nil, nil, nil, nil
        end
        return
    end
    A.me.learned[id] = true
    local left = spellTime(id)
    if left == 0 and IsInInstance and IsInInstance() then
        -- An instance can hide the cooldown or return a misleading zero.
        left = nil
    end
    A.Record("study", left, "Spellbook")
end

local function ownProfession(api)
    return A.professionOpen and not query(api.IsTradeSkillLinked)
        and not query(api.IsTradeSkillGuild) and not query(api.IsTradeSkillGuildMember)
        and not query(api.IsNPCCrafting) and query(api.IsTradeSkillReady) ~= false
end

function A.ScanRecipes()
    local api = C_TradeSkillUI
    local open = ownProfession(api)
    local current = A.ScanSkills(open)
    local seen, results = {}, {}
    local function read(id, info)
        local group = A.spells[id]
        local key = group or ("recipe" .. id)
        local learned = info and readable(info.learned)
        if open and learned == false then
            seen[id] = true
            if group or A.me.timers[key] then
                A.me.learned[id] = false
                if A.me.transmutes then A.me.transmutes[id] = nil end
            end
            return
        end
        local verified = (open and learned) or (group and known(id))
        if not verified and not (group and learned) then return end
        seen[id] = true
        local left
        if learned and api.GetRecipeCooldown then
            local ok, value = pcall(api.GetRecipeCooldown, id)
            if ok and not (issecretvalue and issecretvalue(value)) then
                left = value
                -- An open, loaded recipe book reports nil for a ready
                -- recipe. Failed queries and closed books do not count.
                if open and value == nil then left = 0 end
            end
        end
        if type(left) ~= "number" or left < 0 then left = nil end
        -- Discover other long crafting timers from the player's recipe
        -- book, without filling the list with ordinary zero-CD recipes.
        if not group and not A.me.timers[key] and (not left or left <= 0) then return end
        -- Remember every learned alternative before merging shared timers.
        if verified then A.me.learned[id] = true end
        if group == "transmute" and verified then
            A.LearnMaterials(key, id)
        elseif not group and open then
            A.LearnMaterials(key, id, query(api.GetRecipeSchematic, id, false))
        end
        local source = "Profession"
        if not left or left == 0 then
            local spell = spellTime(id)
            if spell and (not left or spell > 0) then left, source = spell, "Spellbook" end
        end
        local old = results[key]
        if old and (not left or (old.left and old.left >= left)) then return end
        local name
        if not group then name = readable(info.name) or ("Recipe " .. id) end
        results[key] = { left = left, source = source, name = name,
            icon = (info and readable(info.icon)) or query(C_Spell.GetSpellTexture, id) }
    end

    if open then
        for _, id in ipairs(query(api.GetAllRecipeIDs) or {}) do
            local info = query(api.GetRecipeInfo, id)
            if info then read(id, info) end
        end
    end
    for id, key in pairs(A.spells) do
        if not seen[id] then
            local info
            -- The closed book may still hold the pre-craft snapshot.
            -- Use it for first discovery only, never to revise a timer.
            local saved = A.me.timers[key]
            if A.InProfession(key, current) or (not A.professionOpen and not (saved and saved.due)) then
                info = query(api.GetRecipeInfo, id)
            end
            read(id, info)
        end
    end
    for key, data in pairs(results) do
        A.Record(key, data.left, data.source, data.icon, data.name)
    end
end

-- A successful local cast can precede the client's cooldown update.
-- Seed an estimate only for known Forever casts. Scans replace it with
-- the actual remaining time. Never guess when importing an old timer.
local hours = { [19566] = 71, [18560] = 95, [17187] = 47, [1317279] = 47, [A.STUDY_SPELL] = 23,
    [11479] = 1, [11480] = 1, [25146] = 1/6 }
function A.Crafted(id)
    if not readable(id) then return end
    if id == 13399 and A.pouchInBags then
        A.Record("pouch", 600, "Cast estimate")
        return true
    end
    local key = id == 19566 and "salt" or id == A.STUDY_SPELL and "study" or A.spells[id]
    if not key then return end
    if key ~= "salt" then A.me.learned[id] = true end
    if key == "transmute" then A.LearnMaterials(key, id) end
    A.Record(key, (hours[id] or 23) * 3600, "Cast estimate")
    return true
end
