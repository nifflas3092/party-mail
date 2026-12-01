"""Loot Pop tests, through a mock WoW API.  Run: python3 tests/run_tests.py"""

import os
import sys

from lupa import lua51

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = os.path.join(ROOT, "LootPop")
passed = failed = 0


def check(name, cond, detail=""):
    global passed, failed
    if cond:
        passed += 1
    else:
        failed += 1
        print("FAIL:", name, detail)


def read(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


lua = lua51.LuaRuntime(unpack_returned_tuples=True)
lua.execute(read(os.path.join(ROOT, "tests", "mock.lua")))
toc = read(os.path.join(ADDON, "LootPop.toc"))
files = [l.strip() for l in toc.splitlines() if l.strip() and not l.startswith("#")]
check("toc lists 3 files", files == ["Patterns.lua", "LootPop.lua", "Options.lua"], files)
check("toc interface", "## Interface: 16001" in toc and "## Author: Khabana Games" in toc and "## Version: 0.1.1" in toc)
for name in files:
    lua.execute(read(os.path.join(ADDON, name)))
G = lua.globals()
P = G.LootPopPatterns

# ------------------------------------------------------------ patterns

def tup(t):
    return None if t is None else dict(t.items())

link = "|cffa335ee|Hitem:12784::::::::60:::::|h[Arcanite Reaper]|h|r"
check("self loot", tup(P.ParseSelfLoot(f"You receive loot: {link}.")) == {"link": link, "count": 1, "kind": "loot"})
check("self loot multiple", tup(P.ParseSelfLoot(f"You receive loot: {link}x3.")) == {"link": link, "count": 3, "kind": "loot"})
check("pushed", tup(P.ParseSelfLoot(f"You receive item: {link}.")) == {"link": link, "count": 1, "kind": "pushed"})
check("pushed multiple", tup(P.ParseSelfLoot(f"You receive item: {link}x20.")) == {"link": link, "count": 20, "kind": "pushed"})
check("created multiple", tup(P.ParseSelfLoot(f"You create: {link}x5.")) == {"link": link, "count": 5, "kind": "created"})
check("not self", P.ParseSelfLoot(f"Bob receives loot: {link}.") is None)
check("other loot", tup(P.ParseOtherLoot(f"Bob-Realm receives loot: {link}x2.")) == {"who": "Bob-Realm", "link": link, "count": 2, "kind": "loot"})
check("other single", tup(P.ParseOtherLoot(f"Bob receives loot: {link}."))["count"] == 1)
check("junk text", P.ParseSelfLoot("Hello there") is None and P.ParseSelfLoot(None) is None)
cur = "|cffffffff|Hcurrency:1|h[Honor Points]|h|r"
check("currency multiple", tup(P.ParseCurrency(f"You receive currency: {cur} x15.")) == {"link": cur, "count": 15})
check("currency single", tup(P.ParseCurrency(f"You receive currency: {cur}.")) == {"link": cur, "count": 1})
check("rep", tup(P.ParseRep("Your Stormwind reputation has increased by 250.")) == {"faction": "Stormwind", "amount": 250})
check("rep bonus", tup(P.ParseRep("Your Darnassus reputation has increased by 300. (+30.0 bonus)")) == {"faction": "Darnassus", "amount": 300})
check("money all", P.ParseMoney("You loot 1 Gold, 2 Silver, 3 Copper") == 10203)
check("money copper only", P.ParseMoney("You loot 47 Copper") == 47)
check("money share", P.ParseMoney("Your share of the loot is 5 Silver, 1 Copper.") == 501)
check("money none", P.ParseMoney("nothing here") is None)
check("format money", P.FormatMoney(10203) == "|cffffd1001g|r |cffc7c7cf2s|r |cffeda55f3c|r")
check("format 0", P.FormatMoney(0) == "|cffeda55f0c|r")
info = tup(P.LinkInfo(link))
check("link info hex", info["itemID"] == 12784 and info["name"] == "Arcanite Reaper" and info["quality"] == 4, info)
info = tup(P.LinkInfo("|cnIQ3:|Hitem:1482::|h[Shadowfang]|h|r"))
check("link info modern colour", info["quality"] == 3 and info["itemID"] == 1482, info)
check("positional format", P.ToPattern("%1$s receives loot: %2$s.") == "^(.+) receives loot: (.+)%.$", P.ToPattern("%1$s receives loot: %2$s."))
check("special chars escaped", P.ToPattern("Loot (%s) [x%d]") == "^Loot %((.+)%) %[x(%d+)%]$", P.ToPattern("Loot (%s) [x%d]"))

# --------------------------------------------------------------- addon

G.fire("ADDON_LOADED", "LootPop")
LP = G.LootPop
db = G.LootPopDB
check("db defaults", db.enabled and db.minQuality == 1 and db.maxToasts == 5 and db.duration == 5)
check("slash", G.SLASH_LOOTPOP1 == "/lootpop" and G.SlashCmdList.LOOTPOP is not None)
for ev in ("CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "CHAT_MSG_CURRENCY", "CHAT_MSG_COMBAT_FACTION_CHANGE",
           "PLAYER_LEVEL_UP", "BAG_UPDATE_DELAYED", "PLAYER_MONEY", "PLAYER_ENTERING_WORLD"):
    check("registered " + ev, G.registered[ev] is not None)
G.fire("PLAYER_ENTERING_WORLD")


def clear():
    for _ in range(100):
        G.tick(1)
    G.clock = G.clock + 100


grey = "|cff9d9d9d|Hitem:3300::|h[Rabbit's Foot]|h|r"
white = "|cffffffff|Hitem:2589::|h[Linen Cloth]|h|r"
G.fire("CHAT_MSG_LOOT", f"You receive loot: {grey}.")
check("grey hidden by default", G.activeCount() == 0)
G.fire("CHAT_MSG_LOOT", f"You receive loot: {white}x4.")
t = G.toast(1)
check("white shown", G.activeCount() == 1 and t.data.title == "Linen Cloth" and t.data.count == 4)
check("count on icon", t.count.text == 4)
check("icon from item id", t.data.icon == 102589)
G.tick(1)
G.fire("CHAT_MSG_LOOT", f"You receive loot: {white}x2.")
check("same item merged", G.activeCount() == 1 and G.toast(1).data.count == 6)
G.tick(10)  # past mergeSeconds and life
check("toast gone after duration", G.activeCount() == 0)
G.fire("CHAT_MSG_LOOT", f"You receive loot: {white}.")
check("new toast after expiry", G.activeCount() == 1 and G.toast(1).data.count == 1)
clear()

before = len(list(G.sounds.values()))
G.fire("CHAT_MSG_LOOT", f"You receive loot: {link}.")
t = G.toast(1)
check("epic glow", t.glowOn is True and t.data.quality == 4)
check("epic sound", len(list(G.sounds.values())) == before + 1 and G.sounds[before + 1] == 31578)
db.sound = False
G.fire("CHAT_MSG_LOOT", "You receive loot: |cffff8000|Hitem:19019::|h[Thunderfury]|h|r.")
check("sound off", len(list(G.sounds.values())) == before + 1)
db.sound = True
clear()

# stacking and max
for i in range(8):
    G.fire("CHAT_MSG_LOOT", f"You receive loot: |cffffffff|Hitem:{4000 + i}::|h[Thing {i}]|h|r.")
check("max 5 toasts", G.activeCount() == 5)
check("newest first", G.toast(1).data.title == "Thing 7" and G.toast(5).data.title == "Thing 3")
p1, p2 = G.toast(1).point, G.toast(2).point
check("grow up layout", p1[1] == "BOTTOMRIGHT" and p2[5] == p1[5] + 53, (list(p1.values()), list(p2.values())))
db.growUp = False
LP.Layout()
check("grow down layout", G.toast(2).point[1] == "TOPRIGHT" and G.toast(2).point[5] == -53)
db.growUp = True
clear()

# hover pauses, click dismisses, shift-click links
G.fire("CHAT_MSG_LOOT", f"You receive loot: {link}.")
t = G.toast(1)
t._scripts.OnEnter(t)
G.tick(30)
check("hover pauses", G.activeCount() == 1, [G.toast(i).data.title for i in range(1, G.activeCount()+1)])
t._scripts.OnLeave(t)
G.shift = True
t._scripts.OnClick(t, "LeftButton")
check("shift-click inserts link", G.inserted[1] == link and G.activeCount() == 1)
check("never sends chat", len(list(G.sent.values())) == 0)
G.shift = False
t._scripts.OnClick(t, "RightButton")
G.tick(0.7)
check("click dismisses", G.activeCount() == 0)
clear()

# group epics
G.fire("CHAT_MSG_LOOT", f"Bob-Realm receives loot: {link}.")
check("group epic shown", G.activeCount() == 1 and G.toast(1).data.sub == "Bob looted")
G.fire("CHAT_MSG_LOOT", f"Bob-Realm receives loot: {white}.")
check("group common ignored", G.activeCount() == 1)
clear()
db.groupEpics = False
G.fire("CHAT_MSG_LOOT", f"Bob receives loot: {link}.")
check("group epics off", G.activeCount() == 0)
db.groupEpics = True

# quality threshold
db.minQuality = 4
G.fire("CHAT_MSG_LOOT", f"You receive loot: |cff0070dd|Hitem:1482::|h[Shadowfang]|h|r.")
check("below threshold hidden", G.activeCount() == 0)
db.minQuality = 0
G.fire("CHAT_MSG_LOOT", f"You receive loot: {grey}.")
check("grey shown at Poor", G.activeCount() == 1)
db.minQuality = 1
clear()

# money
G.fire("CHAT_MSG_MONEY", "You loot 2 Silver, 5 Copper")
check("money toast", G.activeCount() == 1 and G.toast(1).data.count == 205)
G.fire("CHAT_MSG_MONEY", "You loot 1 Gold")
check("money merged", G.activeCount() == 1 and G.toast(1).data.count == 10205 and "1g" in G.toast(1).data.title)
clear()
# secret money: use the money change instead
stext = "secret money"
G.secret[stext] = True
G.fire("CHAT_MSG_MONEY", stext)
G.money = G.money + 777
G.fire("PLAYER_MONEY")
check("secret money uses delta", G.activeCount() == 1 and G.toast(1).data.count == 777)
clear()
G.money = G.money + 50000
G.fire("PLAYER_MONEY")
check("vendor money ignored", G.activeCount() == 0)

# currency, rep, level
G.fire("CHAT_MSG_CURRENCY", f"You receive currency: {cur} x15.")
check("currency toast", G.activeCount() == 1 and G.toast(1).data.count == 15 and G.toast(1).data.title == "Honor Points")
clear()
G.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Your Stormwind reputation has increased by 250.")
G.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Your Stormwind reputation has increased by 25.")
check("rep merged", G.activeCount() == 1 and G.toast(1).data.sub == "+275 reputation")
clear()
G.fire("PLAYER_LEVEL_UP", 23)
check("level toast", G.activeCount() == 1 and G.toast(1).data.title == "Level 23!")
clear()
db.rep = False
G.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", "Your Stormwind reputation has increased by 250.")
check("rep off", G.activeCount() == 0)
db.rep = True

# secret loot: fall back to comparing bags
G.bags[1] = lua.table_from({"itemID": 2589, "stackCount": 3})
G.fire("BAG_UPDATE_DELAYED")  # baseline
check("bag change without loot message shows nothing", G.activeCount() == 0)
sl = "secret loot"
G.secret[sl] = True
G.fire("CHAT_MSG_LOOT", sl)
G.bags[1] = lua.table_from({"itemID": 2589, "stackCount": 5})
G.bags[2] = lua.table_from({"itemID": 12784, "stackCount": 1, "hyperlink": link})
G.fire("BAG_UPDATE_DELAYED")
titles = sorted(G.toast(i).data.title for i in range(1, G.activeCount() + 1))
check("secret loot via bags", titles == ["Arcanite Reaper", "Name2589"], titles)
counts = {G.toast(i).data.title: G.toast(i).data.count for i in range(1, G.activeCount() + 1)}
check("bag gain counts", counts.get("Name2589") == 2 and counts.get("Arcanite Reaper") == 1, counts)
clear()
G.bags[3] = lua.table_from({"itemID": 4000, "stackCount": 1})
G.fire("BAG_UPDATE_DELAYED")
check("no fallback without hidden message", G.activeCount() == 0)

# errors never escape
ok = True
try:
    G.fire("CHAT_MSG_LOOT", 12345)
    G.fire("CHAT_MSG_LOOT", None)
    G.fire("CHAT_MSG_COMBAT_FACTION_CHANGE", None)
    G.fire("PLAYER_LEVEL_UP", None)
except Exception as exc:
    ok = False
    print(exc)
check("bad input doesn't error", ok)
clear()

# commands
G.SlashCmdList.LOOTPOP("test")
check("test shows 8 samples", G.activeCount() == 8, G.activeCount())
check("test restores settings", db.minQuality == 1 and db.maxToasts == 5)
kinds = [G.toast(i).data.title for i in range(1, 9)]
check("test covers every kind", "Rabbit's Foot" in kinds and "Stormwind" in kinds and any("Level" in k for k in kinds) and any("g" in k for k in kinds), kinds)
clear()
G.SlashCmdList.LOOTPOP("move")
check("move unlocks", LP.IsUnlocked() and G.LootPopAnchor._shown)
G.SlashCmdList.LOOTPOP("lock")
check("lock", not LP.IsUnlocked() and not G.LootPopAnchor._shown)
G.SlashCmdList.LOOTPOP("off")
G.fire("CHAT_MSG_LOOT", f"You receive loot: {link}.")
check("off shows nothing", G.activeCount() == 0)
G.SlashCmdList.LOOTPOP("on")
G.SlashCmdList.LOOTPOP("reset")
check("reset point", list(db.point.values()) == ["BOTTOMRIGHT", "BOTTOMRIGHT", -320, 220])
G.SlashCmdList.LOOTPOP("what")
check("help printed", any("Commands" in str(m) for m in G.printed.values()))
G.SlashCmdList.LOOTPOP("")
opt = G.LootPopOptions
check("options open", opt is not None and opt._shown)
check("options reflect db", opt.checks.sound.checked is True and opt.steppers.minQuality.value.text == "Common")
opt.steppers.minQuality.plus._scripts.OnClick(opt.steppers.minQuality.plus)
check("stepper raises quality", db.minQuality == 2 and opt.steppers.minQuality.value.text == "Uncommon")
for _ in range(10):
    opt.steppers.minQuality.plus._scripts.OnClick(opt.steppers.minQuality.plus)
check("stepper capped", db.minQuality == 5)
opt.steppers.scale.minus._scripts.OnClick(opt.steppers.scale.minus)
check("scale step", abs(db.scale - 0.9) < 1e-9 and opt.steppers.scale.value.text == "90%")
cb = opt.checks.money
cb.checked = False
cb._scripts.OnClick(cb)
check("checkbox writes db", db.money is False)
G.SlashCmdList.LOOTPOP("")
check("options toggle closed", not opt._shown)
check("never sent chat overall", len(list(G.sent.values())) == 0)

# every card has a full four-sided frame around its icon
lua.execute("""
  LootPop.Test()
  _icon_ok = true
  for _, f in ipairs(LootPop._active()) do
    if type(rawget(f, "iconEdges")) ~= "table" or #f.iconEdges ~= 4 or rawget(f, "iconBorder") then _icon_ok = false end
  end
  _icon_n = #LootPop._active()
""")
check("every card has 4 icon frame lines", G._icon_ok and G._icon_n > 0, G._icon_n)

# borders are one real pixel, never rounded away
lua.execute("""
  _px_frame = { GetEffectiveScale = function() return 0.64 end }
  _old_pss = GetPhysicalScreenSize
  GetPhysicalScreenSize = function() return 2560, 1440 end
  _px = LootPop.OnePixel(_px_frame)
  GetPhysicalScreenSize = _old_pss
  _px_none = LootPop.OnePixel({})
""")
check("one pixel at 1440p, scale 0.64", abs(G._px - 768 / (1440 * 0.64)) < 1e-6, G._px)
check("one pixel falls back to 1", G._px_none == 1, G._px_none)

print(f"{passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
