local BM = {}
for _, file in ipairs({ "Data", "Dungeons", "Profiler", "Codec", "Capture", "Sync", "SelfTest", "UI", "Guild", "Core" }) do
    assert(loadfile("borjes-magasin/" .. file .. ".lua"))("borjes-magasin", BM)
end
return BM
