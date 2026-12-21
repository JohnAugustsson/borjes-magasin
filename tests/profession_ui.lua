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
local assignments = { [5001] = 403, [5002] = 400 }
for i = 3, 239 do assignments[5000 + i] = 900 end
BM.Character.professions = {
    { id=202, name="Engineering", rank=225, maxRank=300, recipes=ids,
        categories={
            [100]={name="Classic Engineering",order=1},
            [400]={name="Devices",parentID=100,order=5}, [403]={name="Optics",parentID=400,order=1},
            [900]={name="Parts",order=1}, [800]={name="Unused category",order=0},
        }, recipeCategories=assignments },
    { id=186, name="Mining", rank=150, maxRank=225 },
    { id=185, name="Cooking", rank=5, maxRank=75, recipes={} },
}
local function store(peer, books)
    check(BM.StoreGuildProfessions(peer, BM.Now() .. ":" .. BM.PackProfessions(books)), "Store peer profession data")
    BM.RebuildMembers()
end
store("clara-forever", {})
store("bob-forever", {
    {id=202, name="Ingenieurskunst", rank=200, maxRank=225, recipes={5002}},
    {id=186, name="Mining", rank=150, maxRank=300},
})
local original = BM.GetGuildProfessions
local reads = {}
BM.GetGuildProfessions = function(id)
    reads[id] = (reads[id] or 0) + 1
    return original(id)
end
Mock.Click(BM.Window.tabs.professions)
local p = BM.Window.pages.professions
check(p:IsVisible() and BM.Window:IsVisible(), "Profession tab opens in the ledger")
check(not reads["clara-forever"] and not reads["bob-forever"], "Rendering profession counts does not decode peers' recipe books")
check(p.skills[1].label:GetText() == "Cooking" and p.skills[2].label:GetText() == "Engineering"
    and p.skills[3].label:GetText() == "Mining" and not p.skills[4], "Distinct professions alphabetized by name, grouped by ID")
check(p.skillID == 185 and p.memberID == BM.SelfID and p.skills[1].count:GetText()=="1", "First profession selects a matching member")
check(p.notice:GetText() == "No learned recipes in this book." and p.count:GetText() == "0 learned", "Scanned empty book")
Mock.Click(p.skills[2])
check(p.memberID == BM.SelfID and p.memberName:GetText():find("Alice"), "Top-ranked crafter controls the book")
check(p.skills[2].count:GetText()=="2" and p.rows[1].rank:GetText()=="225 / 300"
    and p.rows[2].rank:GetText()=="200 / 225", "Current skill outranks percentage of cap")
check(BM.Window.footer:GetText()=="Engineering / 2 members","Footer describes the selected profession")
check(not reads["bob-forever"], "Unselected crafter's full recipe book stays lazy")
check(#p.results == 240 and p.count:GetText() == "240 learned", "List contains the entire book")
check(#p.recipeRows == math.ceil(p.recipeScroll.viewportHeight / 25) + 1 and #p.recipeRows < #ids,
    "Large books reuse a viewport-sized row pool")
local function headings()
    local labels = {}
    for _, row in ipairs(p.displayRows) do
        if row.heading then labels[#labels + 1] = row.name end
    end
    return table.concat(labels, ",")
end
check(headings() == "Parts,Devices,Optics,Uncategorized recipes", "Native uiOrder and parent grouping with an unassigned fallback")
check(p.displayRows[1].id == 900 and p.displayRows[1].count == 237, "Category count excludes adjacent categories")
Mock.Click(p.recipeRows[1])
check(#p.displayRows < 12 and #p.results == 240 and p.count:GetText() == "240 learned", "Collapsing a category keeps learned totals")
p.recipeSearch:SetText("pARts")
check(#p.results == 237 and #p.displayRows == 238 and headings() == "Parts", "Searching a collapsed category shows its recipes")
p.recipeSearch:SetText("deVices")
check(#p.results == 2 and headings() == "Classic Engineering,Devices,Optics" and p.results[1].id == 5001,
    "Matching a parent includes its subcategories before directly attached recipes")
p.recipeSearch:SetText("optics")
check(#p.results == 1 and #p.displayRows == 4 and p.displayRows[3].depth == 2, "Matching a child keeps the native ancestor path")
p.recipeSearch:SetText("")
check(#p.displayRows < 12, "Clearing search restores the category's previous collapse state")
Mock.Click(p.recipeRows[1])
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
check(headings() == "Classic Engineering,Devices,Optics", "Name search shows only relevant category headings")
check(p.count:GetText() == "1 of 240" and p.recipeScroll:GetVerticalScroll() == 0, "Filtered count and scroll")
p.recipeSearch:SetText("5001"); check(#p.results == 1 and p.results[1].id == 5001, "Search by ID")
p.recipeSearch:SetText("%["); check(#p.results == 0, "Literal search handles pattern characters")
Mock.Click(p.rows[2])
check(p.memberID=="bob-forever" and BM.State.member==p.memberID and #p.results==1
    and p.results[1].id==5002 and p.recipeTitle:GetText()=="Engineering recipes", "Clicking crafter opens matching book even across locales")
check(p.recipeSearch:GetText()=="" and p.recipeScroll:GetVerticalScroll()==0, "Changing crafter resets recipe state")
BM.Refresh()
check(p.memberID=="bob-forever", "Refresh keeps selected lower-ranked crafter")
p.recipeSearch:SetText("Widget")
Mock.Click(p.skills[3])
check(p.recipeSearch:GetText() == "" and p.notice:GetText() == "No recipe book recorded for this profession.", "Unrecorded book and reset search")
check(p.memberID==BM.SelfID and p.rows[1].member.id==BM.SelfID and p.rows[2].member.id=="bob-forever",
    "Changing profession selects first member, with equal ranks ordered by name")
store("clara-forever", {{ id=185, name="Cooking", rank=100, maxRank=150, recipes={5001} }})
BM.Refresh()
check(p.skillID==186 and p.skills[1].count:GetText()=="2", "New data updates counts without changing profession")
Mock.Click(p.skills[1])
check(p.results[1].name == names[5001] and p.memberName:GetText():find("Clara"), "Highest skill first even if the crafter is offline")
check(headings() == "Recipes without category data", "Legacy recipe IDs stay visible with a distinct category state")
p.recipeSearch:SetText("stews")
check(#p.results == 0, "Legacy category text can't match before a category snapshot arrives")
local categoryPacket = BM.PackProfessionCategories({
    id=185, recipes={5001}, categories={[90]={name="Stews",order=2}}, recipeCategories={[5001]=90},
})
check(BM.StoreGuildProfessionCategories("clara-forever", BM.Now() .. ":" .. assert(categoryPacket)), "Accept standalone category update")
BM.RebuildMembers(); BM.Refresh()
check(p.recipeSearch:GetText() == "stews" and #p.results == 1 and headings() == "Stews",
    "Fresh category data updates a remote member's active filter without reselecting the book")
if arg[1] then Mock.Snapshot(BM.Window,arg[1]) end
Mock.Click(BM.Window.partyFilter)
check(p.memberID == BM.SelfID and not p.rows[2]:IsShown() and p.skills[1].count:GetText()=="1",
    "Party filter excludes the offline guild member and updates counts")
BM.Window.search:SetText("not a member")
check(p.empty:IsShown() and not p.details:IsShown() and #p.results == 0, "No stale book after filtering out every member")
check(not p.skills[1]:IsShown() and p.noSkills:IsShown() and not p.member and not p.skill, "No stale profession or crafter selection")
BM.Window.search:SetText("Mage")
check(p.memberID=="bob-forever" and #p.results==1 and p.skills[1].count:GetText()=="1"
    and not p.skills[3]:IsShown(), "Class search filters both the groups and their member lists")
BM.Window.search:SetText("")
Mock.Click(BM.Window.partyFilter)
store("bob-forever", {{id=202,name="Engineering",rank=300,maxRank=300,recipes={5001,5002}},
    {id=164,name="Blacksmithing",rank=0,maxRank=0}})
BM.Refresh()
check(p.skillID==202 and p.memberID=="bob-forever" and p.rows[1].member.id=="bob-forever"
    and p.rows[1].rank:GetText()=="300 / 300" and #p.results==2, "Rank updates re-sort and keep the selected crafter")
Mock.Click(p.skills[1])
check(p.skillID==164 and p.rows[1].rank:GetText()=="0", "Rank zero and unknown cap are usable")
store("bob-forever", {})
BM.Refresh()
check(p.skillID==185 and p.memberID=="clara-forever" and not p.skills[4]:IsShown(), "Last crafter unlearning a skill removes its group")
BM.Window.search:SetText("Bob")
check(p.noSkills:IsShown() and not p.details:IsVisible() and #p.results==0, "Matching guildmate with empty snapshot contributes no phantom skill")
BM.Window.search:SetText("")
Mock.Click(BM.Window.tabs.gear)
check(BM.State.member=="clara-forever", "Other roster tabs follow the crafter")
print(checks .. " profession UI checks passed.")
