local _, BM = ...

-- Each positive spell-ID delta is encoded in printable base 32. The upper
-- half of the alphabet signals another digit. IDs are independent of locale.
local alphabet = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"
local digits = {}
for i = 1, #alphabet do digits[alphabet:byte(i)] = i - 1 end

local MAX_ID, MAX_BOOKS, MAX_RECIPES = 10000000, 8, 2048
BM.MAX_PROFESSION_BYTES = 65536
local function validBook(id, name, rank, maxRank)
    return BM.Integer(id, 1, MAX_ID) and type(name) == "string" and #name > 0 and BM.Text(name, 96) == name
        and BM.Integer(rank, 0, 10000) and BM.Integer(maxRank, 0, 10000) and (maxRank == 0 or rank <= maxRank)
end

local function packIDs(ids)
    if ids == nil then return "-" end -- An unopened book is different from a known empty one.
    if type(ids) ~= "table" or #ids > MAX_RECIPES then return end
    local out, previous = {}, 0
    for _, id in ipairs(ids) do
        if not BM.Integer(id, previous + 1, MAX_ID) then return end
        local delta = id - previous
        repeat
            local digit = delta % 32
            delta = math.floor(delta / 32)
            local at = 1 + digit + (delta > 0 and 32 or 0)
            out[#out + 1] = alphabet:sub(at, at)
        until delta == 0
        previous = id
    end
    return table.concat(out)
end

-- Validate the same bounds for saved summaries and full books. Only callers
-- opening a book supply an output array for the individual spell IDs.
local function readIDs(s, ids, first, last)
    local count, previous, delta, place = 0, 0, 0, 1
    for i = first, last do
        local digit = digits[s:byte(i)]
        if digit == nil or place > 32^4 then return end
        delta = delta + (digit % 32) * place
        if previous + delta > MAX_ID then return end
        if digit >= 32 then
            place = place * 32
        else
            if digit == 0 or count >= MAX_RECIPES then return end
            previous = previous + delta
            count = count + 1
            if ids then ids[count] = previous end
            delta, place = 0, 1
        end
    end
    return place == 1
end

-- The original profile format remains unchanged. A complete extension starts
-- with its schema number, followed by whole profession records; '|' cannot
-- occur in a sanitized name or the numeric encoding.
function BM.PackProfessions(books)
    if type(books) ~= "table" or #books > MAX_BOOKS then return end
    local out, seen = { "1" }, {}
    for _, book in ipairs(books) do
        if type(book) ~= "table" or not validBook(book.id, book.name, book.rank, book.maxRank) or seen[book.id] then return end
        local ids = packIDs(book.recipes)
        if not ids then return end
        seen[book.id] = true
        out[#out + 1] = table.concat({ book.id, book.rank, book.maxRank, #book.name }, ":") .. ":" .. book.name .. ids
    end
    return table.concat(out, "|")
end

local function unpackProfessions(wire, summaryOnly)
    if type(wire) ~= "string" or #wire > BM.MAX_PROFESSION_BYTES then return end
    if wire == "1" then return {} end
    if wire:sub(1, 2) ~= "1|" or wire:sub(-1) == "|" then return end
    local result, seen, pos = {}, {}, 3
    while pos <= #wire do
        if #result >= MAX_BOOKS then return end
        local ending = wire:find("|", pos, true) or #wire + 1
        local id, rank, maxRank, size, start = wire:match("^(%d+):(%d+):(%d+):(%d+):()", pos)
        id, rank, maxRank, size = tonumber(id), tonumber(rank), tonumber(maxRank), tonumber(size)
        if not size or size < 1 or size > 96 or start + size > ending then return end
        local name = wire:sub(start, start + size - 1)
        if not validBook(id, name, rank, maxRank) or seen[id] then return end
        seen[id] = true
        local first, ids = start + size
        if first + 1 ~= ending or wire:sub(first, first) ~= "-" then
            if not summaryOnly then ids = {} end
            if not readIDs(wire, ids, first, ending - 1) then return end
        end
        result[#result + 1] = { id = id, rank = rank, maxRank = maxRank, name = name, recipes = ids }
        pos = ending + 1
    end
    return result
end

function BM.UnpackProfessions(wire)
    return unpackProfessions(wire, false)
end

-- Keep the 0.6.0 profession packet intact. Each optional category packet
-- describes one skill using actual spell IDs rather than recipe positions.
-- Parent-only nodes carry an empty list. A large book still gets its own
-- 64 KiB allowance and never displaces the base list of learned recipes.
local function validCategory(node)
    return type(node) == "table" and type(node.name) == "string" and #node.name > 0
        and BM.Text(node.name, 96) == node.name and BM.Integer(node.order, 0, 1000000)
        and (node.parentID == nil or BM.Integer(node.parentID, 1, MAX_ID))
end

local function validPath(nodes, id)
    for _ = 1, 16 do
        local node = nodes[id]
        if not validCategory(node) then return false end
        id = node.parentID
        if not id then return true end
    end
    return false
end

function BM.PackProfessionCategories(book)
    if type(book) ~= "table" or not BM.Integer(book.id, 1, MAX_ID) then return end
    local nodes, links = book.categories, book.recipeCategories
    if type(nodes) ~= "table" or type(links) ~= "table" or type(book.recipes) ~= "table" or #book.recipes > MAX_RECIPES then return end
    local groups, keys = {}, {}
    for _, spell in ipairs(book.recipes) do
        local leaf = links[spell]
        if leaf then
            if not BM.Integer(leaf, 1, MAX_ID) then return end
            if not groups[leaf] then
                if not validPath(nodes, leaf) then return end
                local id = leaf
                while id and not groups[id] do
                    if #keys >= 256 then return end
                    keys[#keys + 1], groups[id] = id, {}
                    id = nodes[id].parentID
                end
            end
            groups[leaf][#groups[leaf] + 1] = spell
        end
    end
    if #keys == 0 then return end
    table.sort(keys)
    local out = {"1:" .. book.id}
    for _, id in ipairs(keys) do
        local n, ids = nodes[id], packIDs(groups[id])
        if not ids then return end
        out[#out + 1] = table.concat({id, n.parentID or 0, n.order, #n.name}, ":") .. ":" .. n.name .. ids
    end
    local wire = table.concat(out, "|")
    if #wire + 12 <= BM.MAX_PROFESSION_BYTES then return wire end
end

local function unpackCategories(wire)
    local skill, pos = wire:match("^1:(%d+)|()")
    skill = tonumber(skill)
    if not BM.Integer(skill, 1, MAX_ID) or wire:sub(-1) == "|" then return end
    local nodes, links, count, spells = {}, {}, 0, 0
    while pos <= #wire do
        count = count + 1
        if count > 256 then return end
        local ending = wire:find("|", pos, true) or #wire + 1
        local row = wire:sub(pos, ending - 1)
        local id, parent, order, size, start = row:match("^(%d+):(%d+):(%d+):(%d+):()")
        id, parent, order, size = tonumber(id), tonumber(parent), tonumber(order), tonumber(size)
        if not BM.Integer(id, 1, MAX_ID) or nodes[id] or not BM.Integer(size, 1, 96) or start + size - 1 > #row then return end
        local node = {name = row:sub(start, start + size - 1), parentID = parent ~= 0 and parent or nil, order = order}
        if not validCategory(node) then return end
        nodes[id] = node
        local ids = {}
        if not readIDs(row, ids, start + size, #row) or spells + #ids > MAX_RECIPES then return end
        for _, spell in ipairs(ids) do
            if links[spell] then return end
            links[spell] = id
        end
        spells = spells + #ids
        pos = ending + 1
    end
    if spells == 0 then return end
    for id in pairs(nodes) do if not validPath(nodes, id) then return end end
    return skill, nodes, links
end

local decodedScope, decoded = nil, {}
local function cache(create, key)
    if not BM.GuildScope or not BM.DB then return end
    if decodedScope ~= BM.GuildScope then decodedScope, decoded = BM.GuildScope, {} end
    key = key or "guildProfessions"
    local all = BM.DB[key]
    if type(all) ~= "table" then
        if not create then return end
        all = {}; BM.DB[key] = all
    end
    local guild = all[BM.GuildScope]
    if type(guild) ~= "table" then
        if not create then return end
        guild = {}; all[BM.GuildScope] = guild
    end
    return guild
end

local function splitPayload(raw)
    if type(raw) ~= "string" or #raw > BM.MAX_PROFESSION_BYTES then return end
    local stamp, start = raw:match("^(%d+):()")
    local at = tonumber(stamp)
    if not BM.Integer(at, 1, BM.Now() + 300) then return end
    return raw:sub(start), at
end

local function readPayload(raw)
    local wire, at = splitPayload(raw)
    if wire then return BM.UnpackProfessions(wire), at end
end

local function addCategories(peer, books, at)
    local guild = cache(false, "guildProfessionCategories")
    local metadata = guild and guild[peer]
    if type(metadata) ~= "table" then return end
    for _, book in ipairs(books) do
        local record = metadata[book.id]
        local wire, stamp
        if type(record) == "table" then
            wire, stamp = splitPayload(record.raw)
            if stamp and stamp > at then wire, stamp = splitPayload(record.previous) end
        end
        -- A newer category packet can arrive before its P packet. An old
        -- client can also send a later P on its own. Only decorate recipes
        -- present in that character's accepted snapshot.
        if wire and stamp <= at and book.recipes then
            local skill, nodes, links = unpackCategories(wire)
            if skill == book.id then
                local categories, recipes = {}, {}
                for _, spell in ipairs(book.recipes) do
                    local id = links[spell]
                    if id then
                        recipes[spell] = id
                        while id and not categories[id] do
                            categories[id] = nodes[id]
                            id = nodes[id].parentID
                        end
                    end
                end
                if next(recipes) then book.categories, book.recipeCategories = categories, recipes end
            end
        end
    end
end

local function cachedRecord(peer)
    local guild = cache(false)
    local raw = guild and guild[peer]
    if type(raw) ~= "string" then return end
    local previous = decoded[peer]
    if not previous or previous.raw ~= raw then
        previous = { raw = raw }
        decoded[peer] = previous
    end
    return previous
end

-- Ranking a profession must not open every guildmate's recipe book. Reuse
-- the same guild-scoped record so a new snapshot invalidates both views.
function BM.GetProfessionSummary(m)
    if type(m) ~= "table" or type(m.id) ~= "string" then return end
    if m.id == BM.SelfID then return BM.Character and BM.Character.professions end
    local record = cachedRecord(m.id)
    if not record or record.invalid then return end
    if not record.summary then
        if record.books then
            -- Already validated on receipt or when the member was selected.
            record.summary = {}
            for i, book in ipairs(record.books) do
                record.summary[i] = {id=book.id, name=book.name, rank=book.rank, maxRank=book.maxRank}
            end
        else
            local wire = splitPayload(record.raw)
            record.summary = wire and unpackProfessions(wire, true)
            if not record.summary then record.invalid = true end
        end
    end
    return record.summary
end

function BM.GetGuildProfessions(peer)
    local previous = cachedRecord(peer)
    if not previous or previous.invalid then return end
    if not previous.books then
        local books, at = readPayload(previous.raw)
        if not books then previous.invalid = true; return end
        previous.books, previous.at = books, at
    end
    if not previous.decorated then
        addCategories(peer, previous.books, previous.at)
        previous.decorated = true
    end
    return previous.books, previous.at
end

function BM.StoreGuildProfessionCategories(peer, raw)
    local wire, at = splitPayload(raw)
    local skill = wire and unpackCategories(wire)
    if not skill then return false end
    local baseGuild = cache(false)
    local base, baseAt = splitPayload(baseGuild and baseGuild[peer])
    if baseAt and (at < baseAt or (at == baseAt and not base:find("|" .. skill .. ":", 1, true))) then return false end
    local guild = cache(true, "guildProfessionCategories")
    if not guild then return false end
    local records = guild[peer]
    if type(records) ~= "table" then records = {}; guild[peer] = records end
    local old = records[skill]
    local _, oldAt = splitPayload(type(old) == "table" and old.raw)
    if oldAt and oldAt > at then return false end
    if not records[skill] then
        local count, oldest, oldestAt = 0
        for id, record in pairs(records) do
            local _, stamp = splitPayload(type(record) == "table" and record.raw)
            count = count + 1
            if not oldestAt or (stamp or 0) < oldestAt then oldest, oldestAt = id, stamp or 0 end
        end
        if count >= MAX_BOOKS then
            if at <= oldestAt then return false end
            records[oldest] = nil
        end
    end
    -- Keep at most one fallback if this packet is ahead of the base snapshot.
    -- Losing a P chunk must not hide the last complete category display.
    local previous
    if oldAt and at > (baseAt or 0) then
        previous = oldAt <= (baseAt or 0) and old.raw or old.previous
    end
    records[skill] = {raw = raw, previous = previous}
    decoded[peer] = nil
    return true
end

function BM.StoreGuildProfessions(peer, raw)
    local books, at = readPayload(raw)
    if not books then return false end
    local old, oldAt = BM.GetGuildProfessions(peer)
    if oldAt and oldAt > at then return false end
    if old then
        -- A fresh install can report a skill before its owner reopens the
        -- book. Keep known IDs until an actual book, unlearn, or rank reset.
        local retained = false
        for _, book in ipairs(books) do
            if not book.recipes then
                for _, prior in ipairs(old) do
                    if prior.id == book.id and prior.recipes and book.rank >= prior.rank then
                        book.recipes = prior.recipes; retained = true; break
                    end
                end
            end
        end
        if retained then raw = tostring(at) .. ":" .. BM.PackProfessions(books) end
    end
    local guild = cache(true)
    if not guild then return false end
    local categoryGuild = cache(false, "guildProfessionCategories")
    local records = categoryGuild and categoryGuild[peer]
    if type(records) == "table" then
        local ranks, reset = {}, {}
        for _, b in ipairs(books) do ranks[b.id] = b.rank end
        for _, b in ipairs(old or {}) do
            if ranks[b.id] and b.rank > ranks[b.id] then reset[b.id] = true end
        end
        for id, record in pairs(records) do
            local _, stamp = splitPayload(type(record) == "table" and record.raw)
            if not stamp or (not ranks[id] and stamp <= at) or (reset[id] and stamp < at) then
                records[id] = nil
            elseif not ranks[id] or reset[id] or stamp <= at then
                record.previous = nil
            end
        end
    end
    guild[peer] = raw
    decoded[peer] = { raw = raw, books = books, at = at }
    return true
end
