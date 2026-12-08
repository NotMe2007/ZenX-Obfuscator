local loadstring = loadstring or load -- Lua 5.2+ only has load
-- ZenX: a function with more VM instructions than unpack() can return on
-- Lua 5.1 (about 8000) must still obfuscate. The Windows exe runs Lua 5.1.
local Prometheus = require('src.prometheus')
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Error
local Parser = require('prometheus.parser')
local Compiler = require('prometheus.vm.compiler')

local lines, expected = {'local t = {3, 5, 7}', 'local x = 0'}, 0
for i = 1, 1000 do
    lines[#lines + 1] = 'x = x + ' .. (i % 97) .. ' * t[' .. (i % 3 + 1) .. ']'
    expected = expected + (i % 97) * ({3, 5, 7})[i % 3 + 1]
end
lines[#lines + 1] = 'return x'
local source = table.concat(lines, '\n')

local proto = Compiler:compile(Parser:new({LuaVersion = 'Lua51'}):parse(source))
assert(#proto.code > 9000, 'test needs a function bigger than unpack() allows (' .. #proto.code .. ')')
local generated = Prometheus.Pipeline:fromConfig({LuaVersion = 'Lua51', Seed = 5, Steps = {{Name = 'Vmify'}}})
    :apply(source)
assert(assert(loadstring(generated))() == expected, 'big function changed')
print('VM big function checks passed (' .. #proto.code .. ' instructions)')
