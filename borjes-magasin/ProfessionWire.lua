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

local function unpackIDs(s)
    local ids, previous, delta, place = {}, 0, 0, 1
    for i = 1, #s do
        local digit = digits[s:byte(i)]
        if digit == nil or place > 32^4 then return end
        delta = delta + (digit % 32) * place
        if previous + delta > MAX_ID then return end
        if digit >= 32 then
            place = place * 32
        else
            if digit == 0 or #ids >= MAX_RECIPES then return end
            previous = previous + delta
            ids[#ids + 1] = previous
            delta, place = 0, 1
        end
    end
    if place == 1 then return ids end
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

function BM.UnpackProfessions(wire)
    if type(wire) ~= "string" or #wire > BM.MAX_PROFESSION_BYTES then return end
    if wire == "1" then return {} end
    if wire:sub(1, 2) ~= "1|" or wire:sub(-1) == "|" then return end
    local result, seen, pos = {}, {}, 3
    while pos <= #wire do
        if #result >= MAX_BOOKS then return end
        local ending = wire:find("|", pos, true) or #wire + 1
        local row = wire:sub(pos, ending - 1)
        local id, rank, maxRank, size, start = row:match("^(%d+):(%d+):(%d+):(%d+):()")
        id, rank, maxRank, size = tonumber(id), tonumber(rank), tonumber(maxRank), tonumber(size)
        if not size or size < 1 or size > 96 or start + size - 1 > #row then return end
        local name = row:sub(start, start + size - 1)
        if not validBook(id, name, rank, maxRank) or seen[id] then return end
        seen[id] = true
        local encoded, ids = row:sub(start + size)
        if encoded ~= "-" then
            ids = unpackIDs(encoded)
            if not ids then return end
        end
        result[#result + 1] = { id = id, rank = rank, maxRank = maxRank, name = name, recipes = ids }
        pos = ending + 1
    end
    return result
end

local decodedScope, decoded = nil, {}
local function cache(create)
    if not BM.GuildScope or not BM.DB then return end
    if decodedScope ~= BM.GuildScope then decodedScope, decoded = BM.GuildScope, {} end
    local all = BM.DB.guildProfessions
    if type(all) ~= "table" then
        if not create then return end
        all = {}; BM.DB.guildProfessions = all
    end
    local guild = all[BM.GuildScope]
    if type(guild) ~= "table" then
        if not create then return end
        guild = {}; all[BM.GuildScope] = guild
    end
    return guild
end

local function readPayload(raw)
    if type(raw) ~= "string" or #raw > BM.MAX_PROFESSION_BYTES then return end
    local stamp, start = raw:match("^(%d+):()")
    local at = tonumber(stamp)
    if not BM.Integer(at, 1, BM.Now() + 300) then return end
    return BM.UnpackProfessions(raw:sub(start)), at
end

function BM.GetGuildProfessions(peer)
    local guild = cache(false)
    local raw = guild and guild[peer]
    if not raw then return end
    local previous = decoded[peer]
    if not previous or previous.raw ~= raw then
        local books, at = readPayload(raw)
        previous = { raw = raw, books = books, at = books and at }
        decoded[peer] = previous
    end
    return previous.books, previous.at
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
    guild[peer] = raw
    decoded[peer] = { raw = raw, books = books, at = at }
    return true
end
