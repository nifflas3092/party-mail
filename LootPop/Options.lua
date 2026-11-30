-- Loot Pop: the options window (/lootpop).

local LP = LootPop
local W = 360
local panel

local function MakeFrame()
  local ok, f = pcall(CreateFrame, "Frame", "LootPopOptions", UIParent, "BasicFrameTemplateWithInset")
  if not ok or not f then
    f = CreateFrame("Frame", "LootPopOptions", UIParent)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.06, 0.07, 0.09, 0.96)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
  end
  return f
end

local CHECKS = {
  { "sound", "Sound for epic and legendary loot" },
  { "money", "Show money" },
  { "currency", "Show currency" },
  { "rep", "Show reputation" },
  { "level", "Show level-ups" },
  { "groupEpics", "Show epics your group loots" },
  { "growUp", "Newest at the bottom (older move up)" },
}

-- label, key, min, max, step, how to show the value
local STEPPERS = {
  { "Lowest quality shown", "minQuality", 0, 5, 1, function(v) return LP.QUALITY_NAMES[v] or v end },
  { "Seconds on screen", "duration", 2, 20, 1, function(v) return v .. " s" end },
  { "Most pop-ups at once", "maxToasts", 1, 10, 1, function(v) return v end },
  { "Size", "scale", 0.6, 1.6, 0.1, function(v) return math.floor(v * 100 + 0.5) .. "%" end },
}

local function Build()
  local f = MakeFrame()
  panel = f
  local rowsH = #CHECKS * 26 + #STEPPERS * 30
  f:SetSize(W, 120 + rowsH)
  f:SetPoint("CENTER")
  f:SetFrameStrata("DIALOG")
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:SetClampedToScreen(true)
  tinsert(UISpecialFrames, "LootPopOptions")

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  title:SetPoint("TOP", 0, -6)
  title:SetText("Loot Pop")

  local y = -34
  f.checks = {}
  for _, c in ipairs(CHECKS) do
    local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    cb:SetPoint("TOPLEFT", 14, y)
    cb:SetSize(24, 24)
    local label = cb.Text or cb.text
    if not label then
      label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
      label:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    end
    label:SetText(c[2])
    cb:SetScript("OnClick", function(self)
      LP.db[c[1]] = self:GetChecked() and true or false
      if c[1] == "growUp" then LP.Layout() end
    end)
    f.checks[c[1]] = cb
    y = y - 26
  end

  y = y - 6
  f.steppers = {}
  for _, s in ipairs(STEPPERS) do
    local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("TOPLEFT", 20, y - 5)
    label:SetText(s[1])

    local value = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    value:SetPoint("TOPRIGHT", -58, y - 5)
    value:SetWidth(80)
    value:SetJustifyH("CENTER")

    local function step(dir)
      local v = (LP.db[s[2]] or s[3]) + dir * s[5]
      v = math.max(s[3], math.min(s[4], v))
      v = math.floor(v / s[5] + 0.5) * s[5]
      LP.db[s[2]] = v
      value:SetText(s[6](v))
      if s[2] == "scale" then LP.Layout() end
    end
    local minus = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    minus:SetSize(24, 22)
    minus:SetPoint("RIGHT", value, "LEFT", -2, 0)
    minus:SetText("<")
    minus:SetScript("OnClick", function() step(-1) end)
    local plus = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    plus:SetSize(24, 22)
    plus:SetPoint("LEFT", value, "RIGHT", 2, 0)
    plus:SetText(">")
    plus:SetScript("OnClick", function() step(1) end)
    f.steppers[s[2]] = { value = value, show = s[6], minus = minus, plus = plus, step = step }
    y = y - 30
  end

  local function Button(text, x, width, fn)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(width, 24)
    b:SetPoint("BOTTOMLEFT", x, 14)
    b:SetText(text)
    b:SetScript("OnClick", fn)
    return b
  end
  Button("Test", 14, 90, function() LP.Test() end)
  f.moveButton = Button("Move", 108, 110, function(self)
    LP.SetUnlocked(not LP.IsUnlocked())
    self:SetText(LP.IsUnlocked() and "Lock" or "Move")
  end)
  Button("Reset spot", 222, 124, function() LP.ResetPosition() end)

  f:SetScript("OnShow", function(self)
    for key, cb in pairs(self.checks) do cb:SetChecked(LP.db[key] and true or false) end
    for key, st in pairs(self.steppers) do st.value:SetText(st.show(LP.db[key])) end
    self.moveButton:SetText(LP.IsUnlocked() and "Lock" or "Move")
  end)
  f:Hide()
end

function LP.ToggleOptions()
  if not LP.db then return end
  if not panel then Build() end
  if panel:IsShown() then panel:Hide() else panel:Show() end
end
