-- Tiny WoW API mock for Loot Pop tests.
clock = 1000
function GetTime() return clock end
secret = {}
function issecretvalue(v) return secret[v] == true end
printed = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) printed[#printed + 1] = m end }
SlashCmdList = {}
UISpecialFrames = {}
tinsert = table.insert
shift = false
function IsShiftKeyDown() return shift end
inserted = {}
function ChatEdit_InsertLink(l) inserted[#inserted + 1] = l; return true end
sent = {}
function SendChatMessage(...) sent[#sent + 1] = { ... } end
sounds = {}
SOUNDKIT = { UI_EPICLOOT_TOAST = 31578, UI_LEGENDARY_LOOT_TOAST = 63971 }
function PlaySound(id) sounds[#sounds + 1] = id end
money = 5000
function GetMoney() return money end
function UnitLevel() return 22 end
C_Item = {
  GetItemIconByID = function(id) return 100000 + id end,
  GetItemQualityByID = function(id) return itemQuality and itemQuality[id] end,
}
bags = {}
C_Container = {
  GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
  GetContainerItemInfo = function(bag, slot) return bags[slot] end,
}
function GetItemInfo(id) return "Name" .. id, "|cffffffff|Hitem:" .. id .. "::|h[Name" .. id .. "]|h|r" end

LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
LOOT_ITEM_PUSHED_SELF = "You receive item: %s."
LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d."
LOOT_ITEM_CREATED_SELF = "You create: %s."
LOOT_ITEM_CREATED_SELF_MULTIPLE = "You create: %sx%d."
LOOT_ITEM = "%s receives loot: %s."
LOOT_ITEM_MULTIPLE = "%s receives loot: %sx%d."
CURRENCY_GAINED = "You receive currency: %s."
CURRENCY_GAINED_MULTIPLE = "You receive currency: %s x%d."
FACTION_STANDING_INCREASED = "Your %s reputation has increased by %d."
FACTION_STANDING_INCREASED_ACH_BONUS = "Your %s reputation has increased by %d. (+%.1f bonus)"
GOLD_AMOUNT = "%d Gold"
SILVER_AMOUNT = "%d Silver"
COPPER_AMOUNT = "%d Copper"

registered = {}
local function obj()
  local o = { _scripts = {}, _shown = true }
  return setmetatable(o, { __index = function(t, k)
    local f = function(self, ...)
      local a = { ... }
      if k == "SetScript" then self._scripts[a[1]] = a[2]
      elseif k == "Show" then self._shown = true; if self._scripts.OnShow then self._scripts.OnShow(self) end
      elseif k == "Hide" then self._shown = false
      elseif k == "SetShown" then self._shown = a[1] and true or false
      elseif k == "IsShown" then return self._shown
      elseif k == "SetText" then rawset(self, "text", a[1])
      elseif k == "GetText" then return rawget(self, "text")
      elseif k == "SetChecked" then rawset(self, "checked", a[1])
      elseif k == "GetChecked" then return rawget(self, "checked")
      elseif k == "SetAlpha" then rawset(self, "alpha", a[1])
      elseif k == "SetScale" then rawset(self, "scale", a[1])
      elseif k == "SetTexture" then rawset(self, "tex", a[1])
      elseif k == "SetVertexColor" then rawset(self, "color", a)
      elseif k == "SetTextColor" then rawset(self, "tcolor", a)
      elseif k == "SetPoint" then rawset(self, "point", a)
      elseif k == "GetPoint" then return "CENTER", nil, "CENTER", 10, 20
      elseif k == "RegisterEvent" then registered[a[1]] = self
      elseif k == "CreateTexture" or k == "CreateFontString" then return obj()
      end
    end
    rawset(t, k, f)
    return f
  end })
end
created = 0
function CreateFrame(kind, name, parent, template)
  local f = obj()
  created = created + 1
  if kind == "CheckButton" then f.Text = obj() end
  if name then _G[name] = f end
  return f
end
UIParent = obj()
GameTooltip = obj()

function fire(event, ...)
  local f = registered[event]
  if not f then return false end
  f._scripts.OnEvent(f, event, ...)
  return true
end
function tick(s)
  clock = clock + s
  local f = registered.ADDON_LOADED or registered.CHAT_MSG_LOOT
  if f and f._scripts.OnUpdate then f._scripts.OnUpdate(f, s) end
end
function activeCount() return #LootPop._active() end
function toast(i) return LootPop._active()[i] end
