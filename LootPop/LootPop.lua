-- Loot Pop: neat pop-up cards for the loot, money, currency and reputation
-- you get, plus level-ups. Built for WoW: Forever.
--
-- Only shows things. It never sends chat, loots, or clicks anything for you.

local P = LootPopPatterns
local VERSION = "0.1.1"

local W, H, SPACING = 270, 48, 5
local FADE_IN, FADE_OUT, SLIDE = 0.25, 0.6, 28
local QMARK = "Interface\\Icons\\INV_Misc_QuestionMark"
local ICON_MONEY = "Interface\\Icons\\INV_Misc_Coin_01"
local ICON_REP = "Interface\\Icons\\Achievement_Reputation_01"
local ICON_LEVEL = "Interface\\Icons\\Spell_Holy_SurgeOfLight"
local FLAT = "Interface\\Buttons\\WHITE8X8"

local QUALITY_NAMES = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary" }
local FALLBACK_COLORS = {
  [0] = { 0.62, 0.62, 0.62 }, { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 },
  { 0.64, 0.21, 0.93 }, { 1, 0.5, 0 }, { 0.9, 0.8, 0.5 }, { 0, 0.8, 1 },
}

local DEFAULTS = {
  enabled = true,
  minQuality = 1,      -- Common and up: grey junk is hidden
  duration = 5,
  maxToasts = 5,
  scale = 1,
  growUp = true,       -- newest at the bottom, older ones move up
  sound = true,        -- sound for epic and better
  money = true,
  currency = true,
  rep = true,
  level = true,
  groupEpics = true,   -- show when someone in your group loots an epic
  mergeSeconds = 6,
  point = { "BOTTOMRIGHT", "BOTTOMRIGHT", -320, 220 },
}

local LP = { VERSION = VERSION, QUALITY_NAMES = QUALITY_NAMES, DEFAULTS = DEFAULTS }
LootPop = LP

local db
local active = {}   -- visible toasts, newest first
local pool = {}
local anchor, driver
local unlocked = false
local secretLootAt, moneyFlagAt
local lastMoney
local bagCounts = {}

local function Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffb84dLoot Pop:|r " .. msg)
end
LP.Print = Print

local function Now() return GetTime() end

local function Secret(v)
  return issecretvalue and v ~= nil and issecretvalue(v) or false
end

local function CopyDefaults(src, dst)
  for k, v in pairs(src) do
    if type(v) == "table" then
      if type(dst[k]) ~= "table" then
        dst[k] = {}
        CopyDefaults(v, dst[k])
      end
    elseif dst[k] == nil then
      dst[k] = v
    end
  end
end

local function QualityColor(q)
  local c = ITEM_QUALITY_COLORS and q and ITEM_QUALITY_COLORS[q]
  if c and c.r then return c.r, c.g, c.b end
  local f = FALLBACK_COLORS[q or 1] or FALLBACK_COLORS[1]
  return f[1], f[2], f[3]
end
LP.QualityColor = QualityColor

------------------------------------------------------------------------
-- Toast frames
------------------------------------------------------------------------

local function Edge(f, point1, point2, horizontal)
  local t = f:CreateTexture(nil, "BORDER")
  t:SetTexture(FLAT)
  t:SetPoint(point1)
  t:SetPoint(point2)
  t.horizontal = horizontal
  if horizontal then t:SetHeight(1) else t:SetWidth(1) end
  -- don't let the game round a thin line away to nothing
  if t.SetSnapToPixelGrid then pcall(t.SetSnapToPixelGrid, t, false) end
  if t.SetTexelSnappingBias then pcall(t.SetTexelSnappingBias, t, 0) end
  return t
end

-- Size of one real screen pixel in this frame's units, so 1-pixel borders
-- never round down to zero (that made the right edge vanish at some UI scales).
local function OnePixel(f)
  local eff = f.GetEffectiveScale and f:GetEffectiveScale()
  local _, ph
  if GetPhysicalScreenSize then _, ph = GetPhysicalScreenSize() end
  if type(eff) ~= "number" or eff <= 0 or type(ph) ~= "number" or ph <= 0 then return 1 end
  return 768 / (ph * eff)
end

local function FixEdges(f)
  local px = OnePixel(f)
  if f.px == px then return end
  f.px = px
  for _, e in ipairs(f.edges) do
    if e.horizontal then e:SetHeight(px) else e:SetWidth(px) end
  end
  local ic, e = f.icon, f.iconEdges
  if ic and e then
    for _, t in ipairs(e) do t:ClearAllPoints() end
    -- top and bottom span the corners; left and right sit between them
    e[1]:SetPoint("BOTTOMLEFT", ic, "TOPLEFT", -px, 0)
    e[1]:SetPoint("BOTTOMRIGHT", ic, "TOPRIGHT", px, 0)
    e[1]:SetHeight(px)
    e[2]:SetPoint("TOPLEFT", ic, "BOTTOMLEFT", -px, 0)
    e[2]:SetPoint("TOPRIGHT", ic, "BOTTOMRIGHT", px, 0)
    e[2]:SetHeight(px)
    e[3]:SetPoint("TOPRIGHT", ic, "TOPLEFT", 0, 0)
    e[3]:SetPoint("BOTTOMRIGHT", ic, "BOTTOMLEFT", 0, 0)
    e[3]:SetWidth(px)
    e[4]:SetPoint("TOPLEFT", ic, "TOPRIGHT", 0, 0)
    e[4]:SetPoint("BOTTOMLEFT", ic, "BOTTOMRIGHT", 0, 0)
    e[4]:SetWidth(px)
  end
end
LP.OnePixel = OnePixel

local function OnEnter(self)
  self.paused = true
  if self.data and self.data.link and GameTooltip then
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    pcall(GameTooltip.SetHyperlink, GameTooltip, self.data.link)
    GameTooltip:Show()
  end
end

local function OnLeave(self)
  self.paused = false
  if GameTooltip then GameTooltip:Hide() end
end

local function OnClick(self, button)
  local link = self.data and self.data.link
  if button == "LeftButton" and IsShiftKeyDown and IsShiftKeyDown() and link then
    -- only puts the link in your chat box; you decide whether to send it
    if ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
    return
  end
  LP.Dismiss(self)
end

local function NewToast()
  local f = CreateFrame("Button", nil, UIParent)
  f:SetSize(W, H)
  f:SetFrameStrata("HIGH")
  f:RegisterForClicks("LeftButtonUp", "RightButtonUp")

  f.glow = f:CreateTexture(nil, "BACKGROUND", nil, -2)
  f.glow:SetTexture(FLAT)
  f.glow:SetPoint("TOPLEFT", -5, 5)
  f.glow:SetPoint("BOTTOMRIGHT", 5, -5)
  f.glow:SetBlendMode("ADD")

  f.bg = f:CreateTexture(nil, "BACKGROUND")
  f.bg:SetTexture(FLAT)
  f.bg:SetAllPoints()
  f.bg:SetVertexColor(0.055, 0.06, 0.075, 0.93)

  f.shine = f:CreateTexture(nil, "BACKGROUND", nil, 1)
  f.shine:SetTexture(FLAT)
  f.shine:SetPoint("TOPLEFT", 1, -1)
  f.shine:SetPoint("BOTTOMRIGHT", f, "RIGHT", -1, 0)
  f.shine:SetVertexColor(1, 1, 1, 0.035)

  f.edges = {
    Edge(f, "TOPLEFT", "TOPRIGHT", true),
    Edge(f, "BOTTOMLEFT", "BOTTOMRIGHT", true),
    Edge(f, "TOPLEFT", "BOTTOMLEFT", false),
    Edge(f, "TOPRIGHT", "BOTTOMRIGHT", false),
  }
  f.accent = f:CreateTexture(nil, "ARTWORK")
  f.accent:SetTexture(FLAT)
  f.accent:SetPoint("TOPLEFT", 1, -1)
  f.accent:SetPoint("BOTTOMLEFT", 1, 1)
  f.accent:SetWidth(3)

  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(36, 36)
  f.icon:SetPoint("LEFT", 10, 0)
  f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  -- a full square frame around the icon: four lines just outside it,
  -- sized to one real pixel in FixEdges so no side gets rounded away
  f.iconEdges = {}
  for i = 1, 4 do
    local t = f:CreateTexture(nil, "ARTWORK", nil, 1)
    t:SetTexture(FLAT)
    if t.SetSnapToPixelGrid then pcall(t.SetSnapToPixelGrid, t, false) end
    if t.SetTexelSnappingBias then pcall(t.SetTexelSnappingBias, t, 0) end
    f.iconEdges[i] = t
  end

  f.count = f:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  f.count:SetPoint("BOTTOMRIGHT", f.icon, -1, 2)

  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.title:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 9, -3)
  f.title:SetPoint("RIGHT", -10, 0)
  f.title:SetJustifyH("LEFT")
  f.title:SetWordWrap(false)

  f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.sub:SetPoint("BOTTOMLEFT", f.icon, "BOTTOMRIGHT", 9, 3)
  f.sub:SetPoint("RIGHT", -10, 0)
  f.sub:SetJustifyH("LEFT")
  f.sub:SetTextColor(0.62, 0.66, 0.72)

  f:SetScript("OnEnter", OnEnter)
  f:SetScript("OnLeave", OnLeave)
  f:SetScript("OnClick", OnClick)
  f.paused, f.bump, f.slide, f.glowOn, f.data = false, 0, 0, false, false
  FixEdges(f)
  return f
end

local function Paint(f)
  local d = f.data
  local r, g, b = d.r, d.g, d.b
  for _, e in ipairs(f.edges) do e:SetVertexColor(r, g, b, 0.85) end
  f.accent:SetVertexColor(r, g, b, 1)
  for _, e in ipairs(f.iconEdges) do e:SetVertexColor(r, g, b, 1) end
  f.icon:SetTexture(d.icon or QMARK)
  f.title:SetText(d.title or "")
  f.title:SetTextColor(r, g, b)
  f.sub:SetText(d.sub or "")
  if d.showCount and (d.count or 1) > 1 then
    f.count:SetText(d.count)
  else
    f.count:SetText("")
  end
  f.glowOn = d.glow and true or false
  f.glow:SetVertexColor(r, g, b, 0)
  f.glow:SetShown(f.glowOn)
end

function LP.Layout()
  if not anchor then return end
  local scale = db.scale or 1
  for i, f in ipairs(active) do
    f:SetScale(scale)
    FixEdges(f)
    f:ClearAllPoints()
    local offset = (i - 1) * (H + SPACING)
    if db.growUp then
      f:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", (f.slide or 0) / scale, offset)
    else
      f:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", (f.slide or 0) / scale, -offset)
    end
  end
end

local function Release(f)
  for i, t in ipairs(active) do
    if t == f then table.remove(active, i) break end
  end
  f:Hide()
  f.data = false
  pool[#pool + 1] = f
end

function LP.Dismiss(f)
  if not f.data then return end
  -- skip to the fade-out
  local life = f.life or 0
  if f.age < life - FADE_OUT then f.age = life - FADE_OUT end
  f.paused = false
end

local function Ease(t) return 1 - (1 - t) * (1 - t) end

function LP.Update(elapsed)
  local changed = false
  for i = #active, 1, -1 do
    local f = active[i]
    if not f.paused then f.age = f.age + elapsed end
    local alpha, slide = 1, 0
    if f.age < FADE_IN then
      local t = Ease(f.age / FADE_IN)
      alpha, slide = t, (1 - t) * SLIDE
    elseif f.age > f.life - FADE_OUT then
      alpha = math.max(0, (f.life - f.age) / FADE_OUT)
    end
    if f.bump and f.bump > 0 then
      f.bump = math.max(0, f.bump - elapsed)
    end
    f:SetAlpha(alpha)
    if slide ~= (f.slide or 0) then f.slide = slide; changed = true end
    if f.glowOn then
      local pulse = 0.18 + 0.14 * math.sin(f.age * 4)
      f.glow:SetVertexColor(f.data.r, f.data.g, f.data.b, pulse * alpha)
    end
    if f.age >= f.life then
      Release(f)
      changed = true
    end
  end
  if changed then LP.Layout() end
end

local function PlayToastSound(q)
  if not db.sound or not PlaySound or not SOUNDKIT then return end
  local id
  if q >= 5 then id = SOUNDKIT.UI_LEGENDARY_LOOT_TOAST or SOUNDKIT.UI_EPICLOOT_TOAST
  elseif q >= 4 then id = SOUNDKIT.UI_EPICLOOT_TOAST end
  if id then pcall(PlaySound, id, "Master") end
end

-- data: key, title, sub, icon, r, g, b, link, count, showCount, glow, quality,
--       merge (function(existingData, newData) that combines them)
function LP.Show(data)
  if not db or not db.enabled then return nil end
  local now = Now()
  if data.key then
    for _, f in ipairs(active) do
      local d = f.data
      if d and d.key == data.key and now - (f.updatedAt or 0) <= db.mergeSeconds
        and f.age < f.life - FADE_OUT then
        if data.merge then data.merge(d, data) else d.count = (d.count or 1) + (data.count or 1) end
        Paint(f)
        f.age = math.min(f.age, FADE_IN)
        f.updatedAt = now
        f.bump = 0.2
        return f
      end
    end
  end
  while #active >= math.max(1, db.maxToasts) do
    Release(active[#active])
  end
  local f = table.remove(pool) or NewToast()
  f.data = data
  f.age = 0
  f.life = db.duration + FADE_IN + FADE_OUT
  f.updatedAt = now
  f.slide = SLIDE
  f.paused = false
  f.bump = 0
  f:SetAlpha(0)
  Paint(f)
  f:Show()
  table.insert(active, 1, f)
  LP.Layout()
  if data.quality and data.quality >= 4 then PlayToastSound(data.quality) end
  return f
end

------------------------------------------------------------------------
-- Turning game messages into toasts
------------------------------------------------------------------------

local function ItemIcon(itemID)
  if not itemID then return nil end
  if C_Item and C_Item.GetItemIconByID then
    local ok, icon = pcall(C_Item.GetItemIconByID, itemID)
    if ok and icon then return icon end
  end
  if GetItemInfoInstant then
    local ok, _, _, _, _, icon = pcall(GetItemInfoInstant, itemID)
    if ok and icon then return icon end
  end
  return nil
end

local function ItemQuality(info, link)
  if info.quality then return info.quality end
  if info.itemID and C_Item and C_Item.GetItemQualityByID then
    local ok, q = pcall(C_Item.GetItemQualityByID, info.itemID)
    if ok and q then return q end
  end
  return 1
end

local SUB = { loot = "Looted", pushed = "Received", created = "Created" }

function LP.ItemToast(link, count, kind, who)
  local info = P.LinkInfo(link)
  if not info then return nil end
  local q = ItemQuality(info, link)
  if not who and q < (db.minQuality or 0) then return nil end
  local r, g, b = QualityColor(q)
  local sub = who and (who .. " looted") or (SUB[kind] or "Looted")
  if count and count > 1 and who then sub = sub .. " x" .. count end
  return LP.Show({
    key = (who and ("other:" .. who .. ":") or "item:") .. (info.itemID or info.name),
    title = info.name, sub = sub, icon = ItemIcon(info.itemID) or QMARK,
    r = r, g = g, b = b, link = link, count = count or 1, showCount = not who,
    glow = q >= 4, quality = q,
  })
end

function LP.MoneyToast(copper)
  if not db.money or not copper or copper <= 0 then return nil end
  local r, g, b = 1, 0.82, 0
  return LP.Show({
    key = "money", title = P.FormatMoney(copper), sub = "Money", icon = ICON_MONEY,
    r = r, g = g, b = b, count = copper,
    merge = function(d, new)
      d.count = d.count + new.count
      d.title = P.FormatMoney(d.count)
    end,
  })
end

function LP.CurrencyToast(link, count)
  if not db.currency then return nil end
  local info = P.LinkInfo(link)
  if not info then return nil end
  local icon
  if info.currencyID and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
    local ok, ci = pcall(C_CurrencyInfo.GetCurrencyInfo, info.currencyID)
    if ok and ci then icon = ci.iconFileID end
  end
  local r, g, b = QualityColor(info.quality or 1)
  return LP.Show({
    key = "currency:" .. (info.currencyID or info.name), title = info.name, sub = "Currency",
    icon = icon or QMARK, r = r, g = g, b = b, link = link, count = count or 1, showCount = true,
  })
end

function LP.RepToast(faction, amount)
  if not db.rep or not faction or not amount then return nil end
  local function sub(n) return "+" .. n .. " reputation" end
  return LP.Show({
    key = "rep:" .. faction, title = faction, sub = sub(amount), icon = ICON_REP,
    r = 0.35, g = 0.8, b = 1, count = amount,
    merge = function(d, new)
      d.count = d.count + new.count
      d.sub = sub(d.count)
    end,
  })
end

function LP.LevelToast(level)
  if not db.level then return nil end
  return LP.Show({
    key = "level", title = "Level " .. (level or "up") .. "!", sub = "Ding!", icon = ICON_LEVEL,
    r = 1, g = 0.82, b = 0.2, glow = true,
    merge = function(d, new) d.title = new.title end,
  })
end

-- Bags: used when the game hides loot messages from addons (inside some
-- instances). Then we compare bag contents before and after instead.
local function ScanBags()
  local counts = {}
  if not (C_Container and C_Container.GetContainerNumSlots) then return counts end
  local last = (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4)
  for bag = 0, last do
    local ok, slots = pcall(C_Container.GetContainerNumSlots, bag)
    if ok and type(slots) == "number" and not Secret(slots) then
      for slot = 1, slots do
        local ok2, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok2 and type(info) == "table" and info.itemID and not Secret(info.itemID) then
          counts[info.itemID] = (counts[info.itemID] or 0) + (tonumber(info.stackCount) or 1)
          if info.hyperlink and not Secret(info.hyperlink) then
            counts["link:" .. info.itemID] = info.hyperlink
          end
        end
      end
    end
  end
  return counts
end
LP.ScanBags = ScanBags

local function BagGains(old, new)
  local gains = {}
  for id, n in pairs(new) do
    if type(id) == "number" then
      local diff = n - (old[id] or 0)
      if diff > 0 then gains[#gains + 1] = { id = id, count = diff, link = new["link:" .. id] } end
    end
  end
  table.sort(gains, function(a, b) return a.id < b.id end)
  return gains
end
LP.BagGains = BagGains

local EV = {}

function EV.CHAT_MSG_LOOT(text)
  if Secret(text) then
    secretLootAt = Now()
    return
  end
  local mine = P.ParseSelfLoot(text)
  if mine then
    LP.ItemToast(mine.link, mine.count, mine.kind)
    return
  end
  if db.groupEpics then
    local other = P.ParseOtherLoot(text)
    if other then
      local info = P.LinkInfo(other.link)
      if info and ItemQuality(info) >= 4 then
        LP.ItemToast(other.link, other.count, other.kind, (other.who:gsub("%-.*$", "")))
      end
    end
  end
end

function EV.BAG_UPDATE_DELAYED()
  local new = ScanBags()
  if secretLootAt and Now() - secretLootAt <= 3 then
    for _, gain in ipairs(BagGains(bagCounts, new)) do
      local link = gain.link
      if not link and GetItemInfo then
        local ok, _, l = pcall(GetItemInfo, gain.id)
        if ok then link = l end
      end
      LP.ItemToast(link or ("|Hitem:" .. gain.id .. "|h[Item]|h"), gain.count, "loot")
    end
    secretLootAt = nil
  end
  bagCounts = new
end

function EV.CHAT_MSG_MONEY(text)
  if Secret(text) then
    moneyFlagAt = Now()
    return
  end
  LP.MoneyToast(P.ParseMoney(text))
end

function EV.PLAYER_MONEY()
  local money = GetMoney and GetMoney()
  if not money or Secret(money) then return end
  local delta = lastMoney and (money - lastMoney) or 0
  lastMoney = money
  -- only used when the loot message itself was hidden from addons
  if moneyFlagAt and Now() - moneyFlagAt <= 2 and delta > 0 then
    LP.MoneyToast(delta)
    moneyFlagAt = nil
  end
end

function EV.CHAT_MSG_CURRENCY(text)
  if Secret(text) then return end
  local c = P.ParseCurrency(text)
  if c then LP.CurrencyToast(c.link, c.count) end
end

function EV.CHAT_MSG_COMBAT_FACTION_CHANGE(text)
  if Secret(text) then return end
  local r = P.ParseRep(text)
  if r then LP.RepToast(r.faction, r.amount) end
end

function EV.PLAYER_LEVEL_UP(level)
  if Secret(level) then level = nil end
  LP.LevelToast(tonumber(level))
end

LP._handlers = EV
LP._active = function() return active end

------------------------------------------------------------------------
-- Test, anchor and commands
------------------------------------------------------------------------

function LP.Test()
  if not db.enabled then Print("Loot Pop is off. Type |cffffff00/lootpop on|r first."); return end
  local was, wasMax = db.minQuality, db.maxToasts
  db.minQuality, db.maxToasts = 0, 8
  LP.ItemToast("|cff9d9d9d|Hitem:3300::::::::|h[Rabbit's Foot]|h|r", 1, "loot")
  LP.ItemToast("|cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|r", 4, "loot")
  LP.ItemToast("|cff1eff00|Hitem:1211::::::::|h[Gnoll War Harness]|h|r", 1, "loot")
  LP.ItemToast("|cff0070dd|Hitem:1482::::::::|h[Shadowfang]|h|r", 1, "loot")
  LP.ItemToast("|cffa335ee|Hitem:12784::::::::|h[Arcanite Reaper]|h|r", 1, "loot")
  LP.MoneyToast(12345)
  LP.RepToast("Stormwind", 250)
  LP.LevelToast((UnitLevel and UnitLevel("player") or 1) + 1)
  db.minQuality, db.maxToasts = was, wasMax
end

local function SavePoint()
  local point, _, relPoint, x, y = anchor:GetPoint(1)
  if point then db.point = { point, relPoint, x, y } end
end

local function BuildAnchor()
  anchor = CreateFrame("Frame", "LootPopAnchor", UIParent)
  anchor:SetSize(W, H)
  local p = db.point
  anchor:SetPoint(p[1], UIParent, p[2], p[3], p[4])
  anchor:SetMovable(true)
  anchor:SetClampedToScreen(true)
  anchor:EnableMouse(false)
  anchor:RegisterForDrag("LeftButton")
  anchor:SetScript("OnDragStart", anchor.StartMoving)
  anchor:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    SavePoint()
  end)
  anchor.bg = anchor:CreateTexture(nil, "BACKGROUND")
  anchor.bg:SetTexture(FLAT)
  anchor.bg:SetAllPoints()
  anchor.bg:SetVertexColor(1, 0.72, 0.3, 0.25)
  anchor.label = anchor:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  anchor.label:SetPoint("CENTER")
  anchor.label:SetText("Loot Pop: drag me, then type /lootpop lock")
  anchor:Hide()
end

function LP.SetUnlocked(on)
  unlocked = on and true or false
  anchor:EnableMouse(unlocked)
  anchor:SetShown(unlocked)
  if unlocked then
    Print("Drag the orange bar to move the pop-ups. Type |cffffff00/lootpop lock|r when done.")
  else
    Print("Pop-ups locked in place.")
  end
end
function LP.IsUnlocked() return unlocked end

function LP.ResetPosition()
  db.point = { DEFAULTS.point[1], DEFAULTS.point[2], DEFAULTS.point[3], DEFAULTS.point[4] }
  anchor:ClearAllPoints()
  anchor:SetPoint(db.point[1], UIParent, db.point[2], db.point[3], db.point[4])
  LP.Layout()
  Print("Pop-ups moved back to their starting spot.")
end

function LP.SetEnabled(on)
  db.enabled = on and true or false
  if not db.enabled then
    for i = #active, 1, -1 do Release(active[i]) end
  end
  Print(db.enabled and "On." or "Off. No pop-ups will show.")
end

local function Help()
  Print("v" .. VERSION .. ". Commands:")
  Print("  |cffffff00/lootpop|r  open the options")
  Print("  |cffffff00/lootpop test|r  show sample pop-ups")
  Print("  |cffffff00/lootpop move|r  unlock the pop-ups so you can drag them (again to lock)")
  Print("  |cffffff00/lootpop reset|r  put them back in the starting spot")
  Print("  |cffffff00/lootpop on|r or |cffffff00off|r  turn Loot Pop on or off")
end

local function Slash(msg)
  msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if msg == "" or msg == "options" or msg == "config" then
    if LP.ToggleOptions then LP.ToggleOptions() else Help() end
  elseif msg == "test" then LP.Test()
  elseif msg == "move" or msg == "unlock" then LP.SetUnlocked(not unlocked or msg == "unlock")
  elseif msg == "lock" then LP.SetUnlocked(false)
  elseif msg == "reset" then LP.ResetPosition()
  elseif msg == "on" then LP.SetEnabled(true)
  elseif msg == "off" then LP.SetEnabled(false)
  else Help() end
end

driver = CreateFrame("Frame")
driver:RegisterEvent("ADDON_LOADED")
driver:SetScript("OnEvent", function(self, event, ...)
  if event == "ADDON_LOADED" then
    if ... ~= "LootPop" then return end
    LootPopDB = LootPopDB or {}
    db = LootPopDB
    CopyDefaults(DEFAULTS, db)
    LP.db = db
    BuildAnchor()
    for ev in pairs(EV) do pcall(self.RegisterEvent, self, ev) end
    pcall(self.RegisterEvent, self, "PLAYER_ENTERING_WORLD")
    self:SetScript("OnUpdate", function(_, elapsed)
      if #active > 0 then
        local ok, err = pcall(LP.Update, elapsed)
        if not ok and LP.debug then Print("update error: " .. tostring(err)) end
      end
    end)
    SLASH_LOOTPOP1 = "/lootpop"
    SLASH_LOOTPOP2 = "/lpop"
    SlashCmdList.LOOTPOP = Slash
    self:UnregisterEvent("ADDON_LOADED")
    return
  end
  if event == "PLAYER_ENTERING_WORLD" then
    bagCounts = ScanBags()
    local m = GetMoney and GetMoney()
    if m and not Secret(m) then lastMoney = m end
    return
  end
  local handler = EV[event]
  if handler then
    local ok, err = pcall(handler, ...)
    if not ok and LP.debug then Print("error in " .. event .. ": " .. tostring(err)) end
  end
end)
