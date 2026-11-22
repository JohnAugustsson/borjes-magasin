-- Replay the Forever profession API without requiring an open game client.
local Mock = dofile("tests/mock_wow.lua")
dofile("tests/live_mock.lua")(Mock)
local BM = {}
for _, file in ipairs({"Data", "Professions"}) do
    assert(loadfile("borjes-magasin/" .. file .. ".lua"))("borjes-magasin", BM)
end
BM.Character, BM.SelfProfile = {}, {}
local slots = {1, 2, nil, nil, 5}
local skills = {
    [1] = {"Engineering", 143, 225, 202},
    [2] = {"Mining", 154, 225, 186},
    [5] = {"Cooking", 27, 75, 185},
}
function GetProfessions() return unpack(slots, 1, 7) end
function GetProfessionInfo(index)
    local s = skills[index]
    if s then return s[1], 0, s[2], s[3], nil, nil, s[4] end
end
local source = 202
local ids, facts = {100, 101, 102, 101, 103, 104}, {
    [100]={learned=true,craftable=false,categoryID=81}, [101]={learned=true,isEnchantingRecipe=true,categoryID=82},
    [102]={learned=false,categoryID=999}, [103]={learned=true,isDummyRecipe=true,categoryID=999}, [104]={learned=true,isRecraft=true},
}
local categoryReads, categoryFacts = {}, {
    [41]={categoryID=41,name="Ingenjörskonst",uiOrder=5},
    [60]={categoryID=60,name="Verktyg",parentCategoryID=41,uiOrder=2},
    [81]={categoryID=81,name="Delar",parentCategoryID=41,uiOrder=10},
    [82]={categoryID=82,name="Delar",parentCategoryID=60,uiOrder=1},
}
local linked, guild, member, npc, ready = false, false, false, false, true
local reads = 0
C_TradeSkillUI = {
    IsTradeSkillLinked=function() return linked end,
    IsTradeSkillGuild=function() return guild end,
    IsTradeSkillGuildMember=function() return member end,
    IsNPCCrafting=function() return npc end,
    IsTradeSkillReady=function() return ready end,
    GetBaseProfessionInfo=function() return {professionID=source} end,
    GetChildProfessionInfo=function() return {professionID=source + 10000, parentProfessionID=source} end,
    GetAllRecipeIDs=function() return ids end,
    GetRecipeInfo=function(id)
        reads = reads + 1
        local info = facts[id]
        if info then info.recipeID = id end
        return info
    end,
    GetCategoryInfo=function(id) categoryReads[id] = (categoryReads[id] or 0)+1; return categoryFacts[id] end,
    GetProfessionInfoByRecipeID=function(id)
        if id == 109 or id == 110 then return {professionID=10202, parentProfessionID=202} end
    end,
}
local function skill(id)
    for _, p in ipairs(BM.Character.professions) do if p.id == id then return p end end
end
local function recipes(id)
    local s = assert(skill(id))
    return s.recipes and table.concat(s.recipes, ",") or nil
end
local function event(name, id)
    BM.ProfessionEvent(name, id)
    Mock.Advance(0.6)
end
BM.UpdateProfessionSkills()
assert(#BM.Character.professions == 3 and skill(185).rank == 27 and skill(202).maxRank == 225)
assert(BM.Character.professions[1].id == 202 and BM.Character.professions[2].id == 186
    and BM.Character.professions[3].id == 185, "preserve native profession tab order")
assert(BM.Character.professions == BM.SelfProfile.professions and recipes(202) == nil)
for _, ctx in ipairs({"linked", "guild", "member", "npc", "notReady", "unowned"}) do
    source = ctx == "unowned" and 333 or 202
    linked, guild, member, npc, ready = ctx == "linked", ctx == "guild", ctx == "member", ctx == "npc", ctx ~= "notReady"
    event("TRADE_SKILL_SHOW")
    assert(recipes(202) == nil and reads == 0, "read foreign or unavailable recipe data: "..ctx)
end
source = 202
event("TRADE_SKILL_SHOW")
assert(recipes(202) == "100,101" and recipes(186) == nil and recipes(185) == nil)
local engine = skill(202)
assert(engine.recipeCategories[100] == 81 and engine.recipeCategories[101] == 82)
assert(engine.categories[41].name == "Ingenjörskonst" and engine.categories[41].parentID == nil)
assert(engine.categories[81].parentID == 41 and engine.categories[82].parentID == 60 and engine.categories[60].parentID == 41)
assert(engine.categories[81].order == 10 and categoryReads[41] == 1 and not categoryReads[999],
    "shared parents are read once, and categories of untrained/dummy recipes are excluded")
-- 0.6.0 persisted only the sorted recipe IDs. A scan must upgrade an existing
-- book even if the character has learned nothing new.
engine.categories, engine.recipeCategories = nil, nil
event("TRADE_SKILL_LIST_UPDATE")
assert(skill(202).recipeCategories[101] == 82 and skill(202).categories[82].parentID == 60,
    "unchanged legacy recipe IDs acquire their native categories")
engine = skill(202)
event("TRADE_SKILL_LIST_UPDATE")
assert(engine == skill(202), "an unchanged hierarchy does not dirty the character")
categoryFacts[81].name, categoryFacts[81].uiOrder = "Komponenter", 6
event("TRADE_SKILL_LIST_UPDATE")
assert(engine.categories[81].name == "Delar" and skill(202).categories[81].name == "Komponenter"
    and skill(202).categories[81].order == 6, "metadata changes replace the immutable snapshot even without any new recipes")
local nativeLabel = string.rep("ö", 48)
categoryFacts[81].name = nativeLabel
event("TRADE_SKILL_LIST_UPDATE")
assert(skill(202).categories[81].name == nativeLabel, "a complete 96-byte localized label fits the wire")
categoryFacts[81].name = nativeLabel .. "x"
event("TRADE_SKILL_LIST_UPDATE")
assert(skill(202).categories[81].name == nativeLabel, "oversized labels must not replace a good label with truncated text")
categoryFacts[81].name = "Komponenter"
categoryFacts[81].uiOrder = nil
event("TRADE_SKILL_LIST_UPDATE")
assert(skill(202).categories[81].order == 6, "an incomplete sort field does not discard the last native order")
facts[100].categoryID = 90
categoryFacts[90] = {name="New category",parentCategoryID=91}
event("TRADE_SKILL_LIST_UPDATE")
assert(skill(202).recipeCategories[100] == 81 and not skill(202).categories[90], "incomplete parent chain preserves the prior categorization")
categoryFacts[91] = {name="Cycle",parentCategoryID=90}
event("TRADE_SKILL_LIST_UPDATE")
assert(skill(202).recipeCategories[100] == 81 and not skill(202).categories[91], "cycles cannot enter a stored tree")
categoryFacts[91] = {name="New root",parentCategoryID=0,uiOrder=12}
event("TRADE_SKILL_LIST_UPDATE")
assert(skill(202).recipeCategories[100] == 90 and skill(202).categories[90].parentID == 91
    and not skill(202).categories[91].parentID and not skill(202).categories[81], "new complete chain replaces stale category nodes")
skills[1][2] = 144
BM.RefreshProfessions()
assert(skill(202).rank == 144 and skill(202).recipeCategories[100] == 90, "a skill-up preserves recipe hierarchy")
-- An uncached previously learned entry and a temporary short list must not
-- erase it. A complete later read with an explicit negative flag can remove it.
local recipeInfo = C_TradeSkillUI.GetRecipeInfo
for _, row in ipairs({
    {learned=false}, {recipeID=105,learned=false}, {recipeID={secret=true},learned=false},
    {recipeID=101,learned={secret=true}}, {recipeID=101,learned=true,isRecraft={secret=true}},
}) do
    C_TradeSkillUI.GetRecipeInfo = function(id)
        if id == 101 then return row end
        return recipeInfo(id)
    end
    event("TRADE_SKILL_LIST_UPDATE")
    Mock.Advance(1.5)
    assert(recipes(202) == "100,101" and skill(202).recipeCategories[101] == 82,
        "incomplete or mismatched records must not overwrite a known recipe or its category")
end
C_TradeSkillUI.GetRecipeInfo = recipeInfo
facts[101] = nil
ids = {100}
event("TRADE_SKILL_LIST_UPDATE")
assert(recipes(202) == "100,101")
facts[101] = {learned=false}
event("TRADE_SKILL_LIST_UPDATE")
Mock.Advance(1.5)
assert(recipes(202) == "100")
local all = C_TradeSkillUI.GetAllRecipeIDs
C_TradeSkillUI.GetFilteredRecipeIDs, C_TradeSkillUI.GetAllRecipeIDs = all, nil
source, ids = 185, {}
event("TRADE_SKILL_DATA_SOURCE_CHANGED")
Mock.Advance(1.1)
assert(recipes(185) == nil, "empty filtered page must not mean no known recipes")
ids = {100}
event("TRADE_SKILL_LIST_UPDATE")
assert(recipes(185) == nil, "a partial first read is not a full book")
source = 202
facts[102] = {learned=true}
ids = {102}
event("TRADE_SKILL_DATA_SOURCE_CHANGED")
assert(recipes(202) == "100,102", "filtered search must only add")
C_TradeSkillUI.GetAllRecipeIDs = all
event("TRADE_SKILL_CLOSE")
local before = reads
event("NEW_RECIPE_LEARNED", 109)
assert(recipes(202) == "100,102,109" and reads == before, "attributed learned spell while book closed")
assert(skill(202).recipeCategories[100] == 90 and not skill(202).recipeCategories[109],
    "learning a recipe with the book closed preserves trusted categories and leaves the new category unknown")
event("NEW_RECIPE_LEARNED", 999)
assert(recipes(202) == "100,102,109")
-- Switch books mid-scan. A stale batch must not attach its results to another skill.
source, ids = 186, {}
for i = 400, 500 do ids[#ids + 1] = i; facts[i] = {learned=true} end
BM.ProfessionEvent("TRADE_SKILL_SHOW")
Mock.Advance(.21)
assert(reads >= before + 32 and recipes(186) == nil, "first batch is bounded and remains private")
BM.ProfessionEvent("TRADE_SKILL_DATA_SOURCE_CHANGING")
source, ids = 185, {100}
event("TRADE_SKILL_DATA_SOURCE_CHANGED")
assert(recipes(186) == nil and recipes(185) == "100")
event("TRADE_SKILL_CLOSE")
-- A missing slot or unreadable metadata during loading must not drop its learned list.
slots[1] = nil
BM.UpdateProfessionSkills()
slots[1] = 1
Mock.Advance(1.2)
assert(recipes(202) == "100,102,109")
local engineering = skills[1]
skills[1] = nil
event("SKILL_LINES_CHANGED")
Mock.Advance(1.2)
assert(recipes(202) == "100,102,109")
skills[1] = engineering
slots[1] = nil
event("SKILL_LINES_CHANGED")
Mock.Advance(1.2)
assert(not skill(202) and #BM.Character.professions == 2, "confirmed unlearning removes only the abandoned skill")
slots[1] = 1
event("SKILL_LINES_CHANGED")
assert(recipes(202) == nil, "relearning starts a fresh recipe book")
slots = {}
event("SKILL_LINES_CHANGED")
Mock.Advance(1.2)
assert(#BM.Character.professions == 0, "removing the final skill clears the list")
assert(#Mock.sent == 0, "capture must not send network traffic")
print("Profession capture PASS")
