-- Two Forever clients connected exclusively by the normal CHAT_MSG_ADDON event.
local assertions = 0
local function check(yes, message) assertions = assertions + 1; assert(yes, message) end

local function client(name, saved)
    local env = setmetatable({}, { __index = _G }); env._G = env
    env.BorjesMagasinDB = saved or {heartbeatMinutes = 0}
    env.loadfile = function(path) return setfenv(assert(loadfile(path)), env) end
    env.dofile = function(path) return env.loadfile(path)() end
    local m = env.dofile("tests/mock_wow.lua")
    env.dofile("tests/live_mock.lua")(m, {name = name})
    env.RegionalUniqueNamesEnabled = function() return true end
    env.UnitFullName = function(unit) if unit == "player" then return name:match("^(%S+) (%S+)$") end end
    m.roster = {{name = "Alice Ash", classID = 1, level = 40}, {name = "Alice Oak", classID = 1, level = 40},
        {name = "Bob Oak", classID = 8, level = 40}}
    local send = env.C_ChatInfo.SendAddonMessage
    env.C_ChatInfo.SendAddonMessage = function(...)
        local r = send(...)
        if r == 0 then m.sent[#m.sent][4] = name:gsub(" ", "-") end
        return r
    end
    m.recipes = {}
    for i = 1, 1200 do m.recipes[i] = i * 4891 end
    env.GetProfessions = function() return 1, 2 end
    env.GetProfessionInfo = function(slot)
        return slot == 1 and "Engineer: Ω" or "Mining", nil, 175, 225, nil, nil, slot == 1 and 202 or 186
    end
    local no = function() return false end
    env.C_TradeSkillUI = {
        IsTradeSkillReady=function() return true end, IsTradeSkillLinked=no, IsTradeSkillGuild=no,
        IsTradeSkillGuildMember=no, IsNPCCrafting=no, GetBaseProfessionInfo=function() return {professionID=202} end,
        GetAllRecipeIDs=function() return m.recipes end, GetRecipeInfo=function(id) return {learned=true, recipeID=id} end,
    }
    local b = env.dofile("tests/load.lua")
    m.Fire("ADDON_LOADED", "borjes-magasin"); m.Fire("PLAYER_LOGIN")
    return {b=b, m=m, env=env, cursor=0}
end
local function advance(a,b,seconds,drop)
    local function relay(from,to)
        for i=from.cursor+1,#from.m.sent do
            local msg = from.m.sent[i]
            if not (drop and drop(msg,from)) then to.m.Fire("CHAT_MSG_ADDON", unpack(msg,1,4)) end
        end
        from.cursor = #from.m.sent
    end
    for _=1,seconds*2 do a.m.Advance(.5); b.m.Advance(.5); relay(a,b); relay(b,a) end
end
local function skill(books,id)
    for _,s in ipairs(books or {}) do if s.id==id then return s end end
end
local function packets(client, start)
    local count, last = 0
    for i=start or 1,#client.m.sent do
        local p=client.m.sent[i]
        if p[2]:sub(1,4)=="1|P|" then count=count+1; last=p end
    end
    return count,last
end
local a,b=client("Alice Ash"),client("Bob Oak")
advance(a,b,90)
local first = skill(b.b.GetGuildProfessions("alice-ash"),202)
check(first and first.recipes == nil and first.rank == 175,"unopened skills shared on login, without claiming zero recipes")
check(not b.b.GetGuildProfessions("alice-oak"),"distinct two-word peer")
local afterLogin = #a.m.sent
a.m.Fire("TRADE_SKILL_SHOW"); advance(a,b,9)
check(#skill(a.b.Character.professions,202).recipes == 1200,"actual local client scanned a large book")
check(#a.m.sent==afterLogin,"opening and scanning does not broadcast")
a.b.RequestSync(true); advance(a,b,55)
local remote = skill(b.b.GetGuildProfessions("alice-ash"),202)
check(#remote.recipes==1200 and remote.recipes[1200]==1200*4891 and remote.name=="Engineer: Ω","full multi-packet book via existing request")
check(skill(b.b.GetGuildProfessions("alice-ash"),186).recipes==nil,"unopened second book remains unknown")
local count,last=packets(a,afterLogin+1); check(count>10 and count<35,"compact transfer of 1200 large nonconsecutive numeric IDs")
for i,p in ipairs(a.m.sent) do
    check(#p[2]<=240 and p[3]=="GUILD","bounded hidden guild packets only")
    if i>1 then check(p.at-a.m.sent[i-1].at>=.399,"both data types share a single packet pacer") end
end
local saved=b.env.BorjesMagasinDB
local restored=client("Bob Oak",saved)
check(#skill(restored.b.GetGuildProfessions("alice-ash"),202).recipes==1200,"offline recipe book restored from saved variables")
local before=packets(a)
a.b.SetHeartbeatMinutes(5); advance(a,b,335)
check(packets(a)==before,"unchanged large recipe book is skipped by heartbeat")
a.m.recipes[1201]=1201*4891; a.m.Fire("TRADE_SKILL_LIST_UPDATE"); advance(a,b,9)
check(packets(a)==before,"learned recipes alone do not broadcast")
advance(a,b,305)
check(#skill(b.b.GetGuildProfessions("alice-ash"),202).recipes==1201,"changed book reaches peer on heartbeat")
a.b.SetHeartbeatMinutes(0)
a.m.recipes[1202]=1202*4891; a.m.Fire("TRADE_SKILL_LIST_UPDATE"); advance(a,b,9)
a.b.RequestSync(true)
advance(a,b,55,function(msg,from) return from==a and msg[2]:match("^1|P|[%d%-]+|2|") end)
check(#skill(b.b.GetGuildProfessions("alice-ash"),202).recipes==1201,"missing chunk preserves prior complete book")
check(b.b.GetMember("alice-ash").gold==a.m.gold,"partial recipe stream does not block normal profiles")
a.b.RequestSync(true); advance(a,b,55)
check(#skill(b.b.GetGuildProfessions("alice-ash"),202).recipes==1202,"manual request repairs a dropped transfer")
local bm=b.b
local now=bm.Now()
local function inject(books,at,id,sender,channel)
    local raw=at..":"..assert(bm.PackProfessions(books))
    local total=math.ceil(#raw/180)
    for part=total,1,-1 do
        b.m.Fire("CHAT_MSG_ADDON",bm.PREFIX,"1|P|"..id.."|"..part.."|"..total.."|"..raw:sub(180*(part-1)+1,180*part),channel or "GUILD", sender or "Alice Ash")
    end
end
inject({},now-1000,"91")
check(#skill(bm.GetGuildProfessions("alice-ash"),202).recipes==1202,"stale recipe update rejected")
inject({},now,"92","Alice Alone")
inject({},now,"93","Alice Ash","PARTY")
check(not bm.GetGuildProfessions("alice-alone") and #skill(bm.GetGuildProfessions("alice-ash"),202).recipes==1202,"sender and guild channel verified for extensions")
inject({{id=202,rank=180,maxRank=225,name="Engineering"}},now,"94")
check(#skill(bm.GetGuildProfessions("alice-ash"),202).recipes==1202,"unopened book does not erase previous known IDs")
inject({{id=202,rank=1,maxRank=75,name="Engineering",recipes={}}},now,"95")
check(#skill(bm.GetGuildProfessions("alice-ash"),202).recipes==0,"explicitly empty recipe book replaces old IDs")
inject({},now,"96")
check(#bm.GetGuildProfessions("alice-ash")==0,"known empty profession list communicates an unlearn")
for _, wire in ipairs({"","2","1|","1|1:1:75:9:x","1|1:1:75:1:X0","1|1:1:75:1:X/","1|1:1:75:1:X!","1|1:1:75:1:X-|1:1:75:1:Y-"}) do
    check(bm.UnpackProfessions(wire)==nil,"malformed book rejected: "..wire)
end
local large={}
for i=1,8 do
    local ids={}
    for j=1,2048 do ids[j]=j*4882 end
    large[i]={id=i,name="Skill",rank=1,maxRank=300,recipes=ids}
end
local encoded=assert(bm.PackProfessions(large))
check(#encoded+12 <= bm.MAX_PROFESSION_BYTES and #bm.UnpackProfessions(encoded)[8].recipes==2048,"maximum supported book fits bounded extension")
check(#encoded > bm.MAX_WIRE_BYTES,"large fixture exceeds the original base-profile size")
inject(large,now,"97")
local receivedLarge=bm.GetGuildProfessions("alice-ash")
check(#receivedLarge==8 and receivedLarge[8].recipes[2048]==2048*4882,"reverse-order large transfer is atomic above the base-profile limit")
-- A guildmate who downgrades still sends ordinary v3 gear/gold snapshots.
local oldProfile=a.b.Character.wire
for i=1,math.ceil(#oldProfile/180) do
    b.m.Fire("CHAT_MSG_ADDON",bm.PREFIX,"1|S|8989|"..i.."|"..math.ceil(#oldProfile/180).."|"..
        oldProfile:sub((i-1)*180+1,i*180),"GUILD","Alice Ash")
end
check(bm.GetGuildProfessions("alice-ash")==receivedLarge,"ordinary/older snapshots preserve the separate recipe cache")
a.m.recipes[1203]=1203*4891; a.m.Fire("TRADE_SKILL_LIST_UPDATE"); advance(a,b,9)
local pre=packets(a); a.m.Fire("PLAYER_LOGOUT")
check(packets(a)==pre,"instant logout does not burst a large profession book")

local crafter, viewer = client("Alice Oak"), client("Bob Oak")
local api = crafter.env.C_TradeSkillUI
local groupName = "Explosives: Ω"
api.GetRecipeInfo = function(id)
    return {learned=true, recipeID=id, categoryID=(id % 3 ~= 0) and 11 or nil}
end
api.GetCategoryInfo = function(id)
    if id == 11 then return {name=groupName, uiOrder=3, parentCategoryID=10} end
    if id == 10 then return {name="Gadgets", uiOrder=6} end
end
advance(crafter,viewer,70)
crafter.m.Fire("TRADE_SKILL_SHOW"); advance(crafter,viewer,9)
local start = #crafter.m.sent
crafter.b.RequestSync(true); advance(crafter,viewer,70)
local function remoteBook() return skill(viewer.b.GetGuildProfessions("alice-oak"),202) end
local categorized = remoteBook()
check(categorized.categories[10].name=="Gadgets" and categorized.categories[11].name==groupName
    and categorized.categories[11].order==3 and categorized.categories[11].parentID==10,
    "native roots, nested names, order and localized punctuation cross the guild channel")
check(categorized.recipeCategories[4891]==11 and not categorized.recipeCategories[3*4891]
    and #categorized.recipes==1200,"partial categorization keeps all learned spells")
local pChunks, cChunks = {}, {}
for i=start+1,#crafter.m.sent do
    local msg = crafter.m.sent[i]
    local kind, part, bytes = msg[2]:match("^1|([PC])|[%d%-]+|(%d+)|%d+|(.*)$")
    if kind then
        local chunks = kind=="P" and pChunks or cChunks
        chunks[tonumber(part)] = bytes
        check(msg.at-crafter.m.sent[i-1].at>=.399,"all extensions use the shared pacer")
    end
end
local pRaw = table.concat(pChunks)
check(#cChunks>5 and #pChunks>5,"multi-packet base and category transfers arrived")
local archived = client("Bob Oak",viewer.env.BorjesMagasinDB)
local archivedPeer = {id="alice-oak"}
local unpackBooks, fullReads = archived.b.UnpackProfessions, 0
archived.b.UnpackProfessions = function(...)
    fullReads = fullReads + 1
    return unpackBooks(...)
end
local summary = archived.b.GetProfessionSummary(archivedPeer)
local engineer = skill(summary,202)
check(engineer and engineer.name=="Engineer: Ω" and engineer.rank==175 and engineer.maxRank==225
    and not engineer.recipes and not engineer.categories and not engineer.recipeCategories,
    "offline profession summary contains skill details without recipes or categories")
check(skill(summary,186) and archived.b.GetProfessionSummary(archivedPeer)==summary and fullReads==0,
    "ranking reuses summaries and includes unopened books without a full decode")
check(skill(archived.b.GetGuildProfessions("alice-oak"),202).recipeCategories[4891]==11,
    "offline member categories restored after restart")
check(fullReads==1 and archived.b.GetProfessionSummary(archivedPeer)==summary and not engineer.recipes,
    "selecting a ranked peer opens the full book once and leaves the summary lightweight")
archived.b.UnpackProfessions = unpackBooks
local book={id=202,name="Engineering",rank=175,maxRank=225,recipes={1,2,3},
    categories={[10]={name="Gadgets",order=6}}, recipeCategories={[1]=10,[2]=10}}
local v1="1|202:175:225:11:Engineering111"
check(crafter.b.PackProfessions({book})==v1,"categorized senders produce byte-identical 0.6.0 profession records")
local legacyClient=client("Bob Oak")
check(legacyClient.b.StoreGuildProfessions("alice-oak",pRaw)
    and #skill(legacyClient.b.GetGuildProfessions("alice-oak"),202).recipes==1200,
    "a receiver that ignores C obtains the entire base book")
local test=viewer.b
local stamp=test.Now()
local other="alice-ash"
local function readOther() return skill(test.GetGuildProfessions(other),202) end
local function put(kind, at, body)
    local store = kind=="C" and test.StoreGuildProfessionCategories or test.StoreGuildProfessions
    return store(other,at..":"..body)
end
check(put("P",stamp-6,v1) and not readOther().categories,"legacy flat payload readable on new receiver")
local catBody=assert(test.PackProfessionCategories(book))
check(put("C",stamp-6,catBody) and readOther().recipeCategories[1]==10,"later sidecar decorates cached base")
book.categories[10].name="Devices"
local revised=assert(test.PackProfessionCategories(book))
check(put("C",stamp-3,revised) and readOther().categories[10].name=="Gadgets",
    "receiving a newer category update before its base leaves the current book intact")
check(put("P",stamp-3,v1) and readOther().categories[10].name=="Devices","out-of-order category/base arrival converges")
check(not put("C",stamp-4,catBody),"stale classifications cannot replace newer ones")
for _, invalid in ipairs({"1:202|10:10:1:1:X1", "1:202|10:98:1:1:X1",
    "1:202|10:0:1:1:X1|11:0:1:1:Y1", "1:202|10:0:1:900:X1", "1:202|10:0:1:1:X/"}) do
    check(not put("C",stamp,invalid) and readOther().categories[10].name=="Devices","invalid category extension rejected atomically")
end
check(put("P",stamp-2,"1|202:175:225:11:Engineering22") and not readOther().recipeCategories[1]
    and readOther().recipeCategories[2]==10 and not readOther().recipeCategories[4],
    "an old sender changing recipes keeps only the old classifications of matching spell IDs")
check(put("P",stamp-1,"1") and put("P",stamp,v1) and not readOther().categories,
    "unlearning and then relearning the profession drops obsolete classifications")
check(not put("C",stamp-3,revised) and not readOther().categories,
    "a late category packet from an unlearned career cannot reappear after relearning")

-- Reclassify without changing learned spell IDs. The optional transfer
-- remains atomic when one of its chunks is dropped, then a manual retry repairs it.
groupName="Bombs"
crafter.m.Fire("TRADE_SKILL_LIST_UPDATE"); advance(crafter,viewer,9)
crafter.b.SetHeartbeatMinutes(5)
advance(crafter,viewer,340,function(msg,from)
    return from==crafter and msg[2]:match("^1|C|[%d%-]+|2|")
end)
check(remoteBook().categories[11].name=="Explosives: Ω" and #remoteBook().recipes==1200,
    "dropping one category chunk retains the prior tree and completed base")
local seenChanged=false
for i=start+1,#crafter.m.sent do
    if crafter.m.sent[i][2]:find("Bombs",1,true) then seenChanged=true end
end
check(seenChanged,"changed categories with identical recipes are shared on heartbeat")
crafter.b.RequestSync(true); advance(crafter,viewer,70)
check(remoteBook().categories[11].name=="Bombs","manual resend repairs a partial sidecar")

local maxBook=large[1]
maxBook.categories,maxBook.recipeCategories={},{}
for i=1,256 do maxBook.categories[i]={name=string.rep("Q",96),order=i} end
for i,id in ipairs(maxBook.recipes) do maxBook.recipeCategories[id]=i%256+1 end
local maximum=assert(test.PackProfessionCategories(maxBook))
check(#maximum>test.MAX_WIRE_BYTES and #maximum+12<=test.MAX_PROFESSION_BYTES,
    "maximum category names and learned IDs fit a single skill's bounded transfer")
local function reverse(receiver,kind,id,raw)
    local n=math.ceil(#raw/180)
    for i=n,1,-1 do
        receiver.m.Fire("CHAT_MSG_ADDON",receiver.b.PREFIX,"1|"..kind.."|"..id.."|"..i.."|"..n.."|"..raw:sub(180*(i-1)+1,180*i),"GUILD","Alice Ash")
    end
end
stamp=test.Now()
reverse(viewer,"C","124",stamp..":"..maximum)
reverse(viewer,"P","125",stamp..":"..assert(test.PackProfessions({maxBook})))
local maxRemote=skill(test.GetGuildProfessions(other),maxBook.id)
check(maxRemote.recipeCategories[maxBook.recipes[2048]]==1 and maxRemote.categories[256].order==256,
    "maximum category transfer survives reverse chunk order before the base arrives")
do
    local peer, self = {id=other}, {id=test.SelfID}
    check(test.GetProfessionSummary(self)==test.Character.professions and skill(test.GetProfessionSummary(self),202),
        "the player sees current local skills without a guild echo")
    local largeSummary = test.GetProfessionSummary(peer)
    check(largeSummary[1].rank==1 and not largeSummary[1].recipes and not largeSummary[1].categories
        and not largeSummary[1].recipeCategories and test.GetGuildProfessions(other)[1]==maxRemote,
        "summarizing a decoded book does not strip the selected member's recipe data")
    local originalScope = test.GuildScope
    test.GuildScope = originalScope .. "-another"
    check(not test.GetProfessionSummary(peer), "rankings never reuse a peer from a different guild")
    check(put("P",stamp,"1|185:0:0:7:Cooking-") and skill(test.GetProfessionSummary(peer),185).rank==0,
        "a shared skill with zero rank and unknown maximum remains in the list")
    check(put("P",stamp,"1|185:100:150:7:Cooking") and skill(test.GetProfessionSummary(peer),185).rank==100,
        "a replacement packet at the same timestamp refreshes the ranking")
    check(put("P",stamp,"1") and #test.GetProfessionSummary(peer)==0,
        "known empty profession list clears the previous summary")
    local guild = test.DB.guildProfessions[test.GuildScope]
    for _, bad in ipairs({{}, "not a packet", (stamp+301)..":1", stamp..":1|202:301:300:1:X-",
            stamp..":1|202:1:75:1:X-|202:2:75:1:Y-", stamp..":1|202:1:75:1:X/",
            stamp..":1|202:1:75:1:X0", stamp..":1|202:1:75:1:X"..string.rep("1",2049)}) do
        guild[other] = bad
        check(not test.GetProfessionSummary(peer) and not test.GetGuildProfessions(other),
            "malformed stored snapshots cannot introduce a ranked member or a partial book")
    end
    guild[other] = stamp..":"..encoded
    local restoredSummary = test.GetProfessionSummary(peer)
    check(#restoredSummary==8 and not restoredSummary[8].recipes and #test.GetGuildProfessions(other)[8].recipes==2048,
        "a valid replacement restores a cached maximum-size summary and can still be opened")
    test.GuildScope = originalScope
    check(#test.GetProfessionSummary(peer)==1 and test.GetGuildProfessions(other)[1].categories[256].order==256,
        "switching back restores the original guild's skill and categories")
end
print(assertions.." profession transport, persistence, limits and compatibility checks passed.")
