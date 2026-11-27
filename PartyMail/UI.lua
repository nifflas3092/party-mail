-- Party Mail - interface
local _, ns = ...

local W, H = 640, 480
local ROW_H, ROWS = 32, 9
local ROLE_TEX = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
local ROLE_COORDS = {
    TANK    = { 0, 19 / 64, 22 / 64, 41 / 64 },
    HEALER  = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
    DAMAGER = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 },
}
local CLASS_TEX = "Interface\\WorldStateFrame\\Icons-Classes"
local BACKDROP = {
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
    tile = true, tileSize = 16, edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}
local ACCENT = "|cff8fd3ff"

local frame, rows, offset = nil, {}, 0
local popup -- shared popup menu

------------------------------------------------------------------------
-- Widget helpers
------------------------------------------------------------------------
local function backdrop(f, r, g, b, a)
    if f.SetBackdrop then
        f:SetBackdrop(BACKDROP)
        f:SetBackdropColor(r or 0.05, g or 0.06, b or 0.08, a or 0.96)
        f:SetBackdropBorderColor(0.35, 0.45, 0.55, 1)
    end
end

local function button(parent, text, w, h)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, h or 22)
    b:SetText(text)
    if GameFontHighlightSmall then b:SetNormalFontObject(GameFontHighlightSmall) end
    return b
end

local function label(parent, font, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    if text then fs:SetText(text) end
    return fs
end

local function tooltip(owner, lines)
    owner:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local l = type(lines) == "function" and lines() or lines
        for i, line in ipairs(l) do
            if i == 1 then GameTooltip:SetText(line) else GameTooltip:AddLine(line, 0.85, 0.85, 0.85, true) end
        end
        GameTooltip:Show()
    end)
    owner:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function classColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 0.85, 0.85, 0.85
end

local function setClassIcon(tex, class)
    local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if coords then
        tex:SetTexture(CLASS_TEX)
        tex:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    else
        tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end

local function roleIcon(parent, role, size)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetSize(size, size)
    t:SetTexture(ROLE_TEX)
    local c = ROLE_COORDS[role]
    t:SetTexCoord(c[1], c[2], c[3], c[4])
    return t
end

local function ago(t)
    local s = math.max(0, math.floor(ns.now() - (t or ns.now())))
    if s < 60 then return s .. "s" end
    return math.floor(s / 60) .. "m"
end

------------------------------------------------------------------------
-- Popup menu (dungeons, reply templates)
------------------------------------------------------------------------
local function hidePopup() if popup then popup:Hide() end end

local function showPopup(anchor, items, columns)
    if not popup then
        popup = CreateFrame("Frame", "PartyMailPopup", UIParent, "BackdropTemplate")
        popup:SetFrameStrata("DIALOG")
        backdrop(popup, 0.04, 0.05, 0.07, 0.98)
        popup.buttons = {}
        popup:EnableMouse(true)
    end
    if popup:IsShown() and popup.anchor == anchor then popup:Hide() return end
    popup.anchor = anchor
    for _, b in ipairs(popup.buttons) do b:Hide() end
    columns = columns or 1
    local perCol = math.ceil(#items / columns)
    local bw, bh = 170, 18
    for i, item in ipairs(items) do
        local b = popup.buttons[i]
        if not b then
            b = CreateFrame("Button", nil, popup)
            b:SetSize(bw, bh)
            b.text = label(b, "GameFontHighlightSmall")
            b.text:SetPoint("LEFT", 6, 0)
            b.text:SetPoint("RIGHT", -4, 0)
            b.text:SetJustifyH("LEFT")
            local hl = b:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(0.3, 0.6, 0.9, 0.25)
            popup.buttons[i] = b
        end
        local col = math.floor((i - 1) / perCol)
        local rowi = (i - 1) % perCol
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 6 + col * bw, -6 - rowi * bh)
        b.text:SetText(item.text)
        b:SetScript("OnClick", function() popup:Hide(); item.func() end)
        b:Show()
    end
    popup:SetSize(12 + columns * bw, 12 + perCol * bh)
    popup:ClearAllPoints()
    popup:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    popup:Show()
end

------------------------------------------------------------------------
-- Applicant rows
------------------------------------------------------------------------
local STATUS_BG = {
    new = { 0.25, 0.55, 0.95, 0.16 },
    seen = { 1, 1, 1, 0.04 },
    invited = { 0.95, 0.8, 0.2, 0.14 },
    joined = { 0.2, 0.85, 0.3, 0.16 },
    declined = { 0.5, 0.5, 0.5, 0.06 },
}

local function rowTooltip(row)
    local app = row.app
    if not app then return {} end
    local r, g, b = classColor(app.class)
    local lines = { ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, app.name) }
    local cls = app.classLocal or (app.class and app.class:sub(1, 1) .. app.class:sub(2):lower()) or "Unknown class"
    if app.classGuessed then cls = cls .. " (from their message)" end
    lines[#lines + 1] = cls .. (app.race and (" - " .. app.race) or "")
    if app.level then
        lines[#lines + 1] = ("Level %d %s"):format(app.level, app.levelSource == "game" and "(confirmed)" or "(from their message)")
        local lo, hi = ns.GetRange()
        local xp = ns.XPStatus(app.level, lo, hi, ns.db.xpGap)
        if xp == "none" then
            lines[#lines + 1] = "|cffff5050Too high for this dungeon: nobody in the group would get XP.|r"
        elseif xp == "partial" then
            lines[#lines + 1] = "|cffffb030The lowest-level enemies would give the group no XP.|r"
        end
    else
        lines[#lines + 1] = "Level unknown - click Who, or target them."
    end
    lines[#lines + 1] = " "
    for _, m in ipairs(app.messages) do
        lines[#lines + 1] = ("|cff888888%s ago:|r %s"):format(ago(m.t), m.text)
    end
    lines[#lines + 1] = " "
    lines[#lines + 1] = "|cff8fd3ffClick the row to whisper. Click a role icon to set their role.|r"
    return lines
end

local function makeRow(parent, i)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(W - 24, ROW_H - 2)
    row:SetPoint("TOPLEFT", 12, -((i - 1) * ROW_H))
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)

    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(22, 22)
    row.icon:SetPoint("LEFT", 6, 0)

    row.name = label(row, "GameFontNormal")
    row.name:SetPoint("LEFT", 34, 0)
    row.name:SetWidth(138)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)

    row.level = label(row, "GameFontHighlight")
    row.level:SetPoint("LEFT", 176, 0)
    row.level:SetWidth(60)
    row.level:SetJustifyH("LEFT")

    row.roles = {}
    for k, role in ipairs(ns.ROLES) do
        local rb = CreateFrame("Button", nil, row)
        rb:SetSize(20, 20)
        rb:SetPoint("LEFT", 236 + (k - 1) * 22, 0)
        rb.tex = roleIcon(rb, role, 20)
        rb.tex:SetAllPoints()
        rb.role = role
        rb:SetScript("OnClick", function() if row.app then ns.SetRole(row.app, role) end end)
        tooltip(rb, { "Set role: " .. ns.ROLE_LABEL[role] })
        row.roles[role] = rb
    end

    row.msg = label(row, "GameFontDisableSmall")
    row.msg:SetPoint("LEFT", 306, 0)
    row.msg:SetWidth(120)
    row.msg:SetJustifyH("LEFT")
    row.msg:SetWordWrap(false)

    row.age = label(row, "GameFontDisableSmall")
    row.age:SetPoint("LEFT", 430, 0)
    row.age:SetWidth(36)

    row.invite = button(row, "Invite", 46, 20)
    row.invite:SetPoint("LEFT", 468, 0)
    row.invite:SetScript("OnClick", function() if row.app then ns.Invite(row.app) end end)

    row.reply = button(row, "Reply", 44, 20)
    row.reply:SetPoint("LEFT", row.invite, "RIGHT", 2, 0)
    row.reply:SetScript("OnClick", function(self)
        local app = row.app
        if not app then return end
        local items = {}
        for idx, tpl in ipairs(ns.db.templates) do
            if tpl ~= "" then
                items[#items + 1] = { text = ns.FillTemplate(tpl, app), func = function() ns.Reply(app, idx) end }
            end
        end
        items[#items + 1] = { text = "|cff8fd3ffType my own...|r", func = function() ns.OpenWhisper(app) end }
        showPopup(self, items, 1)
    end)

    row.who = button(row, "Who", 32, 20)
    row.who:SetPoint("LEFT", row.reply, "RIGHT", 2, 0)
    row.who:SetScript("OnClick", function() if row.app then ns.WhoLookup(row.app) end end)
    tooltip(row.who, { "Look up level", "Runs a /who for this player to confirm their level and class." })

    row.x = button(row, "x", 18, 20)
    row.x:SetPoint("LEFT", row.who, "RIGHT", 2, 0)
    row.x:SetScript("OnClick", function() if row.app then ns.Dismiss(row.app) end end)
    tooltip(row.x, { "Dismiss", "Moves them to the bottom. No message is sent." })

    row:SetScript("OnClick", function() if row.app then ns.OpenWhisper(row.app) end end)
    tooltip(row, function() return rowTooltip(row) end)
    return row
end

local function updateRow(row, app)
    row.app = app
    if not app then row:Hide() return end
    row:Show()
    local c = STATUS_BG[app.status] or STATUS_BG.seen
    row.bg:SetColorTexture(c[1], c[2], c[3], c[4])
    setClassIcon(row.icon, app.class)
    local r, g, b = classColor(app.class)
    row.name:SetText(app.name)
    row.name:SetTextColor(r, g, b)
    if app.status == "declined" then row.name:SetTextColor(0.5, 0.5, 0.5) end

    local lo, hi = ns.GetRange()
    if app.level then
        local fit = ns.LevelFit(app.level, lo, hi)
        local col = fit == "fit" and "|cff40ff60" or fit == "low" and "|cffff9030" or "|cffffd040"
        local txt = col .. app.level .. (app.levelSource == "game" and "" or "?") .. "|r"
        local xp = ns.XPStatus(app.level, lo, hi, ns.db.xpGap)
        if xp == "none" then txt = txt .. " |cffff4040noXP|r" elseif xp == "partial" then txt = txt .. " |cffffb030XP-|r" end
        row.level:SetText(txt)
    else
        row.level:SetText("|cff777777--|r")
    end

    local possible = ns.PossibleRoles(app)
    for role, rb in pairs(row.roles) do
        if app.role == role then
            rb.tex:SetAlpha(1); rb.tex:SetDesaturated(false)
        elseif possible[role] then
            rb.tex:SetAlpha(0.45); rb.tex:SetDesaturated(true)
        else
            rb.tex:SetAlpha(0.08); rb.tex:SetDesaturated(true)
        end
    end

    local last = app.messages[#app.messages]
    row.msg:SetText(last and last.text or "")
    row.age:SetText(ago(app.last))

    local status = app.status
    row.invite:SetEnabled(status ~= "joined")
    row.invite:SetText(status == "invited" and "Again" or status == "joined" and "In" or "Invite")
    row.who:SetShown(app.levelSource ~= "game" and status ~= "joined")
end

------------------------------------------------------------------------
-- Refresh
------------------------------------------------------------------------
local function refresh()
    if not frame then return end
    local db = ns.db
    -- recruit toggle
    if db.recruiting then
        frame.recruit:SetText("|cff40ff60Recruiting|r")
    else
        frame.recruit:SetText("|cffaaaaaaNot recruiting|r")
    end
    -- dungeon + range
    local lo, hi, dname = ns.GetRange()
    frame.dungeon:SetText(dname .. "  |cff888888(" .. lo .. "-" .. hi .. ")|r  v")
    local custom = (ns.DUNGEONS[db.dungeon] or ns.DUNGEONS[1]).lo == nil
    frame.customLo:SetShown(custom); frame.customHi:SetShown(custom); frame.customDash:SetShown(custom)
    -- needs
    for _, role in ipairs(ns.ROLES) do frame.needText[role]:SetText(db.need[role] or 0) end
    -- channel + post preview
    frame.channel:SetText("in: " .. (db.channel or ns.DefaultChannel() or "?"))
    local post = ns.BuildPost()
    frame.preview:SetText(post and ("|cff888888Post:|r " .. post) or "|cff888888Set what you need to build an LFG post.|r")
    -- XP banner
    local st, who, lvl = ns.PartyXP()
    if st == "none" then
        frame.xp:SetText(("|cffff5050XP warning:|r %s (level %d) is too high - nobody gets XP in %s."):format(who or "?", lvl or 0, dname))
    elseif st == "partial" then
        frame.xp:SetText(("|cffffb030XP note:|r %s (level %d) means the lowest enemies in %s give no XP."):format(who or "?", lvl or 0, dname))
    else
        frame.xp:SetText(("|cff40ff60Party XP OK|r for %s  |cff666666(rule: no XP if someone is more than %d levels above an enemy)|r"):format(dname, db.xpGap))
    end
    -- list
    local n = #ns.order
    offset = math.max(0, math.min(offset, n - ROWS))
    for i = 1, ROWS do updateRow(rows[i], ns.order[i + offset]) end
    frame.empty:SetShown(n == 0)
    frame.empty:SetText(db.recruiting
        and "Waiting for whispers... they'll appear here, best match on top."
        or "Turn on |cff40ff60Recruiting|r (or Post LFG) and incoming whispers will be collected here.\nTry |cff8fd3ff/pmail demo|r to see how it looks.")
    frame.count:SetText(("%d applicant%s%s"):format(n, n == 1 and "" or "s", ns.unseen > 0 and (" - " .. ACCENT .. ns.unseen .. " new|r") or ""))
    frame.more:SetText(n > ROWS and ("%d-%d of %d (scroll)"):format(offset + 1, math.min(n, offset + ROWS), n) or "")
end
ns.Refresh = refresh

------------------------------------------------------------------------
-- Options panel
------------------------------------------------------------------------
local function checkbox(parent, text, get, set, y)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", 16, y)
    local fs = label(cb, "GameFontHighlightSmall", text)
    fs:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    cb:SetScript("OnShow", function(self) self:SetChecked(get()) end)
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false); refresh() end)
    return cb
end

local function editbox(parent, w, numeric)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(w, 20)
    e:SetAutoFocus(false)
    if numeric then e:SetNumeric(true); e:SetMaxLetters(2) end
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return e
end

local function buildOptions(parent)
    local o = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    o:SetPoint("TOPLEFT", 8, -150)
    o:SetPoint("BOTTOMRIGHT", -8, 34)
    backdrop(o, 0.03, 0.04, 0.06, 0.99)
    o:SetFrameLevel(parent:GetFrameLevel() + 20)
    o:EnableMouse(true)
    o:Hide()
    local db = function() return ns.db end

    local t = label(o, "GameFontNormal", "Options")
    t:SetPoint("TOPLEFT", 16, -10)

    checkbox(o, "Quiet mode: keep applicant whispers out of your chat window while recruiting",
        function() return db().quiet end, function(v) db().quiet = v end, -30)
    checkbox(o, "Play a sound when a new applicant whispers",
        function() return db().sound end, function(v) db().sound = v end, -54)
    checkbox(o, "Open the inbox when the first applicant whispers",
        function() return db().autoOpen end, function(v) db().autoOpen = v end, -78)
    checkbox(o, "Show minimap button",
        function() return not db().minimap.hide end,
        function(v) db().minimap.hide = not v; if ns.UpdateMinimap then ns.UpdateMinimap() end end, -102)

    local gapL = label(o, "GameFontHighlightSmall", "XP rule: the group gets no XP when someone is more than")
    gapL:SetPoint("TOPLEFT", 20, -136)
    local gap = editbox(o, 26, true)
    gap:SetPoint("LEFT", gapL, "RIGHT", 8, 0)
    local gapL2 = label(o, "GameFontHighlightSmall", "levels above an enemy (Blizzard has changed this before).")
    gapL2:SetPoint("LEFT", gap, "RIGHT", 4, 0)
    gap:SetScript("OnShow", function(self) self:SetText(db().xpGap) end)
    gap:SetScript("OnTextChanged", function(self, user)
        local v = tonumber(self:GetText()); if user and v and v > 0 then db().xpGap = v; ns.Resort() end
    end)

    local expL = label(o, "GameFontHighlightSmall", "Forget applicants after")
    expL:SetPoint("TOPLEFT", 20, -160)
    local exp = editbox(o, 26, true)
    exp:SetPoint("LEFT", expL, "RIGHT", 8, 0)
    local expL2 = label(o, "GameFontHighlightSmall", "minutes of silence.")
    expL2:SetPoint("LEFT", exp, "RIGHT", 4, 0)
    exp:SetScript("OnShow", function(self) self:SetText(db().expireMin) end)
    exp:SetScript("OnTextChanged", function(self, user)
        local v = tonumber(self:GetText()); if user and v and v > 0 then db().expireMin = v end
    end)

    local tl = label(o, "GameFontNormalSmall", "Quick replies  |cff888888({role} = a role you still need, {dungeon} = your dungeon)|r")
    tl:SetPoint("TOPLEFT", 20, -188)
    for i = 1, 4 do
        local e = editbox(o, W - 70, false)
        e:SetMaxLetters(200)
        e:SetPoint("TOPLEFT", 26, -204 - (i - 1) * 22)
        e:SetScript("OnShow", function(self) self:SetText(db().templates[i] or "") end)
        e:SetScript("OnTextChanged", function(self, user) if user then db().templates[i] = self:GetText() end end)
    end

    local nl = label(o, "GameFontNormalSmall", "Extra text added to the end of your LFG post (optional)")
    nl:SetPoint("TOPLEFT", 20, -298)
    local note = editbox(o, W - 70, false)
    note:SetMaxLetters(80)
    note:SetPoint("TOPLEFT", 26, -314)
    note:SetScript("OnShow", function(self) self:SetText(db().note or "") end)
    note:SetScript("OnTextChanged", function(self, user) if user then db().note = self:GetText(); refresh() end end)

    local by = label(o, "GameFontDisableSmall", "Party Mail by Khabana Games - never auto-invites or auto-replies: every invite and message is your click.")
    by:SetPoint("BOTTOMLEFT", 16, 8)
    return o
end

------------------------------------------------------------------------
-- Main window
------------------------------------------------------------------------
local function build()
    frame = CreateFrame("Frame", "PartyMailFrame", UIParent, "BackdropTemplate")
    frame:SetSize(W, H)
    frame:SetPoint("CENTER", 0, 60)
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    backdrop(frame)
    if UISpecialFrames then table.insert(UISpecialFrames, "PartyMailFrame") end

    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", 12, -9)
    icon:SetTexture("Interface\\Icons\\INV_Letter_15")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local title = label(frame, "GameFontNormalLarge", "Party Mail")
    title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    local sub = label(frame, "GameFontDisableSmall", "whispers sorted by role, class & level")
    sub:SetPoint("LEFT", title, "RIGHT", 8, -1)
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)

    -- Size controls: A- / A+ in the title bar, and a drag grip in the corner
    local bigger = button(frame, "A+", 28, 20)
    bigger:SetPoint("RIGHT", close, "LEFT", -2, 0)
    bigger:SetScript("OnClick", function() ns.SetScale((ns.db.scale or 1) + 0.1) end)
    tooltip(bigger, { "Bigger", "Makes the window bigger. You can also drag the bottom-right corner, or type /pmail scale 1.2" })
    local smaller = button(frame, "A-", 28, 20)
    smaller:SetPoint("RIGHT", bigger, "LEFT", -2, 0)
    smaller:SetScript("OnClick", function() ns.SetScale((ns.db.scale or 1) - 0.1) end)
    tooltip(smaller, { "Smaller", "Makes the window smaller. You can also drag the bottom-right corner, or type /pmail scale 0.8" })

    local grip = CreateFrame("Button", nil, frame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetFrameLevel(frame:GetFrameLevel() + 30)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function(self)
        local cx = GetCursorPosition()
        local startX, startScale = cx, ns.db.scale or 1
        local ui = UIParent:GetEffectiveScale()
        self:SetScript("OnUpdate", function()
            local x = GetCursorPosition()
            local deltaPx = (x - startX) / ui          -- in UIParent units
            ns.SetScale(startScale * (1 + deltaPx / (W * startScale)), true)
        end)
    end)
    grip:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
    tooltip(grip, { "Resize", "Drag to make the window bigger or smaller." })

    -- Row 1: recruiting toggle + dungeon picker
    frame.recruit = button(frame, "", 130, 24)
    frame.recruit:SetPoint("TOPLEFT", 12, -38)
    frame.recruit:SetScript("OnClick", function() ns.SetRecruiting(not ns.db.recruiting) end)
    tooltip(frame.recruit, { "Recruiting", "While on, every whisper from someone outside your group is collected as an applicant." })

    frame.dungeon = button(frame, "", 230, 24)
    frame.dungeon:SetPoint("LEFT", frame.recruit, "RIGHT", 8, 0)
    frame.dungeon:SetScript("OnClick", function(self)
        local items = {}
        for i, d in ipairs(ns.DUNGEONS) do
            local t = d.lo and ("%s |cff888888%d-%d|r"):format(d.name, d.lo, d.hi) or "Custom level range..."
            items[#items + 1] = { text = t, func = function() ns.db.dungeon = i; ns.Resort() end }
        end
        showPopup(self, items, 2)
    end)
    tooltip(frame.dungeon, { "Dungeon", "Sets the enemy level range used for level fit and the XP check.",
        "Ranges are approximate - pick Custom to type your own." })

    frame.customLo = editbox(frame, 26, true)
    frame.customLo:SetPoint("LEFT", frame.dungeon, "RIGHT", 12, 0)
    frame.customDash = label(frame, "GameFontHighlight", "-")
    frame.customDash:SetPoint("LEFT", frame.customLo, "RIGHT", 2, 0)
    frame.customHi = editbox(frame, 26, true)
    frame.customHi:SetPoint("LEFT", frame.customDash, "RIGHT", 8, 0)
    frame.customLo:SetScript("OnShow", function(self) self:SetText(ns.db.customLo) end)
    frame.customHi:SetScript("OnShow", function(self) self:SetText(ns.db.customHi) end)
    frame.customLo:SetScript("OnTextChanged", function(self, user)
        local v = tonumber(self:GetText()); if user and v and v > 0 then ns.db.customLo = v; ns.Resort() end end)
    frame.customHi:SetScript("OnTextChanged", function(self, user)
        local v = tonumber(self:GetText()); if user and v and v > 0 then ns.db.customHi = v; ns.Resort() end end)

    -- Row 2: needs + post
    frame.needText = {}
    local x = 12
    local needL = label(frame, "GameFontNormalSmall", "Need:")
    needL:SetPoint("TOPLEFT", x, -76)
    x = x + 40
    for _, role in ipairs(ns.ROLES) do
        local ic = roleIcon(frame, role, 20)
        ic:SetPoint("TOPLEFT", x, -71)
        local minus = button(frame, "-", 20, 20)
        minus:SetPoint("LEFT", ic, "RIGHT", 2, 0)
        local val = label(frame, "GameFontHighlight", "0")
        val:SetPoint("LEFT", minus, "RIGHT", 4, 0)
        val:SetWidth(14)
        local plus = button(frame, "+", 20, 20)
        plus:SetPoint("LEFT", val, "RIGHT", 4, 0)
        minus:SetScript("OnClick", function() ns.db.need[role] = math.max(0, (ns.db.need[role] or 0) - 1); ns.Resort() end)
        plus:SetScript("OnClick", function() ns.db.need[role] = math.min(9, (ns.db.need[role] or 0) + 1); ns.Resort() end)
        frame.needText[role] = val
        x = x + 96
    end

    frame.post = button(frame, "Post LFG", 80, 24)
    frame.post:SetPoint("TOPLEFT", x + 6, -69)
    frame.post:SetScript("OnClick", function() ns.Post() end)
    tooltip(frame.post, { "Post LFG", "Sends the post below to the chosen channel once, and turns recruiting on.",
        "One click = one message (30s cooldown)." })

    frame.channel = button(frame, "in: ?", 140, 24)
    frame.channel:SetPoint("LEFT", frame.post, "RIGHT", 4, 0)
    frame.channel:SetScript("OnClick", function(self)
        local items = {}
        for _, c in ipairs(ns.Channels()) do
            items[#items + 1] = { text = c.id .. ". " .. c.name, func = function() ns.db.channel = c.name; refresh() end }
        end
        if #items == 0 then items[1] = { text = "No channels joined", func = function() end } end
        showPopup(self, items, 1)
    end)

    frame.preview = label(frame, "GameFontHighlightSmall")
    frame.preview:SetPoint("TOPLEFT", 14, -102)
    frame.preview:SetWidth(W - 28)
    frame.preview:SetJustifyH("LEFT")
    frame.preview:SetWordWrap(false)

    frame.xp = label(frame, "GameFontHighlightSmall")
    frame.xp:SetPoint("TOPLEFT", 14, -120)
    frame.xp:SetWidth(W - 28)
    frame.xp:SetJustifyH("LEFT")
    frame.xp:SetWordWrap(false)

    -- column headers
    local hdr = { { "Applicant", 46 }, { "Level", 188 }, { "Role", 248 }, { "Last message", 318 }, { "Age", 442 } }
    for _, h in ipairs(hdr) do
        local fs = label(frame, "GameFontDisableSmall", h[1])
        fs:SetPoint("TOPLEFT", h[2], -138)
    end

    -- list
    local list = CreateFrame("Frame", nil, frame)
    list:SetPoint("TOPLEFT", 0, -152)
    list:SetSize(W, ROWS * ROW_H)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) offset = offset - delta; refresh() end)
    for i = 1, ROWS do rows[i] = makeRow(list, i) end
    frame.empty = label(list, "GameFontDisable")
    frame.empty:SetPoint("CENTER", 0, 20)
    frame.empty:SetWidth(W - 80)

    -- footer
    frame.count = label(frame, "GameFontHighlightSmall")
    frame.count:SetPoint("BOTTOMLEFT", 14, 14)
    frame.more = label(frame, "GameFontDisableSmall")
    frame.more:SetPoint("LEFT", frame.count, "RIGHT", 12, 0)

    local opts = buildOptions(frame)
    local optBtn = button(frame, "Options", 70, 22)
    optBtn:SetPoint("BOTTOMRIGHT", -12, 10)
    optBtn:SetScript("OnClick", function() opts:SetShown(not opts:IsShown()) end)
    local clear = button(frame, "Clear", 60, 22)
    clear:SetPoint("RIGHT", optBtn, "LEFT", -4, 0)
    clear:SetScript("OnClick", function() ns.ClearAll() end)
    tooltip(clear, { "Clear", "Removes every applicant from the list." })

    frame:SetScript("OnShow", function()
        refresh()
        if C_Timer and not frame.ticker then frame.ticker = C_Timer.NewTicker(5, refresh) end
    end)
    frame:SetScript("OnHide", function()
        hidePopup()
        if frame.ticker then frame.ticker:Cancel(); frame.ticker = nil end
        ns.MarkAllSeen()
    end)
end

-- Scale the window, keeping its top-left corner where it is on screen.
local MIN_SCALE, MAX_SCALE = 0.6, 1.8
function ns.SetScale(s, quiet)
    s = tonumber(s)
    if not s then return end
    s = math.max(MIN_SCALE, math.min(MAX_SCALE, math.floor(s * 100 + 0.5) / 100))
    ns.db.scale = s
    if not frame then return end
    local old = frame:GetScale() or 1
    local left, top = frame:GetLeft(), frame:GetTop()
    frame:SetScale(s)
    if left and top then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / s, top * old / s)
    end
    if not quiet then ns.Print(("Window size %d%%."):format(s * 100)) end
end

function ns.Show()
    if not frame then
        build()
        frame:SetScale(ns.db.scale or 1)
    end
    frame:Show()
    refresh()
end
function ns.Toggle()
    if not frame then build() end
    if frame:IsShown() then frame:Hide() else ns.Show() end
end

------------------------------------------------------------------------
-- Minimap button with a "new applicants" badge
------------------------------------------------------------------------
local mm
local function placeMinimap()
    local a = math.rad(ns.db.minimap.angle or 210)
    local r = (Minimap:GetWidth() / 2) + 6
    mm:ClearAllPoints()
    mm:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function buildMinimap()
    if not Minimap then return end
    mm = CreateFrame("Button", "PartyMailMinimapButton", Minimap)
    mm:SetSize(31, 31)
    mm:SetFrameStrata("MEDIUM")
    mm:SetFrameLevel(8)
    mm:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mm:RegisterForDrag("LeftButton")
    mm:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local ic = mm:CreateTexture(nil, "BACKGROUND")
    ic:SetSize(20, 20)
    ic:SetPoint("CENTER", 0, 1)
    ic:SetTexture("Interface\\Icons\\INV_Letter_15")
    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local border = mm:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    mm.badge = mm:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    mm.badge:SetPoint("BOTTOMRIGHT", 2, -2)
    mm.dot = mm:CreateTexture(nil, "OVERLAY")
    mm.dot:SetSize(8, 8)
    mm.dot:SetPoint("TOPRIGHT", -3, -3)
    mm.dot:SetColorTexture(0.25, 1, 0.4, 1)

    mm:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then ns.SetRecruiting(not ns.db.recruiting) else ns.Toggle() end
    end)
    mm:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            ns.db.minimap.angle = math.deg(math.atan2(cy / s - my, cx / s - mx))
            placeMinimap()
        end)
    end)
    mm:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    tooltip(mm, function()
        return { "Party Mail",
            ns.db.recruiting and "|cff40ff60Recruiting|r" or "|cffaaaaaaNot recruiting|r",
            ("%d applicants, %d new"):format(#ns.order, ns.unseen),
            "Left-click: open   Right-click: recruiting on/off   Drag: move" }
    end)
    placeMinimap()
end

function ns.UpdateMinimap()
    if not mm then return end
    mm:SetShown(not ns.db.minimap.hide)
    mm.badge:SetText(ns.unseen > 0 and ("|cff8fd3ff" .. ns.unseen .. "|r") or "")
    mm.dot:SetShown(ns.db.recruiting)
end

------------------------------------------------------------------------
-- Hooks from core
------------------------------------------------------------------------
function ns.InitUI()
    buildMinimap()
    ns.OnChanged = function()
        if frame and frame:IsShown() then refresh() end
        ns.UpdateMinimap()
    end
    ns.OnNewApplicant = function(app, needed)
        if ns.db.autoOpen and (not frame or not frame:IsShown()) then ns.Show() end
    end
    ns.UpdateMinimap()
end
