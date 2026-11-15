local Mock = dofile("tests/mock_wow.lua")
dofile("tests/live_mock.lua")(Mock)
local BM = dofile("tests/load.lua")
local checks = 0
local function check(value, message) checks = checks + 1; assert(value, message) end
local expected = {
    "Alcaz Prison", "Blackfathom Deeps", "Blackmaw Hold", "Blackrock Depths", "City of Dalaran",
    "Dire Maul: East", "Dire Maul: North", "Dire Maul: West", "Excavation Site: Wetlands", "Gnomeregan",
    "Hall of Thanes", "Krol'dok Stronghold", "Lower Blackrock Spire", "Maraudon", "Ragefire Chasm",
    "Razorfen Downs", "Razorfen Kraul", "Ruins of Lordaeron", "Scarlet Monastery: Armory",
    "Scarlet Monastery: Cathedral", "Scarlet Monastery: Graveyard", "Scarlet Monastery: Library",
    "Scholomance", "Shadowfang Keep", "Shaper's Terrace", "Stratholme: Living", "Stratholme: Undead",
    "Sunken Temple", "The Deadmines", "The Drowned City", "The Stockade", "Uldaman", "Upper Blackrock Spire",
    "Wailing Caverns", "Zul'Farrak",
}
local names, questIDs = {}, {}
for _, d in ipairs(BM.Dungeons) do
    names[d.name] = true
    local seen = {}
    for _, q in ipairs(d.quests) do
        assert(q.id > 0 and BM.QuestIndex[q.id] and not seen[q.id])
        assert(q.minLevel > 0 and q.minLevel <= 60 and (not q.class or BM.ClassColors[q.class]))
        seen[q.id], questIDs[q.id] = true, true
    end
end
check(#BM.Dungeons == #expected, "Every dungeon and separate wing has exactly one entry")
for _, name in ipairs(expected) do check(names[name], "Catalog includes " .. name) end
local n = 0; for _ in pairs(questIDs) do n = n + 1 end
check(n == 359, "Complete known quest catalog is attached to the dungeon list")
Mock.Fire("ADDON_LOADED", "borjes-magasin"); Mock.Fire("PLAYER_LOGIN"); Mock.Advance(40)
check(BM.SelfProfile.quests[BM.QuestIndex[1806]][1] == 6, "A paladin class quest is unavailable to a warrior")
BM.Open(); BM.ShowTab("quests"); BM.State.member = BM.SelfID
local page = BM.Window.pages.quests
local viewed = {}
for _, d in ipairs(BM.Dungeons) do
    Mock.Click(page.dungeonButtons[d.id])
    check(BM.State.quest == 1 and not page.previous.enabled, "Selecting a dungeon resets its quest page")
    for offset = 0, #d.quests - 1, 4 do
        for column = 1, 4 do
            local q = d.quests[offset + column]
            local cell = page.rows[1].cells[column]
            check(cell:IsShown() == (q ~= nil) and page.questHeaders[column]:IsShown() == (q ~= nil), "Partial final page hides unused cells and headings")
            if q then
                Mock.Click(cell)
                check(BM.State.quest == offset + column and page.detailTitle:GetText():find(q.name, 1, true), "Each page cell selects its own quest")
                cell.scripts.OnEnter(cell); check(Mock.tooltip == q.name, "Page tooltip identifies the same quest")
                viewed[q.id] = true
            end
        end
        if offset + 4 < #d.quests then Mock.Click(page.next) else check(not page.next.enabled, "Final quest page disables Next") end
    end
    if #d.quests > 4 then Mock.Click(page.previous); check(BM.State.quest <= #d.quests - 4, "Previous returns to a real earlier page") end
end
for id in pairs(questIDs) do assert(viewed[id], "Quest inaccessible: " .. id) end
page.dungeonScroll.scripts.OnMouseWheel(page.dungeonScroll, -1000)
check(page.dungeonScroll:GetVerticalScroll() == page.dungeonScroll:GetVerticalScrollRange(), "Dungeon scrollbar reaches the last entry")
page.dungeonScroll.scripts.OnMouseWheel(page.dungeonScroll, 1000)
check(page.dungeonScroll:GetVerticalScroll() == 0, "Dungeon scrollbar returns to the first entry")
BM.State.dungeon, BM.State.quest = "scarlet", 100; BM.Refresh()
check(BM.State.dungeon == "scarlet-library" and BM.State.quest <= #BM.GetDungeon("scarlet").quests, "Old selections migrate and stale quest indexes clamp")
local frames = #Mock.objects
for _ = 1, 3 do for _, d in ipairs(BM.Dungeons) do Mock.Click(page.dungeonButtons[d.id]) end end
check(#Mock.objects == frames, "Repeated dungeon navigation reuses all widgets")
-- Larger catalogs must not multiply work on unrelated tabs or guild members.
BM.ShowTab("gear"); BM.RebuildMembers(); BM.Refresh()
check(rawget(BM.GetMember(BM.SelfID).quests, "deadmines") == nil, "Gear refresh does not build unused quest rows")
local profile = BM.UnpackProfile(BM.Character.wire)
for i, q in ipairs(BM.QuestList) do profile.quests[i] = { i % 7, "" } end
local encoded = BM.Decode(BM.PackProfile(profile))
local reversed = {}; for i = #encoded[8], 1, -1 do reversed[#reversed + 1] = encoded[8][i] end
encoded[8] = reversed
local received = BM.UnpackProfile(BM.Encode(encoded))
for i = 1, #BM.QuestList do assert(received.quests[i][1] == profile.quests[i][1], "Reordering changed quest identity") end
check(received ~= nil, "Quest IDs preserve statuses independently of wire order")
encoded[8] = { { 9999999, 4, "" }, { 1053, 3, "4/4 objectives" } }
received = BM.UnpackProfile(BM.Encode(encoded))
check(received and received.quests[BM.QuestIndex[166]][1] == 0, "Missing and future quests are safe and missing data stays unknown")
BM.GuildCache["bob-forever"] = { profile = received, wire = BM.Encode(encoded), received = BM.Now() }
BM.RebuildMembers(); local m = BM.GetMember("bob-forever")
for _, id in ipairs({ "scarlet-armory", "scarlet-cathedral" }) do
    local found
    for i, q in ipairs(BM.GetDungeon(id).quests) do if q.id == 1053 then found = m.quests[id][i].status == 3 end end
    check(found, "Shared quest status follows the same ID across " .. id)
end
for _, bad in ipairs({ { {1053, 1, ""}, {1053, 4, ""} }, { {0, 4, ""} }, { {1053, 7, ""} }, { {1053, 2, "|bad"} }, { {1053, 2} } }) do
    encoded[8] = bad; check(not BM.UnpackProfile(BM.Encode(encoded)), "Malformed or duplicate quest entries are rejected")
end
for _, schema in ipairs({ 1, 2 }) do
    encoded = BM.Decode(BM.Character.wire); encoded[1] = schema
    if schema == 1 then encoded[11] = nil end
    encoded[8] = {}; for i = 1, 24 do encoded[8][i] = { i % 7, "old " .. i } end
    received = BM.UnpackProfile(BM.Encode(encoded))
    check(received and received.gold == BM.SelfProfile.gold, "Legacy profile preserves gold and history")
    for i, id in ipairs(BM.LegacyQuestIDs) do assert(received.quests[BM.QuestIndex[id]][1] == i % 7) end
    check(received.quests[BM.QuestIndex[96395]][1] == 0, "An old snapshot never fabricates progress for new dungeons")
    encoded[8][25] = { 4, "" }; check(not BM.UnpackProfile(BM.Encode(encoded)), "Invalid legacy catalog length is rejected")
end
-- A full quest log with long progress text and populated gear fits the same transport cap.
profile = BM.UnpackProfile(BM.Character.wire)
for i = 1, 25 do profile.quests[i] = { 2, string.rep("1/100 ", 26) } end
for i = 1, 19 do profile.items[i] = "item:123" .. string.rep(":0", 80) end
local wire = BM.PackProfile(profile)
check(wire and #wire <= BM.MAX_WIRE_BYTES and BM.UnpackProfile(wire), "Full log, gear and dungeon catalog fit bounded packet transport")
check(BM.PackProfile(BM.UnpackProfile(wire)) == wire, "New format has a stable encode/decode round trip")
for i = 1, #BM.QuestList do profile.quests[i] = { 2, string.rep("x", 160) } end
wire = BM.PackProfile(profile)
check(wire and BM.UnpackProfile(wire).quests[1][1] == 2, "Excess objective text is omitted without losing statuses or the snapshot")
check(not BM.Decode("a513:"), "Decoder retains an explicit array limit")
BM.ShowTab("quests"); Mock.Click(page.dungeonButtons["blackrock-depths"]); Mock.Click(page.next)
Mock.Snapshot(CommunitiesFrame, "tests/dungeons.json")
print(checks .. " dungeon catalog, navigation, legacy migration and payload checks passed.")
