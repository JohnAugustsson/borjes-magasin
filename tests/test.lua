local Mock = dofile("tests/mock_wow.lua")
dofile("tests/live_mock.lua")(Mock)
local BM = dofile("tests/load.lua")
local checks = 0
local function check(value, description) checks = checks + 1; assert(value, description) end
Mock.Fire("ADDON_LOADED", "unrelated-addon")
check(BM.DB == nil, "Ignore other addon loading")
Mock.Fire("ADDON_LOADED", "borjes-magasin")
Mock.Fire("PLAYER_LOGIN")
Mock.Advance(2)
BM.Open()
check(BM.Window:IsVisible() and BM.Window:GetParent() == UIParent and not CommunitiesFrame, "Ledger opens without loading Guild & Communities")
check(#BM.Members == 3, "Real guild roster loaded from client API")
check(BM.GetMember("clara-forever").gold == nil, "No invented data for members without snapshots")
check(SLASH_BORJESMAGASIN1 == "/borjes" and SLASH_BORJESMAGASIN2 == "/bm", "Slash command aliases")
local initialGold = BM.GetMember("alice-forever").gold
local sourceOrder = BM.Members[1].id
check(BM.FilterMembers("", "kills", "week")[1].id == "alice-forever", "Known zero ranks above unknown")
check(BM.FilterMembers("", "gold")[1].id == "alice-forever", "Gold ranking")
check(BM.Members[1].id == sourceOrder, "Sorting does not mutate source order")
check(#BM.FilterMembers("priest", "name", "week", true) == 1, "Class search")
check(#BM.FilterMembers("[", "name") == 0, "Search treats patterns as literal text")
check(BM.Money(1234567) == "123g 45s 67c", "Money formatting")
local totals = BM.Totals("week"); check(totals.kills == 0 and totals.gold > 0, "Summary aggregates")

local pvp = BM.Window.pages.pvp
Mock.Click(pvp.headers.ganks)
check(BM.State.pvpSort == "ganks" and pvp.rows[1].member.id == "alice-forever", "Sort by ganks")
Mock.Click(pvp.headers.ganks)
check(BM.State.ascending and BM.Ganks(pvp.rows[1].member, "week") == 0, "Reverse sorting")
Mock.Click(pvp.all); check(BM.State.period == "all", "All-time view")
Mock.Click(pvp.week); check(BM.State.period == "week", "Weekly view")
Mock.Click(pvp.rows[1]); check(BM.State.member == pvp.rows[1].member.id, "Member selection")
Mock.Click(Mock.FindButton("View gear snapshot")); check(BM.State.tab == "gear", "Inspect navigation")
local gear = BM.Window.pages.gear
check(#gear.slots == 19, "All equipment slots present")
gear.slots[1].scripts.OnEnter(gear.slots[1]); check(Mock.tooltip == gear.slots[1].item.link, "Item tooltip")
gear.slots[6].scripts.OnEnter(gear.slots[6]); check(Mock.tooltip:find("Empty") ~= nil, "Empty-slot tooltip")

BM.Window.search:SetText("no such person")
check(gear.empty:IsShown() and not gear.rows[1]:IsShown(), "Empty search state")
BM.Window.search:SetText("alice-forever")
check(gear.rows[1].member.id == "alice-forever" and not gear.rows[2]:IsShown(), "Filtered roster")
Mock.Click(gear.rows[1])
BM.Window.search:SetText("")
BM.ShowTab("quests")
local quests = BM.Window.pages.quests
Mock.Click(quests.dungeonButtons.deadmines)
check(BM.State.dungeon == "deadmines", "Dungeon selection")
Mock.Click(quests.rows[2].cells[3])
check(BM.State.member == quests.rows[2].member.id and BM.State.quest == 3, "Quest-cell selection")
check(quests.detailTitle:GetText():find("Collecting Memories", 1, true) ~= nil, "Quest details follow selection")
quests.rows[2].cells[3].scripts.OnEnter(quests.rows[2].cells[3])
check(Mock.tooltip == "Collecting Memories", "Quest tooltip")
BM.State.member, BM.State.dungeon, BM.State.quest = "alice-forever", "scarlet", 1
BM.ShowTab("gold")
Mock.gold = initialGold + 12783
Mock.Fire("PLAYER_MONEY"); Mock.Advance(2)
check(BM.GetMember("alice-forever").gold == initialGold + 12783, "Money event captures actual balance")
check(BM.Window.pages.gold.balance:GetText() == BM.Money(initialGold + 12783), "Visible balance refreshes")
check(BM.GetMember("alice-forever").history[1] == nil, "No fabricated historical balances")

BM.State.member = "clara-forever" -- Guild member outside the actual party.
Mock.Click(BM.Window.partyFilter)
check(BM.State.partyOnly and BM.DB.partyOnly and BM.GetMember(BM.State.member).inParty, "Party filter saves its setting and replaces an excluded selection")
for _, tab in ipairs({ "pvp", "quests", "gold", "gear" }) do
    BM.ShowTab(tab)
    local count, onlyParty = 0, true
    for _, row in ipairs(BM.Window.pages[tab].rows) do
        if row:IsShown() then count = count + 1; onlyParty = onlyParty and row.member.inParty end
    end
    check(count == 2 and onlyParty, "Party filter applies to " .. tab)
    Mock.Snapshot(BM.Window, "tests/" .. tab .. "-party.json")
end
BM.Window.search:SetText("warrior")
check(gear.rows[1].member.id == "alice-forever" and not gear.rows[2]:IsShown(), "Class search intersects party membership")
BM.Window.search:SetText("clara-forever")
check(gear.empty:IsShown() and not gear.details:IsShown() , "Excluded members show no stale details or update action")
BM.Window.search:SetText("")
BM.ShowTab("gold")
local partyTotals = BM.Totals("week", BM.FilterMembers("", "name", "week", true, true))
check(BM.Window.pages.gold.total.value:GetText() == BM.Money(partyTotals.gold, true), "Gold totals follow the party scope")
BM.ShowTab("pvp")
check(pvp.total.value:GetText() == tostring(partyTotals.kills), "PvP totals follow the party scope")
Mock.Click(BM.Window.partyFilter)
local count = 0; for _, row in ipairs(pvp.rows) do if row:IsShown() then count = count + 1 end end
check(count == 3 and not BM.DB.partyOnly, "Turning party filter off restores the full roster")

-- A larger minimap must move the launcher outwards instead of keeping radius 82.
local function radius()
    local _, _, _, x, y = BM.Launcher:GetPoint()
    return math.sqrt(x * x + y * y), x, y
end
Minimap:SetSize(240, 240)
check(math.abs(radius() - 125) < .001, "Launcher follows the resized round minimap ring")
GetMinimapShape = function() return "SQUARE" end
BM.PositionLauncher()
local _, x, y = radius()
check(math.abs(math.max(math.abs(x), math.abs(y)) - 125) < .001, "Launcher follows a square minimap edge")
GetMinimapShape = nil
Minimap:SetSize(140, 140)
check(math.abs(radius() - 75) < .001, "Launcher follows the ring after shrinking the minimap")

for _, page in pairs(BM.Window.pages) do
    if page.rows then
    page.scroll.scripts.OnMouseWheel(page.scroll, -1000)
    check(page.scroll:GetVerticalScroll() <= page.scroll:GetVerticalScrollRange(), "Scroll clamps at bottom")
    page.scroll.scripts.OnMouseWheel(page.scroll, 1000)
    check(page.scroll:GetVerticalScroll() == 0, "Scroll clamps at top")
    end
end
BM.ShowTab("settings")
local settings = BM.Window.pages.settings
check(settings:IsVisible() and not BM.Window.partyFilter:IsVisible() and not BM.Window.searchBox:IsVisible(), "Settings has its own view without member filters")
check(BM.GetHeartbeatMinutes() == 15, "Heartbeat defaults to 15 minutes")
for _, minutes in ipairs({ 5, 10, 15, 30, 0 }) do
    Mock.Click(settings.heartbeatButtons[minutes])
    check(BM.GetHeartbeatMinutes() == minutes and BM.DB.heartbeatMinutes == minutes, "Heartbeat setting is applied and persisted")
end
Mock.Snapshot(BM.Window, "tests/settings.json")
BM.ShowTab("pvp")
check(BM.Window.partyFilter:IsVisible() and BM.Window.searchBox:IsVisible(), "Member filters return when leaving Settings")
for _, name in ipairs({ "pvp", "quests", "gold", "gear" }) do BM.ShowTab(name) end
local frames = #Mock.objects
for i = 1, 40 do
    BM.ShowTab(({ "pvp", "quests", "gold", "gear" })[i % 4 + 1])
    BM.Window.search:SetText(i % 2 == 0 and "warrior" or "")
end
check(#Mock.objects == frames, "Refresh reuses widgets without leaking frames")
BM.Window.search:SetText("")
local width, height = BM.Window:GetWidth(), BM.Window:GetHeight()
check(width > 814 and height > 426, "The ledger provides more room than the native guild frame")
UIParent:SetSize(780, 440); Mock.Fire("DISPLAY_SIZE_CHANGED")
check(BM.Window:GetScale() * width <= 764 and BM.Window:GetScale() * height <= 424, "Ledger fits smaller screens")
UIParent:SetSize(1920, 1080); Mock.Fire("UI_SCALE_CHANGED")
check(BM.Window:GetScale() == 1, "Full-size display restores the original window scale")
local heading = BM.Window.close:GetParent()
local getCenter = BM.Window.GetCenter
BM.Window.GetCenter = function() return 1900, 980 end
heading.scripts.OnDragStart(heading); heading.scripts.OnDragStop(heading)
check(BM.DB.windowAnchor.x > 0 and BM.DB.windowAnchor.y > 0, "Dragging persists a position relative to the display")
BM.Window.GetCenter = getCenter
UIParent:SetSize(780, 440); Mock.Fire("DISPLAY_SIZE_CHANGED")
local _, _, _, x, y = BM.Window:GetPoint()
check(math.abs(x) <= (780 / BM.Window:GetScale() - width) / 2 + .01 and
    math.abs(y) <= (440 / BM.Window:GetScale() - height) / 2 + .01, "A saved position is clamped after a resolution change")
UIParent:SetSize(1920, 1080); BM.ResetPosition()
local point, relative, _, resetX, resetY = BM.Window:GetPoint()
check(point == "CENTER" and relative == UIParent and resetX == 0 and resetY == 0 and not BM.DB.windowAnchor, "Reset centers the window")
check(#UISpecialFrames == 1 and UISpecialFrames[1] == "BorjesMagasinPanel", "Escape can close the standalone ledger")
SlashCmdList.BORJESMAGASIN(""); check(not BM.Window:IsShown(), "Slash toggles closed")
Mock.Click(BM.Launcher); check(BM.Window:IsShown(), "Minimap toggles open")
local host = Mock.LoadGuildUI()
ShowUIPanel(host)
Mock.Click(host.ChatTab)
local bar = host.Chat.ScrollBar
check(BM.Window:IsVisible() and host.ChatTab:GetChecked() and bar:GetFrameStrata() == "HIGH",
    "Both windows operate independently with the original native chat scrollbar")
Mock.Click(BM.Window.close)
check(host:IsVisible() and host.ChatTab:GetChecked(), "Closing the ledger leaves guild chat open")
Mock.Click(BM.Launcher); Mock.Click(host.CloseButton)
check(BM.Window:IsVisible() and not host:IsShown(), "Closing the native guild panel leaves the ledger open")
local frameCount = #Mock.objects
BM.Open(); Mock.Fire("ADDON_LOADED", "Blizzard_Communities")
check(#Mock.objects == frameCount and #UISpecialFrames == 1, "Repeated opening and native loads reuse the same window")
BM.Close(); Mock.combat = true; BM.Open()
check(BM.Window:IsShown() and not host:IsShown(), "Standalone opens in combat without protected guild UI calls")
Mock.combat = false
-- A completely empty roster must render all pages without stale details.
local realMembers = BM.Members
BM.Members = {}
for _, page in ipairs({ "pvp", "quests", "gold", "gear" }) do
    BM.ShowTab(page); check(BM.Window.pages[page].empty:IsShown(), "Empty roster: " .. page)
end
BM.Members = realMembers
for _, tab in ipairs({ "pvp", "quests", "gold", "gear" }) do
    BM.ShowTab(tab)
    Mock.Snapshot(BM.Window, "tests/" .. tab .. ".json")
end
print(checks .. " checks passed. UI snapshots generated with the mock runtime (not in-game captures).")
