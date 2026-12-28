local _, A = ...

A.STUDY_SPELL = 1225469
A.POUCH_ITEM = 11020
A.groups = {
    study = { name = "Dedicated Study", icon = 133740 },
    pouch = { name = "Evergreen Pouch", icon = "Interface\\Icons\\INV_Misc_Bag_18" },
    salt = { name = "Salt Shaker", icon = 133997 },
    cloth = { name = "Mooncloth", icon = 132895 },
    transmute = { name = "Alchemy transmute", icon = 134459 },
    gold = { name = "Iron to Gold", icon = 133217 },
    silver = { name = "Mithril to Truesilver", icon = 133222 },
}
A.spells = {
    [18560] = "cloth", [11479] = "gold", [11480] = "silver",
    [17187] = "transmute", [1317279] = "transmute", [25146] = "transmute",
}
for id = 17559, 17566 do A.spells[id] = "transmute" end

-- Other warning leads are seconds before completion (zero = ready only).
A.ALL_COUNTDOWNS = -1
A.SILENT = -2
local defaults = {
    login = true, live = true, countdown = false, craftableOnly = false,
    cards = true, pulse = true, raid = false, sound = false, warningLead = 0, warningRepeat = 1800,
    minimap = true, badge = true, evergreenPouch = false,
}

function A.Initialize(db, player)
    db.options = db.options or {}
    db.characters = db.characters or {}
    A.ArchiveLegacy(db)
    for key, value in pairs(defaults) do
        if db.options[key] == nil then db.options[key] = value end
    end
    db.characters[player] = db.characters[player] or { timers = {} }
    A.db, A.opt, A.player = db, db.options, player
    A.me = db.characters[player]
    A.owners = {}
    for owner, char in pairs(db.characters) do A.owners[char] = owner end
    A.ResetInventoryCache()
    A.me.learned = A.me.learned or {}
    A.me.confirmed = A.me.confirmed or {}
    -- Recipe cooldowns can be unreadable with the profession closed.
    -- Retain verified readings and let the login scan update them.
    -- Item cooldowns and Dedicated Study need fresh readings when ready.
    for key, t in pairs(A.me.timers) do
        if not t.due or ((key == "salt" or key == "study" or key == "pouch") and t.due <= GetServerTime()) then
            A.me.confirmed[key] = nil
        end
    end
    A.saltZero, A.pouchInBags = nil, nil
    A.seen, A.active, A.lastLeft, A.pending = {}, {}, {}, {}
end

-- A missing reading is distinct from a zero duration. Never cancel a
-- running timer just because the client returned zero while loading.
function A.Record(key, seconds, source, icon, name)
    local now = GetServerTime()
    local t = A.me.timers[key] or {}
    A.me.timers[key] = t
    local group = A.groups[key]
    t.name = name or t.name or group.name
    t.icon = icon or t.icon or (group and group.icon) or 134400
    if seconds == nil or (seconds == 0 and (t.due or 0) > now) then return end
    local due = seconds > 0 and now + math.ceil(seconds) or 0
    if due > 0 and t.due and math.abs(t.due - due) <= 1 then due = t.due end
    if due == 0 and t.due and t.due <= now then due = t.due end
    if due > now then
        if t.due and t.due <= now then t.snoozeUntil = nil end
        t.firstReady = nil
    elseif due == 0 then
        -- A first reading of zero gives a lower bound, not the actual finish.
        t.firstReady = t.firstReady or now
    end
    t.due, t.source, t.checked, t.recovered = due, source, now, nil
    A.me.confirmed[key] = true
end

function A.ShowPouch(char)
    return A.opt.evergreenPouch and char == A.me and A.pouchInBags
end

function A.Rows(now)
    local rows = {}
    for owner, char in pairs(A.db.characters) do
        for key, t in pairs(char.timers) do
            if (key ~= "study" or (char.learned and char.learned[A.STUDY_SPELL]))
                and (key ~= "pouch" or A.ShowPouch(char)) then
                local left = t.due and math.max(0, t.due - now)
                local since = left == 0 and (t.due > 0 and t.due or t.firstReady)
                rows[#rows + 1] = {
                    id = owner .. "/" .. key, owner = owner, key = key, timer = t,
                    since = since, age = since and math.max(0, now - since),
                    left = left, ready = left == 0, eligible = A.Eligible(char, key),
                }
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.left ~= b.left then return (a.left or math.huge) < (b.left or math.huge) end
        if a.owner ~= b.owner then return a.owner < b.owner end
        return a.timer.name < b.timer.name
    end)
    return rows
end

-- Cards follow the running/ready state. Warnings can also fire when a
-- running timer crosses the selected lead time, without reopening a card.
function A.UpdateAlerts(rows)
    local cards, fresh, nextDue = {}, {}, nil
    if not A.ShowPouch(A.me) then
        local id = A.player .. "/pouch"
        A.seen[id], A.active[id], A.pending[id], A.lastLeft[id] = nil, nil, nil, nil
    end
    local opt = A.opt
    local now = GetServerTime()
    local function wake(at)
        nextDue = math.min(nextDue or math.huge, at)
    end
    for _, r in ipairs(rows) do
        local id, timer = r.id, r.timer
        local lead = timer.warningLead or opt.warningLead
        local state = r.eligible and (r.ready and "ready" or (r.left and "running")) or nil
        local previous = A.seen[id]
        local char = A.db.characters[r.owner]
        local allowed = state and not A.me.muteHere and not char.muteFrom
        local dueSnooze = timer.snoozeUntil and timer.snoozeUntil <= now
        if timer.snoozeUntil and not dueSnooze then
            wake(timer.snoozeUntil)
            allowed = false
        end
        local inWindow = lead ~= A.SILENT and (r.ready or lead == A.ALL_COUNTDOWNS or (r.left and r.left <= lead))
        if previous ~= state then
            A.seen[id], A.active[id], A.pending[id] = state, nil, nil
            local first = previous == nil
            local notify = (first and opt.login) or (not first and (not r.ready or opt.live))
            if allowed and notify then
                if r.ready or opt.countdown then A.active[id] = true end
                A.pending[id] = (first or opt.live) and inWindow
            end
        elseif allowed and state == "running" and opt.live and inWindow and lead > 0 then
            -- Changing the setting alone must not fire a warning.
            if A.lastLeft[id] > lead then A.pending[id] = true end
        end
        A.lastLeft[id] = r.left
        if state and dueSnooze then
            timer.snoozeUntil = nil
            if allowed then
                A.active[id], A.pending[id] = r.ready or opt.countdown, inWindow
            end
        end
        if not allowed or not inWindow then A.pending[id] = nil end
        if not allowed or (not r.ready and not opt.countdown) then A.active[id] = nil end
        -- Hold a blocked alert until supplies arrive. A delivered warning
        -- stays dismissed even if materials subsequently leave the bags.
        if (A.active[id] or A.pending[id]) and (not opt.craftableOnly or A.Materials(char, r.key).state == 1) then
            if A.pending[id] then
                fresh[#fresh + 1] = r
                A.pending[id] = nil
            end
            if opt.cards and A.active[id] then cards[#cards + 1] = r end
        end
        if r.left and r.left > 0 then
            wake(timer.due)
            if allowed and opt.live and (opt.raid or opt.sound) and lead > 0 and r.left > lead then
                wake(timer.due - lead)
            end
        end
    end
    return cards, fresh, nextDue
end

function A.TimeText(left)
    if not left then return "Unknown" end
    if left <= 0 then return "Ready" end
    local days = math.floor(left / 86400)
    local hours = math.floor(left / 3600) % 24
    local mins = math.floor(left / 60) % 60
    if days > 0 then return ("%dd %02dh %02dm"):format(days, hours, mins) end
    if hours > 0 then return ("%dh %02dm"):format(hours, mins) end
    return ("%dm %02ds"):format(mins, left % 60)
end
