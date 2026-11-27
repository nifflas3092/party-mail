-- Minimal WoW API mock for Party Mail
local clock = 1000
function GetTime() return clock end
function advance(s) clock = clock + s end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
sent = {}
local function mock(name)
  local o = { _scripts = {}, _shown = false, _text = "", _name = name, _checked = false }
  allMocks = allMocks or {}; allMocks[#allMocks+1] = o
  return setmetatable(o, { __index = function(t, k)
    if not k:match("^[A-Z]") then return nil end
    local f = function(self, ...)
      if k == "SetScript" then local ev, fn = ...; self._scripts[ev] = fn; return end
      if k == "GetScript" then return self._scripts[...] end
      if k == "Show" then local was=self._shown; self._shown = true; if not was and self._scripts.OnShow then self._scripts.OnShow(self) end; return end
      if k == "Hide" then local was=self._shown; self._shown = false; if was and self._scripts.OnHide then self._scripts.OnHide(self) end; return end
      if k == "SetShown" then if ... then self:Show() else self:Hide() end return end
      if k == "IsShown" then return self._shown end
      if k == "SetText" then self._text = tostring((...)); return end
      if k == "GetText" then return self._text end
      if k == "GetWidth" then return 140 end
      if k == "GetCenter" then return 100, 100 end
      if k == "GetEffectiveScale" then return 1 end
      if k == "GetFrameLevel" then return 1 end
      if k == "GetStringWidth" then return #(rawget(self,"_text") or "") * 6 end
      if k == "GetStringHeight" then return 14 end
      if k == "GetVerticalScroll" then return rawget(self,"_vs") or 0 end
      if k == "SetVerticalScroll" then rawset(self,"_vs",(...)); return end
      if k == "SetMinMaxValues" then rawset(self,"_min",(...)); rawset(self,"_max",select(2,...)); return end
      if k == "GetMinMaxValues" then return rawget(self,"_min") or 0, rawget(self,"_max") or 0 end
      if k == "SetValue" then rawset(self,"_val",(...)); return end
      if k == "GetValue" then return rawget(self,"_val") or 0 end
      if k == "SetHeight" then rawset(self,"_h",(...)); return end
      if k == "GetHeight" then return rawget(self,"_h") or 100 end
      if k == "GetLeft" then return 100 end
      if k == "GetTop" then return 700 end
      if k == "GetRight" then return 740 end
      if k == "GetFont" then return "font", 12 end
      if k == "GetScale" then return rawget(self,"_scale") or 1 end
      if k == "SetScale" then rawset(self,"_scale",(...)); return end
      if k == "GetChecked" then return self._checked end
      if k == "SetChecked" then self._checked = ...; return end
      if k == "CreateTexture" or k == "CreateFontString" then return mock(k) end
      if k == "RegisterEvent" then local e = rawget(self,"_events") or {}; rawset(self,"_events",e); e[...] = true; return end
      return nil
    end
    rawset(t, k, f); return f
  end })
end
frames = {}
function CreateFrame(kind, name, parent, template)
  local f = mock(name or kind)
  f._shown = (kind ~= "Frame" or name == nil) -- buttons visible by default
  if name then _G[name] = f; frames[name] = f end
  return f
end
UIParent = mock("UIParent"); rawset(UIParent, "_h", 700); Minimap = mock("Minimap"); GameTooltip = mock("GameTooltip")
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) print("[chat] " .. m) end }
UISpecialFrames = {}
SlashCmdList = {}
RAID_CLASS_COLORS = { WARRIOR = {r=0.78,g=0.61,b=0.43}, ROGUE = {r=1,g=0.96,b=0.41} }
CLASS_ICON_TCOORDS = { WARRIOR = {0,0.25,0,0.25} }
SOUNDKIT = { TELL_MESSAGE = 3081 }
function PlaySound() end
function GetCursorPosition() return 0, 0 end
C_Timer = { NewTicker = function() return { Cancel = function() end } end, After = function() end }
-- unit / group
party = {}  -- unit -> {guid=,level=,name=}
function UnitExists(u) return u == "player" or party[u] ~= nil end
function UnitGUID(u) if u == "player" then return "Player-1-ME" end return party[u] and party[u].guid end
function UnitLevel(u) if u == "player" then return 22 end return party[u] and party[u].level end
function UnitName(u) if u == "player" then return "Me Leader" end return party[u] and party[u].name end
function UnitIsPlayer() return true end
function IsInRaid() return false end
function GetPlayerInfoByGUID(g)
  local db = { ["Player-1-A"] = {"Warrior","WARRIOR","Human"}, ["Player-1-B"] = {"Priest","PRIEST","Skyborne"} }
  local r = db[g]; if r then return r[1], r[2], r[3] end
end
C_PartyInfo = { InviteUnit = function(n) sent[#sent+1] = "INVITE " .. n end }
C_ChatInfo = { SendChatMessage = function(m, t, _, tgt) sent[#sent+1] = t .. ":" .. tostring(tgt) .. ":" .. m end }
function GetChannelList() return 1, "General", false, 4, "LookingForGroup", false end
function GetChannelName(n) if n == "LookingForGroup" then return 4 end if n == "General" then return 1 end return 0 end
whoResults = {}
C_FriendList = { SendWho = function(f) sent[#sent+1] = "WHO " .. f end, SetWhoToUi = function() end,
  GetNumWhoResults = function() return #whoResults end, GetWhoInfo = function(i) return whoResults[i] end }
ChatFrameUtil = { SendTell = function(n) sent[#sent+1] = "TELL " .. n end,
  AddMessageEventFilter = function(ev, fn) filters = filters or {}; filters[ev] = fn end }

hooks = {}
function hooksecurefunc(a, b, c)
  if type(a) == "string" then local orig = _G[a]; _G[a] = function(...) local r = orig(...); b(...); return r end
  else local orig = a[b]; a[b] = function(...) local r = orig(...); c(...); return r end end
end
C_PartyInfo.UninviteUnit = function(n) sent[#sent+1] = "KICK " .. n end
function UnitClass(u) if u == "player" then return "Warrior", "WARRIOR" end return nil end
function UnitGroupRolesAssigned() return "NONE" end
function IsInGroup() local n=0 for _ in pairs(party) do n=n+1 end return n>0 end
function time() return 123456 end

bindings = { P = "TOGGLEPETBOOK" }
function GetBindingKey(action) local out = {} for k, a in pairs(bindings) do if a == action then out[#out+1] = k end end return unpack(out) end
function GetBindingAction(key) return bindings[key] or "" end
function SetBinding(key, action) bindings[key] = action end
function SaveBindings() savedBindings = true end
function GetCurrentBindingSet() return 1 end
function InCombatLockdown() return false end
function IsAltKeyDown() return false end
function IsControlKeyDown() return false end
function IsShiftKeyDown() return shiftDown or false end
BINDING_NAME_TOGGLEPETBOOK = "Pet Journal"
