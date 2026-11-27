-- Party Mail - core logic: capture whispers, read role/class/level, sort, act
local ADDON, ns = ...

local PartyMail = CreateFrame("Frame", "PartyMailCore")
ns.core = PartyMail
ns.applicants = {}      -- [key] = applicant
ns.order = {}           -- sorted array of applicants
ns.unseen = 0

------------------------------------------------------------------------
-- Small helpers
------------------------------------------------------------------------
local function isSecret(v)
    return issecretvalue and issecretvalue(v) or false
end

local function copyDefaults(src, dst)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            copyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

local function now() return GetTime and GetTime() or os.time() end
ns.now = now

local function keyFor(name)
    return name and string.lower(name) or nil
end
ns.keyFor = keyFor

local function hasNonASCII(s) return s:find("[\128-\255]") ~= nil end

-- word -> role / class lookups
local ROLE_BY_WORD, ROLE_SUBSTR = {}, {}
local CLASS_BY_WORD, CLASS_SUBSTR = {}, {}
for role, words in pairs(ns.ROLE_WORDS) do
    for _, w in ipairs(words) do
        if hasNonASCII(w) then ROLE_SUBSTR[#ROLE_SUBSTR + 1] = { w, role } end
        ROLE_BY_WORD[w] = role
    end
end
for class, words in pairs(ns.CLASS_WORDS) do
    for _, w in ipairs(words) do
        if hasNonASCII(w) then CLASS_SUBSTR[#CLASS_SUBSTR + 1] = { w, class } end
        CLASS_BY_WORD[w] = class
    end
end

local LEVEL_WORDS = { lvl = true, lv = true, level = true, l = true, lev = true, niveau = true, nivel = true, stufe = true, ["ур"] = true, ["уровень"] = true }

------------------------------------------------------------------------
-- Message parsing (pure: no game API, so it is unit-testable)
------------------------------------------------------------------------
-- Returns { roles = {ROLE=true}, class = "CLASS"|nil, level = n|nil }
function ns.ParseMessage(msg)
    local out = { roles = {} }
    if type(msg) ~= "string" or msg == "" then return out end
    local lower = string.lower(msg)

    local tokens = {}
    for tok in lower:gmatch("[^%s%p]+") do tokens[#tokens + 1] = tok end
    -- also split things like "lvl34" / "34lvl" / "l34"
    for i, tok in ipairs(tokens) do
        local a, b = tok:match("^(%a+)(%d+)$")
        if a and LEVEL_WORDS[a] then out.level = out.level or tonumber(b) end
        local c, d = tok:match("^(%d+)(%a+)$")
        if d and (LEVEL_WORDS[d] or CLASS_BY_WORD[d] or ROLE_BY_WORD[d]) then out.level = out.level or tonumber(c) end
    end

    for i, tok in ipairs(tokens) do
        local role = ROLE_BY_WORD[tok]
        if role then out.roles[role] = true end
        local class = CLASS_BY_WORD[tok]
        if class and not out.class then out.class = class end

        local n = tonumber(tok)
        if n and n >= 1 and n <= 60 and not out.level then
            local prev, nxt = tokens[i - 1], tokens[i + 1]
            if (prev and LEVEL_WORDS[prev])
                or (nxt and (LEVEL_WORDS[nxt] or CLASS_BY_WORD[nxt] or ROLE_BY_WORD[nxt]))
                or (prev and (CLASS_BY_WORD[prev] or ROLE_BY_WORD[prev])) then
                out.level = n
            end
        end
    end
    for _, p in ipairs(ROLE_SUBSTR) do
        if lower:find(p[1], 1, true) then out.roles[p[2]] = true end
    end
    if not out.class then
        for _, p in ipairs(CLASS_SUBSTR) do
            if lower:find(p[1], 1, true) then out.class = p[2]; break end
        end
    end
    if out.level and (out.level < 1 or out.level > 60) then out.level = nil end
    return out
end

-- Does a whisper look like a reply to an LFG post? (used by the optional filter)
local REPLY_WORDS = { inv = true, invite = true, invi = true, ["join"] = true, joining = true, spot = true,
    room = true, me = true, pls = true, plz = true, please = true, lf = true, lfg = true, interested = true,
    ready = true, x = true }
function ns.LooksLikeApplicant(msg)
    if type(msg) ~= "string" then return true end
    local t = msg:lower():match("^%s*(.-)%s*$")
    if t == "+" or t == "++" or t == "1" or t == "x" then return true end
    local p = ns.ParseMessage(t)
    if next(p.roles) or p.class or p.level then return true end
    for tok in t:gmatch("[^%s%p]+") do if REPLY_WORDS[tok] then return true end end
    return false
end

function ns.ApplyDefaults(db)
    copyDefaults(ns.DEFAULTS, db)
    if type(db.templates) ~= "table" or #db.templates == 0 then
        db.templates = {}
        for i, t in ipairs(ns.DEFAULT_TEMPLATES) do db.templates[i] = t end
    end
    db.recruiting = false -- always start a session idle
end

function ns.ResetSettings()
    wipe(PartyMailDB)
    ns.ApplyDefaults(PartyMailDB)
    ns.Resort()
    if ReloadUI then ReloadUI() end
end

------------------------------------------------------------------------
-- Dungeon / XP rule
------------------------------------------------------------------------
function ns.GetRange()
    local db = ns.db
    local d = ns.DUNGEONS[db.dungeon] or ns.DUNGEONS[1]
    if d.lo then return d.lo, d.hi, d.name end
    return db.customLo, db.customHi, "Custom"
end

-- "ok" | "partial" (lowest enemies give no XP) | "none" (nothing gives XP)
function ns.XPStatus(level, lo, hi, gap)
    if not level or not lo then return "unknown" end
    gap = gap or 12
    if level - hi > gap then return "none" end
    if level - lo > gap then return "partial" end
    return "ok"
end

-- "fit" | "low" | "high" | "unknown"
function ns.LevelFit(level, lo, hi)
    if not level or not lo then return "unknown" end
    if level < lo - 4 then return "low" end
    if level > hi + 3 then return "high" end
    return "fit"
end

------------------------------------------------------------------------
-- Roles
------------------------------------------------------------------------
function ns.PossibleRoles(app)
    local byClass = app.class and ns.CLASS_ROLES[app.class]
    return byClass or { TANK = true, HEALER = true, DAMAGER = true }
end

-- Decide the applicant's likely role (unless the leader picked one by hand).
function ns.ResolveRole(app)
    if app.roleLocked then return end
    local possible = ns.PossibleRoles(app)
    local stated, nStated, only = {}, 0, nil
    for r in pairs(app.statedRoles or {}) do
        if possible[r] or not app.class then stated[r] = true; nStated = nStated + 1; only = r end
    end
    if nStated == 1 then app.role = only; return end
    local candidates = nStated > 0 and stated or possible
    local nCand, onlyCand = 0, nil
    for r in pairs(candidates) do nCand = nCand + 1; onlyCand = r end
    if nCand == 1 then app.role = onlyCand; return end
    -- several options: prefer one the group still needs
    for _, r in ipairs(ns.ROLES) do
        if candidates[r] and (ns.db.need[r] or 0) > 0 then app.role = r; return end
    end
    app.role = nil
end

------------------------------------------------------------------------
-- Scoring / sorting
------------------------------------------------------------------------
function ns.Score(app)
    if app.status == "joined" or app.status == "declined" or app.status == "left" then return -1000 + (app.last or 0) / 1e9 end
    local need = ns.db.need
    local s = 0
    local lv = ns.LeaverInfo(app.name)
    if lv then s = s - 40 * math.min(lv.n, 3) end
    if app.role and (need[app.role] or 0) > 0 then
        s = s + 100
    else
        local possible = ns.PossibleRoles(app)
        local anyNeeded = false
        for r in pairs(possible) do if (need[r] or 0) > 0 then anyNeeded = true end end
        if not anyNeeded then s = s - 60 elseif not app.role then s = s + 30 end
    end
    local lo, hi = ns.GetRange()
    local fit = ns.LevelFit(app.level, lo, hi)
    if fit == "fit" then s = s + 40 elseif fit == "low" then s = s - 30 elseif fit == "high" then s = s - 10 end
    local xp = ns.XPStatus(app.level, lo, hi, ns.db.xpGap)
    if xp == "none" then s = s - 80 elseif xp == "partial" then s = s - 20 end
    if app.status == "invited" then s = s + 5 end
    return s + (app.first or 0) / 1e9 * -1 -- earlier applicants win ties
end

ns.TABS = { "all", "friends", "group", "trade", "other" }
ns.TAB_LABEL = { all = "All", friends = "Friends & Guild", group = "Groups", trade = "Trade", other = "Everyone else" }

-- Conversations for one tab. Groups sort by best applicant; everything else by most recent.
function ns.List(tab)
    local out = {}
    for _, app in pairs(ns.applicants) do
        if tab == "all" or app.category == tab then out[#out + 1] = app end
    end
    if tab == "group" then
        table.sort(out, function(a, b) return (a.score or 0) > (b.score or 0) end)
    else
        table.sort(out, function(a, b) return (a.last or 0) > (b.last or 0) end)
    end
    return out
end

function ns.Unread(tab)
    local n = 0
    for _, app in pairs(ns.applicants) do
        if (tab == "all" or app.category == tab) then n = n + (app.unread or 0) end
    end
    return n
end

function ns.MarkRead(app)
    if app and (app.unread or 0) > 0 then
        app.unread = 0
        if app.status == "new" then app.status = "seen" end
        ns.Resort()
    end
end

function ns.Resort()
    wipe(ns.order)
    local expire = (ns.db.expireMin or 20) * 60
    local t = now()
    for k, app in pairs(ns.applicants) do
        -- Only LFG applicants expire; social conversations stay for the session.
        if app.category == "group" and app.status ~= "joined" and t - (app.last or t) > expire then
            ns.applicants[k] = nil
        else
            app.score = ns.Score(app)
            ns.order[#ns.order + 1] = app
        end
    end
    table.sort(ns.order, function(a, b) return a.score > b.score end)
    ns.unseen = ns.Unread("all")
    if ns.OnChanged then ns.OnChanged() end
end

------------------------------------------------------------------------
-- Group helpers
------------------------------------------------------------------------
local function groupUnits()
    local units = { "player" }
    if IsInRaid and IsInRaid() then
        for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do units[#units + 1] = "raid" .. i end
    else
        for i = 1, 4 do units[#units + 1] = "party" .. i end
    end
    return units
end

local function groupGUIDs()
    local set = {}
    for _, u in ipairs(groupUnits()) do
        if UnitExists and UnitExists(u) then
            local g = UnitGUID(u)
            if g and not isSecret(g) then set[g] = u end
        end
    end
    return set
end
ns.GroupGUIDs = groupGUIDs

-- Worst XP offender in the current group for the chosen dungeon.
function ns.PartyXP()
    local lo, hi = ns.GetRange()
    local worst, worstName, worstLevel = "ok", nil, nil
    local rank = { ok = 0, unknown = 0, partial = 1, none = 2 }
    for _, u in ipairs(groupUnits()) do
        if UnitExists and UnitExists(u) then
            local lvl = UnitLevel(u)
            if lvl and not isSecret(lvl) and lvl > 0 then
                local st = ns.XPStatus(lvl, lo, hi, ns.db.xpGap)
                if rank[st] > rank[worst] then worst, worstName, worstLevel = st, UnitName(u), lvl end
            end
        end
    end
    return worst, worstName, worstLevel
end

------------------------------------------------------------------------
-- Capturing applicants
------------------------------------------------------------------------
local function learnFromGUID(app)
    if not app.guid or not GetPlayerInfoByGUID then return end
    local ok, locClass, engClass, locRace = pcall(GetPlayerInfoByGUID, app.guid)
    if ok and engClass and not isSecret(engClass) and engClass ~= "" then
        app.class = engClass
        app.classLocal = locClass
        app.race = locRace
    end
end

-- Trade talk: buying, selling, crafting.
local TRADE_WORDS = { wts = true, wtb = true, wtt = true, buy = true, buying = true, sell = true, selling = true,
    sold = true, price = true, gold = true, cod = true, craft = true, crafting = true, crafter = true,
    enchant = true, enchanting = true, mats = true, tip = true, ah = true, offer = true, trade = true,
    trading = true, pay = true, cost = true, cheap = true, stack = true, stacks = true, g = true, ["each"] = true }
function ns.IsTrade(text)
    if type(text) ~= "string" then return false end
    local t = text:lower()
    if t:find("how much", 1, true) or t:find("can you make", 1, true) or t:find("%d+%s*g%f[%W]") then return true end
    for tok in t:gmatch("[^%s%p]+") do if TRADE_WORDS[tok] then return true end end
    return false
end

local function isFriendGUID(guid)
    if not guid or isSecret(guid) then return false end
    return (C_FriendList and C_FriendList.IsFriend and C_FriendList.IsFriend(guid))
        or (IsGuildMember and IsGuildMember(guid)) or false
end

-- Which tab a conversation belongs in.
function ns.Classify(app, text, inGroup)
    if app.isFriend then return "friends" end
    if app.category == "group" then return "group" end
    if ns.db.recruiting and not inGroup and text then
        if (not ns.db.smartFilter or ns.LooksLikeApplicant(text)) and not ns.IsTrade(text) then return "group" end
    end
    if text and ns.IsTrade(text) then return "trade" end
    return app.category or "other"
end

local function getConversation(sender, guid)
    local key = keyFor(sender)
    local t = now()
    local app = ns.applicants[key]
    local isNew = not app
    if isNew then
        app = { name = sender, key = key, first = t, last = t, messages = {}, statedRoles = {}, status = "new", unread = 0 }
        ns.applicants[key] = app
    end
    if guid and not isSecret(guid) then app.guid = guid end
    if isFriendGUID(app.guid) then app.isFriend = true end
    return app, isNew
end

-- dir: "in" (they whispered you) or "out" (you whispered them)
function ns.AddWhisper(sender, msg, guid, dir)
    if not sender or sender == "" then return end
    dir = dir or "in"
    local app, isNew = getConversation(sender, guid)
    local t = now()
    app.last = t

    local text = msg
    if isSecret(msg) then text = nil end
    table.insert(app.messages, { t = t, text = text or "(message hidden by the game)", dir = dir })
    if #app.messages > 60 then table.remove(app.messages, 1) end

    if dir == "out" then
        app.category = app.category or (app.isFriend and "friends") or (text and ns.IsTrade(text) and "trade") or "other"
        if app.status == "new" then app.status = "seen" end
        ns.Resort()
        return app
    end

    local inGroup = app.guid and groupGUIDs()[app.guid] and true or false
    app.category = ns.Classify(app, text, inGroup)
    if app.status == "seen" then app.status = "new" end
    app.unread = (app.unread or 0) + 1
    if ns.IsViewing and ns.IsViewing(app) then app.unread = 0 end

    learnFromGUID(app)
    if text then
        local p = ns.ParseMessage(text)
        for r in pairs(p.roles) do app.statedRoles[r] = true end
        if p.level and app.levelSource ~= "game" then app.level = p.level; app.levelSource = "said" end
        if p.class and not app.class then app.class = p.class; app.classGuessed = true end
    end
    ns.ResolveRole(app)
    ns.Resort()

    if isNew then
        local needed = app.category == "group"
        if ns.db.flash and FlashClientIcon then FlashClientIcon() end
        if ns.db.sound and PlaySound then
            PlaySound((SOUNDKIT and SOUNDKIT.TELL_MESSAGE) or 3081)
        end
        if ns.OnNewApplicant then ns.OnNewApplicant(app, needed) end
    end
    return app
end

function ns.SetLevel(app, level, source)
    if not level or isSecret(level) or level <= 0 then return end
    app.level = level
    app.levelSource = source or "game"
    ns.Resort()
end

function ns.SetRole(app, role)
    app.role = role
    app.roleLocked = true
    ns.Resort()
end

function ns.Dismiss(app)
    app.status = "declined"
    ns.Resort()
end

function ns.ClearAll()
    wipe(ns.applicants)
    ns.Resort()
end

function ns.MarkAllSeen()
    for _, app in pairs(ns.applicants) do if app.status == "new" then app.status = "seen" end end
    ns.Resort()
end

------------------------------------------------------------------------
-- Actions (every one of these runs only from a click)
------------------------------------------------------------------------
local function sendChat(text, chatType, target)
    local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if fn then fn(text, chatType, nil, target) end
end

-- Send a whisper typed in Party Mail's reply box (runs on the player's Enter / Send click).
function ns.SendReply(app, text)
    if not app or not text then return end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return end
    ns.lastRepliedTo = keyFor(app.name)
    sendChat(text, "WHISPER", app.name)
    ns.MarkRead(app)
end

function ns.Invite(app)
    if C_PartyInfo and C_PartyInfo.InviteUnit then
        C_PartyInfo.InviteUnit(app.name)
    elseif InviteUnit then
        InviteUnit(app.name)
    end
    app.status = "invited"
    app.invitedAt = now()
    if ns.db.inviteReply and ns.db.templates[1] and ns.db.templates[1] ~= "" then
        ns.Reply(app, 1)
    end
    ns.Resort()
end

function ns.OpenWhisper(app)
    if ChatFrameUtil and ChatFrameUtil.SendTell then
        ChatFrameUtil.SendTell(app.name)
    elseif ChatFrame_SendTell then
        ChatFrame_SendTell(app.name)
    end
    if app.status == "new" then app.status = "seen"; ns.Resort() end
end

function ns.FillTemplate(text, app)
    local _, _, dname = ns.GetRange()
    local role = app and app.role
    local roleText = "tank or healer"
    for _, r in ipairs(ns.ROLES) do
        if (ns.db.need[r] or 0) > 0 and r ~= role then roleText = ns.ROLE_LABEL[r]:lower(); break end
    end
    text = text:gsub("{role}", roleText)
    text = text:gsub("{dungeon}", dname == "Custom" and "the dungeon" or dname)
    return text
end

function ns.Reply(app, templateIndex)
    local tpl = ns.db.templates[templateIndex]
    if not tpl or tpl == "" then return end
    local text = ns.FillTemplate(tpl, app)
    ns.lastRepliedTo = keyFor(app.name)
    sendChat(text, "WHISPER", app.name)
    if templateIndex == 2 or text:lower():find("sorry") then app.status = "declined" end
    if app.status == "new" then app.status = "seen" end
    ns.Resort()
end

-- /who lookup for level. Needs a click (hardware event) on Forever/Retail.
local pendingWho
function ns.WhoLookup(app)
    if not (C_FriendList and C_FriendList.SendWho) then return end
    pendingWho = app
    if FriendsFrame and FriendsFrame.UnregisterEvent then FriendsFrame:UnregisterEvent("WHO_LIST_UPDATE") end
    if C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(true) end
    C_FriendList.SendWho('n-"' .. app.name .. '"')
    app.whoAt = now()
end

local function onWhoResults()
    local app = pendingWho
    pendingWho = nil
    if FriendsFrame and FriendsFrame.RegisterEvent then FriendsFrame:RegisterEvent("WHO_LIST_UPDATE") end
    if C_FriendList and C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(false) end
    if not app or not C_FriendList.GetNumWhoResults then return end
    local want = keyFor(app.name)
    local wantShort = want:match("^[^%-]+")
    for i = 1, C_FriendList.GetNumWhoResults() do
        local info = C_FriendList.GetWhoInfo(i)
        if info and info.fullName then
            local got = keyFor(info.fullName)
            if got == want or got:match("^[^%-]+") == wantShort then
                if info.filename and info.filename ~= "" then app.class = info.filename; app.classGuessed = nil end
                ns.SetLevel(app, info.level, "game")
                ns.ResolveRole(app)
                ns.Resort()
                return
            end
        end
    end
    app.whoMissed = true
    ns.Resort()
end

-- Pick up levels for free when you target / mouse over an applicant.
local function learnFromUnit(unit)
    if not UnitExists or not UnitExists(unit) or not UnitIsPlayer(unit) then return end
    local g = UnitGUID(unit)
    if not g or isSecret(g) then return end
    for _, app in pairs(ns.applicants) do
        if app.guid == g then
            ns.SetLevel(app, UnitLevel(unit), "game")
            return
        end
    end
end

-- Mark invited applicants who actually joined, and count down the needs.
local function onRoster()
    local guids = groupGUIDs()
    local inGroup = (IsInGroup and IsInGroup()) or ((GetNumGroupMembers and GetNumGroupMembers() or 0) > 0)
    local t = now()
    local changed = false
    for _, app in pairs(ns.applicants) do
      if app.category == "group" then
        if app.status == "joined" and app.guid and not guids[app.guid] then
            -- They were in the group and now they're not.
            app.status = "left"
            if inGroup and not app.kicked and ns.db.trackLeavers
                and t - (app.joinedAt or t) < (ns.db.leaverMin or 15) * 60 then
                ns.RecordLeaver(app.name)
            end
        elseif app.guid and guids[app.guid] and app.status ~= "joined" then
            app.status = "joined"
            app.joinedAt = t
            local unit = guids[app.guid]
            local lvl = UnitLevel(unit)
            if lvl and not isSecret(lvl) and lvl > 0 then app.level = lvl; app.levelSource = "game" end
            if app.role and (ns.db.need[app.role] or 0) > 0 then
                ns.db.need[app.role] = ns.db.need[app.role] - 1
            end
            changed = true
        end
      end
    end
    if changed then
        local remaining = 0
        for _, r in ipairs(ns.ROLES) do remaining = remaining + (ns.db.need[r] or 0) end
        if remaining == 0 and ns.db.recruiting and ns.db.autoStop ~= false then
            ns.SetRecruiting(false)
            ns.Print("Group full - recruiting turned off. Have a good run!")
        end
    end
    ns.Resort()
end

------------------------------------------------------------------------
-- Early leavers (remembered between sessions)
------------------------------------------------------------------------
function ns.RecordLeaver(name)
    local k = keyFor(name)
    if not k then return end
    local r = ns.db.leavers[k] or { n = 0 }
    r.n = r.n + 1
    r.name = name
    r.last = time and time() or 0
    ns.db.leavers[k] = r
end

function ns.LeaverInfo(name)
    local k = keyFor(name)
    return k and ns.db.leavers and ns.db.leavers[k]
end

function ns.ClearLeavers()
    wipe(ns.db.leavers)
    ns.Resort()
    ns.Print("Early-leaver list cleared.")
end

-- If YOU remove someone, they don't count as leaving early.
local function markKicked(name)
    local app = type(name) == "string" and ns.applicants[keyFor(name)]
    if app then app.kicked = true end
end
if hooksecurefunc then
    if C_PartyInfo and C_PartyInfo.UninviteUnit then hooksecurefunc(C_PartyInfo, "UninviteUnit", markKicked) end
    if UninviteUnit then hooksecurefunc("UninviteUnit", markKicked) end
end

------------------------------------------------------------------------
-- Needs: remembered per dungeon, and one-click auto-fill
------------------------------------------------------------------------
local function onlyRole(class)
    local roles = class and ns.CLASS_ROLES[class]
    if not roles then return nil end
    local n, only = 0, nil
    for r in pairs(roles) do n = n + 1; only = r end
    return n == 1 and only or nil
end

function ns.MyRole()
    local r = ns.db.myRole
    if r and r ~= "AUTO" then return r end
    local a = UnitGroupRolesAssigned and UnitGroupRolesAssigned("player")
    if a and a ~= "NONE" and not isSecret(a) then return a end
    local _, cls = UnitClass and UnitClass("player")
    return onlyRole(cls) or "DAMAGER"
end

local function unitRole(u)
    if u == "player" then return ns.MyRole() end
    local r = UnitGroupRolesAssigned and UnitGroupRolesAssigned(u)
    if r and r ~= "NONE" and not isSecret(r) then return r end
    local g = UnitGUID(u)
    for _, app in pairs(ns.applicants) do
        if app.guid and app.guid == g and app.role then return app.role end
    end
    local _, cls = UnitClass and UnitClass(u)
    return onlyRole(cls) or "DAMAGER"
end

function ns.SaveNeeds()
    local _, _, name = ns.GetRange()
    if name == "Custom" then return end
    local t = {}
    for _, r in ipairs(ns.ROLES) do t[r] = ns.db.need[r] or 0 end
    ns.db.needsByDungeon[name] = t
end

function ns.SelectDungeon(i)
    ns.SaveNeeds()
    ns.db.dungeon = i
    local _, _, name = ns.GetRange()
    local saved = ns.db.needsByDungeon[name]
    if saved then
        for _, r in ipairs(ns.ROLES) do ns.db.need[r] = saved[r] or 0 end
    end
    ns.Resort()
end

-- Fill the open spots in a 5-player group: 1 tank, 1 healer, the rest DPS,
-- minus the roles already in your group.
function ns.AutoFillNeeds()
    local have, members = { TANK = 0, HEALER = 0, DAMAGER = 0 }, 0
    for _, u in ipairs(groupUnits()) do
        if UnitExists and UnitExists(u) then
            members = members + 1
            local r = unitRole(u)
            have[r] = (have[r] or 0) + 1
        end
    end
    local open = math.max(0, 5 - members)
    local tank = math.min(math.max(0, 1 - have.TANK), open)
    local heal = math.min(math.max(0, 1 - have.HEALER), open - tank)
    ns.db.need.TANK, ns.db.need.HEALER, ns.db.need.DAMAGER = tank, heal, math.max(0, open - tank - heal)
    ns.SaveNeeds()
    ns.Resort()
    if open == 0 then
        ns.Print("Your group is already full.")
    else
        ns.Print(("Looking for %d: %d tank, %d healer, %d DPS (counting you as %s)."):format(
            open, tank, heal, ns.db.need.DAMAGER, ns.ROLE_LABEL[ns.MyRole()]:lower()))
    end
end

------------------------------------------------------------------------
-- LFG post builder
------------------------------------------------------------------------
function ns.BuildPost()
    local lo, hi, dname = ns.GetRange()
    local parts = {}
    local total = 0
    for _, r in ipairs(ns.ROLES) do
        local n = ns.db.need[r] or 0
        if n > 0 then
            total = total + n
            parts[#parts + 1] = (n > 1 and (n .. " ") or "") .. ns.ROLE_LABEL[r]
        end
    end
    if total == 0 then return nil end
    local where = dname ~= "Custom" and (" for " .. dname) or ""
    local msg = ("LF%dM %s%s (lvl %d-%d) - whisper class & level!"):format(total, table.concat(parts, ", "), where, math.max(1, lo - 2), hi + 2)
    if ns.db.note and ns.db.note ~= "" then msg = msg .. " " .. ns.db.note end
    return msg
end

function ns.Channels()
    local list = {}
    if GetChannelList then
        local t = { GetChannelList() }
        for i = 1, #t, 3 do
            local id, name, disabled = t[i], t[i + 1], t[i + 2]
            if type(id) == "number" and name and not disabled then list[#list + 1] = { id = id, name = name } end
        end
    end
    return list
end

function ns.DefaultChannel()
    local list = ns.Channels()
    for _, want in ipairs({ "lookingforgroup", "lfg", "world", "general" }) do
        for _, c in ipairs(list) do
            if c.name:lower():find(want, 1, true) then return c.name end
        end
    end
    return list[1] and list[1].name
end

ns.postCooldown = 30
function ns.Post()
    local msg = ns.BuildPost()
    if not msg then ns.Print("Set what you need first (tank / healer / dps).") return end
    local t = now()
    if ns.lastPost and t - ns.lastPost < ns.postCooldown then
        ns.Print(("Easy - you can post again in %ds."):format(ns.postCooldown - math.floor(t - ns.lastPost)))
        return
    end
    local chanName = ns.db.channel or ns.DefaultChannel()
    local id = chanName and GetChannelName and GetChannelName(chanName)
    if not id or id == 0 then
        ns.Print("Couldn't find a chat channel to post in. Pick one with the channel button.")
        return
    end
    sendChat(msg, "CHANNEL", id)
    ns.lastPost = t
    if not ns.db.recruiting then ns.SetRecruiting(true) end
end

------------------------------------------------------------------------
-- Recruiting state
------------------------------------------------------------------------
function ns.SetRecruiting(on)
    ns.db.recruiting = on and true or false
    if ns.OnChanged then ns.OnChanged() end
end

function ns.Print(msg)
    local f = DEFAULT_CHAT_FRAME
    if f then f:AddMessage("|cff8fd3ffParty Mail:|r " .. msg) end
end

------------------------------------------------------------------------
-- Chat filter (Quiet mode): keep applicant whispers out of the chat window
------------------------------------------------------------------------
local function whisperFilter(_, event, msg, sender)
    if not (ns.db and ns.db.quiet) then return false end
    if isSecret(sender) then return false end
    return ns.applicants[keyFor(sender)] ~= nil
end

local function addFilter(event, fn)
    if ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter then
        ChatFrameUtil.AddMessageEventFilter(event, fn)
    elseif ChatFrame_AddMessageEventFilter then
        ChatFrame_AddMessageEventFilter(event, fn)
    end
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
PartyMail:RegisterEvent("ADDON_LOADED")
PartyMail:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON then return end
        PartyMailDB = PartyMailDB or {}
        ns.ApplyDefaults(PartyMailDB)
        ns.db = PartyMailDB
        self:UnregisterEvent("ADDON_LOADED")
        self:RegisterEvent("CHAT_MSG_WHISPER")
        self:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
        self:RegisterEvent("GROUP_ROSTER_UPDATE")
        self:RegisterEvent("WHO_LIST_UPDATE")
        self:RegisterEvent("PLAYER_TARGET_CHANGED")
        self:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
        addFilter("CHAT_MSG_WHISPER", whisperFilter)
        addFilter("CHAT_MSG_WHISPER_INFORM", whisperFilter)
        if ns.InitUI then ns.InitUI() end
    elseif event == "CHAT_MSG_WHISPER" then
        local msg, sender, _, _, _, flags, _, _, _, _, _, guid = ...
        if isSecret(sender) or not sender then return end
        if not ns.db.collectAll and not ns.db.recruiting then return end
        ns.AddWhisper(sender, msg, guid, "in")
    elseif event == "CHAT_MSG_WHISPER_INFORM" then
        local msg, target, _, _, _, _, _, _, _, _, _, guid = ...
        if isSecret(target) or not target then return end
        if not ns.db.collectAll and not ns.applicants[keyFor(target)] then return end
        ns.AddWhisper(target, msg, guid, "out")
    elseif event == "GROUP_ROSTER_UPDATE" then
        onRoster()
    elseif event == "WHO_LIST_UPDATE" then
        if pendingWho then onWhoResults() end
    elseif event == "PLAYER_TARGET_CHANGED" then
        learnFromUnit("target")
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        learnFromUnit("mouseover")
    end
end)

------------------------------------------------------------------------
-- Key binding (shows in Key Bindings > AddOns > Party Mail; see Bindings.xml)
------------------------------------------------------------------------
BINDING_HEADER_PARTYMAIL = "Party Mail"
BINDING_NAME_PARTYMAIL_TOGGLE = "Open / close Party Mail"
function PartyMail_Toggle() if ns.Toggle then ns.Toggle() end end

function ns.GetToggleKey()
    return GetBindingKey and GetBindingKey("PARTYMAIL_TOGGLE") or nil
end

function ns.SetToggleKey(key)
    if not SetBinding then return end
    if InCombatLockdown and InCombatLockdown() then ns.Print("You can't change key bindings in combat.") return end
    -- clear any keys already bound to Party Mail
    local old = { GetBindingKey("PARTYMAIL_TOGGLE") }
    for _, k in ipairs(old) do SetBinding(k) end
    if key then
        local prev = GetBindingAction and GetBindingAction(key)
        SetBinding(key, "PARTYMAIL_TOGGLE")
        if prev and prev ~= "" and prev ~= "PARTYMAIL_TOGGLE" then
            local name = (_G["BINDING_NAME_" .. prev]) or prev
            ns.Print(("%s now opens Party Mail (it used to do: %s). Change it back in Key Bindings if you need to."):format(key, name))
        else
            ns.Print(("%s now opens and closes Party Mail."):format(key))
        end
    else
        ns.Print("Party Mail key binding cleared.")
    end
    if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
end

------------------------------------------------------------------------
-- Slash commands
------------------------------------------------------------------------
SLASH_PARTYMAIL1 = "/partymail"
SLASH_PARTYMAIL2 = "/pmail"
SlashCmdList.PARTYMAIL = function(arg)
    arg = (arg or ""):lower():match("^%s*(.-)%s*$")
    if arg == "on" then ns.SetRecruiting(true); ns.Print("Recruiting ON - whispers will be collected.")
    elseif arg == "off" then ns.SetRecruiting(false); ns.Print("Recruiting OFF.")
    elseif arg == "clear" then ns.ClearAll()
    elseif arg == "demo" then ns.Demo()
    elseif arg:match("^demo%s*%d+$") or arg:match("^stress") then
        ns.StressDemo(tonumber(arg:match("(%d+)")) or 30)
    elseif arg:match("^scale") then
        local v = tonumber(arg:match("^scale%s+([%d%.]+)"))
        if v then
            if v > 10 then v = v / 100 end -- accept "120" as 120%
            ns.SetScale(v)
        else
            ns.Print("Usage: /pmail scale 0.8  (0.6 to 1.8, 1 = normal). Or drag the window's bottom-right corner.")
        end
    elseif arg == "button" then
        ns.db.floatButton = not ns.db.floatButton
        if ns.UpdateFloat then ns.UpdateFloat() end
    elseif arg == "minimap" then
        ns.db.minimap.hide = not ns.db.minimap.hide
        if ns.UpdateMinimap then ns.UpdateMinimap() end
    elseif arg == "help" then
        ns.Print("/pmail - open | on / off - recruiting | clear | demo - sample applicants | demo 30 - stress test | scale 0.8 - window size | minimap - show/hide minimap button | button - show/hide floating button")
    elseif arg == "" then
        if ns.Toggle then ns.Toggle() end
    else
        ns.Print(("Unknown command '%s'. Type /pmail help for the list."):format(arg))
    end
end

-- Stress test: lots of fake applicants with long names, long messages and odd text.
function ns.StressDemo(n)
    n = math.max(1, math.min(100, n or 30))
    local first = { "Thalric", "Mirabel", "Bartholomew", "Zyx", "Annaliese", "Kezzik", "Grub", "Ozzymandias",
        "Éowyn", "Sylwen", "Q", "Throkkagar", "Mistyfeather", "Lo", "Vandersnatch", "Ælfric" }
    local last = { "Ashvale", "Dawnsong", "Thunderbranchington-Smythe", "Moss", "Gearspark", "Tallowfoot",
        "Bloodmane", "Silverwhisperwind", "O", "Stormcrow", "Ironhide", "von Grimsby" }
    local msgs = {
        "inv", "+", "x", "inv prot warr 22", "holy pala lvl 21 can heal",
        "hi! I am a level 24 restoration druid and I can also tank in bear form if your tank leaves, I have done this dungeon a bunch of times and know every pull, invite please :)",
        "dps lock 19", "LF group? healer here 23", "хилер 25 инвайт пожалуйста", "heiler stufe 30 bitte einladen",
        "can i join? ready now", "40 rogue can carry lol", "!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!",
        "WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW", "tank 21 geared, will lead", "me pls",
    }
    local classes = { "WARRIOR", "PALADIN", "DRUID", "PRIEST", "SHAMAN", "MAGE", "ROGUE", "HUNTER", "WARLOCK", false }
    local was, snd, fl, ao, sf = ns.db.recruiting, ns.db.sound, ns.db.flash, ns.db.autoOpen, ns.db.smartFilter
    ns.db.recruiting, ns.db.sound, ns.db.flash, ns.db.autoOpen, ns.db.smartFilter = true, false, false, false, true
    local made = 0
    for i = 1, n do
        local name = first[(i - 1) % #first + 1] .. " " .. last[math.floor((i - 1) / #first) % #last + 1]
        local app = ns.AddWhisper(name, msgs[(i * 5 - 1) % #msgs + 1], nil)
        if app then
            local c = classes[(i * 3 - 1) % #classes + 1]
            if c then app.class = c; app.classGuessed = nil end
            if i % 4 == 0 then ns.AddWhisper(name, msgs[(i * 3) % #msgs + 1], nil) end -- some send two
            if i % 6 == 0 then app.isFriend, app.category = true, "friends" end
            if i % 7 == 0 then app.category = "trade"; ns.AddWhisper(name, "WTS [Linen Cloth] x40, 2g each or 70g for all", nil) end
            if i % 5 == 0 then ns.AddWhisper(name, "sure, sounds good - see you there!", nil, "out") end
            ns.ResolveRole(app)
            made = made + 1
        end
    end
    ns.db.recruiting, ns.db.sound, ns.db.flash, ns.db.autoOpen, ns.db.smartFilter = was, snd, fl, ao, sf
    ns.Resort()
    if ns.Show then ns.Show() end
    ns.Print(("Stress test: added %d fake conversations across the tabs. Scroll the list with your mouse wheel. Use Clear to remove them."):format(made))
end

-- Sample data so new users (and screenshots) can see how it works.
function ns.Demo()
    local was, snd, fl, ao = ns.db.recruiting, ns.db.sound, ns.db.flash, ns.db.autoOpen
    ns.db.recruiting, ns.db.sound, ns.db.flash, ns.db.autoOpen = true, false, false, false
    -- LFG replies (Groups tab)
    local samples = {
        { "Thalric Ashvale", "inv prot warr 22", "WARRIOR" },
        { "Mirabel Dawnsong", "hi! holy pala lvl 21 can heal", "PALADIN" },
        { "Kezzik Gearspark", "inv", nil },
        { "Orsk Bloodmane", "40 rogue can carry lol", "ROGUE" },
        { "Sylwen Mossbrook", "resto druid 20 here, can also bear tank", "DRUID" },
        { "Grub Tallowfoot", "dps lock 19", "WARLOCK" },
    }
    for _, s in ipairs(samples) do
        local app = ns.AddWhisper(s[1], s[2], nil, "in")
        if app and s[3] then app.class = s[3]; app.classGuessed = nil; ns.ResolveRole(app) end
    end
    ns.db.recruiting = false
    -- A friend (Friends & Guild tab), with a little back-and-forth
    local friend = ns.AddWhisper("Bramble Stoutbrew", "yo! you still running deadmines tonight?", nil, "in")
    if friend then
        friend.isFriend, friend.category, friend.class = true, "friends", "HUNTER"
        ns.AddWhisper("Bramble Stoutbrew", "yeah after dinner, want in?", nil, "out")
        ns.AddWhisper("Bramble Stoutbrew", "absolutely, ping me when you're on", nil, "in")
        friend.category = "friends"
    end
    -- Trade
    local tr = ns.AddWhisper("Copperpot Fizzwick", "WTS [Copper Bar] x20, 5g each or 90g for the lot", nil, "in")
    if tr then tr.class = "MAGE" end
    -- Everyone else
    local other = ns.AddWhisper("Elandra Moonwhisper", "hey! love your transmog, where did you get that hat?", nil, "in")
    if other then other.class = "PRIEST" end
    ns.db.recruiting, ns.db.sound, ns.db.flash, ns.db.autoOpen = was, snd, fl, ao
    ns.Resort()
    if ns.Show then ns.Show() end
    ns.Print("Added sample conversations in every tab. Use Clear to remove them.")
end
