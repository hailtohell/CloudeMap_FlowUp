# Runs the mock in Lua 5.1 (lupa.lua51), as WoW does.
# PLUGIN_DIR=<this repo> python3 -I tools/mock/run_mock.py <CloudeMap folder> xy tools/mock/mock_plugin.lua
import sys
import lupa.lua51 as lupa
addon_dir, variant = sys.argv[1], sys.argv[2]
lua = lupa.LuaRuntime(unpack_returned_tuples=True)
src = open(sys.argv[3]).read()
fn = lua.eval("function(src, a, b) local f, e = loadstring(src, 'mock.lua'); if not f then error(e) end; return f(a, b) end")
try:
    fn(src, addon_dir, variant)
except Exception as e:
    print("LUA ERROR:", e)
