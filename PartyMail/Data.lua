-- Party Mail - static data (roles, keywords, dungeons)
local _, ns = ...

ns.ROLES = { "TANK", "HEALER", "DAMAGER" }
ns.ROLE_LABEL = { TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS" }

-- Which roles each class can fill. Unknown classes fall back to "any role".
ns.CLASS_ROLES = {
    WARRIOR = { TANK = true, DAMAGER = true },
    PALADIN = { TANK = true, HEALER = true, DAMAGER = true },
    DRUID   = { TANK = true, HEALER = true, DAMAGER = true },
    PRIEST  = { HEALER = true, DAMAGER = true },
    SHAMAN  = { HEALER = true, DAMAGER = true },
    MAGE    = { DAMAGER = true },
    ROGUE   = { DAMAGER = true },
    HUNTER  = { DAMAGER = true },
    WARLOCK = { DAMAGER = true },
}

-- Words players type to say what they are. ASCII words are matched as whole
-- words; non-ASCII words (e.g. Russian) are matched as plain substrings.
ns.ROLE_WORDS = {
    TANK = {
        "tank", "tanks", "tanking", "tanky", "prot", "protection", "bear", "mt",
        "tanque", "танк",
    },
    HEALER = {
        "heal", "heals", "healer", "healz", "healing", "heals", "resto",
        "restoration", "holy", "disc", "discipline", "heiler", "soigneur",
        "soin", "soins", "sanador", "curandero", "cura", "хил", "хилер", "лекарь",
    },
    DAMAGER = {
        "dps", "dd", "damage", "dmg", "ret", "retri", "retribution", "fury",
        "arms", "cat", "enh", "enhance", "enhancement", "elemental", "ele",
        "shadow", "boomkin", "balance", "moonkin", "melee", "ranged", "schaden",
        "degats", "dégâts", "дд", "дпс", "рдд", "мдд",
    },
}

-- Class words, used only when the game can't tell us the class.
ns.CLASS_WORDS = {
    WARRIOR = { "warrior", "warr", "war", "krieger", "guerrier", "guerrero", "воин" },
    PALADIN = { "paladin", "pala", "pally", "pal", "paladín", "паладин", "пал" },
    DRUID   = { "druid", "dru", "drood", "druide", "druida", "друид" },
    PRIEST  = { "priest", "prist", "priester", "pretre", "prêtre", "sacerdote", "жрец", "прист" },
    SHAMAN  = { "shaman", "shammy", "sham", "schamane", "chaman", "шаман" },
    MAGE    = { "mage", "magier", "mago", "маг" },
    ROGUE   = { "rogue", "rog", "schurke", "voleur", "picaro", "pícaro", "разбойник", "рога" },
    HUNTER  = { "hunter", "hunt", "huntard", "jäger", "jager", "chasseur", "cazador", "охотник", "хант" },
    WARLOCK = { "warlock", "lock", "hexenmeister", "démoniste", "demoniste", "brujo", "чернокнижник", "лок" },
}

-- Dungeons with APPROXIMATE enemy level ranges (vanilla values).
-- Forever may tune these; "Custom" lets the leader type their own range.
ns.DUNGEONS = {
    { name = "Custom",                 lo = nil, hi = nil },
    { name = "Ragefire Chasm",         lo = 13, hi = 16 },
    { name = "Wailing Caverns",        lo = 17, hi = 22 },
    { name = "The Deadmines",          lo = 17, hi = 21 },
    { name = "Shadowfang Keep",        lo = 20, hi = 26 },
    { name = "Blackfathom Deeps",      lo = 21, hi = 28 },
    { name = "The Stockade",           lo = 23, hi = 26 },
    { name = "Gnomeregan",             lo = 26, hi = 33 },
    { name = "Razorfen Kraul",         lo = 25, hi = 33 },
    { name = "SM Graveyard",           lo = 27, hi = 33 },
    { name = "SM Library",             lo = 33, hi = 36 },
    { name = "SM Armory",              lo = 34, hi = 38 },
    { name = "SM Cathedral",           lo = 35, hi = 42 },
    { name = "Razorfen Downs",         lo = 35, hi = 41 },
    { name = "Uldaman",                lo = 37, hi = 47 },
    { name = "Zul'Farrak",             lo = 42, hi = 48 },
    { name = "Maraudon",               lo = 40, hi = 51 },
    { name = "Sunken Temple",          lo = 47, hi = 55 },
    { name = "Blackrock Depths",       lo = 48, hi = 58 },
    { name = "Lower Blackrock Spire",  lo = 55, hi = 60 },
    { name = "Dire Maul",              lo = 54, hi = 62 },
    { name = "Scholomance",            lo = 57, hi = 61 },
    { name = "Stratholme",             lo = 56, hi = 62 },
    { name = "Upper Blackrock Spire",  lo = 57, hi = 63 },
}

ns.DEFAULT_TEMPLATES = {
    "Inviting you now!",
    "Sorry, the spot's been filled - good luck!",
    "What class and level are you?",
    "Sorry, we need a {role} specifically.",
}

ns.DEFAULTS = {
    recruiting = false,
    dungeon = 1,
    customLo = 20,
    customHi = 25,
    need = { TANK = 0, HEALER = 1, DAMAGER = 1 },
    xpGap = 12,          -- Forever rule: no XP when a member is MORE than this many levels above the enemy
    quiet = false,       -- hide captured applicant whispers from the chat window
    sound = true,
    autoOpen = true,
    expireMin = 20,
    templates = nil,     -- filled from DEFAULT_TEMPLATES on first load
    channel = nil,
    minimap = { angle = 210, hide = false },
    note = "",
    scale = 1,
    optScale = 1,
    flash = true,          -- flash the taskbar icon on a new applicant
    autoStop = true,       -- stop recruiting when the group is full
    collectAll = true,     -- every whisper becomes a conversation, not just LFG replies
    tab = "all",
    opacity = 1,           -- window background opacity (1 = solid)
    floatButton = false,   -- optional draggable on-screen button
    floatPos = nil,
    smartFilter = true,    -- only whispers that look like LFG replies go in the Groups tab
    generalOpen = true,
    advancedOpen = false,
    inviteReply = false,   -- clicking Invite also sends quick reply #1
    myRole = "AUTO",       -- how to count yourself when auto-filling needs
    needsByDungeon = {},   -- remembered needs per dungeon
    trackLeavers = true,   -- remember people who leave soon after joining
    leaverMin = 15,
    leavers = {},
}
