local loadstring = loadstring or load -- Lua 5.2+ only has load
-- Upstream issue #72: the "Tamper Detected!" and "Access Denied" texts are
-- settings (Message) so a script can show its own text.
local Prometheus = require('src.prometheus')
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Error

local text = 'Get the real copy: "discord" \\ \n line 2'
local function build(steps)
    return Prometheus.Pipeline:fromConfig({LuaVersion = 'Lua51', Seed = 7, Steps = steps})
        :apply('return "ran"')
end

-- AntiDeobfuscator with CrashMode "error" throws the Message as is.
local generated = build({{Name = 'AntiDeobfuscator', Settings = {CrashMode = 'error', Message = text}}})
local chunk = assert(loadstring(generated))
assert(chunk() == 'ran', 'a normal run must not see the message')
game = {PlaceId = 123456} -- what the deobfuscator sandbox fakes
local ok, err = pcall(chunk)
game = nil
assert(not ok and err == text, 'AntiDeobfuscator message: ' .. tostring(err))

-- Defaults stay the same.
generated = build({{Name = 'AntiDeobfuscator', Settings = {CrashMode = 'error'}}})
assert(generated:find('Access Denied', 1, true), 'default AntiDeobfuscator text')
generated = build({{Name = 'AntiTamper', Settings = {UseDebug = false}}})
assert(generated:find('Tamper Detected!', 1, true), 'default AntiTamper text')

-- AntiTamper writes its Message into the error call and still runs.
generated = build({{Name = 'AntiTamper', Settings = {UseDebug = false, Message = text}}})
assert(not generated:find('Tamper Detected!', 1, true), 'AntiTamper ignored Message')
assert(generated:find('Get the real copy', 1, true), 'AntiTamper message missing')
assert(assert(loadstring(generated))() == 'ran', 'AntiTamper output must still run')

-- A wrong type is reported instead of being used.
assert(not pcall(build, {{Name = 'AntiTamper', Settings = {Message = 5}}}), 'Message must be a string')
print('error message checks passed')
