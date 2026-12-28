local _, A = ...
local professions = { [165] = "Leatherworking", [171] = "Alchemy", [197] = "Tailoring" }
local skill = { salt = 165, cloth = 197, gold = 171, silver = 171, transmute = 171 }
local rank = { [18560] = 230, [11479] = 225, [11480] = 225, [25146] = 300 }

local function remember(skills, id, level)
    if professions[id] and type(level) == "number" and level > 0 then
        skills[id] = math.max(skills[id] or 0, level)
    end
end

function A.ScanSkills(open)
    local api, skills = C_TradeSkillUI, {}
    local function add(info)
        if info then
            remember(skills, info.professionID, info.skillLevel)
            remember(skills, info.parentProfessionID, info.skillLevel)
        end
    end
    if GetProfessions and GetProfessionInfo then
        local ok, first, second = pcall(GetProfessions)
        if ok then
            for _, index in pairs({first, second}) do
                local success, _, _, level, _, _, _, id = pcall(GetProfessionInfo, index)
                if success then remember(skills, id, level) end
            end
        end
    end
    if api.GetAllProfessionTradeSkillLines and api.GetProfessionInfoBySkillLineID then
        local success, lines = pcall(api.GetAllProfessionTradeSkillLines)
        for _, id in ipairs(success and lines or {}) do
            local ok, info = pcall(api.GetProfessionInfoBySkillLineID, id)
            if ok then add(info) end
        end
    end
    local current
    if open and api.GetBaseProfessionInfo then
        local ok, info = pcall(api.GetBaseProfessionInfo)
        if ok and info then
            add(info)
            current = info.parentProfessionID or info.professionID
        end
    end
    A.me.skills = skills
    return current
end

function A.InProfession(key, current)
    return current and skill[key] == current
end

local function hasTool(char, id)
    local bags, bank = A.Counts(char, id)
    return (bags or 0) > 0 or (bank or 0) > 0
end

-- An old timer or a recipe listed in another player's book isn't proof.
-- Offline characters retain the last evidence collected while playing them.
function A.Eligible(char, key)
    local confirmed = char.confirmed and char.confirmed[key]
    if key == "pouch" then return confirmed and A.ShowPouch(char) end
    local levels = char.skills or {}
    if key == "salt" then
        local timer = char.timers.salt
        local running = timer and timer.due and timer.due > GetServerTime()
        -- An inventory scan can clear confirmation when the shaker is not
        -- seen. A recorded running cooldown is usable once stock is known.
        local recorded = running and timer.checked
            and (timer.source == "Bags" or timer.source == "Bank" or timer.source == "Cast estimate")
        if not (confirmed or recorded) then return false end
        -- A legacy inventory may have been overwritten at logout. Allow
        -- the recovered countdown only, never an unverified ready alert.
        if confirmed and running and timer.recovered and not char.skills then
            return hasTool(char, 15846)
        end
        return (levels[165] or 0) >= 250 and hasTool(char, 15846)
    end
    if not confirmed then return false end
    if key == "study" then return char.learned and char.learned[A.STUDY_SPELL] == true end
    if skill[key] == 171 and not hasTool(char, 9149) then return false end
    if not skill[key] then
        return char.learned and char.learned[tonumber(key:match("^recipe(%d+)$"))] == true
    end
    if not levels[skill[key]] then return false end
    for id, group in pairs(A.spells) do
        if group == key and char.learned and char.learned[id] then return true end
    end
    return false
end

function A.Opportunities()
    local char, list, count = A.me, {}, 0
    local levels = char.skills or {}
    local function add(title, detail, action, possible)
        list[#list+1] = { opportunity = true, title = title, detail = detail, action = action, possible = possible }
        if possible then count = count+1 end
    end
    local function tool(id, title, line, min)
        local level = levels[line]
        if not level or hasTool(char, id) then return end
        local checked = char.bags and char.bags[id] and char.bank and char.bank[id]
        local action = not checked and "Check bank" or level < min and "Train" or "Acquire"
        if not (char.bags and char.bags[id]) then action = "Scan bags" end
        add(title, professions[line] .. " " .. level .. " / " .. min, action, action == "Acquire")
    end
    tool(15846, "Salt Shaker", 165, 250)
    tool(9149, "Philosopher's Stone", 171, 225)
    local unverified = {}
    for id, key in pairs(A.spells) do
        local line = skill[key]
        local level = levels[line]
        if level and char.learned[id] == false then
            local min = rank[id] or 275
            local name = A.TransmuteName(id) or A.groups[key].name
            add(name, professions[line] .. " " .. level .. " / " .. min,
                level >= min and "Learn recipe" or "Train", level >= min)
        elseif level and char.learned[id] == nil then
            unverified[line] = true
        end
    end
    for line in pairs(unverified) do
        add(professions[line], "Open your profession to verify recipes", "Check book", false)
    end
    table.sort(list, function(a,b)
        if a.possible ~= b.possible then return a.possible end
        return a.title < b.title
    end)
    return list, count
end
