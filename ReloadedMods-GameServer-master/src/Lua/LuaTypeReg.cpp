#include "LuaTypeReg.h"
#include "TypeDef.h"
#include "Log/Logger.h"

extern "C" {
#include <lua.h>
#include <lauxlib.h>
#include <lualib.h>
}

// Vector3i registration
static int vec3i_new(lua_State* L) {
    lua_newtable(L);
    lua_pushinteger(L, 0); lua_setfield(L, -2, "x");
    lua_pushinteger(L, 0); lua_setfield(L, -2, "y");
    lua_pushinteger(L, 0); lua_setfield(L, -2, "z");
    return 1;
}

static int vec3_new(lua_State* L) {
    lua_newtable(L);
    lua_pushnumber(L, 0.0); lua_setfield(L, -2, "x");
    lua_pushnumber(L, 0.0); lua_setfield(L, -2, "y");
    lua_pushnumber(L, 0.0); lua_setfield(L, -2, "z");
    return 1;
}

void registerLuaTypes(lua_State* L) {
    // Vector3i
    lua_newtable(L);
    lua_pushcclosure(L, vec3i_new, 0);
    lua_setfield(L, -2, "new");
    lua_setglobal(L, "Vector3i");

    // Vector3
    lua_newtable(L);
    lua_pushcclosure(L, vec3_new, 0);
    lua_setfield(L, -2, "new");
    lua_setglobal(L, "Vector3");
}