local _, A = ...

local function mode()
    local rules = Enum.GameRule
    if not rules or not C_GameRules then return end
    local function active(rule)
        return rule and C_GameRules.IsGameRuleActive(rule)
    end
    if active(rules.HardcoreRuleset) then return "HC" end
    local pvp = active(rules.PvPRuleset)
    if active(rules.RPRuleset) then return pvp and "RPPvP" or "RP" end
    return pvp and "PvP" or "PvE"
end

function A.PlayerKey()
    local name, surname = UnitName("player")
    if RegionalUniqueNamesEnabled and RegionalUniqueNamesEnabled() or surname and surname ~= "" then
        local sep = Constants and Constants.CharacterNameSeparatorConsts
        local full = name .. (sep and sep.CHARACTERNAME_SURNAME_SEPARATOR or " ") .. (surname or "")
        return full .. "-" .. (mode() or UnitGUID("player"))
    end
    local realm = GetRealmName()
    return name .. "-" .. (realm ~= "" and realm or UnitGUID("player"))
end

local function inventory(id)
    local api = Syndicator and Syndicator.API
    if not api or not api.GetInventoryInfoByItemID then return end
    if api.IsReady and not api.IsReady() then return end
    local ok, result = pcall(api.GetInventoryInfoByItemID, id, false, false)
    if not ok or not result or not result.characters then return end
    local stock = {}
    for _, entry in ipairs(result.characters) do
        if entry.character and entry.realmNormalized and
            ((entry.bags or 0) > 0 or (entry.bank or 0) > 0) then
            stock[entry.character .. "-" .. entry.realmNormalized] = entry
        end
    end
    return stock
end

-- Version 1.1 could mix several characters in a single "First-" record.
-- Keep that snapshot separate. Never attach a mixed recipe book to an alt.
function A.ArchiveLegacy(db)
    for name, char in pairs(db.characters) do
        if name:sub(-1) == "-" then
            db.legacy = db.legacy or {}
            db.legacy[name] = char
            db.characters[name] = nil
        end
    end
end

function A.RecoverShaker()
    if not A.db.legacy then return end
    local stock = inventory(15846)
    if not stock then return end
    for old, data in pairs(A.db.legacy) do
        local salt = data.timers.salt
        if salt and not data.recovered and salt.due and salt.due > GetServerTime() then
            local first, owner = old:sub(1,-2)
            for name in pairs(stock) do
                if name:sub(1, #first+1) == first .. " " then
                    if owner then owner = nil; break end
                    owner = name
                end
            end
            if owner then
                local chars = A.db.characters
                local char = chars[owner] or { timers = {} }
                if not char.timers.salt or not char.timers.salt.due then
                    local copy = {}
                    for k,v in pairs(salt) do copy[k] = v end
                    copy.recovered = true
                    char.timers.salt = copy
                    char.confirmed = char.confirmed or {}
                    char.confirmed.salt = true
                    if owner ~= A.player and not char.skills and data.skills and data.skills[165]
                        and data.bags and (data.bags[15846] or 0) > 0 then
                        char.skills = char.skills or {}
                        char.skills[165] = data.skills[165]
                        if not char.bags then
                            char.bags = {checked=data.bags.checked, [15846]=data.bags[15846], [8150]=data.bags[8150]}
                        end
                    end
                    chars[owner] = char
                    A.owners[char] = owner
                end
                data.recovered = owner
            end
        end
    end
end

-- Read Syndicator on demand, never write its records or add two sources
-- together. Current bag scans and a currently open bank take precedence.
local function validFaction(value)
    if value == "Alliance" or value == "Horde" then return value end
end

local function faction(name)
    local char = A.db.characters[name]
    if char and validFaction(char.faction) then return char.faction end
    local api = Syndicator and Syndicator.API
    if not api or not api.GetCharacter or (api.IsReady and not api.IsReady()) then return end
    local ok, record = pcall(api.GetCharacter, name)
    if not ok or not record or not record.details then return end
    local value = validFaction(record.details.faction)
    if char and value then char.faction = value end
    return value
end

local cache = {}
function A.ResetInventoryCache()
    cache = {}
    local current = UnitFactionGroup and validFaction(UnitFactionGroup("player"))
    if current then A.me.faction = current end
end

local function external(id)
    if cache[id] == nil then cache[id] = inventory(id) or {} end
    return cache[id]
end

function A.Counts(char, id)
    local bags, bank = char.bags and char.bags[id], char.bank and char.bank[id]
    local owner = A.owners[char]
    local other = owner and external(id)[owner]
    local used = false
    if other then
        if char ~= A.me or bags == nil then bags, used = other.bags, true end
        if (char ~= A.me or not A.bankOpen) and ((other.bank or 0) > 0 or bank ~= nil) then
            bank, used = other.bank, true
        end
    end
    return bags, bank, used
end

local modes = { PvE=true, PvP=true, RP=true, RPPvP=true, HC=true }
local function characterMode(name)
    local suffix = name and name:match("%-([^-]+)$")
    if modes[suffix] then return suffix end
end

function A.OtherStock(char, id)
    local found, rows = {}, {}
    -- The recipient is the timer owner, who may be offline and on a
    -- different faction or mode from the player viewing the tooltip.
    local owner = A.owners[char]
    local recipientMode = characterMode(owner)
    if not recipientMode then return rows end
    local recipientFaction = faction(owner)
    if not recipientFaction then return rows end
    local function add(name, bags, bank, syn)
        if (bags or 0) + (bank or 0) > 0 and characterMode(name) == recipientMode
            and faction(name) == recipientFaction then
            rows[#rows+1] = {name=name, bags=bags, bank=bank, syn=syn}
        end
    end
    for name, other in pairs(A.db.characters) do
        found[name] = true
        if other ~= char then add(name, A.Counts(other, id)) end
    end
    for name, entry in pairs(external(id)) do
        if not found[name] then add(name, entry.bags, entry.bank, true) end
    end
    table.sort(rows, function(a,b) return a.name < b.name end)
    return rows
end
