local _, A = ...

-- Quantities for one use. Tools are checked once across all alternatives.
local tools = { salt = 15846, pouch = A.POUCH_ITEM, transmute = 9149, gold = 9149, silver = 9149 }
local fixed = {
    salt = { [8150] = 1 }, cloth = { [14256] = 2 },
    gold = { [3575] = 1 }, silver = { [3860] = 1 },
    pouch = { [11018] = 2, [11022] = 1 },
}
local transmutes = {
    [17187] = { "Arcanite", { [12359] = 1, [12363] = 1 } },
    [1317279] = { "Legionite", { [251291] = 1, [248819] = 1 } },
    [25146] = { "Elemental Fire", { [7077] = 1 } },
    [17559] = { "Air to Fire", { [7082] = 1 } },
    [17560] = { "Fire to Earth", { [7078] = 1 } },
    [17561] = { "Earth to Water", { [7076] = 1 } },
    [17562] = { "Water to Air", { [7080] = 1 } },
    [17563] = { "Undeath to Water", { [12808] = 1 } },
    [17564] = { "Water to Undeath", { [7080] = 1 } },
    [17565] = { "Life to Earth", { [12803] = 1 } },
    [17566] = { "Earth to Life", { [7076] = 1 } },
}
function A.TransmuteName(id)
    return transmutes[id] and transmutes[id][1]
end

local names = {
    [15846] = "Salt Shaker", [9149] = "Philosopher's Stone",
    [A.POUCH_ITEM] = "Evergreen Pouch", [11018] = "Un'Goro Soil", [11022] = "Packet of Tharlendris Seeds",
    [8150] = "Deeprock Salt", [14256] = "Felcloth", [3575] = "Iron Bar",
    [3860] = "Mithril Bar", [12359] = "Thorium Bar", [12363] = "Arcane Crystal",
    [251291] = "Heavy Thorium Bar", [248819] = "Fel Crystal", [7077] = "Heart of Fire",
    [7082] = "Essence of Air", [7078] = "Essence of Fire", [7076] = "Essence of Earth",
    [7080] = "Essence of Water", [12808] = "Essence of Undeath", [12803] = "Living Essence",
}

-- Zero means scanned and absent. A missing key means this ingredient
-- was not covered by the last scan (e.g. a newly discovered recipe).
function A.NewCounts()
    local counts = {}
    for id in pairs(names) do counts[id] = 0 end
    for _, needs in pairs(A.me.requirements or {}) do
        for id in pairs(needs) do counts[id] = 0 end
    end
    return counts
end

function A.LearnMaterials(key, id, schematic)
    if key == "transmute" and transmutes[id] then
        A.me.transmutes = A.me.transmutes or {}
        A.me.transmutes[id] = true
    elseif schematic and schematic.reagentSlotSchematics then
        local needs = {}
        for _, slot in ipairs(schematic.reagentSlotSchematics) do
            if slot.required then
                -- Never claim a partial list is sufficient for a recipe
                -- with currencies or alternative inputs.
                local choices, count = slot.reagents, slot.quantityRequired
                if not choices or #choices ~= 1 or not count or count <= 0 then return end
                local item = choices[1].itemID
                if not item then return end
                needs[item] = (needs[item] or 0) + count
            end
        end
        if next(needs) then
            A.me.requirements = A.me.requirements or {}
            A.me.requirements[key] = needs
        end
    end
end

local states = {
    { text = "In bags", color = "|cff7bffb4" },
    { text = "Use bank", color = "|cff85ccff" },
    { text = "Check bank", color = "|cffffcf78" },
    { text = "Scan bags", color = "|cffffcf78" },
    { text = "Missing", color = "|cffff9189" },
    { text = "Check recipe", color = "|cffaab8cb" },
}

local function item(char, id, need)
    local bags, bank, syn = A.Counts(char, id)
    local state, short
    if not bags then
        state = 4
    elseif bags >= need then
        state = 1
    elseif not bank then
        state = 3
    elseif bags + bank >= need then
        state = 2
    else
        state, short = 5, need - bags - bank
    end
    return { id = id, need = need, bags = bags, bank = bank, short = short, state = state, syn = syn }
end

function A.Materials(char, key)
    if key == "study" then
        return { recipes = {}, state = 1, text = "No materials", color = states[1].color }
    end
    local plan = { recipes = {}, state = 6 }
    if tools[key] then plan.tool = item(char, tools[key], 1) end
    local function add(name, needs)
        local recipe = { name = name, items = {}, state = plan.tool and plan.tool.state or 1 }
        for id, need in pairs(needs) do
            local mat = item(char, id, need)
            recipe.items[#recipe.items + 1] = mat
            recipe.state = math.max(recipe.state, mat.state)
        end
        table.sort(recipe.items, function(a, b) return a.id < b.id end)
        plan.recipes[#plan.recipes + 1] = recipe
        plan.state = math.min(plan.state, recipe.state)
    end
    if key == "transmute" then
        for id in pairs(char.transmutes or {}) do
            local transmute = transmutes[id]
            if transmute then add(transmute[1], transmute[2]) end
        end
        table.sort(plan.recipes, function(a, b)
            if a.state ~= b.state then return a.state < b.state end
            return a.name < b.name
        end)
    else
        local needs = fixed[key] or (char.requirements and char.requirements[key])
        if needs then add(nil, needs) end
    end
    plan.text, plan.color = states[plan.state].text, states[plan.state].color
    return plan
end

local function itemName(id)
    return (C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or names[id] or ("Item #" .. id)
end

-- Reserve one use of each eligible timer before subtracting stock. A tool
-- is reusable across cooldowns, but one stack cannot fund two recipes.
function A.ShoppingList(rows)
    local owners, totals, list, unknown = {}, {}, {}, 0
    for _, r in ipairs(rows) do
        if r.eligible and r.key ~= "study" then
            local plan = A.Materials(A.db.characters[r.owner], r.key)
            local recipe = plan.recipes[1]
            if recipe then
                local needs = owners[r.owner] or {}
                owners[r.owner] = needs
                local function reserve(mat, tool)
                    local need = needs[mat.id] or { qty = 0, uses = {} }
                    needs[mat.id] = need
                    if tool then need.tool = true else need.qty = need.qty + mat.need end
                    need.uses[#need.uses+1] = recipe.name or r.timer.name
                end
                if plan.tool then reserve(plan.tool, true) end
                for _, mat in ipairs(recipe.items) do reserve(mat) end
            else
                unknown = unknown + 1
            end
        end
    end
    for owner, needs in pairs(owners) do
        for id, need in pairs(needs) do
            local required = need.qty + (need.tool and 1 or 0)
            local bags, bank = A.Counts(A.db.characters[owner], id)
            local deficit = required - (bags or 0) - (bank or 0)
            if deficit > 0 then
                local row = totals[id]
                if not row then
                    row = { shopping=true, item=id, name=itemName(id), total=0, details={} }
                    totals[id], list[#list+1] = row, row
                end
                local short = bags and bank and deficit
                row.total = row.total + (short or 0)
                row.details[#row.details+1] = {
                    owner=owner, short=short, uses=table.concat(need.uses, ", "),
                    action=short and ("Missing " .. short) or (bags and "Check bank" or "Scan bags"),
                }
                if not short then row.unchecked = true end
            end
        end
    end
    for _, row in ipairs(list) do
        table.sort(row.details, function(a,b) return a.owner < b.owner end)
    end
    table.sort(list, function(a,b)
        if (a.total > 0) ~= (b.total > 0) then return a.total > 0 end
        return a.name < b.name
    end)
    return list, unknown
end

local function describe(mat)
    local name = itemName(mat.id)
    local counts = ("%s x%d  •  bags %s  bank %s"):format(name, mat.need, mat.bags or "?", mat.bank or "?")
    local action = ""
    if mat.short then action = "  •  missing " .. mat.short
    elseif mat.state == 2 then action = "  •  take " .. (mat.need - mat.bags)
    elseif mat.state == 3 then action = "  •  check bank" end
    return states[mat.state].color .. counts .. action .. "|r" .. (mat.syn and "  [Syn]" or "")
end

function A.MaterialTooltip(tip, char, key)
    local plan = A.Materials(char, key)
    if key == "study" then
        tip:AddLine("Use Dedicated Study from your spellbook. No materials required.", 1, 1, 1, true)
        return
    end
    tip:AddLine(" ")
    tip:AddLine("Materials for one use    " .. plan.color .. plan.text .. "|r")
    local listed = {}
    local function show(prefix, mat)
        tip:AddLine(prefix .. describe(mat), 1, 1, 1, true)
        if listed[mat.id] or ((mat.bags or 0)+(mat.bank or 0) >= mat.need) then return end
        listed[mat.id] = true
        for _, alt in ipairs(A.OtherStock(char, mat.id)) do
            local line = ("    %s   •   bags %s   bank %s"):format(alt.name, alt.bags or "?", alt.bank or "?")
            tip:AddLine(line .. (alt.syn and "  [Syn]" or ""), 0.47, 0.86, 1, true)
        end
    end
    if plan.tool then show("Tool   ", plan.tool) end
    if #plan.recipes == 0 then
        tip:AddLine("Open this character's profession to check recipe requirements.", 1, 0.8, 0.4, true)
    end
    for _, recipe in ipairs(plan.recipes) do
        local prefix = recipe.name and (recipe.name .. "   ") or ""
        for _, mat in ipairs(recipe.items) do
            show(prefix, mat)
            prefix = ""
        end
    end
    local function stamp(counts)
        return counts and counts.checked and date("%b %d %H:%M", counts.checked) or "unscanned"
    end
    tip:AddLine("Local scans   •   Bags " .. stamp(char.bags) .. "   •   Bank " .. stamp(char.bank), 0.68, 0.74, 0.84, true)
    if Syndicator then tip:AddLine("[Syn] includes Syndicator inventory", 0.68, 0.74, 0.84) end
end
