local Mock = dofile("tests/mock_wow.lua")
dofile("tests/live_mock.lua")(Mock)
local BM = dofile("tests/load.lua")
Mock.Fire("ADDON_LOADED", "borjes-magasin")
Mock.Fire("PLAYER_LOGIN")
Mock.Advance(2)
BM.Open()

local checks = 0
local function check(ok, message) checks = checks + 1; assert(ok, message) end
local names, requests = {}, {}
C_Spell = {
    GetSpellName = function(id) return names[id] end,
    RequestLoadSpellData = function(id) requests[id] = (requests[id] or 0) + 1 end,
}
local ids = {}
for i = 1, 240 do
    local id = 5000 + i
    ids[i] = id
    if i > 1 then names[id] = string.format("Widget %03d", i) end
end
BM.Character.professions = {
    { id=202, name="Engineering", rank=225, maxRank=300, recipes=ids },
    { id=186, name="Mining", rank=150, maxRank=225 },
    { id=185, name="Cooking", rank=5, maxRank=75, recipes={} },
}
local function store(peer, books)
    check(BM.StoreGuildProfessions(peer, BM.Now() .. ":" .. BM.PackProfessions(books)), "Store peer profession data")
    BM.RebuildMembers()
end
store("clara-forever", {})
local original = BM.GetGuildProfessions
local reads = {}
BM.GetGuildProfessions = function(id)
    reads[id] = (reads[id] or 0) + 1
    return original(id)
end
Mock.Click(BM.Window.tabs.professions)
local p = BM.Window.pages.professions
check(p:IsVisible() and BM.Window:GetParent() == CommunitiesFrame, "New tab lives in the native guild window")
check(not reads["clara-forever"] and not reads["bob-forever"], "Rendering roster does not decode peers' recipe books")
check(p.memberID == BM.SelfID and p.memberName:GetText():find("Alice"), "Selected roster member controls details")
check(p.skills[1].label:GetText() == "Engineering" and p.skills[1].rank:GetText() == "225 / 300", "Skill name and rank")
check(#p.results == 240 and p.count:GetText() == "240 learned", "List contains the entire book")
check(#p.recipeRows < 12, "Large books reuse a bounded row pool")
p.recipeScroll:SetVerticalScroll(p.recipeScroll:GetVerticalScrollRange())
p.recipeScroll:GetScript("OnVerticalScroll")(p.recipeScroll)
local last
for _, row in ipairs(p.recipeRows) do if row:IsShown() then last = row.recipe end end
check(last == p.results[#p.results], "End of a long recipe book is reachable")

p.recipeSearch:SetText("gOgGlEs")
check(p.notice:GetText() == "No matching recipes.", "Typed query with no current name match")
check(requests[5001] == 1, "Cold spell requested once across filters")
names[5001] = "Flying Tiger Goggles"
Mock.Fire("SPELL_DATA_LOAD_RESULT", 5001, true)
Mock.Advance(.25)
check(#p.results == 1 and p.results[1].name == names[5001], "Spell data arrival updates active name search")
check(p.count:GetText() == "1 of 240" and p.recipeScroll:GetVerticalScroll() == 0, "Filtered count and scroll")
p.recipeSearch:SetText("5001"); check(#p.results == 1 and p.results[1].id == 5001, "Search by ID")
p.recipeSearch:SetText("%["); check(#p.results == 0, "Literal search handles pattern characters")
Mock.Click(p.skills[2])
check(p.recipeSearch:GetText() == "" and p.notice:GetText() == "No recipe book recorded for this profession.", "Unrecorded book and reset search")
Mock.Click(p.skills[3])
check(p.notice:GetText() == "No learned recipes in this book." and p.count:GetText() == "0 learned", "Scanned empty book")
Mock.Click(p.rows[2])
check(p.memberID == "bob-forever" and p.notice:GetText() == "Profession data hasn't been shared yet.", "Member with no shared professions")
Mock.Click(p.rows[3])
check(p.memberID == "clara-forever" and p.notice:GetText() == "No professions learned.", "Known empty profession list")
store("clara-forever", {{ id=185, name="Cooking", rank=100, maxRank=150, recipes={5001} }})
BM.Refresh()
check(p.results[1].name == names[5001] and p.memberName:GetText():find("Clara"), "Offline member's new data refreshes the current selection")
Mock.Click(BM.Window.partyFilter)
check(p.memberID ~= "clara-forever" and not p.rows[3]:IsShown(), "Party filter excludes the offline guild member")
BM.Window.search:SetText("not a member")
check(p.empty:IsShown() and not p.details:IsShown() and #p.results == 0, "No stale book after filtering out every member")
print(checks .. " profession UI checks passed.")
