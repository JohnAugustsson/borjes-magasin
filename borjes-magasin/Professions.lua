local _, BM = ...
local open, generation, scheduled = false, 0, false
local missingCandidate
local ownershipChecks = { "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting" }
local function validID(id) return BM.Integer(id, 1, 10000000) end
local function findSkill(list, id)
    if not validID(id) then return end
    for _, skill in ipairs(list or {}) do if skill.id == id then return skill end end
end

-- Keep the last finished snapshot. Timers and the guild sender can run between
-- scan batches, so replace arrays only after their contents are ready.
local function changed(list)
    BM.Character.professions = list
    if BM.SelfProfile then BM.SelfProfile.professions = list end
    BM.RebuildMembers()
end

function BM.RefreshProfessions(confirmRemoval)
    if not BM.Character or type(GetProfessions) ~= "function" or type(GetProfessionInfo) ~= "function" then return false end
    local ok, a, b, c, d, e, f, g = pcall(GetProfessions)
    if not ok then return false end
    local slots = {a, b, c, d, e, f, g}
    local old = BM.Character.professions
    local list, seen = {}, {}
    local different = not old
    -- Secondary professions may start after empty primary slots.
    for i = 1, 7 do
        local slot = slots[i]
        if BM.Secret(slot) then return false end
        if slot then
            local name, _, rank, maxRank, _, _, id = BM.Read(GetProfessionInfo, slot)
            name = BM.Text(name)
            if not validID(id) or name == "" or not BM.Integer(maxRank, 1, 10000)
                    or not BM.Integer(rank, 0, maxRank) then return false end
            if not seen[id] then
                seen[id] = true
                local last = findSkill(old, id)
                if last and last.name == name and last.rank == rank and last.maxRank == maxRank then
                    list[#list + 1] = last
                    if old[#list] ~= last then different = true end
                else
                    local keep = last and rank >= last.rank
                    list[#list + 1] = {id=id, name=name, rank=rank, maxRank=maxRank,
                        recipes=keep and last.recipes or nil, categories=keep and last.categories or nil,
                        recipeCategories=keep and last.recipeCategories or nil}
                    different = true
                end
            end
        end
    end
    -- Slots (even individual slots) may be missing during a transition. Require
    -- two matching observations before discarding a previously owned skill.
    local missing = {}
    for _, skill in ipairs(old or {}) do
        if not seen[skill.id] then missing[#missing + 1] = skill.id end
    end
    if #missing > 0 or (#list == 0 and not old) then
        local key = table.concat(missing, ",")
        if not confirmRemoval or key ~= missingCandidate then
            missingCandidate = key
            return false
        end
    end
    missingCandidate = nil
    if different or #list ~= #old then
        changed(list)
    end
    return true
end

function BM.UpdateProfessionSkills()
    if not BM.RefreshProfessions() then
        C_Timer.After(1, function() BM.RefreshProfessions(true) end)
    end
end

local function ownerOf(info)
    if type(info) ~= "table" or BM.Secret(info) then return end
    local list = BM.Character.professions
    return findSkill(list, info.parentProfessionID) or findSkill(list, info.professionID)
end

local function ownBook()
    local api = C_TradeSkillUI
    if not open or not BM.Character or not api or not api.GetRecipeInfo then return end
    if BM.Read(api.IsTradeSkillReady) ~= true then return end
    for _, key in ipairs(ownershipChecks) do
        if BM.Read(api[key]) ~= false then return end
    end
    local base, child = BM.Read(api.GetBaseProfessionInfo), BM.Read(api.GetChildProfessionInfo)
    return ownerOf(base) or ownerOf(child), type(child) == "table" and child.professionID or nil
end

-- The Forever recipe book gets the leaf from recipeInfo.categoryID and walks
-- GetCategoryInfo(parentCategoryID). Only publish paths that reach a root.
local function nativeCategories(api, prior)
    local cache = {}
    return function(id)
        if cache[id] ~= nil then return cache[id] end
        local raw = BM.Read(api.GetCategoryInfo, id)
        local node
        if type(raw) == "table" and not BM.Secret(raw.categoryID) and (raw.categoryID == nil or raw.categoryID == id) then
            local parent, name, order = raw.parentCategoryID, raw.name, raw.uiOrder
            if not BM.Secret(parent) and (parent == nil or parent == 0 or validID(parent))
                    and not BM.Secret(name) and type(name) == "string" and name ~= "" and BM.Text(name) == name then
                if not BM.Integer(order, 0, 1000000) then order = prior and prior[id] and prior[id].order or 0 end
                node = {name=name, parentID=validID(parent) and parent or nil, order=order}
            end
        end
        cache[id] = node or false
        return node
    end
end

-- Memoize shared branches. No partial path, detached parent or loop goes into
-- the character's data, even when an API call fails midway through a branch.
local function categoryTree(lookup)
    local nodes, depths, count = {}, {}, 0
    local function attach(leaf)
        if not validID(leaf) then return end
        if depths[leaf] then return true end
        local path, id = {}, leaf
        while id and not depths[id] do
            if #path >= 16 or count + #path >= 256 then return end
            local node = lookup(id)
            if not node then return end
            path[#path + 1] = id
            id = node.parentID
        end
        local depth = id and depths[id] or 0
        if depth + #path > 16 then return end
        for i = #path, 1, -1 do
            depth = depth + 1
            id = path[i]
            nodes[id], depths[id] = lookup(id), depth
        end
        count = count + #path
        return true
    end
    return nodes, attach
end

local function saveRecipes(skill, found, complete, captured, links)
    local old = skill.recipes
    -- A filtered or partly loaded result only provides positive evidence.
    if not complete then
        if not old or not next(found) then return end
        for _, id in ipairs(old) do found[id] = true end
    end
    local ids = {}
    for id in pairs(found) do
        if #ids >= 2048 then return end
        ids[#ids + 1] = id
    end
    table.sort(ids)
    local oldCats, oldLinks = skill.categories or {}, skill.recipeCategories or {}
    local categories, attach = categoryTree(function(id) return (captured and captured[id]) or oldCats[id] end)
    local recipeCategories, same = {}, old ~= nil and #ids == #old
    for i, id in ipairs(ids) do
        local leaf = links and links[id] or oldLinks[id]
        if attach(leaf) then recipeCategories[id] = leaf end
        if same and (old[i] ~= id or oldLinks[id] ~= recipeCategories[id]) then same = false end
    end
    if same then
        for id, node in pairs(categories) do
            local prior = oldCats[id]
            if not prior or node.name ~= prior.name or node.parentID ~= prior.parentID or node.order ~= prior.order then
                same = false; break
            end
        end
    end
    if same then return end
    local list = {}
    for i, current in ipairs(BM.Character.professions) do
        list[i] = current.id == skill.id and {id=current.id, name=current.name, rank=current.rank,
            maxRank=current.maxRank, recipes=ids, categories=next(categories) and categories or nil,
            recipeCategories=next(recipeCategories) and recipeCategories or nil} or current
    end
    changed(list)
end

local scheduleScan
local function startScan(token, retry)
    if token ~= generation or not open then return end
    if not BM.RefreshProfessions() then return end
    local skill, child = ownBook()
    local api = C_TradeSkillUI
    if not skill then return end
    local all = type(api.GetAllRecipeIDs) == "function"
    local ids = BM.Read(all and api.GetAllRecipeIDs or api.GetFilteredRecipeIDs)
    if type(ids) ~= "table" or #ids == 0 then
        -- An empty native array is also returned transiently while opening.
        if not retry then scheduleScan(true)
        elseif all and type(ids) == "table" and not skill.recipes then saveRecipes(skill, {}, true) end
        return
    end
    local scan, listed, complete = {}, {}, all
    for _, id in ipairs(ids) do
        if not validID(id) then complete = false
        elseif not listed[id] then scan[#scan + 1] = id; listed[id] = true end
    end
    -- Some source changes return an initially short list even after the book
    -- signals ready. Require a negative learned flag to remove an older recipe.
    if all then
        for _, id in ipairs(skill.recipes or {}) do
            if not listed[id] then scan[#scan + 1] = id end
        end
    end
    local index, found, links = 1, {}, {}
    local categories, attach = categoryTree(nativeCategories(api, skill.categories))
    local function step()
        if token ~= generation then return end
        local current, activeChild = ownBook()
        if not current or current.id ~= skill.id or activeChild ~= child or current.rank < skill.rank then return end
        local last = math.min(index + 31, #scan)
        for i = index, last do
            local id = scan[i]
            local info = validID(id) and BM.Read(api.GetRecipeInfo, id)
            if type(info) ~= "table" or not validID(info.recipeID) or info.recipeID ~= id
                    or BM.Secret(info.learned) or type(info.learned) ~= "boolean"
                    or BM.Secret(info.isDummyRecipe) or BM.Secret(info.isRecraft) then
                complete = false
            elseif info.learned and not info.isDummyRecipe and not info.isRecraft then
                -- Include genuinely learned recipes even without materials, a
                -- nearby station, or an item output (e.g. an enchant).
                found[id] = true
                if attach(info.categoryID) then links[id] = info.categoryID end
            end
        end
        index = last + 1
        if index <= #scan then C_Timer.After(0, step); return end
        saveRecipes(current, found, complete, categories, links)
        if all and not complete and not retry then scheduleScan(true) end
    end
    step()
end
scheduleScan = function(retry)
    if scheduled or not open then return end
    generation = generation + 1
    scheduled = true
    local token = generation
    C_Timer.After(retry and 1 or 0.2, function()
        if token ~= generation then return end
        scheduled = false
        startScan(token, retry)
    end)
end

local skillUpdate
function BM.ProfessionEvent(event, id)
    if not BM.Character then return end
    if event == "SKILL_LINES_CHANGED" then
        if not skillUpdate then
            skillUpdate = true
            C_Timer.After(0.35, function()
                skillUpdate = nil
                BM.UpdateProfessionSkills()
            end)
        end
    elseif event == "NEW_RECIPE_LEARNED" and validID(id) then
        local api = C_TradeSkillUI
        local skill = ownerOf(BM.Read(api and api.GetProfessionInfoByRecipeID, id))
        if skill and skill.recipes then saveRecipes(skill, {[id]=true}, false) end
    elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" then
        generation, scheduled = generation + 1, false
        if event == "TRADE_SKILL_SHOW" then open = true end
    elseif event == "TRADE_SKILL_CLOSE" or event == "TRADE_SKILL_DATA_SOURCE_CHANGING" then
        generation, scheduled = generation + 1, false
        if event == "TRADE_SKILL_CLOSE" then open = false end
        return
    end
    scheduleScan(false)
end
