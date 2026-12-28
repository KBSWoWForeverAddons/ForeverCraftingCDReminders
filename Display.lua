local _, A = ...
local gold, dim = "|cffffcf78", "|cffaab8cb"
local function fill(frame, r, g, b, alpha, layer)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND")
    t:SetAllPoints()
    t:SetColorTexture(r, g, b, alpha)
    return t
end

local function label(parent, font, x, y, width, align)
    local text = parent:CreateFontString(nil, "OVERLAY", font)
    text:SetPoint("TOPLEFT", x, y)
    text:SetWidth(width)
    text:SetJustifyH(align or "LEFT")
    text:SetWordWrap(false)
    return text
end

local function button(parent, title, x, y, w, action)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetPoint("TOPLEFT", x, y)
    b:SetSize(w, 24)
    b:SetText(title)
    b:SetScript("OnClick", action)
    return b
end

local function draggable(frame, save)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        if save then
            A.opt.x = self:GetLeft() - UIParent:GetLeft()
            A.opt.y = self:GetTop() - UIParent:GetTop()
        end
    end)
end

local function readyText(r)
    if not r.age then return "Ready" end
    local age = r.age
    local duration = age >= 86400 and math.floor(age/86400) .. "d"
        or age >= 3600 and math.floor(age/3600) .. "h"
        or age >= 60 and math.floor(age/60) .. "m" or "<1m"
    return "Ready " .. duration .. (r.timer.due == 0 and age >= 60 and "+" or "")
end

local function finishText(r)
    if r.since then
        local prefix = r.timer.due == 0 and "First seen ready " or "Ready since "
        return prefix .. date("%a %b %d, %H:%M", r.since) .. " (local)"
    elseif r.timer.due and r.timer.due > 0 then
        return "Ready at " .. date("%a %b %d, %H:%M", r.timer.due) .. " (local)"
    end
end

local function tooltip(self)
    local r = self.data
    if not r or r.opportunity then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if r.shopping then
        GameTooltip:SetText(r.name)
        for _, detail in ipairs(r.details) do
            GameTooltip:AddLine(detail.owner .. "   •   " .. detail.action, 1, 0.83, 0.45, true)
            GameTooltip:AddLine(detail.uses, 1, 1, 1, true)
            for _, alt in ipairs(A.OtherStock(A.db.characters[detail.owner], r.item)) do
                GameTooltip:AddLine(("    %s   •   bags %s   bank %s"):format(alt.name, alt.bags or "?", alt.bank or "?"), 0.47, 0.86, 1, true)
            end
        end
        GameTooltip:Show()
        return
    end
    local t = r.timer
    GameTooltip:SetText(t.name)
    GameTooltip:AddLine(r.owner, 1, 1, 1)
    if r.key == "transmute" then
        GameTooltip:AddLine("Shared by Arcanite, Legionite and elemental transmutes.", 0.8, 0.8, 0.8, true)
    end
    local finish = finishText(r)
    if finish then
        GameTooltip:AddLine(finish)
    elseif not t.due and not A.preview then
        local hint = r.key == "study" and "The client has not provided a cooldown reading."
            or "Open the profession or move the item into your bags."
        GameTooltip:AddLine(hint, 1, 0.8, 0.4, true)
    end
    if t.checked then
        GameTooltip:AddLine((t.source or "") .. "  •  " .. date("%b %d, %H:%M", t.checked), 0.7, 0.8, 0.9)
    end
    if t.location then GameTooltip:AddLine("Last seen in " .. t.location) end
    if not r.eligible and r ~= A.preview then
        GameTooltip:AddLine("Alerts paused. Verify the recipe, skill and tools on this character.", 1, 0.8, 0.4, true)
    end
    if r.key then A.MaterialTooltip(GameTooltip, A.db.characters[r.owner], r.key) end
    if r ~= A.preview then
        GameTooltip:AddLine(self.card and "Click to dismiss. Right-click for snooze and warnings."
            or "Click for snooze and warning settings.", 0.6, 0.9, 1)
    end
    GameTooltip:Show()
end

local function makeRow(parent, w, y, card)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(w, 44)
    row:SetPoint("TOPLEFT", 0, y)
    row.card = card
    fill(row, 0.067, 0.092, 0.132, 0.97)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(32, 32)
    row.icon:SetPoint("LEFT", 9, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.name = label(row, "GameFontNormal", 49, -7, w - 160)
    row.who = label(row, "GameFontHighlightSmall", 49, -24, w - 160)
    row.time = label(row, "GameFontHighlight", w - 116, -7, 105, "RIGHT")
    row.materials = label(row, "GameFontHighlightSmall", w - 116, -24, 105, "RIGHT")
    row:SetScript("OnEnter", tooltip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnClick", function(self, key)
        local r = self.data
        if not r or not r.timer then return end
        GameTooltip:Hide()
        if r == A.preview then
            A.preview = nil
        elseif not self.card or key == "RightButton" then
            A.Open("timer", r.id)
            return
        else
            A.active[r.id] = nil
        end
        A.Refresh()
    end)
    if card then
        row.light = fill(row, 0.12, 0.77, 0.44, 0.23, "BORDER")
        local pulse = row.light:CreateAnimationGroup()
        pulse:SetLooping("BOUNCE")
        local fade = pulse:CreateAnimation("Alpha")
        fade:SetFromAlpha(0.12)
        fade:SetToAlpha(1)
        fade:SetDuration(1.1)
        row.pulse = pulse
    end
    return row
end

local function paint(row, r)
    row.data = r
    row:SetShown(r ~= nil)
    if row.pulse then
        local glow = r and r.ready and A.opt.pulse
        row.light:SetShown(not not glow)
        if glow then
            if not row.pulse:IsPlaying() then row.pulse:Play() end
        else
            row.pulse:Stop()
        end
    end
    if not r then return end
    if r.shopping then
        row.icon:SetTexture(C_Item.GetItemIconByID and C_Item.GetItemIconByID(r.item) or 134400)
        row.icon:SetDesaturated(false)
        row.name:SetText(gold .. r.name .. "|r")
        local more = #r.details > 1 and ("  +" .. (#r.details-1) .. " more") or ""
        row.who:SetText(dim .. r.details[1].owner .. more .. "|r")
        row.time:SetText(r.total > 0 and ("|cffff9189Missing " .. r.total .. "|r") or gold .. "Verify|r")
        row.materials:SetText(r.unchecked and "Check counts" or "Confirmed")
        if GameTooltip:IsOwned(row) then tooltip(row) end
        return
    end
    if r.opportunity then
        row.icon:SetTexture("Interface\\AddOns\\ForeverCraftingCDReminders\\Art\\Minimap.tga")
        row.icon:SetDesaturated(not r.possible)
        row.name:SetText(gold .. r.title .. "|r")
        row.who:SetText(dim .. r.detail .. "|r")
        row.time:SetText((r.possible and gold or dim) .. r.action .. "|r")
        row.materials:SetText(r.possible and gold .. "Available|r" or "")
        return
    end
    row.icon:SetTexture(r.timer.icon)
    row.icon:SetDesaturated(not r.ready)
    row.name:SetText(gold .. r.timer.name .. "|r")
    row.who:SetText(dim .. r.owner .. "|r")
    local color = r.ready and "|cff7bffb4" or (r.left and "|cffd5e4ff" or dim)
    local estimate = r.timer.source == "Cast estimate" and "~" or ""
    local text = r.ready and not r.eligible and r ~= A.preview and "Verify"
        or r.ready and readyText(r) or A.TimeText(r.left)
    if r.timer.snoozeUntil and r.timer.snoozeUntil > GetServerTime() then
        row.who:SetText(gold .. "Zzz  |r" .. dim .. r.owner .. "|r")
    end
    row.time:SetText((text == "Verify" and dim or color) .. estimate .. text .. "|r")
    local plan = A.Materials(A.db.characters[r.owner], r.key)
    row.materials:SetText(plan.color .. plan.text .. "|r")
    if GameTooltip:IsOwned(row) then tooltip(row) end
end

local stack, panel
local function position()
    stack:ClearAllPoints()
    if A.opt.x then
        stack:SetPoint("TOPLEFT", UIParent, "TOPLEFT", A.opt.x, A.opt.y)
    else
        stack:SetPoint("TOP", UIParent, "TOP", 0, -155)
    end
end

local function buildStack()
    stack = CreateFrame("Frame", nil, UIParent)
    stack:SetFrameStrata("DIALOG")
    stack:SetSize(310, 30)
    fill(stack, 0.023, 0.032, 0.054, 0.96)
    position()
    draggable(stack, true)
    stack.title = label(stack, "GameFontNormalSmall", 10, -10, 193)
    button(stack, "List", 205, -3, 46, function() A.Open("list") end)
    button(stack, "Clear", 252, -3, 55, function()
        if A.preview then A.preview = nil else A.active = {} end
        A.Refresh()
    end)
    stack.rows = {}
    for i = 1, 5 do stack.rows[i] = makeRow(stack, 310, -30 - (i-1)*46, true) end
    stack:Hide()
end

function A.Announce(fresh)
    if #fresh == 0 or not (A.opt.raid or A.opt.sound) then return end
    local now = GetServerTime()
    local first, count = nil, 0
    for _, row in ipairs(fresh) do
        local last = row.timer.lastWarning
        local preview = row == A.preview
        if preview or not last or now - last >= A.opt.warningRepeat then
            first = first or row
            count = count + 1
            if not preview then row.timer.lastWarning = now end
        end
    end
    if count == 0 then return end
    if A.opt.sound then PlaySound(SOUNDKIT.RAID_WARNING, "Master") end
    if A.opt.raid then
        local r = first
        local msg = r.owner .. "  •  " .. r.timer.name .. "  •  " .. A.TimeText(r.left)
        msg = msg .. "  •  " .. A.Materials(A.db.characters[r.owner], r.key).text
        if count > 1 then msg = msg .. "  (+" .. (count-1) .. " more, /fcd)" end
        RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo.RAID_WARNING)
    end
end

local options = {
    { "login", "Remind on login, reload and first discovery" },
    { "live", "Remind before and at completion while online" },
    { "countdown", "Include running timers in reminder cards" },
    { "craftableOnly", "Only alert with materials and tools in bags" },
    { "evergreenPouch", "Track Evergreen Pouch when carried" },
    { "cards", "Show movable, clickable reminders" },
    { "pulse", "Pulse ready reminders" },
    { "minimap", "Show the minimap button" },
    { "badge", "Mark available opportunities with a gold !" },
    { "raid", "Show a private raid warning" },
    { "sound", "Play a sound once per batch" },
}

local warningTimes = {
    { 0, "Ready only" },
    { 300, "5 min early + ready" },
    { 900, "15 min early + ready" },
    { 1800, "30 min early + ready" },
    { 3600, "1 hour early + ready" },
    { 21600, "6 hours early + ready" },
    { A.ALL_COUNTDOWNS, "All countdowns + ready" },
}

local repeatOptions = {
    [1800] = { label = "Repeat limit  30 min", next = 3600 },
    [3600] = { label = "Repeat limit  1 hour", next = 0 },
    [0] = { label = "Repeat limit  Off", next = 1800 },
}

local function warningIndex(timer)
    if timer and timer.warningLead == nil then return -1 end
    local lead = timer and timer.warningLead or A.opt.warningLead
    if lead == A.SILENT then return 0 end
    for i, entry in ipairs(warningTimes) do
        if entry[1] == lead then return i end
    end
    return 1
end

local function changeWarningTime(step, timer)
    local index = warningIndex(timer) + step
    if index < (timer and -1 or 1) or index > #warningTimes then return end
    local target = timer or A.opt
    if index == -1 then target.warningLead = nil
    elseif index == 0 then target.warningLead = A.SILENT
    else target.warningLead = warningTimes[index][1] end
    A.Refresh()
end

local function check(parent, x, y, text, callback)
    local box = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    box:SetSize(26, 26)
    box:SetPoint("TOPLEFT", x, y)
    if text then
        label(box, "GameFontHighlight", 30, -7, 392):SetText(text)
    end
    box:SetScript("OnClick", function(self)
        callback(self:GetChecked() and true or false)
        A.Refresh()
    end)
    return box
end

local function buildTiming(parent, y, controls)
    local function adjust(step)
        changeWarningTime(step, controls.timer)
    end
    label(parent, "GameFontNormal", 6, y-6, 150):SetText("Warnings & sound")
    controls.lessLead = button(parent, "<", 159, y, 30, function() adjust(-1) end)
    controls.warningTime = label(parent, "GameFontHighlight", 189, y-6, 205, "CENTER")
    controls.moreLead = button(parent, ">", 394, y, 30, function() adjust(1) end)
end

local function drawTiming(controls)
    local index = warningIndex(controls.timer)
    local title = index == -1 and "Use account setting" or index == 0 and "Off" or warningTimes[index][2]
    controls.warningTime:SetText(title)
    controls.lessLead:SetEnabled(index > (controls.timer and -1 or 1))
    controls.moreLead:SetEnabled(index < #warningTimes)
end

local function buildDetail()
    local detail = CreateFrame("Frame", nil, panel.content)
    panel.detail = detail
    detail:SetAllPoints()
    detail.name = label(detail, "GameFontNormalLarge", 6, -8, 416)
    detail.owner = label(detail, "GameFontHighlight", 6, -34, 416)
    detail.finish = label(detail, "GameFontHighlight", 6, -58, 416)
    buildTiming(detail, -96, detail)
    detail.default = label(detail, "GameFontHighlightSmall", 6, -133, 416)
    label(detail, "GameFontHighlightSmall", 6, -153, 416):SetText("Uses the channels enabled in Reminders. Cards are separate.")
    detail.status = label(detail, "GameFontNormal", 6, -197, 416)
    local function snooze(seconds)
        detail.timer.snoozeUntil = GetServerTime() + seconds
        A.Refresh()
    end
    detail.half = button(detail, "Snooze 30 min", 4, -222, 137, function() snooze(1800) end)
    detail.hour = button(detail, "Snooze 1 hour", 145, -222, 137, function() snooze(3600) end)
    detail.cancel = button(detail, "End snooze", 286, -222, 137, function() snooze(0) end)
    button(detail, "Back to timers", 4, -290, 137, function() A.Open("list") end)
end

local function drawDetail(rows)
    local detail = panel.detail
    local r
    for _, row in ipairs(rows) do
        if row.id == panel.selected then r = row; break end
    end
    if not r then detail:Hide(); return end
    detail.timer = r.timer
    detail.name:SetText(r.timer.name)
    detail.owner:SetText(r.owner)
    detail.finish:SetText(finishText(r) or (r.ready and "Ready time unknown" or "Cooldown unknown"))
    detail.default:SetText("Account setting   •   " .. warningTimes[warningIndex()][2])
    drawTiming(detail)
    local untilTime = r.timer.snoozeUntil
    detail.status:SetText(untilTime and ("Snoozed until " .. date("%a %H:%M", untilTime)) or "Snooze this reminder")
    detail.cancel:SetEnabled(untilTime ~= nil)
    detail.half:SetEnabled(r.eligible and r.left ~= nil)
    detail.hour:SetEnabled(r.eligible and r.left ~= nil)
end

local function buildPanel()
    panel = CreateFrame("Frame", "ForeverCraftingCDPanel", UIParent)
    panel:SetSize(454, 486)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    fill(panel, 0.026, 0.039, 0.063, 0.98)
    draggable(panel)
    table.insert(UISpecialFrames, panel:GetName())
    label(panel, "GameFontNormalLarge", 16, -15, 300):SetText("Crafting cooldowns")
    button(panel, "Scan", 338, -9, 65, function() A.ManualScan() end)
    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -3, -3)
    local x = 12
    for _, entry in ipairs({{"list","Timers",60}, {"shopping","Shopping",77}, {"opportunities","Opportunities",109},
            {"settings","Reminders",87}, {"characters","Characters",89}}) do
        local mode = entry[1]
        button(panel, entry[2], x, -42, entry[3], function() A.Open(mode) end)
        x = x + entry[3] + 2
    end
    panel.hint = label(panel, "GameFontHighlightSmall", 16, -80, 426)
    panel.content = CreateFrame("Frame", nil, panel)
    panel.content:SetPoint("TOPLEFT", 12, -102)
    panel.content:SetSize(430, 330)
    panel.rows, panel.chars = {}, {}
    for i = 1, 7 do
        local y = -(i-1)*46
        panel.rows[i] = makeRow(panel.content, 430, y)
        local line = CreateFrame("Frame", nil, panel.content)
        line:SetPoint("TOPLEFT", 0, y)
        line:SetSize(430, 44)
        fill(line, 0.067, 0.092, 0.132, 1)
        line.name = label(line, "GameFontHighlight", 10, -15, 210)
        for j, entry in ipairs({{"muteHere","On"}, {"muteFrom","From"}}) do
            local key = entry[1]
            line[key] = check(line, 235+(j-1)*90, -9, nil, function(v) line.char[key] = v end)
            label(line, "GameFontNormalSmall", 263+(j-1)*90, -16, 60):SetText(entry[2])
        end
        panel.chars[i] = line
    end
    buildDetail()
    panel.settings = CreateFrame("Frame", nil, panel.content)
    panel.settings:SetAllPoints()
    panel.boxes = {}
    for i, entry in ipairs(options) do
        local key = entry[1]
        panel.boxes[key] = check(panel.settings, 2, -(i-1)*22, entry[2], function(v) A.opt[key] = v end)
    end
    buildTiming(panel.settings, -247, panel)
    panel.repeatLimit = button(panel.settings, "", 6, -277, 178, function()
        A.opt.warningRepeat = repeatOptions[A.opt.warningRepeat].next
        A.Refresh()
    end)
    label(panel.settings, "GameFontHighlightSmall", 196, -284, 228):SetText("Per timer, across logins and characters")
    button(panel.settings, "Test & move", 4, -307, 126, function()
        panel:Hide()
        A.Preview()
    end)
    button(panel.settings, "Reset position", 137, -307, 135, function()
        A.opt.x, A.opt.y = nil, nil
        position()
    end)
    panel.empty = panel.content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    panel.empty:SetPoint("CENTER")
    panel.empty:SetWidth(380)
    panel.prev = button(panel, "Previous", 12, -448, 100, function() panel.page = panel.page-1; A.Refresh() end)
    panel.next = button(panel, "Next", 342, -448, 100, function() panel.page = panel.page+1; A.Refresh() end)
    panel.status = label(panel, "GameFontNormalSmall", 114, -455, 226, "CENTER")
    panel:Hide()
end

function A.Open(mode, selected)
    if not panel then buildPanel() end
    panel.selected = selected
    panel.mode, panel.page = mode, 1
    panel:Show()
    panel:Raise()
    A.Refresh()
end

function A.Draw(rows, cards)
    if not stack then buildStack() end
    local prospects, available = A.Opportunities()
    A.UpdateMinimap(available)
    if A.preview then cards = { A.preview } end
    stack:SetShown(#cards > 0)
    stack:SetHeight(30 + math.min(#cards, 5)*46)
    local count = #cards == 1 and "1 reminder" or #cards .. " reminders"
    stack.title:SetText("CRAFTING   /   " .. (A.preview and "PREVIEW" or count))
    for i, row in ipairs(stack.rows) do paint(row, cards[i]) end
    if not panel or not panel:IsShown() then return end
    local list, settings = panel.mode == "list", panel.mode == "settings"
    local names = {}
    if panel.mode == "characters" then
        for name in pairs(A.db.characters) do names[#names + 1] = name end
        table.sort(names)
    end
    local opportunities = panel.mode == "opportunities"
    local shopping, detail = panel.mode == "shopping", panel.mode == "timer"
    local items, unknown
    if shopping then items, unknown = A.ShoppingList(rows) end
    local data = list and rows or opportunities and prospects or items
    local count = data and #data or #names
    local pages = math.max(1, math.ceil(count/7))
    panel.page = math.min(pages, math.max(1, panel.page))
    panel.prev:SetShown(pages > 1)
    panel.next:SetShown(pages > 1)
    panel.prev:SetEnabled(panel.page > 1)
    panel.next:SetEnabled(panel.page < pages)
    panel.status:SetText((settings or detail) and "Saved automatically" or ("Page %d of %d"):format(panel.page, pages))
    panel.empty:SetShown(data ~= nil and count == 0)
    if shopping then
        panel.empty:SetText("No known shortages.\n\nOpen professions and banks to verify missing information.")
    elseif opportunities then
        panel.empty:SetText("No outstanding opportunities found.\n\nOpen your professions and bank to verify recipes and tools.")
    elseif list then
        panel.empty:SetText("No cooldowns recorded yet.\n\nOpen your professions and personal bank to find existing timers.")
    end
    panel.settings:SetShown(settings)
    panel.detail:SetShown(detail)
    for key, box in pairs(panel.boxes) do box:SetChecked(A.opt[key]) end
    if list then
        panel.hint:SetText("Click a timer for snooze and warnings. Hover for materials.")
    elseif detail then
        panel.hint:SetText("These settings apply only to this character's cooldown.")
        drawDetail(rows)
    elseif shopping then
        panel.hint:SetText("One use per verified timer. Hover for details."
            .. (unknown > 0 and ("   •   Unknown recipes: " .. unknown) or ""))
    elseif opportunities then
        panel.hint:SetText("This character   •   " .. available .. " available   •   Current skill / required skill")
    elseif settings then
        panel.hint:SetText("Account-wide alerts. Use Characters to mute individual alts.")
        drawTiming(panel)
        panel.repeatLimit:SetText(repeatOptions[A.opt.warningRepeat].label)
    else
        panel.hint:SetText("Mute On while playing this character. Mute From to hide its alerts.")
    end
    for i, row in ipairs(panel.rows) do
        local index = (panel.page-1)*7+i
        paint(row, data and data[index])
        local name, line = names[index], panel.chars[i]
        line:SetShown(name ~= nil)
        if name then
            line.char = A.db.characters[name]
            line.name:SetText(name)
            line.muteHere:SetChecked(line.char.muteHere)
            line.muteFrom:SetChecked(line.char.muteFrom)
        end
    end
end

function A.Preview()
    A.preview = { owner = A.player, key = "cloth", timer = A.groups.cloth, left = 0, ready = true }
    A.Announce({ A.preview })
    A.Refresh()
end

function A.Visible()
    return (panel and panel:IsShown()) or (stack and stack:IsShown())
end
