local _, BM = ...
local W = {}
BM.BlacklistWire = W
W.MAX_BYTES = 512 -- one versioned report (two 96-byte names and a 240-byte reason)
local waiting, queued, active, urgent, ask, offerAt, askedAt, lastRequest, servingDigest
local retryAt, failedSince, revision, digest, rows, encoded

local function key(entry)
    return BM.Canonical(entry.player) .. "\0" .. BM.Canonical(entry.author)
end
local function pack(entry)
    return BM.Encode({1, entry.player, entry.author, entry.note, entry.at})
end
local function clearOutgoing()
    waiting, queued, active, urgent = {}, 0, nil, nil
    ask, offerAt, servingDigest, retryAt, failedSince = false, nil, nil, 0, nil
end
function W.Reset()
    clearOutgoing()
    askedAt, lastRequest, revision, digest, rows = nil, {}, nil, nil, nil
    encoded = setmetatable({}, {__mode = "k"})
end
W.Reset()

-- Reports are sorted by the model, independent of insertion/network order.
-- Only calculate the cache fingerprint when a peer compares lists.
local function inventory()
    local entries = BM.GetBlacklistEntries()
    if digest and revision == BM.BlacklistRevision then return digest, rows end
    local hash = 5381
    rows = {}
    for _, entry in ipairs(entries) do
        local item = encoded[entry]
        if not item then
            local payload, rowHash = pack(entry), 5381
            for i = 1, #payload do rowHash = (rowHash * 33 + payload:byte(i)) % 2147483647 end
            item = {key(entry), payload, rowHash}
            encoded[entry] = item
        end
        rows[#rows + 1] = item
        hash = (hash * 65599 + item[3]) % 2147483647
    end
    digest, revision = #rows .. "-" .. hash, BM.BlacklistRevision
    return digest, rows
end
local function enqueue(k, payload, immediate)
    if not waiting[k] then
        if queued >= BM.MAX_BLACKLIST_ENTRIES then
            if not immediate then return end
            waiting[next(waiting)] = nil
            queued = queued - 1
        end
        queued = queued + 1
    end
    waiting[k] = payload
    if immediate then urgent = k end
end
local function replay()
    local _, entries = inventory()
    for _, item in ipairs(entries) do enqueue(item[1], item[2]) end
end
function W.Queue(entry)
    enqueue(key(entry), pack(entry), true)
end
function W.Query()
    ask = true
end
function W.Pending()
    return ask or offerAt ~= nil or active ~= nil or queued > 0
end

-- Only an upgraded client asks for this extension. Jitter lets one guildmate
-- volunteer per distinct list. A requester with local-only reports reciprocates.
function W.Control(peer, message)
    local kind, count, hash = message:match("^1|([QD])|(%d+)%-(%d+)$")
    if not kind or #count > 4 or #hash > 10 or tonumber(count) > BM.MAX_BLACKLIST_ENTRIES
        or tonumber(hash) >= 2147483647 then return false end
    local tag = count .. "-" .. hash
    local now = GetTime()
    if kind == "Q" then
        if lastRequest[peer] and now - lastRequest[peer] < 5 then return true end
        lastRequest[peer] = now
        if inventory() ~= tag and not offerAt then offerAt = now + .5 + math.random() * 4 end
    else
        if (offerAt or askedAt) and inventory() == tag then offerAt, askedAt = nil, nil end
        -- Two members can volunteer on the same tick before hearing the other.
        -- The lower sender ID finishes their identical list, even on a busy channel.
        if servingDigest == tag and peer < BM.SelfID and inventory() == tag then
            waiting, queued, active, urgent, servingDigest = {}, 0, nil, nil, nil
        end
        if askedAt and now - askedAt <= 90 and inventory() ~= tag then
            if not offerAt and servingDigest ~= inventory() then offerAt = now + .5 + math.random() * 4 end
            askedAt = nil
        end
    end
    return true
end

function W.Receive(peer, payload)
    local v = BM.Decode(payload)
    if type(v) ~= "table" or #v ~= 5 or v[1] ~= 1 then return false end
    local entry = {player = v[2], author = v[3], note = v[4], at = v[5]}
    local accepted, changed = BM.ApplyBlacklistEntry(peer, entry)
    if not accepted then return false end
    local k = key(entry)
    -- A copy just reached the whole guild. Suppress our duplicate or superseded copy.
    if waiting[k] and (changed or waiting[k] == payload) then
        waiting[k], queued = nil, queued - 1
        if urgent == k then urgent = nil end
    end
    if active and active.key == k and (changed or active.payload == payload) then active = nil end
    if not active and queued == 0 then servingDigest = nil end
    return true
end

-- Shares the single packet budget with snapshots and profession books.
function W.Tick(now, sendControl, sendPart, newTransfer)
    if now < retryAt then return false end
    local ok
    if ask then
        ok = sendControl("1|Q|" .. inventory())
        if ok then ask, askedAt = false, now end
    elseif offerAt and now >= offerAt then
        local tag = inventory()
        ok = sendControl("1|D|" .. tag)
        if ok then
            offerAt, servingDigest = nil, tag
            replay()
            if queued == 0 and not active then servingDigest = nil end
        end
    else
        if not active then
            local k = urgent or next(waiting)
            if not k then return false end
            active = newTransfer(waiting[k], "blacklist")
            active.key = k
            waiting[k], queued, urgent = nil, queued - 1, nil
        end
        ok = sendPart(active, "B")
        if ok and active.next > active.count then
            active = nil
            if queued == 0 then servingDigest = nil end
        end
    end
    if ok then retryAt, failedSince = 0, nil
    else
        failedSince = failedSince or now
        if now - failedSince >= 120 then clearOutgoing()
        else retryAt = now + 10 end
    end
    return true
end
