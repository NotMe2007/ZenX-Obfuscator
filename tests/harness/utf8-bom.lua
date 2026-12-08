local loadstring = loadstring or load -- Lua 5.2+ only has load
-- ZenX: files saved as "UTF-8 with BOM" (Notepad does this) start with the
-- bytes EF BB BF. They must obfuscate like the same file without them.
local Prometheus = require('src.prometheus')
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Error
local BOM = '\239\187\191'
local source = 'local greeting = "hi"\nreturn greeting .. "!", 42'
for _, preset in ipairs({'Minify', 'Roblox', 'Weak', 'Medium'}) do
    local config = require('src.presets')[preset]
    local generated = Prometheus.Pipeline:fromConfig({LuaVersion = 'Lua51', Seed = 3, Steps = config.Steps})
        :apply(BOM .. source)
    assert(generated:sub(1, 3) ~= BOM, preset .. ': output must not start with a BOM')
    local a, b = assert(loadstring(generated))()
    assert(a == 'hi!' and b == 42, preset .. ': BOM file changed')
end
-- A BOM anywhere else is still a real (invalid) character.
assert(not pcall(function()
    Prometheus.Pipeline:fromConfig({LuaVersion = 'Lua51', Seed = 3, Steps = {}}):apply('return 1' .. BOM)
end), 'only a leading BOM is skipped')
print('UTF-8 BOM checks passed')
