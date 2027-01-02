-- Minimal DFHack stubs to load bloodlines.lua outside the game and test its pure logic.
local MOD = ...
local function cls() local c = {}; c.__index = c; c.ATTRS = function() end; c.super = {} ; return setmetatable(c, {__call = function(self, t) return setmetatable(t or {}, self) end}) end
local env = setmetatable({}, {__index = _G})
env.defclass = function(_, parent) return cls() end
env.DEFAULT_NIL = {}
env.NEWLINE = {nl = true}
for _, c in ipairs{'YELLOW','GREY','DARKGREY','LIGHTGREEN','LIGHTCYAN','LIGHTRED','WHITE','RED','BROWN','LIGHTMAGENTA','LIGHTBLUE'} do env['COLOR_' .. c] = c end
env.SC_MAP_LOADED, env.SC_MAP_UNLOADED = 1, 2
env.qerror = function(m) error(m, 0) end
local modules = {
  gui = {ZScreen = cls(), ViewRect = function() end, get_interface_rect = function() end},
  json = {decode_file = function() error('no file') end, encode_file = function() end, decode = function() error('x') end},
  ['plugins.overlay'] = {OverlayWidget = cls(), get_state = function() return {config = {}} end},
  utils = {assign = function(a, b) for k, v in pairs(b) do a[k] = v end end},
  ['gui.widgets'] = {Window = cls(), Label = cls(), HotkeyLabel = cls(), CycleHotkeyLabel = cls()},
}
env.require = function(n) return modules[n] end
env.reqscript = function(name)
  local code = name:match('strings_(.+)$')
  local f = io.open(MOD .. '/internal/bloodlines/strings_' .. code .. '.lua')
  if not f then error('not found') end
  local src = f:read('a'); f:close()
  local senv = setmetatable({}, {__index = _G})
  assert(load(src, 'strings', 't', senv))()
  return senv
end
local function enum(names) local t = {_first_item = 0, _last_item = #names - 1}; for i, n in ipairs(names) do t[i - 1] = n; t[n] = i - 1 end; return t end
env.df = {
  physical_attribute_type = enum{'STRENGTH','AGILITY','TOUGHNESS','ENDURANCE','RECUPERATION','DISEASE_RESISTANCE'},
  mental_attribute_type = enum{'ANALYTICAL_ABILITY','FOCUS','WILLPOWER','CREATIVITY','INTUITION','PATIENCE','MEMORY','LINGUISTIC_ABILITY','SPATIAL_SENSE','MUSICALITY','KINESTHETIC_SENSE','EMPATHY','SOCIAL_AWARENESS'},
  personality_facet_type = enum{'LOVE_PROPENSITY','HATE_PROPENSITY','ENVY_PROPENSITY','CHEER_PROPENSITY','DEPRESSION_PROPENSITY','ANGER_PROPENSITY','ANXIETY_PROPENSITY','LUST_PROPENSITY','STRESS_VULNERABILITY','GREED',
    'IMMODERATION','VIOLENT','PERSEVERANCE','WASTEFULNESS','DISCORD','FRIENDLINESS','POLITENESS','DISDAIN_ADVICE','BRAVERY','CONFIDENCE','VANITY','AMBITION','GRATITUDE','IMMODESTY','HUMOR','VENGEFUL','PRIDE','CRUELTY',
    'SINGLEMINDED','HOPEFUL','CURIOUS','BASHFUL','PRIVACY','PERFECTIONIST','CLOSEMINDED','TOLERANT','EMOTIONALLY_OBSESSIVE','SWAYED_BY_EMOTIONS','ALTRUISM','DUTIFULNESS','THOUGHTLESSNESS','ORDERLINESS','TRUST',
    'GREGARIOUSNESS','ASSERTIVENESS','ACTIVITY_LEVEL','EXCITEMENT_SEEKING','IMAGINATION','ABSTRACT_INCLINED','ART_INCLINED'},
  global = {game = {main_interface = {view_sheets = {}}}},
}
-- like the real one: it begins with NONE = -1
do local e = env.df.personality_facet_type e[-1], e.NONE, e._first_item = 'NONE', -1, -1 end
env.dfhack = {onStateChange = {}, utf2df = function(s) return s end, findScript = function(name) return MOD .. '/' .. name .. '.lua' end,
  filesystem = {mtime = function() return 1 end, isfile = function() return true end, listdir = function() return {'strings_en.lua'} end}, persistent = {}}
-- DFHack's random generator; every run of the tests rolls the same numbers
local generator = {drandom = function() return math.random() end, random = function(_, n) return math.random(n) - 1 end}
env.dfhack.random = {new = function() return generator end}
env.dfhack_flags = {module = true}
-- The tests also reach the top-level locals of each part: here they become
-- globals (tools/check_globals.py finds a local that another part needs).
local function read(path) local f = assert(io.open(path)); local src = f:read('a'); f:close(); return src end
env.loadfile = function(path, mode, e)
  local src = '\n' .. read(path)
  src = src:gsub('\nlocal function ', '\nfunction '):gsub('\nlocal ([%w_, ]+=)', '\n%1')
  return load(src, '@' .. path, mode, e)
end
assert(load(read(MOD .. '/bloodlines.lua'), '@bloodlines.lua', 't', env))()
env.TEST = env
return env
