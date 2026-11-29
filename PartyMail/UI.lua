-- Party Mail - interface (chat-app style whisper inbox)
local _, ns = ...

local W, H = 820, 540
local LIST_W, ROW_H, MAXROWS = 280, 50, 12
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
local LOGO = "Interface\\AddOns\\PartyMail\\Media\\icon"  -- the "inv" postage stamp logo

local frame
local popup -- shared popup menu
local listOffset, selectedKey = 0, nil

------------------------------------------------------------------------
-- Widget helpers
------------------------------------------------------------------------
local function backdrop(f, r, g, b, a)
    f.baseColor = { r or 0.05, g or 0.06, b or 0.08 }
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
-- Soft, flat buttons (replace the old red Blizzard buttons)
------------------------------------------------------------------------
local STYLE = {
    primary = { 0.20, 0.45, 0.78, 0.95 },
    soft    = { 1, 1, 1, 0.08 },
    good    = { 0.22, 0.55, 0.32, 0.95 },
    danger  = { 0.62, 0.20, 0.20, 0.95 },
    tab     = { 1, 1, 1, 0.04 },
    tabOn   = { 0.20, 0.45, 0.78, 0.45 },
}
local function flat(parent, text, w, h, style)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h or 22)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.10)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER", 0, 0)
    b:SetFontString(fs)
    b:SetText(text or "")
    b:SetPushedTextOffset(0, -1)
    function b:SetStyle(st)
        local c = STYLE[st] or STYLE.soft
        self.bg:SetColorTexture(c[1], c[2], c[3], c[4])
        self.style = st
    end
    b:SetStyle(style or "soft")
    b:SetScript("OnDisable", function(self) self:SetAlpha(0.4) end)
    b:SetScript("OnEnable", function(self) self:SetAlpha(1) end)
    return b
end
-- The options window uses button(); give it the same soft style.
local function button(parent, text, w, h) return flat(parent, text, w, h, "soft") end

local function softBg(f, a)
    local t = f:CreateTexture(nil, "BACKGROUND", nil, -6)
    t:SetAllPoints()
    t:SetColorTexture(1, 1, 1, a or 0.03)
    return t
end

-- Unread badge: a round red bubble with the count, a warm glow on the mailbox icon,
-- and a little bounce whenever the count goes up.
local CIRCLE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local function makeUnreadBadge(parent, iconTex, size, anchorTo, ox, oy)
    local b = CreateFrame("Frame", nil, parent)
    b:SetSize(size, size)
    b:SetPoint("CENTER", anchorTo or parent, "TOPRIGHT", ox or 0, oy or 0)
    b:SetFrameLevel((parent:GetFrameLevel() or 1) + 6)
    local ring = b:CreateTexture(nil, "BACKGROUND")
    ring:SetPoint("TOPLEFT", -1, 1)
    ring:SetPoint("BOTTOMRIGHT", 1, -1)
    ring:SetColorTexture(1, 1, 1, 0.9)
    local circle = b:CreateTexture(nil, "ARTWORK")
    circle:SetAllPoints()
    circle:SetColorTexture(0.86, 0.16, 0.16, 1)
    if circle.SetMask then
        pcall(circle.SetMask, circle, CIRCLE_MASK)
        pcall(ring.SetMask, ring, CIRCLE_MASK)
    end
    b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b.text:SetPoint("CENTER", 0, 0)
    if iconTex then
        local glow = parent:CreateTexture(nil, "OVERLAY")
        glow:SetPoint("TOPLEFT", iconTex, "TOPLEFT", -5, 5)
        glow:SetPoint("BOTTOMRIGHT", iconTex, "BOTTOMRIGHT", 5, -5)
        glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        if glow.SetBlendMode then glow:SetBlendMode("ADD") end
        glow:SetVertexColor(1, 0.8, 0.35)
        b.glow = glow
    end
    if b.CreateAnimationGroup then
        local ag = b:CreateAnimationGroup()
        if ag then
            local up = ag:CreateAnimation("Translation")
            up:SetOffset(0, 5); up:SetDuration(0.12); up:SetOrder(1)
            local down = ag:CreateAnimation("Translation")
            down:SetOffset(0, -5); down:SetDuration(0.18); down:SetOrder(2)
            b.bounce = ag
        end
    end
    b.last = 0
    function b:SetCount(n)
        n = n or 0
        self:SetShown(n > 0)
        if self.glow then self.glow:SetShown(n > 0) end
        self.text:SetText(n > 9 and "9+" or tostring(n))
        if n > self.last and self.bounce and self:IsVisible() then self.bounce:Play() end
        self.last = n
    end
    b:SetCount(0)
    return b
end

local EMPTY_TEXT = {
    all = "No whispers yet - they'll show up here as they arrive.\nTry |cff8fd3ff/pmail demo|r to see how it looks.",
    friends = "Whispers from friends and guildmates land here.",
    group = "Turn on Recruiting or Post LFG.\nReplies land here, best match on top.",
    trade = "Buying, selling and crafting whispers land here.",
    other = "Whispers from everyone else land here.",
}

------------------------------------------------------------------------
-- Conversation list (left)
------------------------------------------------------------------------
local listRows, currentList, visibleRows = {}, {}, 8

local function rolePrefix(app)
    local lo, hi = ns.GetRange()
    local bits = {}
    if app.level then
        local fit = ns.LevelFit(app.level, lo, hi)
        local col = fit == "fit" and "|cff40ff60" or fit == "low" and "|cffff9030" or "|cffffd040"
        bits[#bits + 1] = col .. app.level .. "|r"
        local xp = ns.XPStatus(app.level, lo, hi, ns.db.xpGap)
        if xp == "none" then bits[#bits + 1] = "|cffff4040noXP|r" elseif xp == "partial" then bits[#bits + 1] = "|cffffb030XP-|r" end
    end
    if app.role then bits[#bits + 1] = "|cffd8d8d8" .. ns.ROLE_LABEL[app.role] .. "|r" end
    local lv = ns.LeaverInfo(app.name)
    if lv then bits[#bits + 1] = ("|cffff5050left early x%d|r"):format(lv.n) end
    if app.status == "invited" then bits[#bits + 1] = "|cffffd040invited|r"
    elseif app.status == "joined" then bits[#bits + 1] = "|cff40ff60in group|r"
    elseif app.status == "left" then bits[#bits + 1] = "|cffff9090left|r" end
    return #bits > 0 and (table.concat(bits, "  ") .. "  ") or ""
end

local function selectConversation(app)
    selectedKey = app and app.key or nil
    if app then ns.MarkRead(app) end
    if frame and frame.reply then frame.reply:SetText("") end
    ns.Refresh()
end

local function makeListRow(parent, i)
    local r = CreateFrame("Button", nil, parent)
    r:SetSize(LIST_W, ROW_H - 4)
    r:SetPoint("TOPLEFT", 0, -((i - 1) * ROW_H))
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.06)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(26, 26)
    r.icon:SetPoint("LEFT", 8, 0)
    r.name = label(r, "GameFontNormal")
    r.name:SetPoint("TOPLEFT", 42, -7)
    r.name:SetWidth(LIST_W - 110)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.time = label(r, "GameFontDisableSmall")
    r.time:SetPoint("TOPRIGHT", -10, -8)
    r.preview = label(r, "GameFontDisableSmall")
    r.preview:SetPoint("TOPLEFT", 42, -26)
    r.preview:SetWidth(LIST_W - 74)
    r.preview:SetJustifyH("LEFT")
    r.preview:SetWordWrap(false)
    r.divider = r:CreateTexture(nil, "BORDER")
    r.divider:SetColorTexture(1, 1, 1, 0.05)
    r.divider:SetHeight(1)
    r.divider:SetPoint("BOTTOMLEFT", 8, -2)
    r.divider:SetPoint("BOTTOMRIGHT", -8, -2)
    r.accent = r:CreateTexture(nil, "ARTWORK")
    r.accent:SetColorTexture(0.35, 0.65, 1, 1)
    r.accent:SetWidth(3)
    r.accent:SetPoint("TOPLEFT", 0, 0)
    r.accent:SetPoint("BOTTOMLEFT", 0, 0)
    r.dot = r:CreateTexture(nil, "OVERLAY")
    r.dot:SetSize(18, 14)
    r.dot:SetPoint("BOTTOMRIGHT", -8, 7)
    r.dot:SetColorTexture(0.25, 0.55, 0.95, 1)
    r.count = label(r, "GameFontHighlightSmall")
    r.count:SetPoint("CENTER", r.dot, "CENTER", 0, 0)
    r:SetScript("OnClick", function(self) if self.app then selectConversation(self.app) end end)
    return r
end

local function updateListRow(r, app)
    r.app = app
    if not app then r:Hide() return end
    r:Show()
    local selected = app.key == selectedKey
    r.bg:SetColorTexture(selected and 0.20 or 1, selected and 0.45 or 1, selected and 0.78 or 1, selected and 0.28 or 0.02)
    r.accent:SetShown(selected)
    setClassIcon(r.icon, app.class)
    local cr, cg, cb = classColor(app.class)
    r.name:SetText(app.name)
    r.name:SetTextColor(cr, cg, cb)
    r.time:SetText(ago(app.last))
    local last = app.messages[#app.messages]
    local msg = last and ((last.dir == "out" and "|cff8fd3ffYou:|r " or "") .. last.text) or ""
    r.preview:SetText((app.category == "group" and rolePrefix(app) or "") .. msg)
    local u = app.unread or 0
    r.dot:SetShown(u > 0)
    r.count:SetText(u > 0 and tostring(u) or "")
end

------------------------------------------------------------------------
-- Conversation view (right): header, message bubbles, reply box
------------------------------------------------------------------------
local bubbles = {}

local function getBubble(i)
    local b = bubbles[i]
    if b then return b end
    b = CreateFrame("Frame", nil, frame.threadChild)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.text = label(b, "GameFontHighlight")
    b.text:SetPoint("TOPLEFT", 9, -7)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(true)
    b.time = label(frame.threadChild, "GameFontDisableSmall")
    bubbles[i] = b
    return b
end

local function renderThread(app)
    local paneW = frame.pane:GetWidth() or (W - LIST_W - 36)
    local maxW = math.floor((paneW - 40) * 0.72)
    local y = -10
    local n = app and #app.messages or 0
    for i = 1, n do
        local m = app.messages[i]
        local b = getBubble(i)
        b.text:SetWidth(maxW)
        b.text:SetText(m.text)
        local tw = math.min(maxW, math.ceil(b.text:GetStringWidth() or maxW))
        b.text:SetWidth(tw)
        local th = math.ceil(b.text:GetStringHeight() or 14)
        b:SetSize(tw + 18, th + 14)
        b:ClearAllPoints()
        b.time:ClearAllPoints()
        if m.dir == "out" then
            b:SetPoint("TOPRIGHT", frame.threadChild, "TOPRIGHT", -12, y)
            b.bg:SetColorTexture(0.20, 0.42, 0.72, 0.90)
            b.time:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", -2, -2)
            b.time:SetText("You - " .. ago(m.t))
        else
            b:SetPoint("TOPLEFT", frame.threadChild, "TOPLEFT", 10, y)
            b.bg:SetColorTexture(1, 1, 1, 0.10)
            b.time:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 2, -2)
            b.time:SetText(ago(m.t))
        end
        b:Show()
        b.time:Show()
        y = y - (th + 14) - 20
    end
    for i = n + 1, #bubbles do bubbles[i]:Hide(); bubbles[i].time:Hide() end
    local contentH = -y + 4
    frame.threadChild:SetHeight(contentH)
    local viewH = frame.threadScroll:GetHeight() or 300
    frame.threadMax = math.max(0, contentH - viewH)
    if frame.threadStick ~= false then frame.threadScroll:SetVerticalScroll(frame.threadMax) end
end

local function updatePane(app)
    local p = frame.pane
    p.empty:SetShown(not app)
    p.content:SetShown(app and true or false)
    if not app then
        p.empty:SetText(#currentList > 0 and "Pick a conversation on the left." or EMPTY_TEXT[ns.db.tab or "all"])
        return
    end
    setClassIcon(p.icon, app.class)
    local cr, cg, cb = classColor(app.class)
    p.name:SetText(app.name)
    p.name:SetTextColor(cr, cg, cb)
    local bits = {}
    local cls = app.classLocal or (app.class and (app.class:sub(1, 1) .. app.class:sub(2):lower()))
    if app.level then bits[#bits + 1] = "Level " .. app.level end
    if cls then bits[#bits + 1] = cls end
    bits[#bits + 1] = ns.TAB_LABEL[app.category or "other"]
    local sub = table.concat(bits, "  -  ")
    if app.category == "group" then
        local lo, hi = ns.GetRange()
        local xp = ns.XPStatus(app.level, lo, hi, ns.db.xpGap)
        if xp == "none" then sub = sub .. "  |cffff5050- too high, nobody would get XP|r"
        elseif xp == "partial" then sub = sub .. "  |cffffb030- lowest enemies give no XP|r" end
    end
    local lv = ns.LeaverInfo(app.name)
    if lv then sub = sub .. ("  |cffff5050- left early %dx before|r"):format(lv.n) end
    p.sub:SetText(sub)

    -- role picker only for LFG applicants
    local possible = ns.PossibleRoles(app)
    for role, rb in pairs(p.roles) do
        rb:SetShown(app.category == "group")
        if app.role == role then rb.tex:SetAlpha(1); rb.tex:SetDesaturated(false)
        elseif possible[role] then rb.tex:SetAlpha(0.45); rb.tex:SetDesaturated(true)
        else rb.tex:SetAlpha(0.08); rb.tex:SetDesaturated(true) end
    end
    p.invite:SetText(app.status == "invited" and "Invite again" or app.status == "joined" and "In group" or "Invite")
    p.invite:SetEnabled(app.status ~= "joined")
    p.who:SetShown(app.levelSource ~= "game")
    renderThread(app)
end

------------------------------------------------------------------------
-- Refresh everything
------------------------------------------------------------------------
local function refresh()
    if not frame then return end
    local db = ns.db
    local tab = db.tab or "all"

    -- settle which conversation is open first, so the unread counts below are current
    currentList = ns.List(tab)
    local selApp = selectedKey and ns.applicants[selectedKey]
    local inTab = false
    for _, a in ipairs(currentList) do if a == selApp then inTab = true break end end
    if not inTab then selApp = currentList[1]; selectedKey = selApp and selApp.key end
    if selApp and frame:IsShown() and (selApp.unread or 0) > 0 then
        selApp.unread = 0
        if selApp.status == "new" then selApp.status = "seen" end
    end
    ns.unseen = ns.Unread("all")

    -- tabs with unread counts
    for _, t in ipairs(ns.TABS) do
        local b = frame.tabs[t]
        local u = ns.Unread(t)
        b:SetText(ns.TAB_LABEL[t] .. (u > 0 and ("  |cff8fd3ff" .. u .. "|r") or ""))
        b:SetStyle(t == tab and "tabOn" or "tab")
        if b.under then b.under:SetShown(t == tab) end
    end

    -- recruiting bar only on the Groups tab
    local rb = frame.recruitBar
    local showRB = tab == "group"
    rb:SetShown(showRB)
    local top = showRB and -154 or -80
    frame.body:ClearAllPoints()
    frame.body:SetPoint("TOPLEFT", 12, top)
    frame.body:SetPoint("BOTTOMRIGHT", -12, 14)
    if showRB then
        rb.recruit:SetText(db.recruiting and "Recruiting" or "Not recruiting")
        rb.recruit:SetStyle(db.recruiting and "good" or "soft")
        local lo, hi, dname = ns.GetRange()
        rb.dungeon:SetText(dname .. "  |cff999999" .. lo .. "-" .. hi .. "|r  v")
        local custom = (ns.DUNGEONS[db.dungeon] or ns.DUNGEONS[1]).lo == nil
        rb.customLo:SetShown(custom); rb.customHi:SetShown(custom); rb.customDash:SetShown(custom)
        for _, role in ipairs(ns.ROLES) do rb.needText[role]:SetText(db.need[role] or 0) end
        rb.channel:SetText("in: " .. (db.channel or ns.DefaultChannel() or "?"))
        local st, who, lvl = ns.PartyXP()
        if st == "none" then
            rb.xp:SetText(("|cffff5050XP warning:|r %s (%d) is too high - nobody gets XP in %s."):format(who or "?", lvl or 0, dname))
        elseif st == "partial" then
            rb.xp:SetText(("|cffffb030XP note:|r %s (%d) - the lowest enemies in %s give no XP."):format(who or "?", lvl or 0, dname))
        else
            rb.xp:SetText(("|cff40ff60Party XP OK|r for %s"):format(dname))
        end
    end

    -- conversation list
    local bodyH = (H - (showRB and 154 or 80) - 14)
    visibleRows = math.max(1, math.min(MAXROWS, math.floor(bodyH / ROW_H)))
    local n = #currentList
    listOffset = math.max(0, math.min(listOffset, n - visibleRows))
    for i = 1, MAXROWS do
        updateListRow(listRows[i], i <= visibleRows and currentList[i + listOffset] or nil)
    end
    frame.listEmpty:SetShown(false) -- the conversation pane already shows the empty message

    -- list scroll indicator
    local sb = frame.listInd
    local extra = n - visibleRows
    sb:SetShown(extra > 0)
    if extra > 0 then
        local trackH = visibleRows * ROW_H - 32
        sb:SetHeight(visibleRows * ROW_H)
        local thumbH = math.max(14, trackH * visibleRows / n)
        sb.thumb:SetHeight(thumbH)
        sb.thumb:ClearAllPoints()
        sb.thumb:SetPoint("TOP", sb.track, "TOP", 0, -((trackH - thumbH) * listOffset / extra))
        sb.up:SetAlpha(listOffset > 0 and 1 or 0.25)
        sb.down:SetAlpha(listOffset < extra and 1 or 0.25)
    end

    updatePane(selApp)
    if frame.unread then frame.unread:SetCount(ns.unseen or 0) end
    if ns.UpdateMinimap then ns.UpdateMinimap() end
end
ns.Refresh = refresh

function ns.IsViewing(app)
    return frame and frame:IsShown() and app and app.key == selectedKey and (ns.db.tab == "all" or ns.db.tab == app.category)
end

function ns.RemoveConversation(app)
    if not app then return end
    ns.applicants[app.key] = nil
    if selectedKey == app.key then selectedKey = nil end
    ns.Resort()
end

function ns.SetTab(t)
    ns.db.tab = t
    listOffset = 0
    selectedKey = nil
    if frame and frame.threadScroll then frame.threadStick = true end
    refresh()
end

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
        { "Quiet mode: keep whispers out of your chat window (read and answer them in Party Mail)", "quiet" },
        { "Play a sound when someone new whispers you", "sound" },
        { "Flash the game's taskbar icon when someone whispers (handy when you're tabbed out)", "flash" },
        { "Open Party Mail when someone answers your LFG post", "autoOpen" },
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
    y = y - 40
    do
        local opL = label(gen, "GameFontHighlight", "Window background opacity:")
        opL:SetPoint("TOPLEFT", 30, y)
        local sl = CreateFrame("Slider", nil, gen)
        sl:SetOrientation("HORIZONTAL")
        sl:SetSize(220, 16)
        sl:SetPoint("LEFT", opL, "RIGHT", 14, 0)
        sl:SetMinMaxValues(30, 100)
        sl:SetValueStep(5)
        if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
        sl:EnableMouse(true)
        local track = sl:CreateTexture(nil, "BACKGROUND")
        track:SetColorTexture(1, 1, 1, 0.12)
        track:SetHeight(4)
        track:SetPoint("LEFT", 0, 0)
        track:SetPoint("RIGHT", 0, 0)
        local thumb = sl:CreateTexture(nil, "OVERLAY")
        thumb:SetColorTexture(0.45, 0.72, 1, 1)
        thumb:SetSize(10, 16)
        sl:SetThumbTexture(thumb)
        local val = label(gen, "GameFontHighlight", "100%")
        val:SetPoint("LEFT", sl, "RIGHT", 12, 0)
        sl:SetScript("OnShow", function(self)
            local v = math.floor((db().opacity or 1) * 100 + 0.5)
            self:SetValue(v); val:SetText(v .. "%")
        end)
        sl:SetScript("OnValueChanged", function(self, v)
            v = math.floor(v / 5 + 0.5) * 5
            val:SetText(v .. "%")
            db().opacity = v / 100
            if ns.ApplyOpacity then ns.ApplyOpacity() end
        end)
        sl:SetScript("OnMouseWheel", function(self, d) self:SetValue((self:GetValue() or 100) + d * 5) end)
        sl:EnableMouseWheel(true)
        tooltip(sl, { "Background opacity", "Makes the Party Mail windows see-through. Text stays fully readable. 100% is solid." })
        y = y - 40
    end
    checkbox(gen, "Show a floating Party Mail button on screen (drag it anywhere; click to open or close)",
        function() return db().floatButton end,
        function(v) db().floatButton = v; if ns.UpdateFloat then ns.UpdateFloat() end end, y)
    y = y - 40
    local keyL = label(gen, "GameFontHighlight", "Key to open and close Party Mail:")
    keyL:SetPoint("TOPLEFT", 30, y)
    local keyB = button(gen, "", 150, 24)
    keyB:SetPoint("LEFT", keyL, "RIGHT", 10, 0)
    local keyHint = label(gen, "GameFontDisable", "")
    keyHint:SetPoint("LEFT", keyB, "RIGHT", 10, 0)
    local function showKey()
        keyB:SetText(ns.GetToggleKey() or "|cff999999Not set|r")
        keyHint:SetText("click, then press a key")
    end
    keyB:SetScript("OnShow", showKey)
    keyB:SetScript("OnClick", function(self)
        if InCombatLockdown and InCombatLockdown() then ns.Print("You can't change key bindings in combat.") return end
        self.capturing = true
        self:SetText("|cffffd040Press a key...|r")
        keyHint:SetText("Esc cancels, Backspace clears")
        self:EnableKeyboard(true)
        if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(false) end
    end)
    keyB:SetScript("OnKeyDown", function(self, key)
        if not self.capturing then return end
        if key == "LSHIFT" or key == "RSHIFT" or key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" then return end
        self.capturing = nil
        self:EnableKeyboard(false)
        if key == "ESCAPE" then showKey() return end
        if key == "BACKSPACE" or key == "DELETE" then ns.SetToggleKey(nil) showKey() return end
        local combo = (IsAltKeyDown and IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown and IsControlKeyDown() and "CTRL-" or "")
            .. (IsShiftKeyDown and IsShiftKeyDown() and "SHIFT-" or "") .. key
        ns.SetToggleKey(combo)
        showKey()
    end)
    tooltip(keyB, { "Key binding", "Click, then press the key you want (for example P, or SHIFT-M).",
        "You can also set it in the game's Key Bindings menu under AddOns > Party Mail." })
    y = y - 34
    gen:SetHeight(-y)

    ---------------------------------------------------------------- Advanced (collapsible)
    local advBtn = collapsible("Advanced")
    local adv = CreateFrame("Frame", nil, content)
    adv:SetWidth(CW)

    local ay = -10
    section(adv, "Groups tab", ay)
    ay = ay - 36
    do
        local get, set = flag("smartFilter")
        checkbox(adv, "While recruiting, only whispers that look like LFG replies go in Groups (\"inv\", \"+\", a class, role or level)", get, set, ay)
        ay = ay - 40
        local fl = label(adv, "GameFontDisable", "Friends and guildmates always go to Friends & Guild, and trade talk to Trade.")
        fl:SetPoint("TOPLEFT", 28, ay)
        ay = ay - 40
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
    local expL = label(adv, "GameFontHighlight", "Forget LFG applicants after")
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
        advBtn:SetOpen(aOpen, "click to hide", "groups tab, early leavers, XP rule, quick replies, reset")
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
        frame:SetPoint("CENTER", 0, 40)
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
    frame:SetPoint("CENTER", 0, 40)
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    backdrop(frame, 0.05, 0.06, 0.08, 1)
    -- soft drop shadow
    local shadow = CreateFrame("Frame", nil, frame)
    shadow:SetPoint("TOPLEFT", -8, 8)
    shadow:SetPoint("BOTTOMRIGHT", 8, -10)
    shadow:SetFrameLevel(math.max(0, (frame:GetFrameLevel() or 1) - 1))
    local sht = shadow:CreateTexture(nil, "BACKGROUND")
    sht:SetAllPoints()
    sht:SetColorTexture(0, 0, 0, 0.35)
    frame.shadow = sht
    -- gentle gradient band behind the title and tabs
    local band = frame:CreateTexture(nil, "BACKGROUND", nil, -5)
    band:SetPoint("TOPLEFT", 3, -3)
    band:SetPoint("TOPRIGHT", -3, -3)
    band:SetHeight(72)
    band:SetColorTexture(1, 1, 1, 1)
    if band.SetGradient and CreateColor then
        pcall(band.SetGradient, band, "VERTICAL", CreateColor(0.06, 0.08, 0.12, 0), CreateColor(0.16, 0.26, 0.42, 0.55))
    else
        band:SetColorTexture(0.12, 0.18, 0.28, 0.35)
    end
    frame.band = band
    local accent = frame:CreateTexture(nil, "ARTWORK")
    accent:SetColorTexture(0.35, 0.6, 0.95, 0.6)
    accent:SetHeight(1)
    accent:SetPoint("TOPLEFT", 12, -72)
    accent:SetPoint("TOPRIGHT", -12, -72)
    if UISpecialFrames then table.insert(UISpecialFrames, "PartyMailFrame") end
    if frame.CreateAnimationGroup then
        local ag = frame:CreateAnimationGroup()
        if ag then
            local a = ag:CreateAnimation("Alpha")
            a:SetFromAlpha(0); a:SetToAlpha(1); a:SetDuration(0.15)
            frame.fade = ag
        end
    end

    -- title row
    local icon = frame:CreateTexture(nil, "ARTWORK")
    icon:SetSize(22, 22)
    icon:SetPoint("TOPLEFT", 14, -11)
    icon:SetTexture(LOGO)
    frame.unread = makeUnreadBadge(frame, icon, 15, icon, 1, 1)
    local title = label(frame, "GameFontNormalLarge", "Party Mail")
    title:SetTextColor(0.953, 0.910, 0.824)  -- logo cream
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    local sub = label(frame, "GameFontDisableSmall", "Whisper Inbox & LFG Helper")
    sub:SetTextColor(0.878, 0.408, 0.333)  -- logo post red, lifted for dark backgrounds
    sub:SetPoint("LEFT", title, "RIGHT", 10, -1)
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -2, -2)
    local opt = flat(frame, "Options", 70, 22, "soft")
    opt:SetPoint("RIGHT", close, "LEFT", -6, 0)
    opt:SetScript("OnClick", function() ns.ToggleOptions() end)
    local clear = flat(frame, "Clear tab", 70, 22, "soft")
    clear:SetPoint("RIGHT", opt, "LEFT", -6, 0)
    clear:SetScript("OnClick", function()
        for _, app in ipairs(ns.List(ns.db.tab or "all")) do ns.applicants[app.key] = nil end
        selectedKey = nil
        ns.Resort()
    end)
    tooltip(clear, { "Clear tab", "Removes every conversation in this tab." })

    -- tabs
    frame.tabs = {}
    local widths = { all = 60, friends = 130, group = 90, trade = 74, other = 120 }
    local x = 12
    for _, t in ipairs(ns.TABS) do
        local b = flat(frame, ns.TAB_LABEL[t], widths[t], 26, "tab")
        b:SetPoint("TOPLEFT", x, -44)
        b:SetScript("OnClick", function() ns.SetTab(t) end)
        b.under = b:CreateTexture(nil, "OVERLAY")
        b.under:SetColorTexture(0.45, 0.72, 1, 1)
        b.under:SetHeight(2)
        b.under:SetPoint("BOTTOMLEFT", 0, 0)
        b.under:SetPoint("BOTTOMRIGHT", 0, 0)
        frame.tabs[t] = b
        x = x + widths[t] + 4
    end

    -- recruiting bar (Groups tab)
    local rb = CreateFrame("Frame", nil, frame)
    rb:SetPoint("TOPLEFT", 12, -78)
    rb:SetPoint("TOPRIGHT", -12, -78)
    rb:SetHeight(68)
    softBg(rb, 0.04)
    frame.recruitBar = rb
    rb.recruit = flat(rb, "", 120, 24, "soft")
    rb.recruit:SetPoint("TOPLEFT", 8, -6)
    rb.recruit:SetScript("OnClick", function() ns.SetRecruiting(not ns.db.recruiting) end)
    tooltip(rb.recruit, { "Recruiting", "While on, whispers that look like LFG replies land in this tab, best match on top." })
    rb.dungeon = flat(rb, "", 220, 24, "soft")
    rb.dungeon:SetPoint("LEFT", rb.recruit, "RIGHT", 6, 0)
    rb.dungeon:SetScript("OnClick", function(self)
        local items = {}
        for i, d in ipairs(ns.DUNGEONS) do
            local t = d.lo and ("%s |cff888888%d-%d|r"):format(d.name, d.lo, d.hi) or "Custom level range..."
            items[#items + 1] = { text = t, func = function() ns.SelectDungeon(i) end }
        end
        showPopup(self, items, 2)
    end)
    tooltip(rb.dungeon, { "Dungeon", "Sets the level range used for level fit and the XP check.", "Ranges are approximate - pick Custom to type your own." })
    local function numBox(parent)
        local e = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
        e:SetSize(26, 20); e:SetAutoFocus(false); e:SetNumeric(true); e:SetMaxLetters(2)
        e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        return e
    end
    rb.customLo = numBox(rb)
    rb.customLo:SetPoint("LEFT", rb.dungeon, "RIGHT", 12, 0)
    rb.customDash = label(rb, "GameFontHighlight", "-")
    rb.customDash:SetPoint("LEFT", rb.customLo, "RIGHT", 2, 0)
    rb.customHi = numBox(rb)
    rb.customHi:SetPoint("LEFT", rb.customDash, "RIGHT", 8, 0)
    rb.customLo:SetScript("OnShow", function(self) self:SetText(ns.db.customLo) end)
    rb.customHi:SetScript("OnShow", function(self) self:SetText(ns.db.customHi) end)
    rb.customLo:SetScript("OnTextChanged", function(self, user)
        local v = tonumber(self:GetText()); if user and v and v > 0 then ns.db.customLo = v; ns.Resort() end end)
    rb.customHi:SetScript("OnTextChanged", function(self, user)
        local v = tonumber(self:GetText()); if user and v and v > 0 then ns.db.customHi = v; ns.Resort() end end)
    rb.channel = flat(rb, "in: ?", 140, 24, "soft")
    rb.channel:SetPoint("TOPRIGHT", -8, -6)
    rb.channel:SetScript("OnClick", function(self)
        local items = {}
        for _, c in ipairs(ns.Channels()) do
            items[#items + 1] = { text = c.id .. ". " .. c.name, func = function() ns.db.channel = c.name; refresh() end }
        end
        if #items == 0 then items[1] = { text = "No channels joined", func = function() end } end
        showPopup(self, items, 1)
    end)
    rb.post = flat(rb, "Post LFG", 84, 24, "primary")
    rb.post:SetPoint("RIGHT", rb.channel, "LEFT", -6, 0)
    rb.post:SetScript("OnClick", function() ns.Post() end)
    tooltip(rb.post, function()
        local p = ns.BuildPost()
        return { "Post LFG", p or "Set what you need first.", "One click = one message (30s cooldown). Turns recruiting on." }
    end)

    rb.needText = {}
    local needL = label(rb, "GameFontNormalSmall", "Need:")
    needL:SetPoint("TOPLEFT", 10, -44)
    local nx = 50
    for _, role in ipairs(ns.ROLES) do
        local ic = roleIcon(rb, role, 18)
        ic:SetPoint("TOPLEFT", nx, -39)
        local minus = flat(rb, "-", 18, 18, "soft")
        minus:SetPoint("LEFT", ic, "RIGHT", 3, 0)
        local val = label(rb, "GameFontHighlight", "0")
        val:SetPoint("LEFT", minus, "RIGHT", 4, 0)
        val:SetWidth(14)
        local plus = flat(rb, "+", 18, 18, "soft")
        plus:SetPoint("LEFT", val, "RIGHT", 4, 0)
        minus:SetScript("OnClick", function() ns.db.need[role] = math.max(0, (ns.db.need[role] or 0) - 1); ns.SaveNeeds(); ns.Resort() end)
        plus:SetScript("OnClick", function() ns.db.need[role] = math.min(9, (ns.db.need[role] or 0) + 1); ns.SaveNeeds(); ns.Resort() end)
        rb.needText[role] = val
        nx = nx + 90
    end
    local auto = flat(rb, "Auto", 50, 20, "soft")
    auto:SetPoint("TOPLEFT", nx + 4, -38)
    auto:SetScript("OnClick", function() ns.AutoFillNeeds() end)
    tooltip(auto, { "Auto-fill", "Fills the open spots in a 5-player group: 1 tank, 1 healer, the rest DPS, minus who's already in your group.", "Set how you count yourself in Options." })
    rb.xp = label(rb, "GameFontHighlightSmall")
    rb.xp:SetPoint("LEFT", auto, "RIGHT", 14, 0)
    rb.xp:SetPoint("RIGHT", rb, "RIGHT", -10, 0)
    rb.xp:SetJustifyH("LEFT")
    rb.xp:SetWordWrap(false)

    -- body: list (left) + conversation (right)
    local body = CreateFrame("Frame", nil, frame)
    frame.body = body
    body:SetPoint("TOPLEFT", 12, -80)
    body:SetPoint("BOTTOMRIGHT", -12, 14)

    local list = CreateFrame("Frame", nil, body)
    list:SetPoint("TOPLEFT", 0, 0)
    list:SetPoint("BOTTOMLEFT", 0, 0)
    list:SetWidth(LIST_W + 12)
    softBg(list, 0.02)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta) listOffset = listOffset - delta; refresh() end)
    for i = 1, MAXROWS do listRows[i] = makeListRow(list, i) end
    frame.listEmpty = label(list, "GameFontDisable")
    frame.listEmpty:SetPoint("CENTER", 0, 20)
    frame.listEmpty:SetWidth(LIST_W - 30)

    -- slim scroll indicator for the list
    local sb = CreateFrame("Frame", nil, list)
    sb:SetPoint("TOPRIGHT", list, "TOPRIGHT", -1, 0)
    sb:SetSize(10, 300)
    local function arrow(dir)
        local b = CreateFrame("Button", nil, sb)
        b:SetSize(12, 12)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.tex:SetTexture(dir == "up" and "Interface\\Buttons\\Arrow-Up-Up" or "Interface\\Buttons\\Arrow-Down-Up")
        b:SetScript("OnClick", function() listOffset = listOffset + (dir == "up" and -1 or 1); refresh() end)
        tooltip(b, { dir == "up" and "Scroll up" or "Scroll down", "Or use your mouse wheel over the list." })
        return b
    end
    sb.up = arrow("up"); sb.up:SetPoint("TOP", sb, "TOP", 0, 2)
    sb.down = arrow("down"); sb.down:SetPoint("BOTTOM", sb, "BOTTOM", 0, -2)
    sb.track = sb:CreateTexture(nil, "BACKGROUND")
    sb.track:SetColorTexture(1, 1, 1, 0.08)
    sb.track:SetWidth(4)
    sb.track:SetPoint("TOP", sb.up, "BOTTOM", 0, -2)
    sb.track:SetPoint("BOTTOM", sb.down, "TOP", 0, 2)
    sb.thumb = sb:CreateTexture(nil, "ARTWORK")
    sb.thumb:SetColorTexture(0.55, 0.72, 0.9, 0.9)
    sb.thumb:SetWidth(4)
    sb:Hide()
    frame.listInd = sb

    -- conversation pane
    local p = CreateFrame("Frame", nil, body)
    frame.pane = p
    p:SetPoint("TOPLEFT", list, "TOPRIGHT", 10, 0)
    p:SetPoint("BOTTOMRIGHT", 0, 0)
    softBg(p, 0.03)
    p.empty = label(p, "GameFontDisable")
    p.empty:SetPoint("CENTER", 0, 10)
    p.empty:SetWidth(360)
    p.content = CreateFrame("Frame", nil, p)
    p.content:SetAllPoints()
    local c = p.content

    p.icon = c:CreateTexture(nil, "ARTWORK")
    p.icon:SetSize(30, 30)
    p.icon:SetPoint("TOPLEFT", 12, -10)
    p.name = label(c, "GameFontNormalLarge")
    p.name:SetPoint("TOPLEFT", 52, -10)
    p.sub = label(c, "GameFontDisableSmall")
    p.sub:SetPoint("TOPLEFT", 52, -30)
    p.sub:SetWidth(300)
    p.sub:SetJustifyH("LEFT")
    p.sub:SetWordWrap(false)

    p.remove = flat(c, "x", 24, 22, "soft")
    p.remove:SetPoint("TOPRIGHT", -10, -12)
    p.remove:SetScript("OnClick", function() ns.RemoveConversation(ns.applicants[selectedKey or ""]) end)
    tooltip(p.remove, { "Remove conversation", "Takes it out of Party Mail. No message is sent." })
    p.who = flat(c, "Who", 44, 22, "soft")
    p.who:SetPoint("RIGHT", p.remove, "LEFT", -6, 0)
    p.who:SetScript("OnClick", function() local a = ns.applicants[selectedKey or ""]; if a then ns.WhoLookup(a) end end)
    tooltip(p.who, { "Look up level", "Runs a /who for this player to confirm their level and class." })
    p.invite = flat(c, "Invite", 86, 22, "good")
    p.invite:SetPoint("RIGHT", p.who, "LEFT", -6, 0)
    p.invite:SetScript("OnClick", function() local a = ns.applicants[selectedKey or ""]; if a then ns.Invite(a) end end)
    tooltip(p.invite, function()
        return { "Invite", ns.db.inviteReply and "Invites them and sends your first quick reply." or "Invites them to your group." }
    end)
    p.roles = {}
    local prev = p.invite
    for k = #ns.ROLES, 1, -1 do
        local role = ns.ROLES[k]
        local rbtn = CreateFrame("Button", nil, c)
        rbtn:SetSize(20, 20)
        rbtn:SetPoint("RIGHT", prev, "LEFT", -4, 0)
        rbtn.tex = roleIcon(rbtn, role, 20)
        rbtn.tex:SetAllPoints()
        rbtn:SetScript("OnClick", function() local a = ns.applicants[selectedKey or ""]; if a then ns.SetRole(a, role) end end)
        tooltip(rbtn, { "Set role: " .. ns.ROLE_LABEL[role] })
        p.roles[role] = rbtn
        prev = rbtn
    end
    local line = c:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(1, 1, 1, 0.08)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", 10, -50)
    line:SetPoint("TOPRIGHT", -10, -50)

    -- messages
    local ts = CreateFrame("ScrollFrame", nil, c)
    ts:SetPoint("TOPLEFT", 0, -54)
    ts:SetPoint("BOTTOMRIGHT", 0, 48)
    local tc = CreateFrame("Frame", nil, ts)
    tc:SetSize(W - LIST_W - 46, 10)
    ts:SetScrollChild(tc)
    ts:EnableMouseWheel(true)
    ts:SetScript("OnMouseWheel", function(self, delta)
        local v = math.max(0, math.min(frame.threadMax or 0, self:GetVerticalScroll() - delta * 40))
        self:SetVerticalScroll(v)
        frame.threadStick = v >= (frame.threadMax or 0) - 2 -- follow new messages only when at the bottom
    end)
    frame.threadScroll, frame.threadChild = ts, tc

    -- reply bar
    local reply = CreateFrame("EditBox", nil, c)
    reply:SetHeight(30)
    reply:SetPoint("BOTTOMLEFT", 10, 10)
    reply:SetPoint("BOTTOMRIGHT", -146, 10)
    reply:SetAutoFocus(false)
    reply:SetMaxLetters(255)
    if ChatFontNormal then reply:SetFontObject(ChatFontNormal) end
    reply:SetTextInsets(10, 10, 0, 0)
    local rbg = reply:CreateTexture(nil, "BACKGROUND")
    rbg:SetAllPoints()
    rbg:SetColorTexture(0, 0, 0, 0.45)
    reply.hint = label(reply, "GameFontDisable", "Write a reply...")
    reply.hint:SetPoint("LEFT", 10, 0)
    reply:SetScript("OnTextChanged", function(self) self.hint:SetShown(self:GetText() == "") end)
    reply:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local glow = reply:CreateTexture(nil, "BORDER")
    glow:SetColorTexture(0.35, 0.65, 1, 0.9)
    glow:SetHeight(2)
    glow:SetPoint("BOTTOMLEFT", 0, 0)
    glow:SetPoint("BOTTOMRIGHT", 0, 0)
    glow:Hide()
    reply:SetScript("OnEditFocusGained", function() glow:Show(); rbg:SetColorTexture(0, 0, 0, 0.65) end)
    reply:SetScript("OnEditFocusLost", function() glow:Hide(); rbg:SetColorTexture(0, 0, 0, 0.45) end)
    local function send()
        local a = ns.applicants[selectedKey or ""]
        local text = reply:GetText()
        if a and text and text ~= "" then
            ns.SendReply(a, text)
            reply:SetText("")
            frame.threadStick = true
        end
    end
    reply:SetScript("OnEnterPressed", send)
    frame.reply = reply
    local sendB = flat(c, "Send", 64, 30, "primary")
    sendB:SetPoint("BOTTOMRIGHT", -10, 10)
    sendB:SetScript("OnClick", send)
    local quick = flat(c, "Quick", 64, 30, "soft")
    quick:SetPoint("RIGHT", sendB, "LEFT", -6, 0)
    quick:SetScript("OnClick", function(self)
        local a = ns.applicants[selectedKey or ""]
        if not a then return end
        local items = {}
        for idx, tpl in ipairs(ns.db.templates) do
            if tpl ~= "" then items[#items + 1] = { text = ns.FillTemplate(tpl, a), func = function() ns.Reply(a, idx) end } end
        end
        showPopup(self, items, 1)
    end)
    tooltip(quick, { "Quick replies", "Send one of your saved replies (edit them in Options)." })

    addSizeControls(frame, close, "scale", W)

    frame:SetScript("OnShow", function()
        if frame.fade then frame.fade:Play() end
        frame.threadStick = true
        refresh()
        if C_Timer and not frame.ticker then frame.ticker = C_Timer.NewTicker(5, refresh) end
    end)
    frame:SetScript("OnHide", function()
        hidePopup()
        if frame.ticker then frame.ticker:Cancel(); frame.ticker = nil end
        if frame.reply then frame.reply:ClearFocus() end
    end)
end

function ns.SetScale(s, quiet) applyScale(frame, "scale", s, quiet, "Window") end

-- Background opacity (text and buttons stay solid).
local function fadeBg(f, a)
    if not f or not f.baseColor then return end
    local c = f.baseColor
    if f.solidBg then f.solidBg:SetColorTexture(c[1], c[2], c[3], a) end
    if f.SetBackdropColor then f:SetBackdropColor(c[1], c[2], c[3], a) end
end
function ns.ApplyOpacity()
    local a = math.max(0.3, math.min(1, ns.db.opacity or 1))
    fadeBg(frame, a)
    if frame and frame.shadow then frame.shadow:SetAlpha(a) end
    if frame and frame.band then frame.band:SetAlpha(a) end
    fadeBg(_G.PartyMailOptionsFrame, a)
end

function ns.Show()
    if not frame then
        build()
        frame:SetScale(ns.db.scale or 1)
        ns.ApplyOpacity()
    end
    frame:Show()
    refresh()
end
function ns.Toggle()
    if not frame then build() end
    if frame:IsShown() then frame:Hide() else ns.Show() end
end

------------------------------------------------------------------------
-- Minimap button with an unread badge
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
    ic:SetTexture(LOGO)
    local border = mm:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    mm.unread = makeUnreadBadge(mm, ic, 14, ic, 3, 3)
    mm.dot = mm:CreateTexture(nil, "OVERLAY")
    mm.dot:SetSize(7, 7)
    mm.dot:SetPoint("BOTTOMLEFT", 5, 5)
    mm.dot:SetColorTexture(0.25, 1, 0.4, 1)
    tooltip(mm.dot, { "Recruiting for a group" })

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
            ("%d conversations, %d unread"):format(#ns.order, ns.unseen),
            "Left-click: open   Right-click: LFG recruiting on/off   Drag: move" }
    end)
    placeMinimap()
end

------------------------------------------------------------------------
-- Optional floating button (drag anywhere, click to open/close)
------------------------------------------------------------------------
local fb
local function buildFloat()
    fb = CreateFrame("Button", "PartyMailFloatButton", UIParent)
    fb:SetSize(40, 40)
    fb:SetFrameStrata("MEDIUM")
    fb:SetMovable(true)
    fb:SetClampedToScreen(true)
    fb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    fb:RegisterForDrag("LeftButton")
    local bg = fb:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.06, 0.08, 0.85)
    local ic = fb:CreateTexture(nil, "ARTWORK")
    ic:SetPoint("TOPLEFT", 3, -3)
    ic:SetPoint("BOTTOMRIGHT", -3, 3)
    ic:SetTexture(LOGO)
    local hl = fb:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.15)
    fb.unread = makeUnreadBadge(fb, ic, 18, fb, -3, -3)
    fb:SetScript("OnClick", function(_, btn)
        if btn == "RightButton" then ns.SetRecruiting(not ns.db.recruiting) else ns.Toggle() end
    end)
    fb:SetScript("OnDragStart", function(self) self:StartMoving() end)
    fb:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint()
        ns.db.floatPos = { point or "CENTER", rel or "CENTER", x or 0, y or 0 }
    end)
    tooltip(fb, function()
        return { "Party Mail", ("%d unread"):format(ns.unseen or 0),
            "Left-click: open / close   Right-click: LFG recruiting on/off   Drag: move" }
    end)
    local p = ns.db.floatPos
    fb:ClearAllPoints()
    if p then fb:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else fb:SetPoint("CENTER", UIParent, "CENTER", 0, -200) end
end

function ns.UpdateFloat()
    if ns.db.floatButton and not fb then buildFloat() end
    if not fb then return end
    fb:SetShown(ns.db.floatButton and true or false)
    fb.unread:SetCount(ns.unseen or 0)
end

function ns.UpdateMinimap()
    if ns.UpdateFloat then ns.UpdateFloat() end
    if not mm then return end
    mm:SetShown(not ns.db.minimap.hide)
    mm.unread:SetCount(ns.unseen or 0)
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
        if ns.db.autoOpen and needed and ns.db.recruiting and (not frame or not frame:IsShown()) then
            ns.db.tab = "group"
            ns.Show()
        end
    end
    ns.UpdateMinimap()
end
