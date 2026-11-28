local ADDON = "PartyMail"
local ns = {}
local dir = ADDON_DIR
for _, f in ipairs({ "Data.lua", "Core.lua", "UI.lua" }) do
  local chunk, err = loadfile(dir .. "/" .. f)
  assert(chunk, err)
  chunk(ADDON, ns)
end
local core = ns.core
local function fire(ev, ...) core._scripts.OnEvent(core, ev, ...) end
local fails, passes = 0, 0
local function check(cond, msg) if cond then passes = passes + 1 else fails = fails + 1; print("FAIL: " .. msg) end end
local function roles(t) local o = {} for _, r in ipairs({"TANK","HEALER","DAMAGER"}) do if t[r] then o[#o+1] = r end end return table.concat(o, ",") end

-- Parser
local cases = {
  { "inv prot warr 22", "TANK", "WARRIOR", 22 },
  { "hi! holy pala lvl 21 can heal", "HEALER", "PALADIN", 21 },
  { "inv", "", nil, nil },
  { "34 rogue can carry lol", "", "ROGUE", 34 },
  { "resto druid 20 here, can also bear tank", "TANK,HEALER", "DRUID", 20 },
  { "dps lock 19", "DAMAGER", "WARLOCK", 19 },
  { "LVL34 mage", "", "MAGE", 34 },
  { "hey can i join? 2 more quests then ready", "", nil, nil },
  { "хилер жрец 25", "HEALER", "PRIEST", 25 },
  { "heiler schamane stufe 30", "HEALER", "SHAMAN", 30 },
  { "lf1m", "", nil, nil },
}
for _, c in ipairs(cases) do
  local p = ns.ParseMessage(c[1])
  check(roles(p.roles) == c[2], ("roles for %q: got %s want %s"):format(c[1], roles(p.roles), c[2]))
  check(p.class == c[3], ("class for %q: got %s want %s"):format(c[1], tostring(p.class), tostring(c[3])))
  check(p.level == c[4], ("level for %q: got %s want %s"):format(c[1], tostring(p.level), tostring(c[4])))
end

-- XP rule
check(ns.XPStatus(40, 20, 26, 12) == "none", "xp none")
check(ns.XPStatus(35, 20, 26, 12) == "partial", "xp partial")
check(ns.XPStatus(32, 20, 26, 12) == "ok", "xp ok at exactly 12 above lo")
check(ns.XPStatus(nil, 20, 26, 12) == "unknown", "xp unknown")

-- Load
fire("ADDON_LOADED", "PartyMail")
check(ns.db ~= nil and #ns.db.templates == 4, "db initialised with templates")
check(filters and filters.CHAT_MSG_WHISPER, "chat filter registered")

-- Whispers ignored while not recruiting
fire("CHAT_MSG_WHISPER", "inv", "Random Guy", "", "", "", "", 0, 0, "", 0, 1, "Player-1-X")
check(ns.applicants["random guy"] and ns.applicants["random guy"].category == "other", "not recruiting: goes to Everyone else")

ns.db.dungeon = 5 -- Shadowfang Keep 20-26
ns.db.need = { TANK = 1, HEALER = 1, DAMAGER = 1 }
ns.SetRecruiting(true)
fire("CHAT_MSG_WHISPER", "40 rogue lol", "Orsk Bloodmane", "", "", "", "", 0, 0, "", 0, 1, "Player-1-C")
check(PartyMailFrame and PartyMailFrame:IsShown(), "auto-opened on first applicant")
fire("CHAT_MSG_WHISPER", "inv", "Thalric Ashvale", "", "", "", "", 0, 0, "", 0, 2, "Player-1-A") -- warrior via GUID
advance(3)
fire("CHAT_MSG_WHISPER", "can heal, 23", "Mirabel Dawnsong", "", "", "", "", 0, 0, "", 0, 3, "Player-1-B") -- priest via GUID
fire("CHAT_MSG_WHISPER", "gm hi", "Gm Person", "", "", "", "GM", 0, 0, "", 0, 4, "Player-1-G")
check(#ns.List("group") == 3 and #ns.order == 5, "three in Groups, five conversations total, got " .. #ns.List("group") .. "/" .. #ns.order)
local a = ns.applicants["thalric ashvale"]
check(a.class == "WARRIOR", "class from GUID")
local m = ns.applicants["mirabel dawnsong"]
check(m.role == "HEALER" and m.level == 23, "priest healer lvl 23")
local gl = ns.List("group"); check(gl[3].name == "Orsk Bloodmane", "XP-killer rogue sorted last in Groups, got " .. gl[3].name)
check(ns.unseen == ns.Unread("group") + ns.Unread("other") + ns.Unread("trade") + ns.Unread("friends") and ns.Unread("group") >= 2, "unread counts add up: group " .. ns.Unread("group") .. " total " .. ns.unseen)
-- second whisper from same person merges
fire("CHAT_MSG_WHISPER", "prot spec btw, lvl 24", "Thalric Ashvale", "", "", "", "", 0, 0, "", 0, 5, "Player-1-A")
check(#ns.List("group") == 3 and #a.messages == 2 and a.role == "TANK" and a.level == 24, "merged second whisper")

-- quiet filter
ns.db.quiet = true
check(filters.CHAT_MSG_WHISPER(nil, "CHAT_MSG_WHISPER", "x", "Thalric Ashvale") == true, "quiet hides applicant whisper")
check(filters.CHAT_MSG_WHISPER(nil, "CHAT_MSG_WHISPER", "x", "Friend Bob") == false, "quiet keeps others")

-- actions
ns.Invite(a); check(sent[#sent] == "INVITE Thalric Ashvale" and a.status == "invited", "invite")
ns.Reply(m, 3); check(sent[#sent]:find("WHISPER:Mirabel Dawnsong:What class") ~= nil, "reply template")
ns.Reply(ns.applicants["orsk bloodmane"], 2); check(ns.applicants["orsk bloodmane"].status == "declined", "decline template marks declined")
ns.WhoLookup(m); check(sent[#sent] == 'WHO n-"Mirabel Dawnsong"', "who sent")
whoResults = { { fullName = "Mirabel Dawnsong", level = 25, filename = "PRIEST" } }
fire("WHO_LIST_UPDATE"); check(m.level == 25 and m.levelSource == "game", "who result sets level")

-- post
local post = ns.BuildPost(); print("post: " .. post)
check(post:find("LF3M Tank, Healer, DPS for Shadowfang Keep") ~= nil, "post text")
ns.Post(); check(sent[#sent]:find("^CHANNEL:4:LF3M") ~= nil, "posted to LookingForGroup channel 4: " .. sent[#sent])
local n = #sent; ns.Post(); check(#sent == n, "post cooldown")

-- joining decrements needs
party.party1 = { guid = "Player-1-A", level = 24, name = "Thalric Ashvale" }
fire("GROUP_ROSTER_UPDATE")
check(a.status == "joined" and ns.db.need.TANK == 0, "joined + tank need decremented")
party.party2 = { guid = "Player-1-B", level = 25, name = "Mirabel Dawnsong" }
fire("GROUP_ROSTER_UPDATE")
check(ns.db.need.HEALER == 0 and ns.db.recruiting == true, "healer joined, still need dps")
-- party XP
party.party3 = { guid = "Player-1-Z", level = 40, name = "Big Friend" }
local st, who = ns.PartyXP(); check(st == "none" and who == "Big Friend", "party xp warns about lvl 40")
-- whispers from group members are ignored
fire("CHAT_MSG_WHISPER", "omw", "Big Friend", "", "", "", "", 0, 0, "", 0, 9, "Player-1-Z")
check(ns.applicants["big friend"] and ns.applicants["big friend"].category ~= "group", "group member whisper is not an applicant")

-- UI exercise: refresh, options, popups, demo, slash
ns.Refresh()
SlashCmdList.PARTYMAIL("help"); SlashCmdList.PARTYMAIL("clear"); check(#ns.order == 0, "clear")
SlashCmdList.PARTYMAIL("demo"); check(#ns.List("group") == 6 and #ns.order == 9 and #ns.List("friends") == 1 and #ns.List("trade") == 1 and #ns.List("other") == 1, "demo fills every tab")
SlashCmdList.PARTYMAIL(""); SlashCmdList.PARTYMAIL(""); -- toggle hide/show
-- click every button script we can find
local clicked = 0
local function walk(o, seen)
  if type(o) ~= "table" or seen[o] then return end; seen[o] = true
  if o._scripts and o._scripts.OnClick then pcall(o._scripts.OnClick, o, "LeftButton"); clicked = clicked + 1 end
  for k, v in pairs(o) do if type(v) == "table" then walk(v, seen) end end
end
SlashCmdList.PARTYMAIL("scale 1.3"); check(ns.db.scale == 1.3 and PartyMailFrame:GetScale() == 1.3, "scale command")
SlashCmdList.PARTYMAIL("scale 500"); check(ns.db.scale == 1.8, "scale clamps high")
ns.SetScale(0.1); check(ns.db.scale == 0.6, "scale clamps low")
ns.ToggleOptions(); check(PartyMailOptionsFrame and PartyMailOptionsFrame:IsShown(), "options window opens")
ns.ToggleOptions(); check(not PartyMailOptionsFrame:IsShown(), "options window closes")
-- new filters
check(ns.LooksLikeApplicant("inv pls") and ns.LooksLikeApplicant("+") and ns.LooksLikeApplicant("holy pala 21"), "looks like applicant")
check(not ns.LooksLikeApplicant("hey are you coming to the guild event tonight?"), "chatter is not an applicant")
ns.db.smartFilter = true; ns.db.recruiting = true
fire("CHAT_MSG_WHISPER", "hey wanna trade some cloth", "Chatty Person", "", "", "", "", 0, 0, "", 0, 20, "Player-1-Q")
check(ns.applicants["chatty person"].category == "trade", "trade chatter goes to Trade")
fire("CHAT_MSG_WHISPER", "+", "Plus Person", "", "", "", "", 0, 0, "", 0, 21, "Player-1-P")
check(ns.applicants["plus person"] ~= nil, "smart filter keeps +")
ns.db.smartFilter = false
C_FriendList.IsFriend = function(g) return g == "Player-1-F" end
fire("CHAT_MSG_WHISPER", "inv", "My Friend", "", "", "", "", 0, 0, "", 0, 22, "Player-1-F")
check(ns.applicants["my friend"].category == "friends", "friends go to Friends & Guild")
ns.ToggleOptions(); ns.db.advancedOpen = true; PartyMailOptionsFrame:Hide(); PartyMailOptionsFrame:Show()
ns.ResetWindows(); check(ns.db.scale == 1 and ns.db.optScale == 1, "reset windows")
-- per-dungeon needs + auto fill
ns.SelectDungeon(5); ns.db.need.TANK, ns.db.need.HEALER, ns.db.need.DAMAGER = 0, 1, 2; ns.SaveNeeds()
ns.SelectDungeon(3); ns.db.need.TANK, ns.db.need.HEALER, ns.db.need.DAMAGER = 1, 0, 0; ns.SaveNeeds()
ns.SelectDungeon(5); check(ns.db.need.HEALER == 1 and ns.db.need.DAMAGER == 2 and ns.db.need.TANK == 0, "needs remembered per dungeon")
for k in pairs(party) do party[k] = nil end
ns.db.myRole = "TANK"; ns.AutoFillNeeds()
check(ns.db.need.TANK == 0 and ns.db.need.HEALER == 1 and ns.db.need.DAMAGER == 3, "auto fill solo as tank: 0/1/3")
ns.db.myRole = "AUTO"; ns.AutoFillNeeds()
check(ns.db.need.TANK == 1 and ns.db.need.HEALER == 1 and ns.db.need.DAMAGER == 2, "auto fill solo warrior(auto=dps): 1/1/2")
-- invite + reply
ns.db.inviteReply = true; ns.db.recruiting = true
fire("CHAT_MSG_WHISPER", "inv healer 22", "Heal Buddy", "", "", "", "", 0, 0, "", 0, 30, "Player-1-H")
local hb = ns.applicants["heal buddy"]; local before = #sent
ns.Invite(hb); check(sent[before+1] == "INVITE Heal Buddy" and sent[before+2]:find("WHISPER:Heal Buddy:Inviting") ~= nil, "invite sends reply")
ns.db.inviteReply = false
-- leaver: joins then leaves quickly
party.party1 = { guid = "Player-1-H", level = 22, name = "Heal Buddy" }; party.party2 = { guid = "Player-1-Y", level = 22, name = "Other" }
fire("GROUP_ROSTER_UPDATE"); check(hb.status == "joined", "heal buddy joined")
party.party1 = nil; advance(60); fire("GROUP_ROSTER_UPDATE")
check(hb.status == "left" and ns.LeaverInfo("Heal Buddy") and ns.LeaverInfo("Heal Buddy").n == 1, "early leaver recorded")
-- kicked person not recorded
fire("CHAT_MSG_WHISPER", "inv dps 22", "Kick Me", "", "", "", "", 0, 0, "", 0, 31, "Player-1-K")
party.party1 = { guid = "Player-1-K", level = 22, name = "Kick Me" }; fire("GROUP_ROSTER_UPDATE")
C_PartyInfo.UninviteUnit("Kick Me"); party.party1 = nil; fire("GROUP_ROSTER_UPDATE")
check(ns.LeaverInfo("Kick Me") == nil, "kicked player not a leaver")
ns.ClearLeavers(); check(ns.LeaverInfo("Heal Buddy") == nil, "clear leavers")
party.party2 = nil
-- options scroll: open everything on a short screen
ns.db.generalOpen = true; ns.db.advancedOpen = true; PartyMailOptionsFrame.layout()
check(PartyMailOptionsFrame:GetHeight() <= 660, "options capped to screen: " .. PartyMailOptionsFrame:GetHeight())
ns.db.generalOpen = false; ns.db.advancedOpen = false; PartyMailOptionsFrame.layout()
check(PartyMailOptionsFrame:GetHeight() < 200, "both collapsed is small: " .. PartyMailOptionsFrame:GetHeight())
-- social inbox
ns.ClearAll()
fire("CHAT_MSG_WHISPER", "WTS 20 copper bars 5g each", "Trader Joe", "", "", "", "", 0, 0, "", 0, 40, "Player-1-T")
check(ns.applicants["trader joe"].category == "trade", "WTS goes to Trade")
fire("CHAT_MSG_WHISPER_INFORM", "how much for all?", "Trader Joe", "", "", "", "", 0, 0, "", 0, 41, "Player-1-T")
local tj = ns.applicants["trader joe"]
check(#tj.messages == 2 and tj.messages[2].dir == "out", "outgoing whisper recorded in the conversation")
fire("CHAT_MSG_WHISPER_INFORM", "hey there", "New Person", "", "", "", "", 0, 0, "", 0, 42, "Player-1-N")
check(ns.applicants["new person"] and ns.applicants["new person"].category == "other" and (ns.applicants["new person"].unread or 0) == 0, "whispering someone first starts a conversation")
local before = #sent; ns.SendReply(tj, "  deal!  "); check(sent[before+1] == "WHISPER:Trader Joe:deal!", "reply box sends a trimmed whisper: " .. tostring(sent[before+1]))
ns.SendReply(tj, "   "); check(#sent == before + 1, "empty reply not sent")
ns.SetTab("trade"); ns.Show(); check(ns.Unread("trade") == 0, "viewing a tab marks the open conversation read")
ns.SetTab("all")
check(ns.IsTrade("can you make me a bracer?") and ns.IsTrade("50g?") and not ns.IsTrade("hello friend"), "trade detection")
-- key binding + floating button
ns.SetToggleKey("P"); check(bindings.P == "PARTYMAIL_TOGGLE" and ns.GetToggleKey() == "P" and savedBindings, "P bound to Party Mail")
ns.SetToggleKey("SHIFT-M"); check(bindings.P == nil and bindings["SHIFT-M"] == "PARTYMAIL_TOGGLE", "rebinding clears the old key")
ns.SetToggleKey(nil); check(ns.GetToggleKey() == nil, "binding cleared")
check(type(PartyMail_Toggle) == "function" and BINDING_NAME_PARTYMAIL_TOGGLE ~= nil, "binding globals exist")
SlashCmdList.PARTYMAIL("button"); check(ns.db.floatButton == true and PartyMailFloatButton and PartyMailFloatButton:IsShown(), "floating button on")
SlashCmdList.PARTYMAIL("button"); check(not PartyMailFloatButton:IsShown(), "floating button off")
-- unread badges + opacity
ns.ClearAll(); ns.db.recruiting = false
PartyMailFrame:Hide()
fire("CHAT_MSG_WHISPER", "hey", "Badge Test", "", "", "", "", 0, 0, "", 0, 70, "Player-1-BT")
fire("CHAT_MSG_WHISPER", "you there?", "Badge Test", "", "", "", "", 0, 0, "", 0, 71, "Player-1-BT")
check(PartyMailMinimapButton.unread:IsShown() and PartyMailMinimapButton.unread.text._text == "2", "minimap badge shows 2 unread")
for i = 1, 11 do fire("CHAT_MSG_WHISPER", "hi " .. i, "Person " .. i, "", "", "", "", 0, 0, "", 0, 80 + i, "Player-1-X" .. i) end
check(PartyMailMinimapButton.unread.text._text == "9+", "badge caps at 9+")
ns.db.opacity = 0.5; ns.ApplyOpacity(); ns.db.opacity = 1; ns.ApplyOpacity()
check(true, "opacity applies without errors")
-- 1.0.1: counts agree right after opening
ns.ClearAll(); ns.db.recruiting = false; PartyMailFrame:Hide()
fire("CHAT_MSG_WHISPER", "one", "Count A", "", "", "", "", 0, 0, "", 0, 200, "Player-1-CA")
fire("CHAT_MSG_WHISPER", "two", "Count B", "", "", "", "", 0, 0, "", 0, 201, "Player-1-CB")
ns.SetTab("all"); ns.Show()
check(ns.unseen == 1 and PartyMailFrame.tabs.all._text:find("1") and not PartyMailFrame.tabs.all._text:find("2") and PartyMailFrame.unread.text._text == "1", "tab count and badge agree after opening: " .. PartyMailFrame.tabs.all._text .. " / " .. PartyMailFrame.unread.text._text)
-- expiry
fire("CHAT_MSG_WHISPER", "hey whats up", "Old Pal", "", "", "", "", 0, 0, "", 0, 99, "Player-1-OP"); advance(60 * 30); ns.Resort(); check(#ns.List("group") == 0, "LFG applicants expire after silence"); check(#ns.order > 0, "social conversations stay")
print(("\n%d passed, %d failed"):format(passes, fails))
