-- Runs the unit tests outside the game, with small stand-ins for DFHack:
--   lua5.3 test/run.lua        (from the repository root)
-- They cover the logic (genes, saving, texts, main loop), not the windows.
dofile_harness = assert(loadfile('test/harness.lua'))('bloodlines/scripts_modinstalled')
dofile('test/tests.lua')
