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
    -- Solid fill so nothing behind the window shows through its text.
    if not f.solidBg then
        f.solidBg = f:CreateTexture(nil, "BACKGROUND", nil, -8)
        f.solidBg:SetPoint("TOPLEFT", 3, -3)
        f.solidBg:SetPoint("BOTTOMRIGHT", -3, 3)
    end
    f.solidBg:SetColorTexture(r or 0.05, g or 0.06, b or 0.08, 1)
    if f.SetBackdrop then
        f:SetBackdrop(BACKDROP)
        f:SetBackdropColor(r or 0.05, g or 0.06, b or 0.08, 1)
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
    left = { 0.85, 0.2, 0.2, 0.10 },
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
    local lv = ns.LeaverInfo(app.name)
    if lv then
        lines[#lines + 1] = ("|cffff5050Left your group early %d time%s before.|r"):format(lv.n, lv.n == 1 and "" or "s")
    end
    if app.status == "left" then lines[#lines + 1] = "|cffff9090Has left your group.|r" end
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
    tooltip(row.invite, function() return { "Invite", row.invite.tip or "Invites them to your group." } end)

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
        local txt = col .. app.level .. "|r"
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
    local lv = ns.LeaverInfo(app.name)
    local prefix = lv and ("|cffff5050[left early x%d]|r "):format(lv.n) or ""
    row.msg:SetText(prefix .. (last and last.text or ""))
    row.age:SetText(ago(app.last))

    local status = app.status
    row.invite:SetEnabled(status ~= "joined")
    row.invite:SetText(status == "invited" and "Again" or status == "joined" and "In" or "Invite")
    row.invite.tip = ns.db.inviteReply and "Invites them and sends your first quick reply." or "Invites them to your group."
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
    -- scroll indicator: thin bar + arrows, only when there's more than fits
    local sb = frame.scrollInd
    if sb then
        local extra = n - ROWS
        sb:SetShown(extra > 0)
        if extra > 0 then
            local trackH = ROWS * ROW_H - 32 -- arrows (12 + 12) plus gaps
            local thumbH = math.max(14, trackH * ROWS / n)
            sb.thumb:SetHeight(thumbH)
            sb.thumb:ClearAllPoints()
            sb.thumb:SetPoint("TOP", sb.track, "TOP", 0, -((trackH - thumbH) * offset / extra))
            sb.up:SetAlpha(offset > 0 and 1 or 0.25)
            sb.down:SetAlpha(offset < extra and 1 or 0.25)
        end
    end
    frame.empty:SetShown(n == 0)
    frame.empty:SetText(db.recruiting
        and "Waiting for whispers... they'll appear here, best match on top."
        or "Turn on |cff40ff60Recruiting|r (or Post LFG) and incoming whispers will be collected here.\nTry |cff8fd3ff/pmail demo|r to see how it looks.")
    frame.count:SetText(("%d applicant%s%s"):format(n, n == 1 and "" or "s", ns.unseen > 0 and (" - " .. ACCENT .. ns.unseen .. " new|r") or ""))
    frame.more:SetText(n > ROWS and ("%d-%d of %d (scroll)"):format(offset + 1, math.min(n, offset + ROWS), n) or "")
end
ns.Refresh = refresh

------------------------------------------------------------------------
-- Window scaling (shared by the main window and the options window)
------------------------------------------------------------------------
local MIN_SCALE, MAX_SCALE = 0.6, 1.8

-- Scale a window, keeping its top-left corner where it is on screen.
local function applyScale(f, dbKey, s, quiet, what)
    s = tonumber(s)
    if not s then return end
    s = math.max(MIN_SCALE, math.min(MAX_SCALE, math.floor(s * 100 + 0.5) / 100))
    ns.db[dbKey] = s
    if not f then return end
    local old = f:GetScale() or 1
    local left, top = f:GetLeft(), f:GetTop()
    f:SetScale(s)
    if left and top then
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * old / s, top * old / s)
    end
    if f.layout then f.layout() end
    if not quiet then ns.Print(("%s size %d%%."):format(what or "Window", s * 100)) end
end

-- A drag grip in the bottom-right corner that resizes the window smoothly.
local function addSizeControls(f, _, dbKey, baseWidth)
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -3, 3)
    grip:SetFrameLevel(f:GetFrameLevel() + 30)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function(self, btn)
        if btn and btn ~= "LeftButton" then return end
        local left, top = f:GetLeft(), f:GetTop()
        if not left or not top then return end
        local ui = UIParent:GetEffectiveScale()
        local startX = GetCursorPosition() / ui
        local startScale = f:GetScale() or 1
        -- Remember where the top-left corner is on screen, once, so it never drifts.
        local leftUI, topUI = left * startScale, top * startScale
        local moved = false
        self:SetScript("OnUpdate", function()
            local dx = GetCursorPosition() / ui - startX
            if not moved and math.abs(dx) < 3 then return end -- a plain click does nothing
            moved = true
            local s = math.max(MIN_SCALE, math.min(MAX_SCALE, startScale + dx / baseWidth))
            f:SetScale(s)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", leftUI / s, topUI / s)
            ns.db[dbKey] = s
            if f.layout then f.layout() end
        end)
    end)
    grip:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        if ns.db[dbKey] then ns.db[dbKey] = math.floor(ns.db[dbKey] * 100 + 0.5) / 100 end
    end)
    tooltip(grip, { "Resize", "Drag to make this window bigger or smaller." })
end

------------------------------------------------------------------------
-- Options window (its own movable, resizable window)
------------------------------------------------------------------------
local OW, OH = 640, 600
local optFrame

local function checkbox(parent, text, get, set, y)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(28, 28)
    cb:SetPoint("TOPLEFT", 24, y)
    local fs = label(cb, "GameFontHighlight", text)
    fs:SetPoint("LEFT", cb, "RIGHT", 6, 1)
    fs:SetWidth(OW - 110)
    fs:SetJustifyH("LEFT")
    cb:SetScript("OnShow", function(self) self:SetChecked(get()) end)
    cb:SetScript("OnClick", function(self) set(self:GetChecked() and true or false); refresh() end)
    return cb
end

local function editbox(parent, w, numeric)
    local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    e:SetSize(w, 24)
    e:SetAutoFocus(false)
    if ChatFontNormal then e:SetFontObject(ChatFontNormal) end
    if numeric then e:SetNumeric(true); e:SetMaxLetters(2); e:SetJustifyH("CENTER") end
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return e
end

local function section(parent, text, y)
    local fs = label(parent, "GameFontNormalLarge", text)
    fs:SetPoint("TOPLEFT", 20, y)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.35, 0.45, 0.55, 0.5)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 20, y - 22)
    line:SetPoint("TOPRIGHT", -20, y - 22)
    return fs
end

local function buildOptions()
    local o = CreateFrame("Frame", "PartyMailOptionsFrame", UIParent, "BackdropTemplate")
    o:SetSize(OW, OH)
    o:SetFrameStrata("DIALOG")
    o:SetMovable(true)
    o:SetClampedToScreen(true)
    o:EnableMouse(true)
    o:RegisterForDrag("LeftButton")
    o:SetScript("OnDragStart", o.StartMoving)
    o:SetScript("OnDragStop", o.StopMovingOrSizing)
    backdrop(o, 0.04, 0.05, 0.07, 0.98)
    o:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames, "PartyMailOptionsFrame") end
    local db = function() return ns.db end
    local function flag(key) return function() return db()[key] end, function(v) db()[key] = v end end

    local title = label(o, "GameFontNormalHuge", "Party Mail Options")
    title:SetPoint("TOPLEFT", 20, -16)
    local close = CreateFrame("Button", nil, o, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    addSizeControls(o, close, "optScale", OW)

    -- Everything below the title scrolls when the window can't fit on screen.
    local TOP, CW = 52, OW - 28
    local scroll = CreateFrame("ScrollFrame", nil, o)
    scroll:SetPoint("TOPLEFT", 0, -TOP)
    scroll:SetPoint("BOTTOMRIGHT", -28, 10)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(CW, 10)
    scroll:SetScrollChild(content)

    local bar = CreateFrame("Slider", nil, o)
    bar:SetPoint("TOPRIGHT", -10, -(TOP + 4))
    bar:SetPoint("BOTTOMRIGHT", -10, 14)
    bar:SetWidth(12)
    bar:SetOrientation("VERTICAL")
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    bar:SetValue(0)
    bar:EnableMouse(true)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(1, 1, 1, 0.08)
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetColorTexture(0.55, 0.72, 0.9, 0.9)
    thumb:SetSize(12, 48)
    bar:SetThumbTexture(thumb)
    bar:SetScript("OnValueChanged", function(_, v) scroll:SetVerticalScroll(v) end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        local lo, hi = bar:GetMinMaxValues()
        bar:SetValue(math.max(lo, math.min(hi, bar:GetValue() - delta * 50)))
    end)

    -- Collapsible section header: +/- icon, title, hint, underline.
    local function collapsible(text)
        local h = CreateFrame("Button", nil, content)
        h:SetSize(CW - 40, 30)
        h.icon = h:CreateTexture(nil, "ARTWORK")
        h.icon:SetSize(16, 16)
        h.icon:SetPoint("LEFT", 0, 0)
        h.text = label(h, "GameFontNormalLarge", text)
        h.text:SetPoint("LEFT", h.icon, "RIGHT", 8, 0)
        h.hint = label(h, "GameFontDisable", "")
        h.hint:SetPoint("LEFT", h.text, "RIGHT", 12, 0)
        local hl = h:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(1, 1, 1, 0.05)
        local line = h:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(0.35, 0.45, 0.55, 0.5)
        line:SetHeight(1)
        line:SetPoint("BOTTOMLEFT", 0, -2)
        line:SetPoint("BOTTOMRIGHT", 0, -2)
        function h:SetOpen(open, hintOpen, hintClosed)
            self.icon:SetTexture(open and "Interface\\Buttons\\UI-MinusButton-Up" or "Interface\\Buttons\\UI-PlusButton-Up")
            self.hint:SetText(open and hintOpen or hintClosed)
        end
        return h
    end

    ---------------------------------------------------------------- General
    local genBtn = collapsible("General")
    local gen = CreateFrame("Frame", nil, content)
    gen:SetWidth(CW)
    local y = -10
    local general = {
        { "Quiet mode: keep applicant whispers out of your chat window while recruiting", "quiet" },
        { "Play a sound when a new applicant whispers", "sound" },
        { "Flash the game's taskbar icon when someone whispers (handy when you're tabbed out)", "flash" },
        { "Open the inbox when the first applicant whispers", "autoOpen" },
        { "Turn recruiting off automatically when the group is full", "autoStop" },
    }
    for _, g in ipairs(general) do
        local get, set = flag(g[2])
        checkbox(gen, g[1], get, set, y)
        y = y - 34
    end
    checkbox(gen, "Show the minimap button",
        function() return not db().minimap.hide end,
        function(v) db().minimap.hide = not v; if ns.UpdateMinimap then ns.UpdateMinimap() end end, y)
    y = y - 34
    do
        local get, set = flag("inviteReply")
        checkbox(gen, "Clicking Invite also sends your first quick reply (\"Inviting you now!\")", get, set, y)
    end
    y = y - 40
    local meL = label(gen, "GameFontHighlight", "When auto-filling the roles you need, count me as:")
    meL:SetPoint("TOPLEFT", 30, y)
    local ROLE_CYCLE = { "AUTO", "TANK", "HEALER", "DAMAGER" }
    local ROLE_NAME = { AUTO = "Auto (from my class)", TANK = "Tank", HEALER = "Healer", DAMAGER = "DPS" }
    local me = button(gen, "", 170, 24)
    me:SetPoint("LEFT", meL, "RIGHT", 10, 0)
    me:SetScript("OnShow", function(self) self:SetText(ROLE_NAME[db().myRole or "AUTO"]) end)
    me:SetScript("OnClick", function(self)
        local cur = db().myRole or "AUTO"
        local idx = 1
        for i, r in ipairs(ROLE_CYCLE) do if r == cur then idx = i end end
        db().myRole = ROLE_CYCLE[idx % #ROLE_CYCLE + 1]
        self:SetText(ROLE_NAME[db().myRole])
    end)
    tooltip(me, { "Your role", "Used by the Auto button next to Need. Click to change." })
    y = y - 34
    gen:SetHeight(-y)

    ---------------------------------------------------------------- Advanced (collapsible)
    local advBtn = collapsible("Advanced")
    local adv = CreateFrame("Frame", nil, content)
    adv:SetWidth(CW)

    local ay = -10
    section(adv, "Who counts as an applicant", ay)
    ay = ay - 36
    do
        local get, set = flag("ignoreFriends")
        checkbox(adv, "Ignore whispers from friends and guildmates", get, set, ay)
        ay = ay - 34
        get, set = flag("smartFilter")
        checkbox(adv, "Only collect whispers that look like replies (\"inv\", \"+\", a class, role or level)", get, set, ay)
        ay = ay - 50
    end

    section(adv, "Early leavers", ay)
    ay = ay - 36
    do
        local get, set = flag("trackLeavers")
        checkbox(adv, "Remember people who leave the group soon after joining, and warn me if they whisper again", get, set, ay)
        ay = ay - 40
        local lvL = label(adv, "GameFontHighlight", "Counts as leaving early within")
        lvL:SetPoint("TOPLEFT", 28, ay)
        local lvE = editbox(adv, 36, true)
        lvE:SetPoint("LEFT", lvL, "RIGHT", 10, 0)
        local lvL2 = label(adv, "GameFontHighlight", "minutes of joining. People you remove don't count.")
        lvL2:SetPoint("LEFT", lvE, "RIGHT", 8, 0)
        lvE:SetScript("OnShow", function(self) self:SetText(db().leaverMin) end)
        lvE:SetScript("OnTextChanged", function(self, user)
            local v = tonumber(self:GetText()); if user and v and v > 0 then db().leaverMin = v end
        end)
        ay = ay - 56
    end

    section(adv, "Dungeon XP rule", ay)
    ay = ay - 38
    local gapL = label(adv, "GameFontHighlight", "No XP for the group when someone is more than")
    gapL:SetPoint("TOPLEFT", 28, ay)
    local gap = editbox(adv, 36, true)
    gap:SetPoint("LEFT", gapL, "RIGHT", 10, 0)
    local gapL2 = label(adv, "GameFontHighlight", "levels above an enemy.")
    gapL2:SetPoint("LEFT", gap, "RIGHT", 8, 0)
    gap:SetScript("OnShow", function(self) self:SetText(db().xpGap) end)
    gap:SetScript("OnTextChanged", function(self, user)
        local v = tonumber(self:GetText()); if user and v and v > 0 then db().xpGap = v; ns.Resort() end
    end)
    local gapHint = label(adv, "GameFontDisable", "Blizzard has changed this rule before - if it changes again, update the number here.")
    gapHint:SetPoint("TOPLEFT", 28, ay - 24)
    ay = ay - 62
    local expL = label(adv, "GameFontHighlight", "Forget applicants after")
    expL:SetPoint("TOPLEFT", 28, ay)
    local exp = editbox(adv, 36, true)
    exp:SetPoint("LEFT", expL, "RIGHT", 10, 0)
    local expL2 = label(adv, "GameFontHighlight", "minutes without a new whisper.")
    expL2:SetPoint("LEFT", exp, "RIGHT", 8, 0)
    exp:SetScript("OnShow", function(self) self:SetText(db().expireMin) end)
    exp:SetScript("OnTextChanged", function(self, user)
        local v = tonumber(self:GetText()); if user and v and v > 0 then db().expireMin = v end
    end)

    ay = ay - 56
    section(adv, "Quick replies", ay)
    ay = ay - 34
    local hint = label(adv, "GameFontDisable", "{role} = a role you still need      {dungeon} = your dungeon")
    hint:SetPoint("TOPLEFT", 28, ay)
    ay = ay - 26
    for i = 1, 4 do
        local n = label(adv, "GameFontNormal", i .. ".")
        n:SetPoint("TOPLEFT", 28, ay - 4)
        local e = editbox(adv, OW - 110, false)
        e:SetMaxLetters(200)
        e:SetPoint("TOPLEFT", 52, ay)
        e:SetScript("OnShow", function(self) self:SetText(db().templates[i] or "") end)
        e:SetScript("OnTextChanged", function(self, user) if user then db().templates[i] = self:GetText() end end)
        ay = ay - 32
    end

    ay = ay - 28
    section(adv, "LFG post", ay)
    ay = ay - 36
    local nl = label(adv, "GameFontHighlight", "Extra text added to the end of your post (optional):")
    nl:SetPoint("TOPLEFT", 28, ay)
    local note = editbox(adv, OW - 90, false)
    note:SetMaxLetters(80)
    note:SetPoint("TOPLEFT", 32, ay - 22)
    note:SetScript("OnShow", function(self) self:SetText(db().note or "") end)
    note:SetScript("OnTextChanged", function(self, user) if user then db().note = self:GetText(); refresh() end end)
    ay = ay - 74

    section(adv, "Reset", ay)
    ay = ay - 40
    local resetWin = button(adv, "Reset window sizes and positions", 230, 26)
    resetWin:SetPoint("TOPLEFT", 28, ay)
    resetWin:SetScript("OnClick", function() ns.ResetWindows() end)
    local resetAll = button(adv, "Reset all settings", 160, 26)
    resetAll:SetPoint("LEFT", resetWin, "RIGHT", 12, 0)
    resetAll:SetScript("OnClick", function(self)
        if self.armed then
            ns.ResetSettings()
        else
            self.armed = true
            self:SetText("|cffff5050Click again to confirm|r")
            if C_Timer then C_Timer.After(4, function() self.armed = nil; self:SetText("Reset all settings") end) end
        end
    end)
    tooltip(resetAll, { "Reset all settings", "Puts every Party Mail setting back to default and reloads your UI." })
    ay = ay - 34
    local clearLv = button(adv, "Clear early-leaver list", 230, 26)
    clearLv:SetPoint("TOPLEFT", 28, ay)
    clearLv:SetScript("OnClick", function() ns.ClearLeavers() end)
    ay = ay - 40
    adv:SetHeight(-ay)

    local function layout()
        local gOpen = db().generalOpen ~= false
        local aOpen = db().advancedOpen and true or false
        local y = -6
        genBtn:ClearAllPoints()
        genBtn:SetPoint("TOPLEFT", 20, y)
        genBtn:SetOpen(gOpen, "click to hide", "sounds, alerts, invite reply, your role")
        y = y - 36
        gen:ClearAllPoints()
        gen:SetPoint("TOPLEFT", 0, y)
        gen:SetShown(gOpen)
        if gOpen then y = y - gen:GetHeight() end
        y = y - 14
        advBtn:ClearAllPoints()
        advBtn:SetPoint("TOPLEFT", 20, y)
        advBtn:SetOpen(aOpen, "click to hide", "filters, early leavers, XP rule, quick replies, reset")
        y = y - 36
        adv:ClearAllPoints()
        adv:SetPoint("TOPLEFT", 0, y)
        adv:SetShown(aOpen)
        if aOpen then y = y - adv:GetHeight() end
        local contentH = -y + 12
        content:SetHeight(contentH)

        -- Never taller than the screen; scroll the rest.
        local scale = o:GetScale() or 1
        local screenH = (UIParent:GetHeight() or 768) - 40
        local h = math.min(TOP + contentH + 12, screenH / scale)
        o:SetHeight(h)
        local range = math.max(0, math.floor(contentH - (h - TOP - 12)))
        bar:SetMinMaxValues(0, range)
        bar:SetShown(range > 0)
        if bar:GetValue() > range then bar:SetValue(range) end
        scroll:SetVerticalScroll(math.min(bar:GetValue(), range))
    end
    o.layout = layout
    genBtn:SetScript("OnClick", function() db().generalOpen = not (db().generalOpen ~= false); layout() end)
    advBtn:SetScript("OnClick", function() db().advancedOpen = not db().advancedOpen; layout() end)
    o:SetScript("OnShow", layout)
    layout()
    return o
end

function ns.ResetWindows()
    ns.db.scale, ns.db.optScale = 1, 1
    if frame then
        frame:SetScale(1)
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", 0, 60)
    end
    if optFrame then
        optFrame:SetScale(1)
        optFrame:ClearAllPoints()
        if frame and frame:IsShown() then optFrame:SetPoint("TOPLEFT", frame, "TOPRIGHT", 8, 0) else optFrame:SetPoint("CENTER") end
    end
    ns.Print("Window sizes and positions reset.")
end

function ns.ToggleOptions()
    if not optFrame then
        optFrame = buildOptions()
        optFrame:SetScale(ns.db.optScale or 1)
        if frame and frame:GetRight() then
            optFrame:SetPoint("TOPLEFT", frame, "TOPRIGHT", 8, 0)
        else
            optFrame:SetPoint("CENTER")
        end
    end
    optFrame:SetShown(not optFrame:IsShown())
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

    addSizeControls(frame, close, "scale", W)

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
            items[#items + 1] = { text = t, func = function() ns.SelectDungeon(i) end }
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
        minus:SetScript("OnClick", function() ns.db.need[role] = math.max(0, (ns.db.need[role] or 0) - 1); ns.SaveNeeds(); ns.Resort() end)
        plus:SetScript("OnClick", function() ns.db.need[role] = math.min(9, (ns.db.need[role] or 0) + 1); ns.SaveNeeds(); ns.Resort() end)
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

    local auto = button(frame, "Auto", 48, 24)
    auto:SetPoint("LEFT", frame.channel, "RIGHT", 4, 0)
    auto:SetScript("OnClick", function() ns.AutoFillNeeds() end)
    tooltip(auto, { "Auto-fill", "Fills the open spots in a 5-player group: 1 tank, 1 healer, the rest DPS, minus the roles already in your group.",
        "Set how you count yourself in Options." })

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

    -- Scroll indicator on the right edge of the list (shown only when needed)
    local sb = CreateFrame("Frame", nil, list)
    sb:SetPoint("TOPRIGHT", list, "TOPRIGHT", -4, 0)
    sb:SetSize(8, ROWS * ROW_H)
    local function arrow(dir)
        local b = CreateFrame("Button", nil, sb)
        b:SetSize(12, 12)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.tex:SetTexture(dir == "up" and "Interface\\Buttons\\Arrow-Up-Up" or "Interface\\Buttons\\Arrow-Down-Up")
        b:SetScript("OnClick", function() offset = offset + (dir == "up" and -1 or 1); refresh() end)
        tooltip(b, { dir == "up" and "Scroll up" or "Scroll down", "Or use your mouse wheel over the list." })
        return b
    end
    sb.up = arrow("up")
    sb.up:SetPoint("TOP", sb, "TOP", 0, 2)
    sb.down = arrow("down")
    sb.down:SetPoint("BOTTOM", sb, "BOTTOM", 0, -2)
    sb.track = sb:CreateTexture(nil, "BACKGROUND")
    sb.track:SetColorTexture(1, 1, 1, 0.08)
    sb.track:SetWidth(4)
    sb.track:SetPoint("TOP", sb.up, "BOTTOM", 0, -2)
    sb.track:SetPoint("BOTTOM", sb.down, "TOP", 0, 2)
    sb.thumb = sb:CreateTexture(nil, "ARTWORK")
    sb.thumb:SetColorTexture(0.55, 0.72, 0.9, 0.9)
    sb.thumb:SetWidth(4)
    sb:Hide()
    frame.scrollInd = sb
    frame.empty = label(list, "GameFontDisable")
    frame.empty:SetPoint("CENTER", 0, 20)
    frame.empty:SetWidth(W - 80)

    -- footer
    frame.count = label(frame, "GameFontHighlightSmall")
    frame.count:SetPoint("BOTTOMLEFT", 14, 14)
    frame.more = label(frame, "GameFontDisableSmall")
    frame.more:SetPoint("LEFT", frame.count, "RIGHT", 12, 0)

    local optBtn = button(frame, "Options", 70, 22)
    optBtn:SetPoint("BOTTOMRIGHT", -12, 10)
    optBtn:SetScript("OnClick", function() ns.ToggleOptions() end)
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

function ns.SetScale(s, quiet) applyScale(frame, "scale", s, quiet, "Window") end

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
