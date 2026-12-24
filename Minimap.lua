local name, A = ...
local icons = LibStub("LibDBIcon-1.0")
local title = "Forever Crafting CD Reminders"
local button, shown

local function build()
    local launcher = LibStub("LibDataBroker-1.1"):NewDataObject(name, {
        type = "launcher", label = title,
        icon = "Interface\\AddOns\\ForeverCraftingCDReminders\\Art\\Minimap.tga",
        OnClick = function(_, key)
            A.Open(key == "RightButton" and "opportunities" or "list")
        end,
        OnTooltipShow = function(tip)
            tip:SetText(title)
            tip:AddLine("Opportunities on this character: " .. (button and button.count or 0), 1, 0.82, 0.2)
            tip:AddLine("Left-click for timers. Right-click for opportunities.", 1, 1, 1)
            tip:AddLine("Drag to move.", 0.7, 0.8, 1)
        end,
    })
    A.opt.icon = A.opt.icon or { minimapPos = math.deg(A.opt.angle or 3.85) % 360 }
    shown = A.opt.minimap
    A.opt.icon.hide = not shown
    icons:Register(name, launcher, A.opt.icon)
    button = icons:GetMinimapButton(name)
    button.badge = button:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    button.badge:SetFont(STANDARD_TEXT_FONT, 19, "THICKOUTLINE")
    button.badge:SetTextColor(1, 0.83, 0.05)
    button.badge:SetText("!")
    button.badge:SetPoint("CENTER", button, "TOPRIGHT", -4, -6)
end

function A.UpdateMinimap(count)
    if not button then build() end
    button.count = count
    button.badge:SetShown(A.opt.badge and count > 0)
    -- Let a minimap manager control the button between user changes.
    if shown ~= A.opt.minimap then
        shown = A.opt.minimap
        A.opt.icon.hide = not shown
        if shown then icons:Show(name) else icons:Hide(name) end
    end
end
