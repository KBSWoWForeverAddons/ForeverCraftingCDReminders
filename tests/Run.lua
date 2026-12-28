-- Run from the addon root with Lua 5.1. No WoW libraries needed.
local A, now, combat, pending, tick, events = {}, 1000000, false, {}
local function eq(value, expected, label)
    assert(value == expected, ("%s: expected %s, got %s"):format(label, tostring(expected), tostring(value)))
end
local function flush()
    while #pending > 0 do table.remove(pending, 1)() end
end
function GetServerTime() return now end
function GetTime() return now - 999900 end
function UnitName() return "Mira" end
function GetRealmName() return "Test" end
function InCombatLockdown() return combat end
local secret = {}
function issecretvalue(value) return value == secret end
C_Timer = {
    After = function(_, callback) table.insert(pending, callback) end,
    NewTicker = function(_, callback) tick = callback end,
}
local bags, cds, recipes, known, stacks = {}, {}, {}, {}, {}
date = os.date
Enum = { BagIndex = { Backpack=0, Bag_1=1, Bag_2=2, Bag_3=3, Bag_4=4,
    ReagentBag=5, CharacterBankTab_1=6, CharacterBankTab_2=7 }, BankType = { Character=0 } }
C_Bank = { FetchPurchasedBankTabIDs = function() return {6,7} end }
C_Container = {
    GetContainerNumSlots = function(bag) return (bag == 0 or bag >= 6) and 16 or #(bags[bag] or {}) end,
    GetContainerItemID = function(bag, slot) return bags[bag] and bags[bag][slot] end,
    GetContainerItemInfo = function(bag, slot)
        return {stackCount = stacks[bag] and stacks[bag][slot] or 1}
    end,
    GetContainerItemCooldown = function(bag) return unpack(cds[bag] or {0,0,0}) end,
}
C_Item = { GetItemCooldown = function() return 0, 0, true end }
C_SpellBook = { IsSpellKnown = function(id) return known[id] ~= nil end }
C_Spell = { GetSpellCooldown = function(id) return known[id] end }
local skills = { [165]=300, [171]=300, [197]=300 }
C_TradeSkillUI = {
    GetAllProfessionTradeSkillLines = function() return {165,171,197} end,
    GetProfessionInfoBySkillLineID = function(id) return {professionID=id, skillLevel=skills[id]} end,
    GetAllRecipeIDs = function()
        local ids = {}
        for id in pairs(recipes) do table.insert(ids, id) end
        return ids
    end,
    GetRecipeInfo = function(id) return recipes[id] end,
    GetRecipeCooldown = function(id) return recipes[id].left end,
    GetRecipeSchematic = function(id) return recipes[id].schematic end,
}
local function noop() end
local widget = {}
local function frame(_, name)
    return setmetatable({ name = name, scripts = {} }, {__index = function(_, k)
        if widget[k] then return widget[k] end
        if k:match("^[A-Z]") then return noop end
    end})
end
widget.CreateFontString = frame
function widget:CreateTexture()
    local tex = frame()
    tex.parent = self
    return tex
end
function widget:GetParent() return self.parent end
function widget:SetTexture(value) self.texture = value end
function widget:RegisterUnitEvent() events = self end
function securecallfunction(fn, ...) return fn(...) end
widget.CreateAnimationGroup, widget.CreateAnimation = frame, frame
function widget:SetScript(which, fn) self.scripts[which] = fn end
function widget:Show() self.shown = true end
function widget:Hide() self.shown = false end
function widget:SetShown(value) self.shown = value end
function widget:SetChecked(value) self.checked = value end
function widget:SetText(value) self.text = value end
function widget:GetChecked() return self.checked end
function widget:IsShown() return self.shown end
function widget:GetName() return self.name end
function widget:GetWidth() return 140 end
function widget:GetHeight() return 140 end
function widget:GetFrameLevel() return 4 end
local frames = {}
function CreateFrame(kind, name)
    local f = frame(kind,name)
    frames[#frames+1] = f
    if name then _G[name] = f end
    return f
end
UIParent, UISpecialFrames, SlashCmdList, GameTooltip = frame(), {}, {}, frame()
Minimap = frame()
local warnings, sounds, lastWarning = 0, 0
function RaidNotice_AddMessage(_, msg) warnings, lastWarning = warnings+1, msg end
function PlaySound() sounds = sounds+1 end
ChatTypeInfo, SOUNDKIT = {}, {}
for file in io.lines("ForeverCraftingCDReminders.toc") do
    if file:match("%.lua$") then assert(loadfile((file:gsub("\\", "/"))))("ForeverCraftingCDReminders", A) end
end
for _, f in ipairs(frames) do
    if f ~= events and f.scripts.OnEvent then f.scripts.OnEvent(f, "PLAYER_LOGIN") end
end
local function fire(event, ...) events.scripts.OnEvent(events, event, ...) end
local db = { options = { countdown=true, raid=true, sound=true } }
ForeverCraftingCDRemindersDB = db
bags[0] = {9149}
bags[7], cds[7] = {15846}, {2^32/1000 - 100, 1200, 1}
known[18560] = { startTime=-500, duration=2700, isEnabled=true }
fire("PLAYER_LOGIN")
flush()
local timers = A.me.timers
eq(timers.salt, nil, "closed bank skipped")
eq(timers.cloth.due, now+2100, "existing cooldown from before login")
eq(A.Materials(A.me, "cloth").text, "Check bank", "unscanned bank is unknown")
eq(warnings, 0, "existing raid setting defaults to ready only")
eq(sounds, 0, "running timer silent on login")
fire("BANKFRAME_OPENED")
flush()
eq(timers.salt.due, now+1000, "bank import")
eq(timers.salt.location, "Bank", "location")
eq(A.Materials(A.me, "salt").recipes[1].items[1].short, 1, "salt missing")
eq(warnings, 0, "bank countdown card without warning")
local stack
for _, f in ipairs(frames) do if f.rows and f.title then stack = f end end
local first = stack.rows[1]
eq(first.data.key, "salt", "soonest countdown first")
first.scripts.OnClick(first)
eq(stack.rows[1].data.key, "cloth", "click removes just one alert")
eq(timers.salt.due, now+1000, "click preserves timer")
cds[7] = {0,0,1}
fire("BAG_UPDATE_DELAYED")
flush()
eq(timers.salt.due, now+1000, "zero does not erase running timer")
fire("BANKFRAME_CLOSED")
flush()
recipes = {
    [17187]={learned=true,left=600}, [17559]={learned=true,left=0},
    [11479]={learned=true}, [11480]={learned=false,left=500},
    [999]={learned=true,left=450,name="Extra cloth"}, [888]={learned=true,left=0},
    [777]={learned=true,left=secret},
}
fire("TRADE_SKILL_SHOW")
flush()
eq(timers.transmute.due, now+600, "shared transmute wins over zero")
eq(#A.Materials(A.me, "transmute").recipes, 2, "all learned alternatives saved")
eq(timers.gold.due, 0, "independent iron cooldown")
eq(timers.silver, nil, "unlearned ignored")
eq(timers.recipe999.name, "Extra cloth", "discovered recipe")
eq(timers.recipe888, nil, "ordinary recipe ignored")
eq(timers.recipe777, nil, "hidden value ignored")
eq(#A.Rows(now), 5, "shared timers grouped")
eq(warnings, 1, "ready timer triggers a warning")
eq(sounds, 1, "ready timer triggers a sound")
assert(lastWarning:find("Iron to Gold") and not lastWarning:find("more"), "exclude running timers from summary")
C_TradeSkillUI.IsTradeSkillLinked = function() return true end
recipes[11480].learned = true
A.ScanRecipes()
eq(timers.silver, nil, "linked book skipped")
recipes[11480].learned = false
C_TradeSkillUI.IsTradeSkillLinked = nil
fire("TRADE_SKILL_CLOSE")
local cmd = SlashCmdList.FOREVERCRAFTINGCD
cmd("settings")
eq(ForeverCraftingCDPanel.boxes.countdown.checked, true, "settings reflect saved option")
local box = ForeverCraftingCDPanel.boxes.pulse
box:SetChecked(false)
box.scripts.OnClick(box)
eq(db.options.pulse, false, "settings persist")
cmd("characters")
eq(ForeverCraftingCDPanel.chars[1].char, A.me, "character settings")
cmd("scan")
eq(ForeverCraftingCDPanel.rows[1].data.key, "gold", "ready first")
cmd("test")
eq(A.preview.ready, true, "preview")
cmd("clear")
tick()
eq(next(A.active), nil, "dismissal sticks")
now = now + 450
combat = true
tick()
eq(next(A.active), nil, "combat delayed")
combat = false
fire("PLAYER_REGEN_ENABLED")
flush()
eq(A.active["Mira-Test/recipe999"], true, "dismissed countdown alerts on expiry")
local before = warnings
tick()
eq(warnings, before, "no repeat on tick")
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 17187)
flush()
eq(timers.transmute.due, now + 47*3600, "cast fallback")
bags[1], cds[1] = {15846}, {GetTime(), 12345, 1}
fire("BAG_UPDATE_COOLDOWN")
flush()
eq(timers.salt.due, now+12345, "bag cooldown refresh")
eq(timers.salt.location, "Bags", "bank withdrawal")
A.Initialize(db, "Other-Test")
local cards, fresh = A.UpdateAlerts(A.Rows(now))
eq(#cards, 5, "alt sees all cooldowns")
eq(#fresh, 2, "reload only announces ready timers")
A.me.muteHere = true
A.Initialize(db, "Other-Test")
eq(#A.UpdateAlerts(A.Rows(now)), 0, "mute on")
A.me.muteHere = false
db.characters["Mira-Test"].muteFrom = true
A.Initialize(db, "Other-Test")
eq(#A.UpdateAlerts(A.Rows(now)), 0, "mute from")
db.characters["Mira-Test"].muteFrom = false
A.opt.countdown, A.opt.login = false, false
A.Initialize(db, "Other-Test")
eq(#A.UpdateAlerts(A.Rows(now)), 0, "login disabled")
now = now + 2000
eq(#A.UpdateAlerts(A.Rows(now)), 1, "live ready only")
eq(A.TimeText(86465), "1d 00h 01m", "duration")
eq(A.TimeText(nil), "Unknown", "unavailable data")
A.Initialize(db, "Bank-Test")
bags[1], cds[7], A.bankOpen = {}, {0,0,0}, true
A.ScanItems()
eq(A.me.timers.salt.due, nil, "disabled bank slot is not ready")
known[18560] = { startTime=secret, duration=2000, isEnabled=true }
A.ScanRecipes()
eq(A.me.timers.cloth.due, nil, "secret time not used")
recipes[18560] = { learned=true, left=2345 }
A.ScanRecipes()
eq(A.me.timers.cloth.due, now+2345, "cached recipe on login")
eq(A.Materials({}, "cloth").text, "Scan bags", "pre-upgrade character")
eq(A.Materials({}, "transmute").text, "Check recipe", "unknown transmute options")
bags[0] = {14256, 9149, 12359, 3575, 8150}
bags[6] = {14256, 12363, 3860}
stacks[6] = {5, 2, 1}
A.ScanItems()
eq(A.Materials(A.me, "cloth").text, "Use bank", "split bag and bank")
eq(A.Materials(A.me, "salt").text, "Use bank", "banked shaker tool")
eq(A.Materials(A.me, "silver").text, "Use bank", "banked mithril")
eq(A.Materials(A.me, "gold").text, "In bags", "iron and stone")
eq(A.me.bank[14256], 5, "stack quantity")
A.LearnMaterials("transmute", 17187)
A.LearnMaterials("transmute", 17559)
local function transmute() return A.Materials(A.me, "transmute") end
eq(transmute().text, "Use bank", "shared group best option")
eq(transmute().recipes[1].name, "Arcanite", "bank option first")
bags[1] = {7082}
cds[1] = nil
A.ScanItems()
eq(transmute().text, "In bags", "alternative in bags")
eq(transmute().recipes[1].name, "Air to Fire", "craftable option first")
bags[0][2] = 14256
bags[6] = {}
fire("BAG_UPDATE_DELAYED")
fire("BANKFRAME_CLOSED")
flush()
eq(A.me.bags[14256], 2, "multiple stacks combined")
eq(A.me.bank[14256], 0, "withdrawal captured before close")
eq(A.Materials(A.me, "cloth").text, "In bags", "withdrawn mats")
eq(transmute().text, "Missing", "missing common tool")
eq(transmute().tool.short, 1, "stone shortage")
bags[0][2] = 9149
A.ScanItems()
eq(A.Materials(A.me, "cloth").recipes[1].items[1].short, 1, "exact shortfall")
local lines = {}
function GameTooltip:AddLine(text) lines[#lines+1] = text end
cmd("scan")
local clothRow
for _, row in ipairs(ForeverCraftingCDPanel.rows) do
    if row.data and row.data.owner == A.player and row.data.key == "cloth" then clothRow = row end
end
assert(clothRow and clothRow.materials.text:find("Missing"), "material status rendered")
clothRow.scripts.OnEnter(clothRow)
assert(table.concat(lines, " "):find("Felcloth x2.*bags 1.*bank 0.*missing 1"), "tooltip breakdown")
recipes[999].schematic = { reagentSlotSchematics = {
    {required=true, reagents={{itemID=9090}}, quantityRequired=3},
    {required=false, reagents={{itemID=8888}}, quantityRequired=5},
} }
bags[1] = {9090}
stacks[1] = {2}
fire("TRADE_SKILL_SHOW")
flush()
eq(A.Materials(A.me, "recipe999").text, "Check bank", "old bank did not cover new input")
fire("BANKFRAME_OPENED")
flush()
eq(A.Materials(A.me, "recipe999").recipes[1].items[1].short, 1, "discovered recipe shortage")
bags[6], stacks[6] = {9090}, {5}
fire("BAG_UPDATE_DELAYED")
flush()
eq(A.Materials(A.me, "recipe999").text, "Use bank", "discovered recipe covered")
local saved = A.me
A.Initialize(db, "New-Test")
eq(A.Materials(A.me, "cloth").text, "Scan bags", "separate alt inventory")
eq(A.Materials(saved, "recipe999").text, "Use bank", "offline snapshot retained")

-- Upgrade with an old ready row, then reproduce a zero from a loading bag.
local new = {characters = {["Early-Test"] = {timers = {salt = {name="Salt Shaker", due=0}}}}}
A.Initialize(new, "Early-Test")
bags, cds, stacks, recipes, known = {}, {}, {}, {}, {}
A.bankOpen, A.professionOpen = nil, nil
A.ScanRecipes()
A.ScanItems()
A.Refresh()
eq(next(A.active), nil, "saved zero cannot alert without item")
eq(LibDBIcon10_ForeverCraftingCDReminders.count, 0, "no opportunities from unscanned bank")
bags[0], cds[0] = {15846}, {0,0,1}
A.ScanItems()
A.Refresh()
eq(next(A.active), nil, "first zero cannot alert")
cds[0] = {GetTime(), 246000, 1}
now = now + 3
flush()
eq(A.me.timers.salt.due, now+245997, "real cooldown supersedes transient zero")
eq(next(A.active), nil, "cooling item gives no ready alert")
now = now+245998
A.Refresh()
eq(A.active["Early-Test/salt"], true, "verified expiry alerts")
bags[0] = {}
fire("BANKFRAME_OPENED")
flush()
eq(next(A.active), nil, "absent item removes alert")
local mini = LibStub("LibDBIcon-1.0"):GetMinimapButton("ForeverCraftingCDReminders")
eq(mini, LibDBIcon10_ForeverCraftingCDReminders, "standard minimap registration")
assert(mini.icon.texture:find("Minimap.tga") and mini.dataObject.OnTooltipShow, "launcher icon and tooltip")
mini.scripts.OnEnter(mini)
eq(LibDBIconTooltip.text, "Forever Crafting CD Reminders", "launcher title")
eq(mini.badge:IsShown(), true, "confirmed missing tools light badge")
mini.scripts.OnClick(mini,"RightButton")
eq(ForeverCraftingCDPanel.mode, "opportunities", "right click opens opportunities")
eq(ForeverCraftingCDPanel.rows[1].data.possible, true, "available first")
mini.scripts.OnClick(mini,"LeftButton")
eq(ForeverCraftingCDPanel.mode, "list", "left click opens timers")
skills[165], skills[171] = 200, 0
recipes = { [18560]={learned=false} }
fire("TRADE_SKILL_SHOW")
flush()
eq(mini.count, 1, "only learned profession with sufficient skill gets recipe opportunity")
eq(next(A.active), nil, "unlearned recipe silent")
recipes[18560].learned = true
fire("TRADE_SKILL_LIST_UPDATE")
flush()
eq(mini.badge:IsShown(), false, "learned recipe clears badge")
eq(A.active["Early-Test/cloth"], true, "learned recipe can alert")
recipes[18560].learned = false
fire("TRADE_SKILL_LIST_UPDATE")
flush()
eq(next(A.active), nil, "lost recipe suppresses reminder")
bags[0], cds[0] = {15846}, {0,0,1}
A.ScanItems()
now = now+3
flush()
eq(next(A.active), nil, "shaker alone cannot alert without skill")
skills[165] = 250
fire("SKILL_LINES_CHANGED")
flush()
eq(A.active["Early-Test/salt"], true, "verified ready after skill threshold")
-- Same first name, different surnames and game modes.
local family, rules = "Caster", {}
function UnitFactionGroup() return "Alliance" end
function UnitName() return "Example", family end
function RegionalUniqueNamesEnabled() return true end
Enum.GameRule = { PvPRuleset=1, RPRuleset=2, HardcoreRuleset=3 }
C_GameRules = { IsGameRuleActive = function(i) return rules[i] end }
for _, pair in ipairs({{{},"PvE"},{{true},"PvP"},{{false,true},"RP"},{{true,true},"RPPvP"},{{false,false,true},"HC"}}) do
    rules = pair[1]
    eq(A.PlayerKey(),"Example Caster-" .. pair[2], "mode identity")
end
rules = {}
local legacy = {timers={salt={name="Salt Shaker",due=now+249192}}, skills={[165]=278},
    bags={[8150]=19,[15846]=1,checked=now}, confirmed={salt=true}}
local migrated = {characters={["Example-"]=legacy}, options={countdown=true}}
local function entry(name, bags, bank)
    return {character=name,realmNormalized="PvE",bags=bags,bank=bank}
end
local stock = {
    [15846]={entry("Example Crafter",1,0)},
    [8150]={entry("Example Crafter",19,0),entry("Example Banker",3,10)},
}
Syndicator = {API={ IsReady=function() return true end,
    GetCharacter=function(name) return {details={faction="Alliance"}} end,
    GetInventoryInfoByItemID=function(id) return {characters=stock[id] or {}} end }}
A.Initialize(migrated,A.PlayerKey())
A.RecoverShaker()
local owner = "Example Crafter-PvE"
local crafter = migrated.characters[owner]
eq(migrated.characters["Example-"],nil,"legacy collision archived")
eq(crafter.timers.salt.due,now+249192,"timer recovered")
A.me.bags, A.me.bank = {[8150]=0,[15846]=0}, {[8150]=0,[15846]=0}
local cards = A.UpdateAlerts(A.Rows(now))
eq(#cards,1,"warlock sees shaman countdown")
eq(cards[1].owner,owner,"countdown correctly attributed")
eq(A.Materials(crafter,"salt").recipes[1].items[1].bags,19,"offline bags")
local others = A.OtherStock(A.me,8150)
eq(#others,2,"Syndicator-only banker and no double count")
eq(others[1].bank,10,"bank quantity")
eq(others[2].bags,19,"alt quantity")
stock[8150][3] = entry("Example Enemy",12,1)
stock[8150][4] = entry("Example Unknown",2,0)
stock[8150][5] = entry("Example Banker",8,5)
stock[8150][5].realmNormalized = "PvP"
Syndicator.API.GetCharacter = function(name)
    if name == "Example Unknown-PvE" then return end
    return {details={faction=name == "Example Enemy-PvE" and "Horde" or "Alliance"}}
end
A.ResetInventoryCache()
eq(#A.OtherStock(A.me,8150),2,"exclude enemy, unknown and PvP Syndicator donors")
local offline = {timers={}, faction="Horde"}
migrated.characters["Other Crafter-PvE"] = offline
A.owners[offline] = "Other Crafter-PvE"
migrated.characters["Other Crafter-HC"] = {timers={}, faction="Horde", bags={[8150]=23}}
local matches = A.OtherStock(offline,8150)
eq(#matches,1,"filter relative to offline crafter")
eq(matches[1].name,"Example Enemy-PvE","offline faction takes precedence")
offline.faction = nil
A.owners[offline] = "Example Unknown-PvE"
eq(#A.OtherStock(offline,8150),0,"unknown recipient faction")
A.owners[offline] = "Other Crafter-PvE"
lines = {}
A.MaterialTooltip(GameTooltip,A.me,"salt")
assert(table.concat(lines," "):find("Example Crafter%-PvE.*bags 19"), "alt tooltip")
family = "Crafter"
A.Initialize(migrated,A.PlayerKey())
eq(A.me,crafter,"switch to owner")
eq(#A.OtherStock(A.me,8150),1,"exclude owner")
Syndicator = nil
A.ResetInventoryCache()
family = "Caster"
A.Initialize(migrated,A.PlayerKey())
eq(A.OtherStock(A.me,8150)[1].bags,19,"local fallback")
eq(#A.UpdateAlerts(A.Rows(now)),1,"timer independent of Syndicator")

-- Exercise timing via the settings controls and real ticker, with no visible UI.
local prefs = {options={raid=true, sound=true, countdown=true, warningRepeat=0}}
A.Initialize(prefs, "Timers-Test")
A.me.skills, A.me.learned = {[197]=300}, {[18560]=true}
A.Record("cloth", 2*86400, "Profession")
local startWarnings, startSounds = warnings, sounds
cmd("settings")
local panel = ForeverCraftingCDPanel
eq(panel.warningTime.text, "Ready only", "default timing label")
eq(warnings, startWarnings, "two days left stays quiet")
eq(sounds, startSounds, "two days left has no sound")
eq(first.data.key, "cloth", "two-day card still visible")
first.scripts.OnClick(first)
panel.moreLead.scripts.OnClick()
panel.moreLead.scripts.OnClick()
eq(prefs.options.warningLead, 900, "15 minute lead saved")
eq(panel.warningTime.text, "15 min early + ready", "advance timing label")
panel:Hide()
eq(A.Visible(), false, "all reminders hidden")
now = now + 2*86400 - 901
tick()
eq(warnings, startWarnings, "outside warning window")
now = now + 1
tick()
eq(warnings, startWarnings+1, "wake for advance warning")
eq(sounds, startSounds+1, "one advance sound")
assert(lastWarning:find("15m 00s"), "warning includes remaining time")
eq(A.Visible(), false, "warning does not reopen dismissed card")
A.Refresh()
eq(warnings, startWarnings+1, "no repeat within warning window")
now = now + 900
tick()
eq(warnings, startWarnings+2, "ready after advance warning")
eq(first.data.ready, true, "ready card after dismissed countdown")

prefs.options.countdown = false
A.Record("cloth", 600, "Profession")
A.me.learned[991], A.me.learned[992] = true, true
A.Record("recipe991", 900, "Profession", nil, "Near")
A.Record("recipe992", 901, "Profession", nil, "Far")
A.Initialize(prefs, "Timers-Test")
A.Refresh()
eq(warnings, startWarnings+3, "near timers on reload without countdown cards")
eq(sounds, startSounds+3, "one sound per filtered batch")
assert(lastWarning:find("Mooncloth") and lastWarning:find("+1 more", 1, true), "filtered batch count")
eq(A.Visible(), false, "early warnings independent of cards")
cmd("settings")
panel.moreLead.scripts.OnClick()
eq(warnings, startWarnings+3, "changing lead does not replay alerts")
panel.lessLead.scripts.OnClick()
A.me.muteHere = true
now = now + 1
tick()
eq(warnings, startWarnings+3, "mute suppresses threshold crossing")
A.me.muteHere = false
for i = 1, 4 do panel.moreLead.scripts.OnClick() end
eq(panel.warningTime.text, "All countdowns + ready", "all timers option")
A.Record("cloth", 2*86400, "Profession")
A.Initialize(prefs, "Timers-Test")
A.Refresh()
assert(lastWarning:find("+2 more", 1, true), "all countdowns includes long timer")

-- First discovery and online transitions have separate switches.
local quiet = {options={raid=true, warningLead=300, login=false, warningRepeat=0}}
A.Initialize(quiet, "Alt-Test")
A.me.learned[993] = true
A.Record("recipe993", 240, "Profession", nil, "Short")
before = warnings
A.Refresh()
eq(warnings, before, "login disabled inside warning window")
now = now + 240
tick()
eq(warnings, before+1, "online completion with login disabled")
quiet.options.live = false
A.Record("recipe993", 600, "Profession")
A.Refresh()
now = now + 300
tick()
now = now + 300
tick()
eq(warnings, before+1, "online switch silences advance and ready warnings")
quiet.options.live = true
A.Record("recipe993", 600, "Profession")
A.Refresh()
combat = true
now = now + 300
tick()
eq(warnings, before+1, "advance warning deferred in combat")
now = now + 300
combat = false
tick()
eq(warnings, before+2, "only one warning after combat spans both events")
assert(lastWarning:find("Ready"), "skip stale advance warning after combat")

-- Exercise each timer's settings through the UI. Use an offline crafter
-- to test persisted snoozes without a login inventory scan.
local ownerKey = "Tailor-PvE"
local tailor = {skills={[197]=300},learned={[18560]=true},confirmed={cloth=true},
    timers={cloth={name="Mooncloth",due=now-7200}}, bags={[14256]=1}, bank={[14256]=1}}
local account = {characters={[ownerKey]=tailor}, options={raid=true,sound=true,warningRepeat=0}}
A.Initialize(account, "Watcher-PvE")
before = warnings
cmd("")
eq(warnings, before+1, "craftable filter off by default")
assert(panel.rows[1].time.text:find("Ready 2h"), "time ready shown on row")
first.scripts.OnClick(first, "RightButton")
local detail = panel.detail
eq(panel.mode, "timer", "right click card for timer actions")
assert(detail.finish.text:find("Ready since"), "exact ready timestamp")
eq(detail.warningTime.text, "Use account setting", "inherit global timing")
detail.half.scripts.OnClick()
eq(tailor.timers.cloth.snoozeUntil, now+1800, "snooze 30 minutes")
eq(stack:IsShown(), false, "snooze hides card")
panel:Hide()
now = now+1799
A.Initialize(account, "Watcher-PvE")
A.Refresh()
eq(warnings, before+1, "snooze survives reload")
now = now+1
tick()
eq(warnings, before+2, "snooze expires while hidden")
tick()
eq(warnings, before+2, "snooze wakes once")
cmd("settings")
local filter = panel.boxes.craftableOnly
filter:SetChecked(true)
filter.scripts.OnClick(filter)
eq(stack:IsShown(), false, "banked materials do not pass bag filter")
A.Initialize(account, "Watcher-PvE")
A.Refresh()
eq(warnings, before+2, "banked materials suppress login")
tailor.bags[14256], tailor.bank[14256] = 2, 0
A.Refresh()
eq(warnings, before+3, "withdrawal releases ready reminder")
tailor.bags[14256] = 0
A.Refresh()
tailor.bags[14256] = 2
A.Refresh()
eq(warnings, before+3, "no duplicate after bag changes")
cmd("")
panel.rows[1].scripts.OnClick(panel.rows[1], "LeftButton")
detail.moreLead.scripts.OnClick()
eq(detail.warningTime.text, "Off", "disable one timer's warnings")
detail.hour.scripts.OnClick()
eq(tailor.timers.cloth.snoozeUntil, now+3600, "snooze one hour")
local silentSounds = sounds
now = now + 3600
tick()
eq(warnings, before+3, "silent override blocks raid warning")
eq(sounds, silentSounds, "silent override blocks sound")
eq(stack:IsShown(), true, "silent override permits cards")
detail.moreLead.scripts.OnClick()
detail.moreLead.scripts.OnClick()
eq(tailor.timers.cloth.warningLead, 300, "per-timer advance setting")
eq(account.options.warningLead, 0, "unchanged account default")
tailor.timers.cloth.due = now + 600
A.Refresh()
panel:Hide()
now = now+300
tick()
eq(warnings, before+4, "per-timer warning wakes ticker")
cmd("")
panel.rows[1].scripts.OnClick(panel.rows[1], "LeftButton")
for i=1,3 do detail.lessLead.scripts.OnClick() end
eq(tailor.timers.cloth.warningLead, nil, "return to global timing")

-- Different recipes use the same stock, an alt has its own shortage,
-- and a third owner has not scanned the bank.
tailor.learned[999], tailor.confirmed.recipe999 = true, true
tailor.timers.recipe999 = {name="Felcloth robe",due=now+400}
tailor.requirements = {recipe999={[14256]=3}}
local function newTailor(bank)
    return {skills={[197]=300},learned={[18560]=true},confirmed={cloth=true},
        timers={cloth={name="Mooncloth",due=0}},bags={[14256]=0},bank=bank}
end
account.characters["Other-PvE"] = newTailor({[14256]=1})
account.characters["Unknown-PvE"] = newTailor()
A.Initialize(account, "Watcher-PvE")
cmd("shop")
local shopping = panel.rows[1].data
eq(shopping.name, "Felcloth", "shopping item")
eq(shopping.total, 4, "reserve stock once per owner, exclude unknown counts")
eq(#shopping.details, 3, "individual shopping breakdown")
eq(shopping.unchecked, true, "unscanned bank flagged")
lines = {}
panel.rows[1].scripts.OnEnter(panel.rows[1])
assert(table.concat(lines," "):find("Tailor%-PvE.*Missing 3"), "shopping tooltip")
eq(panel.rows[2].data, nil, "combine items in one row")
local shared = {bags={[9149]=1}, bank={}, transmutes={[17187]=true,[17559]=true}}
for _, id in ipairs({12359,12363,7082}) do shared.bags[id], shared.bank[id] = 0,0 end
account.characters.Alchemist = shared
local single = A.ShoppingList({{eligible=true,key="transmute",owner="Alchemist",timer=A.groups.transmute}})
eq(#single, 1, "one alternative per shared cooldown")
eq(single[1].item, 7082, "consistent transmute selection")
account.characters.Alchemist = nil

A.Initialize({}, "Fresh-PvE")
A.me.learned[18560], A.me.skills = true, {[197]=300}
A.Record("cloth",0,"Profession")
now = now+125
A.Record("cloth",0,"Profession")
cmd("")
assert(panel.rows[1].time.text:find("Ready 2m+", 1, true), "first observed ready time survives rescans")
panel.rows[1].scripts.OnClick(panel.rows[1])
assert(detail.finish.text:find("First seen ready"), "do not invent completion before discovery")
detail.hour.scripts.OnClick()
detail.cancel.scripts.OnClick()
eq(A.me.timers.cloth.snoozeUntil,nil,"end snooze early")
eq(stack:IsShown(),true,"end snooze restores card")
detail.hour.scripts.OnClick()
A.Record("cloth",600,"Profession")
eq(A.me.timers.cloth.snoozeUntil,nil,"new craft clears old snooze")
eq(A.me.timers.cloth.firstReady,nil,"new craft clears observed ready time")

-- Repeat suppression is saved per timer, and a different timer can still alert.
local repeatCrafter = newTailor({[14256]=0})
local repeatDB = {characters={["Repeat-PvE"]=repeatCrafter}, options={raid=true,sound=true}}
A.Initialize(repeatDB, "Watcher-PvE")
local firstWarningAt, warningCount, soundCount = now, warnings, sounds
cmd("settings")
eq(panel.repeatLimit.text, "Repeat limit  30 min", "default repeat setting")
eq(warnings, warningCount+1, "first ready warning")
repeatCrafter.learned[999], repeatCrafter.confirmed.recipe999 = true, true
repeatCrafter.timers.recipe999 = {name="Other craft",due=now+1}
A.Refresh()
now = now+1
A.Initialize(repeatDB, "Another-PvE")
A.Refresh()
eq(warnings, warningCount+2, "different timer can warn immediately after character switch")
assert(lastWarning:find("Other craft") and not lastWarning:find("more"), "suppressed timer excluded from summary")
eq(sounds, soundCount+2, "sound also suppressed for duplicate")
eq(stack:IsShown(), true, "cards are independent of warnings")
now = firstWarningAt+1799
A.Initialize(repeatDB, "Another-PvE")
A.Refresh()
eq(warnings, warningCount+2, "reload inside 30 minutes stays quiet")
now = firstWarningAt+1800
A.Refresh()
eq(warnings, warningCount+2, "no delayed warning when repeat limit expires")
A.Initialize(repeatDB, "Another-PvE")
A.Refresh()
eq(warnings, warningCount+3, "new login can warn at 30 minutes")
panel.repeatLimit.scripts.OnClick()
eq(repeatDB.options.warningRepeat, 3600, "select one-hour repeat limit")
panel.repeatLimit.scripts.OnClick()
eq(repeatDB.options.warningRepeat, 0, "disable repeat limit")

-- A previously verified recipe can be ready on reload even when the
-- closed profession and spellbook don't expose its cooldown.
local reloadOwner = A.PlayerKey()
local reloadCrafter = newTailor({[14256]=0})
reloadCrafter.timers.cloth.due = now-60
ForeverCraftingCDRemindersDB = {characters={[reloadOwner]=reloadCrafter}}
A.professionOpen = nil
known, recipes = {}, {}
skills[197] = 300
fire("PLAYER_LOGIN")
flush()
eq(stack.rows[1].data.key, "cloth", "saved verified recipe shows a card on reload")
eq(stack.rows[1].data.ready, true, "reload card is ready")
skills[197] = nil
fire("PLAYER_LOGIN")
flush()
eq(stack:IsShown(), false, "reload scan still checks that the profession is learned")

-- Reload on an alt with a recorded running shaker cooldown and a cleared
-- confirmation flag, as after a transient inventory scan on the crafter.
local saltCrafter = {
    timers = {salt = {name="Salt Shaker", due=now+86400, checked=now, source="Bags"}},
    skills = {[165]=278}, bags = {[15846]=1}, confirmed = {},
}
ForeverCraftingCDRemindersDB = {
    characters = {["SaltCrafter-PvE"]=saltCrafter},
    options = {countdown=true, warningRepeat=0},
}
fire("PLAYER_LOGIN")
flush()
eq(stack.rows[1].data.owner, "SaltCrafter-PvE", "reload shows the offline shaker owner")
eq(stack.rows[1].data.left, 86400, "reload shows the recorded shaker countdown")
saltCrafter.bags[15846] = 0
A.Refresh()
eq(stack:IsShown(), false, "recorded countdown still requires shaker stock")
saltCrafter.bags[15846] = 1
saltCrafter.timers.salt.due = now
A.Refresh()
eq(stack:IsShown(), false, "recorded countdown alone cannot verify readiness")

local study = 1225469
ForeverCraftingCDRemindersDB = {options={craftableOnly=true}}
fire("PLAYER_LOGIN")
flush()
eq(A.me.timers.study, nil, "unlearned Study is not tracked")
local instance = true
function IsInInstance() return instance end
known[study] = {startTime=0,duration=0,isEnabled=true}
fire("SPELLS_CHANGED")
flush()
eq(A.me.timers.study.due, nil, "instance zero does not imply ready")
eq(stack:IsShown(), false, "no false ready card in instance")
instance = false
fire("PLAYER_ENTERING_WORLD")
flush()
eq(stack.rows[1].data.key, "study", "Study gets the default ready card with craftable-only enabled")
eq(stack.rows[1].data.timer.icon, 133740, "Study spell icon")
local shortages, unknown = A.ShoppingList(A.Rows(now))
eq(#shortages, 0, "Study requires no purchases")
eq(unknown, 0, "Study does not require recipe verification")
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "studycast", study)
flush()
eq(A.me.timers.study.due, now+23*3600, "Study cast uses 23 hour fallback")
eq(stack:IsShown(), false, "no countdown card by default")
known[study] = {startTime=GetTime()-60,duration=3600,isEnabled=true}
cmd("scan")
eq(A.me.timers.study.due, now+3540, "readable spell cooldown replaces cast estimate")
known[study].startTime = secret
fire("PLAYER_ENTERING_WORLD")
flush()
eq(A.me.timers.study.due, now+3540, "hidden spell reading preserves saved countdown")
local studyDB, studyOwner = A.db, A.player
A.Initialize(studyDB, "StudyAlt-PvE")
now = now+3540
tick()
eq(stack.rows[1].data.key, "study", "Study completes while playing an alt")
eq(stack.rows[1].data.owner, studyOwner, "Study belongs to the original caster")
known[study] = nil
fire("PLAYER_LOGIN")
flush()
for _, row in ipairs(A.Rows(now)) do
    assert(row.key ~= "study", "unlearning Study hides the saved row")
end

local pouch = 11020
local pouchAlt = {timers={pouch={name="Evergreen Pouch", due=0}}, bags={[pouch]=1}, confirmed={pouch=true}}
ForeverCraftingCDRemindersDB = {
    characters={["PouchAlt-PvE"]=pouchAlt}, options={craftableOnly=true},
}
bags, cds, stacks = {[0]={pouch, 11018}, [6]={11022}}, {[0]={0,0,1}}, {[0]={[2]=2}}
A.bankOpen = nil
fire("PLAYER_LOGIN")
flush()
eq(A.opt.evergreenPouch, false, "Evergreen Pouch is opt-in")
eq(#A.Rows(now), 0, "disabled pouch stays off the timers list")
cmd("settings")
local pouchOption = ForeverCraftingCDPanel.boxes.evergreenPouch
local function enablePouch(enabled)
    pouchOption:SetChecked(enabled)
    pouchOption.scripts.OnClick(pouchOption)
end
enablePouch(true)
eq(#A.Rows(now), 1, "only the current character's pouch is shown")
eq(A.Rows(now)[1].owner, A.player, "pouch belongs to the logged-in character")
fire("BANKFRAME_OPENED")
flush()
eq(A.Materials(A.me, "pouch").text, "Use bank", "banked seeds count toward materials")
eq(stack:IsShown(), false, "banked seeds do not pass the materials filter")
bags[0][3], bags[6] = 11022, {}
fire("BAG_UPDATE_DELAYED")
flush()
eq(stack.rows[1].data.key, "pouch", "ready pouch alerts after restocking")
fire("UNIT_SPELLCAST_SUCCEEDED", "player", "pouchcast", 13399)
flush()
eq(A.me.timers.pouch.due, now+600, "pouch cast estimates the ten-minute cooldown")
cds[0] = {GetTime()-30,600,1}
fire("BAG_UPDATE_COOLDOWN")
flush()
eq(A.me.timers.pouch.due, now+570, "bag cooldown replaces the cast estimate")
now = now+570
tick()
eq(stack.rows[1].data.key, "pouch", "pouch alerts when cooldown expires")
enablePouch(false)
eq(stack:IsShown(), false, "disabling the option removes the card immediately")
enablePouch(true)
bags[0], bags[6] = {11018, 11022}, {pouch}
fire("BAG_UPDATE_DELAYED")
flush()
eq(#A.Rows(now), 0, "banking the pouch hides its timer")
eq(stack:IsShown(), false, "banking the pouch removes its card")
print("All cooldown tests passed.")
