local _, BM = ...
local C = {
    bg = { .055, .065, .08, 1 }, panel = { .085, .10, .125, 1 },
    row = { .105, .12, .145, 1 }, selected = { .20, .18, .13, 1 },
    border = { .23, .27, .32, 1 }, gold = { .91, .73, .43 },
    text = { .91, .92, .94 }, muted = { .58, .64, .71 },
    green = { .45, .80, .65 }, red = { .91, .48, .43 },
}
local W, H = 1008, 568
local PAGE_W, PAGE_H = 976, 416
local window
local quality = { [1] = C.text, [2] = { .40, .82, .39 }, [3] = { .36, .65, 1 }, [4] = { .74, .48, .95 } }
local classCoords = {
    WARRIOR = { 0, .25, 0, .25 }, MAGE = { .25, .5, 0, .25 }, ROGUE = { .5, .75, 0, .25 },
    DRUID = { .75, 1, 0, .25 }, HUNTER = { 0, .25, .25, .5 }, PRIEST = { .5, .75, .25, .5 },
    WARLOCK = { .75, 1, .25, .5 }, PALADIN = { 0, .25, .5, .75 }, SHAMAN = { .25, .5, .25, .5 },
}
local function label(parent, x, y, w, h, value, size, color, align)
    local f = parent:CreateFontString(nil, "OVERLAY")
    f:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size or 12, "")
    f:SetPoint("TOPLEFT", x, -y); f:SetSize(w, h)
    f:SetJustifyH(align or "LEFT"); f:SetJustifyV("MIDDLE")
    f:SetWordWrap(false); f:SetText(value or ""); f:SetTextColor(unpack(color or C.text))
    return f
end
local function surface(parent, x, y, w, h, color, kind)
    local f = CreateFrame(kind or "Frame", nil, parent, "BackdropTemplate")
    f:SetPoint("TOPLEFT", x, -y); f:SetSize(w, h)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(unpack(color or C.panel)); f:SetBackdropBorderColor(unpack(C.border))
    return f
end
local function tooltip(owner, title, lines)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT"); GameTooltip:SetText(title, unpack(C.gold))
    for _, line in ipairs(lines or {}) do GameTooltip:AddLine(line, .8, .84, .9, true) end
    GameTooltip:Show()
end
local function button(parent, x, y, w, h, title, click)
    local b = surface(parent, x, y, w, h, C.row, "Button")
    b.label = label(b, 5, 0, w - 10, h, title, 11, C.text, "CENTER")
    b:SetScript("OnClick", click)
    b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(unpack(C.gold)) end)
    b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(unpack(C.border)); GameTooltip:Hide() end)
    return b
end
local function active(b, yes)
    b:SetBackdropColor(unpack(yes and C.selected or C.row))
    b.label:SetTextColor(unpack(yes and C.gold or C.muted))
end
local function icon(parent, x, y, size, texture)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetPoint("TOPLEFT", x, -y); t:SetSize(size, size)
    t:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
    return t
end
local function setClass(texture, class)
    texture:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
    texture:SetTexCoord(unpack(classCoords[class] or classCoords.WARRIOR))
end
local function scroll(parent, x, y, w, h)
    local sf = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", x, -y); sf:SetSize(w - 24, h)
    local child = CreateFrame("Frame", nil, sf); child:SetSize(w - 26, h)
    sf:SetScrollChild(child); sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, delta)
        self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScroll() - delta * 36, self:GetVerticalScrollRange())))
    end)
    sf.content, sf.contentWidth, sf.viewportHeight = child, w - 26, h
    return sf
end
local function stat(parent, x, w, title, accent)
    local f = surface(parent, x, 0, w, 42)
    f.title = label(f, 10, 3, w - 20, 13, title, 9, C.muted)
    f.value = label(f, 10, 17, w - 20, 22, "", 18, accent or C.gold)
    return f
end
local function members(query, sort, period, ascending)
    return BM.FilterMembers(query, sort, period, ascending, BM.State.partyOnly)
end
local function selectMember(id) BM.State.member = id; BM.Refresh() end
local function fillMember(row, m)
    row.member = m
    row.name:SetText(m.name); row.name:SetTextColor(unpack(BM.ClassColors[m.class] or C.muted))
    active(row, BM.State.member == m.id)
end
local function memberRow(parent, y, w, height)
    local row = button(parent, 0, y, w, height, "", function(r) selectMember(r.member.id) end)
    row.name = label(row, 8, 2, w - 16, 16, "", 11)
    row.sub = label(row, 8, 18, w - 16, 13, "", 9, C.muted)
    return row
end
local function rowsFor(page, list, factory, fill, rowHeight)
    local sf = page.scroll
    for _, r in ipairs(page.rows) do r:Hide() end
    for i, m in ipairs(list) do
        if not page.rows[i] then page.rows[i] = factory(sf.content, (i - 1) * rowHeight, sf.contentWidth) end
        local r = page.rows[i]; fill(r, m, i); r:Show()
    end
    sf.content:SetHeight(math.max(sf.viewportHeight, #list * rowHeight))
    sf:SetVerticalScroll(math.min(sf:GetVerticalScroll(), math.max(0, #list * rowHeight - sf.viewportHeight)))
    page.empty:SetShown(#list == 0)
    page.details:SetShown(#list > 0)
end
local function createPVP(parent)
    local p = CreateFrame("Frame", nil, parent); p:SetAllPoints(); p.rows = {}
    p.total = stat(p, 0, 246, "QUALIFYING KILLS")
    p.ganks = stat(p, 256, 246, "GRAY-PLAYER GANKS", C.red)
    for _, card in ipairs({ p.total, p.ganks }) do
        card:EnableMouse(true)
        card:SetScript("OnEnter", function(self)
            tooltip(self, "World PvP killing blows", { "Tracked since installing the live addon, including your pet.", "Qualifying: non-gray enemies at your level minus 5 or higher.", "Gray enemies count as ganks; unknown levels stay unclassified.", "Battlegrounds, arenas and other instances are excluded.", "Last 7 days uses UTC days. Counters are reported by members." })
        end)
        card:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    p.leader = stat(p, 512, 252, "TOP OF THE BOARD", C.green)
    p.week = button(p, 774, 0, 110, 42, "Last 7 days", function() BM.State.period = "week"; BM.Refresh() end)
    p.all = button(p, 894, 0, 82, 42, "All time", function() BM.State.period = "all"; BM.Refresh() end)
    local panel = surface(p, 0, 54, 594, 362)
    label(panel, 4, 0, 24, 26, "#", 10, C.muted, "CENTER")
    local function sort(key)
        if BM.State.pvpSort == key then BM.State.ascending = not BM.State.ascending
        else BM.State.pvpSort, BM.State.ascending = key, key == "name" end
        BM.Refresh()
    end
    p.headers = {
        name = button(panel, 32, 4, 294, 26, "Member", function() sort("name") end),
        kills = button(panel, 336, 4, 108, 26, "Qualifying", function() sort("kills") end),
        ganks = button(panel, 454, 4, 108, 26, "Ganks", function() sort("ganks") end),
    }
    p.scroll = scroll(panel, 4, 36, 586, 320)
    p.empty = label(panel, 8, 150, 578, 36, "No members match these filters.", 12, C.muted, "CENTER")
    local d = surface(p, 606, 54, 370, 362); p.details = d
    p.detailName = label(d, 14, 10, 342, 24, "", 15)
    p.detailSub = label(d, 14, 38, 342, 20, "", 10, C.muted)
    p.encounters = {}
    for i = 1, 6 do
        local y = 70 + (i - 1) * 40
        p.encounters[i] = { name = label(d, 14, y, 342, 19, "", 13),
            sub = label(d, 14, y + 19, 235, 16, "", 11, C.muted),
            kind = label(d, 251, y + 19, 105, 16, "", 11, C.green, "RIGHT") }
    end
    button(d, 14, 320, 342, 30, "View gear snapshot", function() BM.ShowTab("gear") end)
    function p:Refresh()
        local ranking = members("", "kills", BM.State.period)
        local total = BM.Totals(BM.State.period, ranking)
        self.total.value:SetText(total.snapshots > 0 and total.kills or "--"); self.ganks.value:SetText(total.snapshots > 0 and total.ganks or "--")
        self.leader.title:SetText(BM.State.partyOnly and "TOP OF YOUR PARTY" or "TOP OF THE BOARD")
        self.leader.value:SetText(ranking[1] and BM.Kills(ranking[1], BM.State.period) and (ranking[1].name:match("^([^%-]+)") .. " / " .. BM.Kills(ranking[1], BM.State.period)) or "No snapshots")
        active(self.week, BM.State.period == "week"); active(self.all, BM.State.period == "all")
        for key, b in pairs(self.headers) do active(b, key == BM.State.pvpSort) end
        local ranks = {}; for i, m in ipairs(ranking) do ranks[m.id] = i end
        rowsFor(self, members(BM.State.query, BM.State.pvpSort, BM.State.period, BM.State.ascending), function(par, y, width)
            local row = button(par, 0, y, width, 36, "", function(r) selectMember(r.member.id) end)
            row.rank = label(row, 0, 0, 24, 36, "", 12, C.gold, "CENTER")
            row.name = label(row, 32, 2, 292, 17, "", 12)
            row.sub = label(row, 32, 20, 292, 14, "", 10, C.muted)
            row.kills = label(row, 332, 0, 108, 36, "", 15, C.text, "CENTER")
            row.ganks = label(row, 450, 0, 108, 36, "", 15, C.red, "CENTER")
            return row
        end, function(row, m)
            fillMember(row, m); row.rank:SetText(m.hasSnapshot and ranks[m.id] or "--")
            row.sub:SetText("Lv " .. m.level .. " " .. m.className .. " / " .. m.age)
            row.kills:SetText(BM.Kills(m, BM.State.period) or "--"); row.ganks:SetText(BM.Ganks(m, BM.State.period) or "--")
        end, 38)
        local m = BM.GetMember(BM.State.member)
        if not m then return end
        self.detailName:SetText(m.name); self.detailName:SetTextColor(unpack(BM.ClassColors[m.class] or C.muted))
        self.detailSub:SetText(m.hasSnapshot and ("Recent killing blows / " .. m.age) or "Waiting for this member to share")
        for i, row in ipairs(self.encounters) do
            local k = m.kills[i]
            row.name:SetText(k and (k.name .. (k.level and " (" .. k.level .. ")" or "")) or (i == 1 and "No recorded encounters" or ""))
            row.sub:SetText(k and (k.zone .. " / " .. k.age) or "")
            row.kind:SetText(k and k.kind or ""); row.kind:SetTextColor(unpack(k and k.kind == "Gank" and C.red or k and k.kind == "Qualifying" and C.green or C.muted))
        end
    end
    return p
end
local function createQuests(parent)
    local p = CreateFrame("Frame", nil, parent); p:SetAllPoints(); p.rows = {}; p.dungeonButtons = {}
    local side = surface(p, 0, 0, 204, PAGE_H)
    label(side, 10, 7, 184, 20, "DUNGEON QUESTS", 10, C.gold)
    p.dungeonScroll = scroll(side, 6, 34, 192, 374)
    for i, d in ipairs(BM.Dungeons) do
        local id = d.id
        local b = button(p.dungeonScroll.content, 0, (i - 1) * 51, p.dungeonScroll.contentWidth, 48, "", function()
            BM.State.dungeon, BM.State.quest = id, 1; BM.Refresh()
        end)
        local title = label(b, 7, 1, 152, 31, d.name, 12); title:SetWordWrap(true)
        label(b, 7, 32, 152, 14, d.range, 10, C.muted)
        b:SetScript("OnEnter", function(self) tooltip(self, d.name, { d.range, #d.quests .. " quests" }) end)
        b.listOffset = (i - 1) * 51
        p.dungeonButtons[id] = b
    end
    p.dungeonScroll.content:SetHeight(#BM.Dungeons * 51)
    local panel = surface(p, 216, 0, 760, PAGE_H)
    p.title = label(panel, 12, 8, 730, 26, "", 16)
    p.pageText = label(panel, 12, 40, 620, 24, "", 10, C.muted, "RIGHT")
    local function changePage(delta)
        local dungeon = BM.GetDungeon(BM.State.dungeon)
        local page = math.floor(((BM.State.quest or 1) - 1) / 4) + delta
        if page >= 0 and page * 4 < #dungeon.quests then BM.State.quest = page * 4 + 1; BM.Refresh() end
    end
    p.previous = button(panel, 642, 38, 48, 26, "<", function() changePage(-1) end)
    p.next = button(panel, 698, 38, 48, 26, ">", function() changePage(1) end)
    label(panel, 12, 72, 205, 31, "MEMBER", 9, C.muted)
    p.questHeaders = {}
    for i = 1, 4 do
        local h = button(panel, 228 + (i - 1) * 124, 70, 120, 32, "", function() end)
        h.label:SetFont(STANDARD_TEXT_FONT, 11, ""); h.label:SetWordWrap(true)
        h:SetScript("OnEnter", function(self) if self.quest then tooltip(self, self.quest.name, { "Quest #" .. self.quest.id }) end end)
        p.questHeaders[i] = h
    end
    p.scroll = scroll(panel, 8, 108, 744, 192)
    p.empty = label(panel, 10, 164, 734, 36, "No members match these filters.", 12, C.muted, "CENTER")
    local d = surface(panel, 8, 312, 744, 96, C.bg); p.details = d
    p.detailTitle = label(d, 10, 4, 722, 24, "", 14, C.gold)
    p.detailStatus = label(d, 10, 29, 722, 18, "", 12)
    p.detailObjective = label(d, 10, 50, 722, 19, "", 11, C.muted)
    p.detailPrerequisite = label(d, 10, 72, 722, 18, "", 11, C.muted)
    function p:Refresh()
        local dungeon = BM.GetDungeon(BM.State.dungeon)
        BM.State.dungeon = dungeon.id
        if self.lastDungeon ~= dungeon.id then
            local y, sf = self.dungeonButtons[dungeon.id].listOffset, self.dungeonScroll
            local top = sf:GetVerticalScroll()
            if y < top then top = y elseif y + 48 > top + sf.viewportHeight then top = y + 48 - sf.viewportHeight end
            sf:SetVerticalScroll(math.max(0, math.min(top, sf:GetVerticalScrollRange())))
            self.lastDungeon = dungeon.id
        end
        BM.State.quest = math.max(1, math.min(BM.State.quest or 1, #dungeon.quests))
        local offset = math.floor((BM.State.quest - 1) / 4) * 4
        self.title:SetText(dungeon.name .. " / " .. dungeon.range)
        self.pageText:SetText(#dungeon.quests > 0 and ("Quests " .. (offset + 1) .. "-" .. math.min(offset + 4, #dungeon.quests) .. " of " .. #dungeon.quests) or "No quests catalogued")
        self.previous:SetEnabled(offset > 0); self.next:SetEnabled(offset + 4 < #dungeon.quests)
        for id, b in pairs(self.dungeonButtons) do active(b, id == dungeon.id) end
        for i, header in ipairs(self.questHeaders) do
            local quest = dungeon.quests[offset + i]; header.quest = quest
            header.label:SetText(quest and quest.short or ""); header:SetShown(quest ~= nil)
        end
        rowsFor(self, members(BM.State.query, "name", "week", true), function(par, y, width)
            local row = button(par, 0, y, width, 30, "", function(r) selectMember(r.member.id) end)
            row.name = label(row, 5, 0, 208, 30, "", 12)
            row.cells = {}
            for q = 1, 4 do
                local cell = button(row, 220 + (q - 1) * 124, 1, 120, 28, "", function(self)
                    BM.State.member, BM.State.quest = row.member.id, self.questIndex; BM.Refresh()
                end)
                cell:SetScript("OnEnter", function(self)
                    local d = BM.GetDungeon(BM.State.dungeon)
                    local quest = d.quests[self.questIndex]
                    if quest then tooltip(self, quest.name, { row.member.name, BM.Statuses[row.member.quests[d.id][self.questIndex].status].label, "Click for details" }) end
                end)
                row.cells[q] = cell
            end
            return row
        end, function(row, m)
            fillMember(row, m); row.name:SetText(m.name .. " / " .. m.level)
            for q, cell in ipairs(row.cells) do
                local index = offset + q; cell.questIndex = index
                local state = m.quests[dungeon.id][index]
                cell:SetShown(state ~= nil)
                if state then
                    local s = BM.Statuses[state.status]
                    cell.label:SetText(s.short); cell.label:SetTextColor(unpack(s.color))
                    cell:SetBackdropColor(unpack(m.id == BM.State.member and index == BM.State.quest and C.selected or C.row))
                end
            end
        end, 32)
        local m, q = BM.GetMember(BM.State.member), BM.State.quest
        if not m then return end
        local quest, state = dungeon.quests[q], m.quests[dungeon.id][q]
        self.details:SetShown(quest ~= nil and not self.empty:IsShown())
        if not quest then return end
        self.detailTitle:SetText(m.name .. " / " .. quest.name)
        self.detailStatus:SetText(BM.Statuses[state.status].label .. (state.progress and " - " .. state.progress or ""))
        self.detailStatus:SetTextColor(unpack(BM.Statuses[state.status].color))
        self.detailObjective:SetText(quest.objective and ("Objective: " .. quest.objective) or
            ("Quest #" .. quest.id .. " / Level " .. quest.minLevel .. "+ / " .. (quest.faction or "Both factions") .. (quest.class and (" / " .. quest.class) or "")))
        self.detailPrerequisite:SetText("Snapshot: " .. m.age .. (quest.prereq and (" / prerequisite quest #" .. quest.prereq) or " / further requirements not confirmed"))
    end
    return p
end
local function createGold(parent)
    local p = CreateFrame("Frame", nil, parent); p:SetAllPoints(); p.rows = {}
    p.total = stat(p, 0, 316, "KNOWN GUILD BALANCES")
    p.average = stat(p, 328, 320, "AVERAGE KNOWN BALANCE", C.text)
    p.richest = stat(p, 660, 316, "LARGEST BALANCE", C.green)
    local panel = surface(p, 0, 54, 594, 362)
    label(panel, 12, 4, 258, 26, "MEMBER", 10, C.muted)
    label(panel, 276, 4, 142, 26, "BALANCE", 10, C.gold, "RIGHT")
    label(panel, 426, 4, 130, 26, "UPDATED", 10, C.muted, "RIGHT")
    p.scroll = scroll(panel, 4, 36, 586, 320)
    p.empty = label(panel, 8, 156, 578, 36, "No members match these filters.", 12, C.muted, "CENTER")
    local d = surface(p, 606, 54, 370, 362); p.details = d
    p.name = label(d, 16, 12, 338, 28, "", 15)
    p.balance = label(d, 16, 48, 338, 32, "", 20, C.gold)
    p.updated = label(d, 16, 86, 338, 20, "", 10, C.muted)
    label(d, 16, 126, 338, 20, "DAILY BALANCE OBSERVATIONS (UTC)", 9, C.muted)
    p.bars = {}
    for i = 1, 7 do
        local y = 165 + (i - 1) * 26
        local bar = CreateFrame("StatusBar", nil, d)
        bar:SetPoint("TOPLEFT", 72, -y); bar:SetSize(168, 12)
        bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        bar:SetStatusBarColor(unpack(C.gold)); bar:SetMinMaxValues(0, 1)
        label(d, 16, y - 3, 48, 18, i == 7 and "Today" or (7 - i) .. "d ago", 9, C.muted)
        p.bars[i] = { bar = bar, value = label(d, 248, y - 3, 106, 18, "", 11, C.text, "RIGHT") }
    end
    function p:Refresh()
        local roster = members("", "gold")
        local total, richest = BM.Totals("week", roster), roster[1]
        self.total.title:SetText(BM.State.partyOnly and "KNOWN PARTY BALANCES" or "KNOWN GUILD BALANCES")
        self.total.value:SetText(total.balances > 0 and BM.Money(total.gold, true) or "Unknown")
        self.average.value:SetText(total.balances > 0 and BM.Money(math.floor(total.gold / total.balances), true) or "Unknown")
        self.richest.value:SetText(richest and richest.gold and (richest.name:match("^([^%-]+)") .. " / " .. BM.Money(richest.gold, true)) or "No snapshots")
        rowsFor(self, members(BM.State.query, "gold"), function(par, y, width)
            local row = memberRow(par, y, width, 36)
            row.name:SetWidth(258); row.sub:SetWidth(258)
            row.money = label(row, 272, 0, 142, 36, "", 12, C.gold, "RIGHT")
            row.age = label(row, 422, 0, 130, 36, "", 10, C.muted, "RIGHT")
            return row
        end, function(row, m)
            fillMember(row, m); row.sub:SetText("Lv " .. m.level .. " " .. m.className)
            row.money:SetText(BM.Money(m.gold)); row.age:SetText(m.age)
        end, 38)
        local m = BM.GetMember(BM.State.member)
        if not m then return end
        self.name:SetText(m.name); self.name:SetTextColor(unpack(BM.ClassColors[m.class] or C.muted))
        self.balance:SetText(BM.Money(m.gold)); self.updated:SetText("Last snapshot: " .. m.age)
        local maximum = 1; for _, value in pairs(m.history) do maximum = math.max(maximum, value) end
        for i, b in ipairs(self.bars) do b.bar:SetValue((m.history[i] or 0) / maximum); b.value:SetText(BM.Money(m.history[i], true)) end
    end
    return p
end
local function gearSlot(parent, x, y, w, h)
    local b = button(parent, x, y, w, h, "", function() end)
    b.icon = icon(b, 5, (h - 26) / 2, 26)
    b.slot = label(b, 38, 1, w - 45, 13, "", 10, C.muted)
    b.name = label(b, 38, 14, w - 45, h - 15, "", 12)
    b:SetScript("OnEnter", function(self)
        local item = self.item; if not item then return end
        self:SetBackdropBorderColor(unpack(C.gold))
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if item.link then
            GameTooltip:SetHyperlink(item.link)
        else
            GameTooltip:SetText(item.empty and "Empty " .. item.slot:lower() .. " slot" or "No equipment snapshot", unpack(C.muted))
        end
        GameTooltip:Show()
    end)
    return b
end
local function createGear(parent)
    local p = CreateFrame("Frame", nil, parent); p:SetAllPoints(); p.rows = {}; p.slots = {}
    local side = surface(p, 0, 0, 204, PAGE_H)
    p.scroll = scroll(side, 6, 8, 192, 400)
    p.empty = label(side, 6, 176, 190, 40, "No matching members.", 11, C.muted, "CENTER")
    local panel = surface(p, 216, 0, 760, PAGE_H); p.details = panel
    p.name = label(panel, 12, 8, 390, 30, "", 16)
    p.age = label(panel, 426, 8, 322, 30, "", 10, C.muted, "RIGHT")
    for i = 1, 16 do
        p.slots[i] = gearSlot(panel, i <= 8 and 10 or 502, 50 + ((i - 1) % 8) * 39, 248, 35)
    end
    for i = 17, 19 do p.slots[i] = gearSlot(panel, 10 + (i - 17) * 248, 370, 244, 36) end
    p.portrait = icon(panel, 344, 98, 72)
    p.level = label(panel, 262, 186, 236, 26, "", 13, C.text, "CENTER")
    p.spec = label(panel, 262, 218, 236, 20, "", 11, C.muted, "CENTER")
    p.zone = label(panel, 262, 246, 236, 20, "", 10, C.muted, "CENTER")
    p.xpFrame = CreateFrame("Frame", nil, panel)
    p.xpFrame:SetPoint("TOPLEFT", 280, -287); p.xpFrame:SetSize(200, 56)
    p.xpTitle = label(p.xpFrame, 0, 0, 200, 16, "", 10, C.gold, "CENTER")
    p.xpBar = surface(p.xpFrame, 0, 20, 200, 12, C.row, "StatusBar")
    p.xpBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    p.xpBar:SetStatusBarColor(.48, .38, .78); p.xpBar:SetMinMaxValues(0, 1)
    p.xpText = label(p.xpFrame, 0, 37, 200, 16, "", 10, C.text, "CENTER")
    p.xpFrame:EnableMouse(true)
    p.xpFrame:SetScript("OnEnter", function(self)
        local m = self.member; if not m then return end
        local lines = { "Last snapshot: " .. m.age }
        if m.xp ~= nil then
            lines[#lines + 1] = string.format("%d XP remaining to level %d.", m.xpMax - m.xp, m.level + 1)
        else lines[#lines + 1] = "No XP for this level yet. The member needs the updated addon and a fresh sync." end
        tooltip(self, "Experience", lines)
    end)
    p.xpFrame:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function p:Refresh()
        rowsFor(self, members(BM.State.query, "name", "week", true), function(par, y, width)
            return memberRow(par, y, width, 34)
        end, function(row, m)
            fillMember(row, m); row.sub:SetText("Lv " .. m.level .. " " .. m.className)
        end, 36)
        local m = BM.GetMember(BM.State.member)
        if not m then return end
        self.name:SetText(m.name); self.name:SetTextColor(unpack(BM.ClassColors[m.class] or C.muted))
        self.age:SetText((m.online and "Online" or "Offline") .. " / " .. m.age)
        setClass(self.portrait, m.class)
        self.level:SetText("Level " .. m.level .. " " .. m.className)
        self.spec:SetText(m.hasSnapshot and "Shared by member" or "Waiting for snapshot"); self.zone:SetText(m.zone)
        self.xpFrame.member = m
        self.xpFrame:SetShown(type(m.level) == "number" and m.level < BM.MAX_LEVEL)
        self.xpTitle:SetText("XP PROGRESS")
        self.xpBar:SetShown(m.xp ~= nil)
        self.xpBar:SetValue(m.xp ~= nil and m.xp / m.xpMax or 0)
        if m.xp ~= nil then
            self.xpTitle:SetText(string.format("To level %d / %.1f%%", m.level + 1, m.xp / m.xpMax * 100))
            self.xpText:SetText(string.format("%d / %d XP", m.xp, m.xpMax))
        else self.xpText:SetText("XP not shared yet") end
        for i, slot in ipairs(self.slots) do
            local item = m.gear[i]; slot.item = item
            slot.slot:SetText(item.slot); slot.icon:SetTexture(item.icon)
            slot.icon:SetDesaturated(item.empty == true); slot.icon:SetAlpha(item.empty and .25 or 1)
            slot.name:SetText(item.empty and "Empty slot" or item.name)
            slot.name:SetTextColor(unpack(item.empty and C.muted or quality[item.quality] or C.text))
        end
    end
    return p
end
local function recipeName(id)
    local name = BM.Read(C_Spell and C_Spell.GetSpellName, id)
    if not name and C_Spell and C_Spell.GetSpellInfo then
        local info = BM.Read(C_Spell.GetSpellInfo, id)
        if type(info) == "table" then name = info.name end
    end
    if not name then name = BM.Read(GetSpellInfo, id) end
    name = BM.Text(name, 160)
    if name ~= "" then return name end
end

local function compareRecipeLabels(left, right)
    if strcmputf8i then return strcmputf8i(left, right) end
    left, right = left:lower(), right:lower()
    if left == right then return 0 end
    return left < right and -1 or 1
end

-- Build paths only for categories present in the selected character's book.
-- Native category order is uiOrder then localized name, with subcategories
-- before any recipes attached directly to their parent.
local function recipeGroups(skill, query)
    local definitions = skill and skill.categories or {}
    local root = { children = {}, items = {}, count = 0 }
    local nodes, visiting = {}, {}
    local function groupFor(id)
        if nodes[id] then return nodes[id] end
        local def = definitions[id]
        if not def or visiting[id] then return end
        visiting[id] = true
        local parent = groupFor(def.parentID) or root
        visiting[id] = nil
        local node = { id = id, name = def.name, order = def.order or 0, parent = parent,
            heading = true, count = 0, children = {}, items = {},
            matches = parent.matches or (query ~= "" and def.name:lower():find(query, 1, true) ~= nil) }
        parent.children[#parent.children + 1] = node
        nodes[id] = node
        return node
    end
    local uncategorized = { id = 0, name = next(definitions) and "Uncategorized recipes" or "Recipes without category data",
        other = true, heading = true, count = 0, parent = root, children = {}, items = {} }
    uncategorized.matches = query ~= "" and uncategorized.name:lower():find(query, 1, true) ~= nil
    root.children[1] = uncategorized
    return root, function(id) return groupFor(id) or uncategorized end
end

local function sortRecipeGroups(node)
    table.sort(node.children, function(a, b)
        if a.other ~= b.other then return b.other == true end
        if a.order ~= b.order then return a.order < b.order end
        local names = compareRecipeLabels(a.name, b.name)
        if names ~= 0 then return names < 0 end
        return a.id < b.id
    end)
    for _, child in ipairs(node.children) do sortRecipeGroups(child) end
    table.sort(node.items, function(a, b)
        local names = compareRecipeLabels(a.name, b.name)
        if names ~= 0 then return names < 0 end
        return a.id < b.id
    end)
end

-- The profession ID is shared across client languages. Only the chosen
-- crafter's full recipe book needs to be loaded to draw the page.
local function professionGroups(roster)
    local byID, groups = {}, {}
    for _, m in ipairs(roster) do
        for _, skill in ipairs(BM.GetProfessionSummary(m) or {}) do
            local group = byID[skill.id]
            if not group then
                group = { id = skill.id, name = skill.name, members = {} }
                byID[skill.id] = group
                groups[#groups + 1] = group
            elseif m.id == BM.SelfID then
                group.name = skill.name
            end
            group.members[#group.members + 1] = { member = m, rank = skill.rank, maxRank = skill.maxRank }
        end
    end
    table.sort(groups, function(a, b)
        local order = compareRecipeLabels(a.name, b.name)
        if order ~= 0 then return order < 0 end
        return a.id < b.id
    end)
    return groups, byID
end

local function bySkill(a, b)
    if a.rank ~= b.rank then return a.rank > b.rank end
    local order = compareRecipeLabels(a.member.name, b.member.name)
    if order ~= 0 then return order < 0 end
    return a.member.id < b.member.id
end

local function createProfessions(parent)
    local p = CreateFrame("Frame", nil, parent); p:SetAllPoints()
    p.rows, p.skills, p.recipeRows = {}, {}, {}
    p.collapsed = {}
    local names, requested = {}, {}
    local w, h = parent:GetWidth(), parent:GetHeight()
    local skillW, sideW = 196, 244
    local detailW = w - skillW - sideW - 16
    local recipeW = detailW - 12
    local skills = surface(p, 0, 0, skillW, h)
    label(skills, 8, 5, skillW-16, 19, "PROFESSIONS", 11, C.gold)
    p.skillScroll = scroll(skills, 4, 29, skillW-8, h-35)
    p.noSkills = label(skills, 8, h/2-20, skillW-16, 40, "No shared professions.", 11, C.muted, "CENTER")
    local side = surface(p, skillW+8, 0, sideW, h)
    label(side, 8, 5, 95, 19, "MEMBERS", 11, C.gold)
    label(side, 108, 5, sideW-118, 19, "Highest skill first", 10, C.muted, "RIGHT")
    p.scroll = scroll(side, 4, 29, sideW-8, h-35)
    p.empty = label(side, 6, h/2-20, sideW-12, 40, "No matching members.", 12, C.muted, "CENTER")
    p.details = surface(p, skillW+sideW+16, 0, detailW, h)
    p.memberName = label(p.details, 10, 2, detailW-160, 28, "", 16)
    p.dataAge = label(p.details, detailW-158, 2, 148, 28, "", 10, C.muted, "RIGHT")
    local recipes = surface(p.details, 6, 33, recipeW, h-39, C.bg)
    p.recipeTitle = label(recipes, 8, 4, recipeW-140, 23, "Learned recipes", 14, C.gold)
    p.count = label(recipes, recipeW-128, 4, 119, 23, "", 11, C.muted, "RIGHT")
    local box = surface(recipes, 8, 32, recipeW-16, 27, C.row)
    local search = CreateFrame("EditBox", nil, box)
    search:SetPoint("LEFT", 7, 0); search:SetSize(recipeW-60, 25); search:SetFontObject("GameFontHighlight")
    search:SetAutoFocus(false); search:SetMaxLetters(80)
    local hint = label(box, 7, 0, recipeW-60, 27, "Filter recipes or categories", 12, C.muted)
    button(box, recipeW-43, 2, 24, 23, "x", function() search:SetText(""); search:ClearFocus() end)
    p.recipeSearch = search
    p.recipeScroll = scroll(recipes, 6, 66, recipeW-12, h-111)
    p.notice = label(recipes, 12, 74, recipeW-32, 110, "", 12, C.muted, "CENTER")
    p.notice:SetWordWrap(true)
    local rowHeight = 25
    for i = 1, math.ceil(p.recipeScroll.viewportHeight / rowHeight) + 1 do
        local row = button(p.recipeScroll.content, 0, 0, p.recipeScroll.contentWidth, rowHeight - 1, "", function(self)
            if self.heading and p.lastQuery == "" then
                local id = self.heading.id
                p.collapsed[id] = not p.collapsed[id]
                p:LayoutRecipes(false)
            end
        end)
        row.label:SetJustifyH("LEFT")
        row.count = label(row, p.recipeScroll.contentWidth-54, 0, 45, rowHeight-1, "", 10, C.muted, "RIGHT")
        row:SetScript("OnEnter", function(self)
            if self.heading then
                tooltip(self, self.heading.name, { self.heading.count .. " learned recipes" })
                return
            end
            if not self.recipe then return end
            if names[self.recipe.id] and GameTooltip.SetSpellByID then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetSpellByID(self.recipe.id); GameTooltip:Show()
            else tooltip(self, self.recipe.name, { "Recipe spell #" .. self.recipe.id }) end
        end)
        p.recipeRows[i] = row
    end
    function p:DrawRecipes()
        local first = math.floor(self.recipeScroll:GetVerticalScroll() / rowHeight) + 1
        for i, row in ipairs(self.recipeRows) do
            local index = first + i - 1
            local entry = self.displayRows and self.displayRows[index]
            row.heading = entry and entry.heading and entry or nil
            row.recipe = entry and not entry.heading and entry or nil
            row:SetShown(entry ~= nil)
            if entry then
                row:SetPoint("TOPLEFT", 0, -(index - 1) * rowHeight)
                local inset = 6 + math.min(entry.depth or 0, 8) * 12
                row.label:SetPoint("TOPLEFT", inset, 0)
                row.label:SetWidth(self.recipeScroll.contentWidth - inset - (entry.heading and 60 or 6))
                row.label:SetTextColor(unpack(entry.heading and C.gold or C.text))
                row:SetBackdropColor(unpack(entry.heading and C.panel or C.row))
                row.count:SetShown(entry.heading == true)
                local prefix = ""
                if entry.heading then
                    row.count:SetText(tostring(entry.count))
                    if self.lastQuery == "" then prefix = self.collapsed[entry.id] and "+  " or "−  " end
                end
                row.label:SetText(prefix .. entry.name)
            end
        end
    end
    p.recipeScroll:HookScript("OnVerticalScroll", function() p:DrawRecipes() end)
    function p:LayoutRecipes(reset)
        self.displayRows, self.results = {}, {}
        local function append(node, depth, expanded)
            for _, child in ipairs(node.children) do
                if child.count > 0 then
                    child.depth = depth
                    if expanded then self.displayRows[#self.displayRows + 1] = child end
                    append(child, depth + 1, expanded and (self.lastQuery ~= "" or not self.collapsed[child.id]))
                end
            end
            for _, recipe in ipairs(node.items) do
                recipe.depth = depth
                self.results[#self.results + 1] = recipe
                if expanded then self.displayRows[#self.displayRows + 1] = recipe end
            end
        end
        append(self.tree, 0, true)
        local height = math.max(self.recipeScroll.viewportHeight, #self.displayRows * rowHeight)
        self.recipeScroll.content:SetHeight(height)
        self.recipeScroll:SetVerticalScroll(reset and 0 or math.min(self.recipeScroll:GetVerticalScroll(), height - self.recipeScroll.viewportHeight))
        self:DrawRecipes()
    end
    local function deferRecipes()
        if p.refreshPending then return end
        p.refreshPending = true
        C_Timer.After(.12, function()
            p.refreshPending = nil
            if p:IsVisible() then p:RefreshRecipes(false) end
        end)
    end
    function p:RefreshRecipes(reset)
        local m, skill = self.member, self.skill
        local book = skill and skill.recipes
        local query = (search:GetText() or ""):lower():match("^%s*(.-)%s*$")
        if book and not reset and self.completedBook == book and self.lastQuery == query
                and self.lastCategories == skill.categories and self.lastMapping == skill.recipeCategories then return end
        self.visibleIDs = {}
        local tree, groupFor = recipeGroups(skill, query)
        local now, requests, complete = GetTime(), 0, true
        for _, id in ipairs(book or {}) do
            self.visibleIDs[id] = true
            if not names[id] and (not requested[id] or now - requested[id] >= 30) then
                if requests < 16 then
                    names[id] = recipeName(id)
                    if not names[id] then
                        requested[id] = now
                        if C_Spell and C_Spell.RequestLoadSpellData then
                            BM.Read(C_Spell.RequestLoadSpellData, id); requests = requests + 1
                        end
                    end
                else deferRecipes() end
            end
            local name = names[id] or ("Recipe #" .. id)
            if not names[id] then complete = false end
            local group = groupFor(skill.recipeCategories and skill.recipeCategories[id])
            if query == "" or group.matches or name:lower():find(query, 1, true) or tostring(id) == query then
                group.items[#group.items + 1] = { id = id, name = name }
                while group do group.count = group.count + 1; group = group.parent end
            end
        end
        self.completedBook, self.lastQuery = complete and book or nil, query
        self.lastCategories, self.lastMapping = skill and skill.categories, skill and skill.recipeCategories
        -- The native unfiltered book omits root headers that contain only other
        -- categories. Search keeps the full path to a result.
        if query == "" then
            local visible = {}
            for _, node in ipairs(tree.children) do
                if #node.items == 0 then
                    for _, child in ipairs(node.children) do visible[#visible + 1] = child end
                else visible[#visible + 1] = node end
            end
            tree.children = visible
        end
        self.tree = tree
        sortRecipeGroups(tree)
        self:LayoutRecipes(reset)
        local n = #self.results
        self.count:SetText(book and (query ~= "" and (n .. " of " .. #book) or (#book .. " learned")) or "")
        box:SetShown(book ~= nil and #book > 0)
        self.notice:SetShown(n == 0)
        if n == 0 then
            local notice
            if not m then notice = "No matching members."
            elseif not book then notice = "No recipe book recorded for this profession."
            elseif #book == 0 then notice = "No learned recipes in this book."
            else notice = "No matching recipes." end
            self.notice:SetText(notice)
        end
    end
    search:SetScript("OnTextChanged", function(self)
        hint:SetShown(self:GetText() == ""); p:RefreshRecipes(true)
    end)
    search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    p:SetScript("OnHide", function() search:ClearFocus() end)
    pcall(p.RegisterEvent, p, "SPELL_DATA_LOAD_RESULT")
    p:SetScript("OnEvent", function(_, _, id, success)
        if BM.Secret(id) or BM.Secret(success) or not success or not requested[id] then return end
        names[id] = recipeName(id)
        if names[id] then requested[id] = nil end
        if p:IsVisible() and p.visibleIDs and p.visibleIDs[id] then deferRecipes() end
    end)
    function p:DrawSkills(groups)
        local sf = self.skillScroll
        for i, prof in ipairs(groups) do
            local b = self.skills[i]
            if not b then
                b = button(sf.content, 0, (i - 1) * 30, sf.contentWidth, 28, "", function(self)
                    p.skillID = self.profID; BM.Refresh()
                end)
                b.label:SetWidth(sf.contentWidth - 42); b.label:SetJustifyH("LEFT")
                b.count = label(b, sf.contentWidth-36, 0, 30, 28, "", 11, C.text, "RIGHT")
                self.skills[i] = b
            end
            b.profID = prof.id; b.label:SetText(prof.name)
            b.count:SetText(tostring(#prof.members))
            active(b, b.profID == self.skillID); b:Show()
        end
        for i = #groups + 1, #self.skills do self.skills[i]:Hide() end
        self.noSkills:SetShown(#groups == 0)
        local height = math.max(sf.viewportHeight, #groups * 30)
        sf.content:SetHeight(height)
        sf:SetVerticalScroll(math.min(sf:GetVerticalScroll(), height - sf.viewportHeight))
    end
    function p:Refresh(roster)
        local groups, byID = professionGroups(roster)
        local group = byID[self.skillID]
        if not group then
            group = groups[1]
            self.skillScroll:SetVerticalScroll(0)
        end
        self.skillID = group and group.id
        local newGroup = not self.skill or self.skill.id ~= self.skillID
        self.recipeTitle:SetText(group and (group.name .. " recipes") or "Learned recipes")
        self:DrawSkills(groups)
        local list = group and group.members or {}
        table.sort(list, bySkill)
        local m
        if not newGroup then
            for _, entry in ipairs(list) do
                if entry.member.id == BM.State.member then m = entry.member; break end
            end
        end
        if not m and list[1] then
            m = list[1].member
            self.scroll:SetVerticalScroll(0)
        end
        if m then BM.State.member = m.id end
        rowsFor(self, list, function(par, y, width)
            local row = memberRow(par, y, width, 34)
            row.sub:SetWidth(width-94)
            row.rank = label(row, width-84, 16, 76, 16, "", 11, C.gold, "RIGHT")
            return row
        end, function(row, entry)
            local member = entry.member
            fillMember(row, member)
            row.sub:SetText("Lv " .. member.level .. " " .. member.className)
            row.rank:SetText(entry.maxRank and entry.maxRank > 0 and
                (entry.rank .. " / " .. entry.maxRank) or tostring(entry.rank))
        end, 36)
        local changed = newGroup or self.memberID ~= (m and m.id)
        self.member, self.memberID, self.skill = m, m and m.id, nil
        self.memberName:SetText(m and m.name or "")
        self.memberName:SetTextColor(unpack(m and BM.ClassColors[m.class] or C.muted))
        self.dataAge:SetText(m and m.professionsAt and ("Shared " .. BM.Age(m.professionsAt)) or "")
        if m then
            for _, skill in ipairs(m.professions or {}) do
                if skill.id == self.skillID then self.skill = skill; break end
            end
        end
        if changed then self.collapsed = {} end
        if changed and search:GetText() ~= "" then search:SetText("") else self:RefreshRecipes(changed) end
        if not group then return #roster == 0 and "No matching members" or "No professions shared by these members" end
        return group.name .. " / " .. #list .. (#list == 1 and " member" or " members")
    end
    return p
end
local function createBlacklist(parent)
    local p = CreateFrame("Frame", nil, parent); p:SetAllPoints()
    local list = surface(p, 0, 0, 594, PAGE_H)
    local form = surface(p, 606, 0, 370, PAGE_H)
    local removal = surface(p, 606, 0, 370, PAGE_H)
    p.removal = removal
    label(removal, 16, 8, 338, 30, "Remove from blacklist?", 16, C.gold)
    removal.player = label(removal, 16, 50, 338, 68, "", 16)
    removal.player:SetWordWrap(true); removal.player:SetNonSpaceWrap(true)
    removal.message = label(removal, 16, 125, 338, 56, "", 13)
    removal.message:SetWordWrap(true)
    local pendingRemoval
    local function closeRemoval()
        pendingRemoval = nil
        removal:Hide(); form:Show()
    end
    removal.cancel = button(removal, 16, 204, 160, 32, "Cancel", closeRemoval)
    removal.confirm = button(removal, 184, 204, 170, 32, "Remove player", function()
        local target = pendingRemoval
        closeRemoval()
        if not target or target.scope ~= BM.GuildScope then return end
        local ok, err = BM.RemoveBlacklistEntry(target.player, target.reports)
        local message = err
        if ok then
            message = target.player .. " removed from the blacklist."
            if BM.DB.sharing == false then message = message .. " Guild sharing is paused." end
        end
        p.notice:SetTextColor(unpack(ok and C.green or C.red))
        p.notice:SetText(message)
        p:Refresh()
    end)
    removal.confirm.label:SetTextColor(unpack(C.red))
    removal:Hide()
    local function showRemoval(entry)
        if not entry or p.scope ~= BM.GuildScope or not BM.CanRemoveBlacklistEntry() then return end
        local _, id = BM.BlacklistPlayerName(entry.player)
        local reports = BM.BlacklistReportsFor(id)
        if not reports or #reports == 0 then return end
        pendingRemoval = { scope = p.scope, player = entry.player, reports = reports }
        removal.player:SetText(entry.player)
        removal.message:SetText(#reports == 1 and "This will remove the guild's note about this player."
            or ("This will remove all " .. #reports .. " guild notes about this player."))
        p.search:ClearFocus(); p.nameInput:ClearFocus(); p.noteInput:ClearFocus()
        form:Hide(); removal:Show()
    end
    local function field(box, x, y, width, height, limit)
        local border = surface(box, x, y, width, height, C.bg)
        local edit = CreateFrame("EditBox", nil, border)
        edit:SetPoint("TOPLEFT", 8, -4); edit:SetSize(width - 16, height - 8)
        edit:SetFontObject("GameFontHighlight"); edit:SetAutoFocus(false); edit:SetMaxLetters(limit)
        edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        return edit
    end

    label(list, 12, 6, 234, 32, "Guild blacklist", 16, C.gold)
    p.search = field(list, 256, 8, 326, 30, 100)
    local hint = label(p.search:GetParent(), 8, 0, 310, 30, "Find a player, note or author", 12, C.muted)
    p.scroll = scroll(list, 6, 48, 582, PAGE_H - 56)
    p.empty = label(list, 16, 132, 552, 92, "", 13, C.muted, "CENTER")
    p.empty:SetWordWrap(true)
    p.reportRows, p.layout = {}, {}
    local width = p.scroll.contentWidth
    local measure = label(p.scroll.content, 0, 0, width - 20, 0, "", 12)
    measure:SetWordWrap(true); measure:SetNonSpaceWrap(true); measure:SetAlpha(0)
    local rowHeights = setmetatable({}, { __mode = "k" })
    local measureScale = p:GetEffectiveScale()
    local function drawRows()
        local top = p.scroll:GetVerticalScroll()
        local first, last = 1, #p.layout
        while first <= last do
            local middle = math.floor((first + last) / 2)
            local item = p.layout[middle]
            if item.top + item.height <= top then first = middle + 1 else last = middle - 1 end
        end
        local used = 0
        for i = first, #p.layout do
            local item = p.layout[i]
            if item.top >= top + p.scroll.viewportHeight then break end
            used = used + 1
            local row = p.reportRows[used]
            if not row then
                row = surface(p.scroll.content, 0, 0, width, 1, C.row)
                row.player = label(row, 10, 4, width - 100, 18, "", 13, C.gold)
                row.age = label(row, width - 88, 4, 78, 18, "", 10, C.muted, "RIGHT")
                row.author = label(row, 10, 23, width - 20, 15, "", 10, C.muted)
                row.remove = button(row, width - 112, 19, 102, 22, "Remove player", function(self)
                    showRemoval(self:GetParent().entry)
                end)
                row.note = label(row, 10, 42, width - 20, 0, "", 12)
                row.note:SetWordWrap(true); row.note:SetNonSpaceWrap(true); row.note:SetJustifyV("TOP")
                p.reportRows[used] = row
            end
            local entry = item.entry
            row.entry = entry
            row:SetPoint("TOPLEFT", 0, -item.top); row:SetHeight(item.height - 4)
            row.player:SetText(entry.player); row.age:SetText(BM.Age(entry.at))
            row.remove:SetShown(p.canRemove)
            row.author:SetWidth(p.canRemove and width - 130 or width - 20)
            row.author:SetText("By " .. entry.author); row.note:SetText(entry.note)
            row.note:SetHeight(item.height - 54)
            row:Show()
        end
        for i = used + 1, #p.reportRows do p.reportRows[i].entry = nil; p.reportRows[i]:Hide() end
    end
    p.scroll:HookScript("OnVerticalScroll", drawRows)

    label(form, 16, 8, 338, 30, "Add a note", 16, C.gold)
    label(form, 16, 50, 338, 21, "Player's full name", 12)
    p.nameInput = field(form, 16, 74, 338, 34, 128)
    label(form, 16, 126, 170, 22, "Reason to avoid", 12)
    p.length = label(form, 192, 126, 162, 22, "", 10, C.muted, "RIGHT")
    p.noteInput = field(form, 16, 152, 338, 116, 320)
    p.noteInput:SetMultiLine(true); p.noteInput:SetJustifyV("TOP")
    p.nameInput:SetScript("OnEnterPressed", function(self) self:ClearFocus(); p.noteInput:SetFocus() end)
    p.nameInput:SetScript("OnTabPressed", function(self) self:ClearFocus(); p.noteInput:SetFocus() end)
    p.noteInput:SetScript("OnTabPressed", function(self) self:ClearFocus(); p.nameInput:SetFocus() end)
    p.noteInput:SetScript("OnTextChanged", function(self)
        local bytes = #(self:GetText() or "")
        p.length:SetText(bytes .. " / 240 bytes"); p.length:SetTextColor(unpack(bytes > 240 and C.red or C.muted))
    end)
    p.noteInput:SetText("")
    p.notice = label(form, 16, 356, 338, 48, "", 12, C.muted)
    p.notice:SetWordWrap(true)
    local tip = label(form, 16, 274, 338, 34, "Saving again for the same player updates your own note.", 11, C.muted)
    tip:SetWordWrap(true)
    local drafts = {}
    local function takeDraft(id)
        if not id then return end
        for i = #drafts, 1, -1 do
            if drafts[i].id == id then return table.remove(drafts, i) end
        end
    end
    local function ownReason(id)
        if id then
            for _, report in ipairs(BM.BlacklistReportsFor(id) or {}) do
                if BM.Canonical(report.author) == BM.SelfID then return report.note end
            end
        end
        return ""
    end
    function p:PrepareNote(name, id)
        closeRemoval()
        local currentName, reason = self.nameInput:GetText(), self.noteInput:GetText()
        local _, currentID = BM.BlacklistPlayerName(currentName)
        if currentID ~= id then
            local draft = takeDraft(id)
            if reason ~= "" and reason ~= ownReason(currentID) then
                takeDraft(currentID)
                drafts[#drafts + 1] = { id = currentID, name = currentName, note = reason }
            end
            self.noteInput:SetText(draft and draft.note or ownReason(id))
        elseif reason == "" then
            self.noteInput:SetText(ownReason(id))
        end
        self.nameInput:SetText(name); self.notice:SetText("")
        self.nameInput:ClearFocus(); self.search:ClearFocus(); self.noteInput:SetFocus()
    end
    p.submit = button(form, 16, 316, 338, 32, "Save note", function()
        if p.scope ~= BM.GuildScope then p:Refresh(); return end
        local note = p.noteInput:GetText():gsub("[\r\n]+", " ")
        local ok, err = BM.AddBlacklistEntry(p.nameInput:GetText(), note)
        local message = err
        if ok then
            local _, id = BM.BlacklistPlayerName(p.nameInput:GetText())
            takeDraft(id)
            local prior = table.remove(drafts)
            p.nameInput:SetText(prior and prior.name or ""); p.noteInput:SetText(prior and prior.note or "")
            p.nameInput:ClearFocus(); p.noteInput:ClearFocus()
            message = BM.DB.sharing == false and "Note saved locally. Guild sharing is paused." or "Note saved."
            if prior then message = message .. " Previous draft restored." end
        end
        p.notice:SetTextColor(unpack(ok and C.green or C.red))
        p.notice:SetText(message)
        p:Refresh()
    end)
    function p:Refresh()
        self.canRemove = BM.CanRemoveBlacklistEntry()
        if pendingRemoval and (not self.canRemove or pendingRemoval.scope ~= BM.GuildScope) then closeRemoval() end
        if self.scope ~= BM.GuildScope then
            self.scope = BM.GuildScope
            drafts = {}
            self.nameInput:SetText(""); self.noteInput:SetText(""); self.notice:SetText("")
            if self.search:GetText() ~= "" then self.search:SetText("") end
            self.scroll:SetVerticalScroll(0)
        end
        self.submit:SetEnabled(BM.GuildScope ~= nil)
        local query = (self.search:GetText() or ""):match("^%s*(.-)%s*$"):lower()
        local entries, height = BM.GetBlacklistEntries(), 0
        local scale = self:GetEffectiveScale()
        if scale ~= measureScale then
            measureScale, rowHeights = scale, setmetatable({}, { __mode = "k" })
            self.lastEntries = nil
        end
        if self.lastEntries == entries and self.lastQuery == query then drawRows(); return end
        self.lastEntries, self.lastQuery = entries, query
        self.layout = {}
        for _, entry in ipairs(entries) do
            if query == "" or entry.player:lower():find(query, 1, true) or entry.author:lower():find(query, 1, true)
                or entry.note:lower():find(query, 1, true) then
                local rowHeight = rowHeights[entry]
                if not rowHeight then
                    measure:SetText(entry.note)
                    rowHeight = 54 + math.max(16, math.ceil(measure:GetStringHeight()) + 6)
                    rowHeights[entry] = rowHeight
                end
                self.layout[#self.layout + 1] = { entry = entry, top = height, height = rowHeight }
                height = height + rowHeight
            end
        end
        self.empty:SetShown(#self.layout == 0)
        self.empty:SetText(not BM.GuildScope and "Join a guild to view and add blacklist notes."
            or (#entries == 0 and "No players have been added to the guild blacklist." or "No notes match your search."))
        self.scroll.content:SetHeight(math.max(height, self.scroll.viewportHeight))
        self.scroll:SetVerticalScroll(math.min(self.scroll:GetVerticalScroll(), math.max(0, height - self.scroll.viewportHeight)))
        drawRows()
    end
    p.search:SetScript("OnTextChanged", function(self)
        hint:SetShown(self:GetText() == "")
        p.scroll:SetVerticalScroll(0)
        if p:IsVisible() then p:Refresh() end
    end)
    p.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    p:SetScript("OnHide", function()
        closeRemoval()
        p.search:ClearFocus(); p.nameInput:ClearFocus(); p.noteInput:ClearFocus()
    end)
    return p
end

local function createSettings(parent)
    local p = surface(parent, 0, 0, PAGE_W, PAGE_H)
    label(p, 22, 20, 900, 32, "Guild sync", 18, C.gold)
    label(p, 22, 64, 900, 24, "Heartbeat: how often to share an updated snapshot while you play.", 12)
    p.heartbeatButtons = {}
    for i, minutes in ipairs({ 0, 5, 10, 15, 30 }) do
        p.heartbeatButtons[minutes] = button(p, 22 + (i - 1) * 185, 110, 170, 38,
            minutes == 0 and "Off" or (minutes .. " minutes"), function()
                BM.SetHeartbeatMinutes(minutes); BM.Refresh()
            end)
    end
    p.summary = label(p, 22, 170, 900, 26, "", 12, C.green)
    label(p, 22, 228, 900, 26, "Login, logout and Sync now still share your latest data when the heartbeat is off.", 11)
    label(p, 22, 264, 900, 26, "Guildmates' login or manual sync requests can also receive your latest snapshot.", 11, C.muted)
    label(p, 22, 300, 900, 26, "Pause sharing stops all sending and receiving. Your own tracking continues.", 11, C.muted)
    label(p, 22, 356, 900, 24, "Logout delivery is best effort; a fast exit or disconnect can interrupt it.", 10, C.muted)
    function p:Refresh()
        local minutes = BM.GetHeartbeatMinutes()
        for value, b in pairs(self.heartbeatButtons) do active(b, minutes == value) end
        self.summary:SetText(minutes == 0 and "Heartbeat off. No periodic broadcasts." or
            ("Heartbeat every " .. minutes .. " minutes. Changing this restarts the interval."))
    end
    return p
end

-- A party warning has its own frame so it works while the guild ledger is closed.
local function createPartyWarning()
    local width = 420
    local f = surface(UIParent, 0, 0, width, 140)
    f:ClearAllPoints(); f:SetPoint("TOP", UIParent, "TOP", 0, -72)
    f:SetFrameStrata("DIALOG"); f:SetClampedToScreen(true)
    f:SetBackdropBorderColor(unpack(C.red))
    label(f, 16, 10, width - 32, 18, "Party member on the guild blacklist", 12, C.red)
    f.player = label(f, 16, 32, width - 32, 0, "", 18, C.gold)
    f.note = label(f, 16, 0, width - 32, 0, "", 13)
    f.author = label(f, 16, 0, width - 32, 0, "", 11, C.muted)
    for _, text in ipairs({f.player, f.note, f.author}) do
        text:SetWordWrap(true); text:SetNonSpaceWrap(true); text:SetJustifyV("TOP")
    end
    f.nextReport = button(f, 0, 0, 138, 26, "", function()
        f.index = f.index % #f.warning.reports + 1
        f:Render()
    end)
    f.nextReport:ClearAllPoints(); f.nextReport:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 12)
    f.dismiss = button(f, 0, 0, 146, 26, "Dismiss", function() BM.DismissPartyWarning(f.warning.id) end)
    f.dismiss:ClearAllPoints(); f.dismiss:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -16, 12)

    local function wrapAt(text, y, value)
        text:ClearAllPoints(); text:SetPoint("TOPLEFT", 16, -y)
        text:SetHeight(0); text:SetText(value)
        local height = math.ceil(text:GetStringHeight()) + (text == f.note and 12 or 4)
        text:SetHeight(height)
        return y + height
    end
    function f:Render()
        local reports = self.warning.reports
        local report = reports[self.index]
        local y = wrapAt(self.player, 32, self.warning.player)
        y = wrapAt(self.note, y + 5, report.note)
        y = wrapAt(self.author, y + 3, "Reported by " .. report.author)
        self:SetHeight(y + 50)
        self.nextReport:SetShown(#reports > 1)
        self.nextReport.label:SetText("Next note (" .. self.index .. "/" .. #reports .. ")")
        self.dismiss.label:SetText(self.waiting > 0 and ("Dismiss (" .. self.waiting .. " waiting)") or "Dismiss")
    end
    return f
end

function BM.SetPartyWarnings(warnings)
    local warning, f = warnings[1], BM.PartyWarningPopup
    if not warning then
        if f then f.warning = nil; f:Hide() end
        return
    end
    if not f then f = createPartyWarning(); BM.PartyWarningPopup = f end
    if not f.warning or f.warning.id ~= warning.id then f.index = 1 end
    f.warning, f.waiting = warning, #warnings - 1
    f.index = math.min(f.index, #warning.reports)
    f:Render(); f:Show()
end
function BM.ApplyScale()
    if not window then return end
    local width, height = UIParent:GetWidth(), UIParent:GetHeight()
    if width <= 0 or height <= 0 then return end
    local scale = math.min(1, math.max(.1, (width - 16) / W), math.max(.1, (height - 16) / H))
    window:SetScale(scale)
    local anchor = type(BM.DB.windowAnchor) == "table" and BM.DB.windowAnchor
    local function offset(value, screen, size)
        local limit = math.max(0, (screen / scale - size) / 2)
        return math.max(-limit, math.min(limit, (tonumber(value) or 0) * screen / scale))
    end
    window:ClearAllPoints()
    window:SetPoint("CENTER", UIParent, "CENTER", offset(anchor and anchor.x, width, W),
        offset(anchor and anchor.y, height, H))
end
function BM.RefreshSyncStatus()
    if not window or not window.status or not window.sync or not window.sharing then return end
    window.status:SetText(BM.SyncStatus())
    window.sync.label:SetText(BM.SyncButtonText())
    window.sharing.label:SetText(BM.DB.sharing == false and "Resume sharing" or "Pause sharing")
end
function BM.Refresh()
    if not window or not window:IsVisible() then return end
    local tab = BM.State.tab
    local rosterPage = tab ~= "settings" and tab ~= "blacklist"
    window.partyFilter:SetShown(rosterPage); window.searchBox:SetShown(rosterPage)
    for id, page in pairs(window.pages) do page:SetShown(id == BM.State.tab); active(window.tabs[id], id == BM.State.tab) end
    BM.RefreshSyncStatus()
    if not rosterPage then
        window.pages[tab]:Refresh()
        if tab == "settings" then window.footer:SetText("Settings saved for this account")
        else window.footer:SetText(BM.GuildName or "") end
        return
    end
    local visible = members(BM.State.query, "name", "week", true)
    active(window.partyFilter, BM.State.partyOnly)
    window.partyFilter.label:SetText(BM.State.partyOnly and "Party only: On" or "Party only: Off")
    if tab == "professions" then
        window.footer:SetText(window.pages.professions:Refresh(visible))
        return
    end
    local selected = false
    for _, m in ipairs(visible) do if m.id == BM.State.member then selected = true; break end end
    if not selected and visible[1] then BM.State.member = visible[1].id end
    window.pages[BM.State.tab]:Refresh()
    local m = BM.GetMember(BM.State.member)
    local total = BM.Totals("week", visible)
    window.footer:SetText((#visible > 0 and m.name or "No matches") .. " / " .. total.snapshots .. "/" .. #visible .. " snapshots")
end
function BM.ShowTab(tab) BM.State.tab = tab; BM.Refresh() end
function BM.CreateWindow()
    if window then return window end
    window = CreateFrame("Frame", "BorjesMagasinPanel", UIParent, "BackdropTemplate")
    BM.Window = window
    window:Hide(); window:SetSize(W, H)
    window:EnableMouse(true); window:SetMovable(true); window:SetClampedToScreen(true)
    window:SetFrameStrata("DIALOG"); window:SetToplevel(true)
    window:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    window:SetBackdropColor(unpack(C.bg)); window:SetBackdropBorderColor(unpack(C.border))
    table.insert(UISpecialFrames, "BorjesMagasinPanel")

    local heading = surface(window, 1, 1, W - 2, 44)
    heading:EnableMouse(true); heading:RegisterForDrag("LeftButton")
    heading:SetScript("OnDragStart", function() window:StartMoving() end)
    heading:SetScript("OnDragStop", function()
        window:StopMovingOrSizing()
        local x, y = window:GetCenter()
        local px, py = UIParent:GetCenter()
        if x and px then
            local scale = window:GetEffectiveScale() / UIParent:GetEffectiveScale()
            BM.DB.windowAnchor = { x = (x * scale - px) / UIParent:GetWidth(), y = (y * scale - py) / UIParent:GetHeight() }
        end
        window:SetUserPlaced(false)
        BM.ApplyScale()
    end)
    icon(heading, 14, 7, 30, "Interface\\AddOns\\borjes-magasin\\Textures\\MinimapIcon")
    label(heading, 54, 0, 360, 44, "Börjes Magasin", 20, C.gold)
    window.status = label(heading, 428, 0, 518, 44, "", 12, C.muted, "RIGHT")
    window.close = button(heading, 960, 7, 32, 30, "×", BM.Close)
    window.close:SetScript("OnEnter", function(self) tooltip(self, "Close", { "Escape" }) end)
    window.tabs, window.pages = {}, {}
    local tabX = 16
    for _, tab in ipairs({ { "pvp", "World PvP", 94 }, { "quests", "Dungeon Quests", 122 }, { "gold", "Gold", 57 },
        { "gear", "Gear", 57 }, { "professions", "Professions", 102 }, { "blacklist", "Blacklist", 82 }, { "settings", "Settings", 76 } }) do
        local id = tab[1]
        window.tabs[id] = button(window, tabX, 56, tab[3], 32, tab[2], function() BM.ShowTab(id) end)
        tabX = tabX + tab[3] + 6
    end
    window.partyFilter = button(window, 650, 56, 108, 32, "Party only: Off", function()
        BM.State.partyOnly = not BM.State.partyOnly; BM.DB.partyOnly = BM.State.partyOnly
        BM.UpdateParty()
        for _, page in pairs(window.pages) do if page.rows then page.scroll:SetVerticalScroll(0) end end
        BM.Refresh()
    end)
    window.partyFilter:SetScript("OnEnter", function(self)
        tooltip(self, "Party only", { "Shows guild members in your current party (or raid subgroup).", "You are included." })
    end)
    local searchBox = surface(window, 766, 56, 226, 32)
    window.searchBox = searchBox
    local search = CreateFrame("EditBox", nil, searchBox)
    search:SetPoint("LEFT", 8, 0); search:SetSize(180, 30); search:SetFontObject("GameFontHighlight")
    search:SetAutoFocus(false); search:SetMaxLetters(60)
    local placeholder = label(searchBox, 8, 0, 180, 32, "Search members or classes", 12, C.muted)
    search:SetScript("OnTextChanged", function(self)
        BM.State.query = self:GetText(); placeholder:SetShown(BM.State.query == "")
        if window.pages.pvp then
            for _, page in pairs(window.pages) do if page.rows then page.scroll:SetVerticalScroll(0) end end
            BM.Refresh()
        end
    end)
    search:SetScript("OnEscapePressed", function(self) self:ClearFocus(); BM.Close() end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    button(searchBox, 196, 4, 25, 24, "x", function() search:SetText(""); search:ClearFocus() end)
    window.search = search
    local content = CreateFrame("Frame", nil, window)
    content:SetPoint("TOPLEFT", 16, -98); content:SetSize(PAGE_W, PAGE_H)
    window.pages.pvp = createPVP(content); window.pages.quests = createQuests(content)
    window.pages.gold = createGold(content); window.pages.gear = createGear(content)
    window.pages.professions = createProfessions(content); window.pages.blacklist = createBlacklist(content)
    window.pages.settings = createSettings(content)
    window.footer = label(window, 16, 526, 510, 28, "", 12, C.muted)
    window.sync = button(window, 624, 526, 210, 28, "Sync now", function() BM.RequestSync(true); BM.Refresh() end)
    window.sync:SetScript("OnEnter", function(self)
        tooltip(self, "Request guild snapshots", { "Uses hidden addon messages; other members need this addon.", "Only each character can publish their own snapshot.", "Offline members keep their last received snapshot.", "Requests may wait up to 30 seconds for the send cooldown.", "The header shows sending progress and received snapshots.", "No replies can mean no online guildmates are using this addon." })
    end)
    window.sharing = button(window, 844, 526, 148, 28, "Pause sharing", function() BM.ToggleSharing(); BM.Refresh() end)
    window.sharing:SetScript("OnEnter", function(self)
        tooltip(self, "Guild data sharing", { "Shares gold, gear, dungeon quests, PvP counters, professions, learned recipes and blacklist notes.", "Pausing stops sending and receiving; local tracking continues.", "Previously received copies remain on other guild members' clients." })
    end)
    window:SetScript("OnHide", function()
        window:StopMovingOrSizing(); search:ClearFocus(); GameTooltip:Hide()
    end)
    BM.ApplyScale(); BM.Refresh()
    return window
end
function BM.ResetPosition()
    BM.DB.windowAnchor = nil
    BM.State.query, BM.State.partyOnly, BM.DB.partyOnly = "", false, false
    if window then
        window.search:SetText(""); window.pages.professions.recipeSearch:SetText(""); window.pages.blacklist.search:SetText(""); BM.ApplyScale()
    end
end
function BM.CreateLauncher()
    local b = CreateFrame("Button", "BorjesMagasinMinimapButton", Minimap)
    b:SetSize(32, 32); b:SetFrameStrata("MEDIUM"); b:SetFrameLevel(Minimap:GetFrameLevel() + 10)
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local texture = icon(b, 6, 6, 20, "Interface\\AddOns\\borjes-magasin\\Textures\\MinimapIcon")
    texture:SetTexCoord(0, 1, 0, 1)
    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder"); border:SetSize(54, 54); border:SetPoint("TOPLEFT")
    local function position()
        local a = math.rad(BM.DB.minimapAngle or 220)
        local x, y = math.cos(a), math.sin(a)
        -- Follow the actual minimap edge, like the other addon launchers.
        local w, h = Minimap:GetWidth() / 2 + 5, Minimap:GetHeight() / 2 + 5
        if GetMinimapShape and GetMinimapShape() == "SQUARE" then
            local edge = math.max(math.abs(x), math.abs(y))
            x, y = x / edge, y / edge
        end
        b:ClearAllPoints(); b:SetPoint("CENTER", Minimap, "CENTER", x * w, y * h)
    end
    BM.PositionLauncher = position
    Minimap:HookScript("OnSizeChanged", position)
    b:SetScript("OnShow", position)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local x, y = GetCursorPosition(); local mx, my = Minimap:GetCenter(); local scale = Minimap:GetEffectiveScale()
            BM.DB.minimapAngle = math.deg(math.atan2(y / scale - my, x / scale - mx)); position()
        end)
    end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnClick", function() BM.Toggle() end)
    b:SetScript("OnEnter", function(self) tooltip(self, "borjes-magasin", { "Click to open the guild ledger", "Drag to move this button", "Guild snapshots / " .. BM.SyncStatus() }) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    position(); BM.Launcher = b
    C_Timer.After(0, position)
end
