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
local function enum(names) local t = {_first_item = 0, _last_item = #names - 1}; for i, n in ipairs(names) do t[i - 1] = n end; return t end
env.df = {
  physical_attribute_type = enum{'STRENGTH','AGILITY','TOUGHNESS','ENDURANCE','RECUPERATION','DISEASE_RESISTANCE'},
  mental_attribute_type = enum{'ANALYTICAL_ABILITY','FOCUS','WILLPOWER','CREATIVITY','INTUITION','PATIENCE','MEMORY','LINGUISTIC_ABILITY','SPATIAL_SENSE','MUSICALITY','KINESTHETIC_SENSE','EMPATHY','SOCIAL_AWARENESS'},
  global = {game = {main_interface = {view_sheets = {}}}},
}
env.dfhack = {onStateChange = {}, utf2df = function(s) return s end, findScript = function() return MOD .. '/internal/bloodlines/strings_en.lua' end,
  filesystem = {listdir = function() return {'strings_en.lua'} end}, persistent = {}}
env.dfhack_flags = {module = true}
local f = io.open(MOD .. '/bloodlines.lua'); local src = f:read('a'); f:close()
-- expose locals for tests: append an export block before the command-line section
src = src:gsub('\n%-%-%-+\n%-%- 20%. Command line', [[

TEST = {decimal = decimal, litter_letter = litter_letter, wrap_lines = wrap_lines, T = T, TC = TC, genes_for_value = genes_for_value,
  value_from_genes = value_from_genes, cross = cross, expressed_defects = expressed_defects, prime_counts = prime_counts,
  genetic_value = genetic_value, inbreeding_coefficient = inbreeding_coefficient, migrate_state = migrate_state,
  round_floats = round_floats, birth_text = birth_text, fill_missing_fields = fill_missing_fields,
  default_state = default_state, set_language = set_language, generation_of = generation_of, MENTAL = MENTAL,
  details_mode = details_mode, mental_shown = mental_shown, scan = scan, heritable_values = heritable_values, read_config = read_config, inbreeding_mode = inbreeding_mode, defects_on = defects_on}
%0]])
assert(load(src, 'bloodlines', 't', env))()
return env
