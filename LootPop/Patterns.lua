-- Loot Pop: turns the game's own loot, money, currency and reputation
-- messages into data. Pure Lua (no frames), so it can be tested outside WoW.
--
-- Patterns are built from Blizzard's global format strings (LOOT_ITEM_SELF
-- and friends), so they follow the client's language. English fallbacks are
-- used only if a global is missing.

local P = {}
LootPopPatterns = P

local function G(name, fallback)
  local v = _G[name]
  if type(v) == "string" and v ~= "" then return v end
  return fallback
end

-- "You receive loot: %sx%d." -> "^You receive loot: (.+)x(%d+)%.$"
function P.ToPattern(fmt)
  if type(fmt) ~= "string" then return nil end
  fmt = fmt:gsub("%%%d%$([sd])", "%%%1") -- "%1$s" -> "%s" (positional forms)
  -- swap the format codes for placeholders, escape the rest, then put
  -- captures where the placeholders were
  fmt = fmt:gsub("%%%.?%d*f", "\2"):gsub("%%s", "\1"):gsub("%%d", "\3")
  local p = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
  p = p:gsub("\1", "(.+)"):gsub("\3", "(%%d+)"):gsub("\2", "[%%d%%.]+")
  return "^" .. p .. "$"
end

local built

-- Order matters: the "multiple" forms must be tried before the single ones,
-- or "[Item]x3." would be read as an item called "[Item]x3".
function P.Build()
  built = {
    self = {},
    other = {},
    currency = {},
    rep = {},
  }
  local function add(list, global, fallback, kind)
    local pat = P.ToPattern(G(global, fallback))
    if pat then list[#list + 1] = { pat, kind } end
  end
  add(built.self, "LOOT_ITEM_SELF_MULTIPLE", "You receive loot: %sx%d.", "loot")
  add(built.self, "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "You receive item: %sx%d.", "pushed")
  add(built.self, "LOOT_ITEM_CREATED_SELF_MULTIPLE", "You create: %sx%d.", "created")
  add(built.self, "LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE", "You receive bonus loot: %sx%d.", "loot")
  add(built.self, "LOOT_ITEM_SELF", "You receive loot: %s.", "loot")
  add(built.self, "LOOT_ITEM_PUSHED_SELF", "You receive item: %s.", "pushed")
  add(built.self, "LOOT_ITEM_CREATED_SELF", "You create: %s.", "created")
  add(built.self, "LOOT_ITEM_BONUS_ROLL_SELF", "You receive bonus loot: %s.", "loot")

  add(built.other, "LOOT_ITEM_MULTIPLE", "%s receives loot: %sx%d.", "loot")
  add(built.other, "LOOT_ITEM_PUSHED_MULTIPLE", "%s receives item: %sx%d.", "pushed")
  add(built.other, "LOOT_ITEM", "%s receives loot: %s.", "loot")
  add(built.other, "LOOT_ITEM_PUSHED", "%s receives item: %s.", "pushed")

  add(built.currency, "CURRENCY_GAINED_MULTIPLE_BONUS", "You receive currency: %s x%d. (Bonus Objective)", "currency")
  add(built.currency, "CURRENCY_GAINED_MULTIPLE", "You receive currency: %s x%d.", "currency")
  add(built.currency, "CURRENCY_GAINED", "You receive currency: %s.", "currency")

  add(built.rep, "FACTION_STANDING_INCREASED_ACH_BONUS", "Your %s reputation has increased by %d. (+%.1f bonus)", "rep")
  add(built.rep, "FACTION_STANDING_INCREASED_BONUS", "Your %s reputation has increased by %d. (+%.1f Refer-A-Friend bonus)", "rep")
  add(built.rep, "FACTION_STANDING_INCREASED_DOUBLE_BONUS", "Your %s reputation has increased by %d. (+%.1f bonus) (+%.1f bonus)", "rep")
  add(built.rep, "FACTION_STANDING_INCREASED", "Your %s reputation has increased by %d.", "rep")
  return built
end

local function B()
  return built or P.Build()
end

-- Returns { link=, count=, kind= } for your own loot, or nil.
function P.ParseSelfLoot(text)
  if type(text) ~= "string" then return nil end
  for _, e in ipairs(B().self) do
    local link, count = text:match(e[1])
    if link then
      return { link = link, count = tonumber(count) or 1, kind = e[2] }
    end
  end
  return nil
end

-- Returns { who=, link=, count= } for someone else's loot, or nil.
function P.ParseOtherLoot(text)
  if type(text) ~= "string" then return nil end
  for _, e in ipairs(B().other) do
    local who, link, count = text:match(e[1])
    if who and link then
      return { who = who, link = link, count = tonumber(count) or 1, kind = e[2] }
    end
  end
  return nil
end

function P.ParseCurrency(text)
  if type(text) ~= "string" then return nil end
  for _, e in ipairs(B().currency) do
    local link, count = text:match(e[1])
    if link then return { link = link, count = tonumber(count) or 1 } end
  end
  return nil
end

function P.ParseRep(text)
  if type(text) ~= "string" then return nil end
  for _, e in ipairs(B().rep) do
    local faction, amount = text:match(e[1])
    if faction and amount then return { faction = faction, amount = tonumber(amount) } end
  end
  return nil
end

-- "You loot 1 Gold, 2 Silver, 3 Copper" -> 10203 (copper)
function P.ParseMoney(text)
  if type(text) ~= "string" then return nil end
  local total, found = 0, false
  local units = {
    { G("GOLD_AMOUNT", "%d Gold"), 10000 },
    { G("SILVER_AMOUNT", "%d Silver"), 100 },
    { G("COPPER_AMOUNT", "%d Copper"), 1 },
  }
  for _, u in ipairs(units) do
    local pat = u[1]:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%d", "(%%d+)")
    local n = text:match(pat)
    if n then
      total = total + tonumber(n) * u[2]
      found = true
    end
  end
  return found and total or nil
end

-- Item and currency links

local HEX_QUALITY = {
  ["9d9d9d"] = 0, ["ffffff"] = 1, ["1eff00"] = 2, ["0070dd"] = 3,
  ["a335ee"] = 4, ["ff8000"] = 5, ["e6cc80"] = 6, ["00ccff"] = 7,
}

function P.LinkInfo(link)
  if type(link) ~= "string" then return nil end
  local info = {}
  info.itemID = tonumber(link:match("|Hitem:(%d+)"))
  info.currencyID = tonumber(link:match("|Hcurrency:(%d+)"))
  info.name = link:match("|h%[(.-)%]|h") or link:match("%[(.-)%]") or link
  local q = link:match("|cnIQ(%d)")
  if q then
    info.quality = tonumber(q)
  else
    local hex = link:match("|c%x%x(%x%x%x%x%x%x)")
    info.quality = hex and HEX_QUALITY[hex:lower()]
  end
  return info
end

-- 10203 -> "1g 2s 3c"
function P.FormatMoney(copper)
  copper = math.floor(tonumber(copper) or 0)
  local g = math.floor(copper / 10000)
  local s = math.floor(copper / 100) % 100
  local c = copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = "|cffffd100" .. g .. "g|r" end
  if s > 0 then parts[#parts + 1] = "|cffc7c7cf" .. s .. "s|r" end
  if c > 0 or #parts == 0 then parts[#parts + 1] = "|cffeda55f" .. c .. "c|r" end
  return table.concat(parts, " ")
end

return P
