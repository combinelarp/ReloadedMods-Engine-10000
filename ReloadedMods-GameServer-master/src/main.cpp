#include "TypeDef.h"
#include "Object/Singleton.h"
#include "Server.h"
#include "ServerConfig.h"
#include "ConfigIO.h"
#include "Log/Logger.h"
#include "MapConfigLoader.h"
#include "Lua/LuaEngine.h"
#include "Lua/ScriptManager.h"
#include "Lua/LuaStubs.h"
#include "DB/SqliteDB.h"
#include "Setting/MultiLanTipSetting.h"

#include "json.hpp"
#include <unistd.h>

using json = nlohmann::json;

static void ApplyJson(ServerConfig& cfg, const json& j)
{
    cfg.ip = j.value("ip", cfg.ip);
    cfg.port = j.value("port", cfg.port);
    cfg.maxPlayers = j.value("maxPlayers", cfg.maxPlayers);
    cfg.onlineMode = j.value("onlineMode", cfg.onlineMode);
    cfg.mapFolder = j.value("mapFolder", cfg.mapFolder);
    cfg.spawnPosX = j.value("spawnPosX", cfg.spawnPosX);
    cfg.spawnPosY = j.value("spawnPosY", cfg.spawnPosY);
    cfg.spawnPosZ = j.value("spawnPosZ", cfg.spawnPosZ);
    cfg.luaGameFolder = j.value("luaGameFolder", cfg.luaGameFolder);
}

int main(int argc, char** argv)
{
    ServerConfig cfg;

    try {
        if (argc >= 2) {
            json j = json::parse(argv[1]);
            ApplyJson(cfg, j);
            LogInfo("Config loaded from argv JSON");
        }
        else {
            if (!LoadConfig(cfg, "config.json")) {
                LogWarn("config.json not found, creating default");

                json def;
                def["ip"] = cfg.ip;
                def["port"] = cfg.port;
                def["maxPlayers"] = cfg.maxPlayers;
                def["mapFolder"] = cfg.mapFolder;
                def["luaGameFolder"] = cfg.luaGameFolder;

                SaveConfig(cfg, "config.json");
            }

            LogInfo("Config loaded from config.json");
        }
    }
    catch (const std::exception& e) {
        LogError("Failed to load config JSON: %s", e.what());
        return 1;
    }

    // Load spawn position from map config.yml
    int sx = cfg.spawnPosX, sy = cfg.spawnPosY, sz = cfg.spawnPosZ;
    if (loadSpawnPosFromConfigYml(cfg.mapFolder, sx, sy, sz)) {
        cfg.spawnPosX = sx;
        cfg.spawnPosY = sy;
        cfg.spawnPosZ = sz;
        LogInfo("Spawn position loaded from config.yml: [%d, %d, %d]", cfg.spawnPosX, cfg.spawnPosY, cfg.spawnPosZ);
    }

    LogDebug("IP=%s, Port=%d, Max Players=%d, Map Path=%s, Online Mode=%s",
         cfg.ip.c_str(), cfg.port, cfg.maxPlayers, cfg.mapFolder.c_str(), cfg.onlineMode ? "true" : "false");

    Server server(
        &cfg
    );

    if (!server.start()) {
        LogError("Server failed to start");
        return 1;
    }

    LogInfo("Server started");

    SqliteDB::getInstance()->init("gameData/game.db");

    // HostApi.broadCastMsgByType sends a tip id; the 1.2.4 client cannot
    // localise it, so the server has to resolve the text itself.
    MultiLanTipSetting::loadSetting("Media/Setting/GameTip");

    // Load Lua scripts (Common lib + configurable game folder).
    ScriptManager::getInstance()->loadScripts("Script/Common", cfg.luaGameFolder.c_str());

    // Trigger GameInit event so scripts initialize match/config and spawn pos.
    {
        lua_State* L = LuaEngine::getInstance()->getLuaState();
        std::string configPath = cfg.mapFolder + "/config.yml";

        lua_newtable(L);
        const char* worldMethods[] = {
            "setTimeStopped", "setWorldTime", "resetMap", "setBlockToAir", "setBlock",
            "getBlockId", "getEntity", "removeEntity", "spawnItemInWorld", "addRankNpc",
            "addMerchant", "addVehicle", "addCreature", "addCreatureWithName",
            "addCreatureWithPlayer", "addActorNpcWithJsonResult", "addSessionNpc",
            "addSimpleEffect", "changePlayerActor", "restorePlayerActor",
            "addGoodsGroupToShop", "addGoodsToShop", "resetSignText", NULL
        };
        for (int i = 0; worldMethods[i]; i++) {
            lua_pushcclosure(L, [](lua_State*) -> int { return 0; }, 0);
            lua_setfield(L, -2, worldMethods[i]);
        }
        lua_setglobal(L, "_serverworld_stub");

        lua_newtable(L);
        lua_pushstring(L, "http://localhost");
        lua_setfield(L, -2, "rankAddr");
        lua_pushstring(L, "http://localhost");
        lua_setfield(L, -2, "rewardAddr");
        lua_pushstring(L, "http://localhost");
        lua_setfield(L, -2, "propAddr");
        lua_pushstring(L, "http://localhost");
        lua_setfield(L, -2, "blockymodsRewardAddr");
        lua_pushinteger(L, cfg.maxPlayers);
        lua_setfield(L, -2, "maxPlayers");
        lua_setglobal(L, "_cfg_stub");

        lua_newtable(L);
        lua_pushinteger(L, cfg.spawnPosX);
        lua_setfield(L, -2, "x");
        lua_pushinteger(L, cfg.spawnPosY);
        lua_setfield(L, -2, "y");
        lua_pushinteger(L, cfg.spawnPosZ);
        lua_setfield(L, -2, "z");
        lua_setglobal(L, "initPos");

        if (luaEventBegin(L, "GameInitEvent")) {
            lua_pushstring(L, configPath.c_str());
            lua_pushstring(L, "v1");
            lua_getglobal(L, "_serverworld_stub");
            lua_getglobal(L, "_cfg_stub");
            lua_getglobal(L, "initPos");
            luaEventEnd(L, 5);
        }

        lua_getglobal(L, "initPos");
        if (lua_istable(L, -1)) {
            lua_getfield(L, -1, "x");
            if (lua_isnumber(L, -1)) cfg.spawnPosX = (int)lua_tointeger(L, -1);
            lua_pop(L, 1);
            lua_getfield(L, -1, "y");
            if (lua_isnumber(L, -1)) cfg.spawnPosY = (int)lua_tointeger(L, -1);
            lua_pop(L, 1);
            lua_getfield(L, -1, "z");
            if (lua_isnumber(L, -1)) cfg.spawnPosZ = (int)lua_tointeger(L, -1);
            lua_pop(L, 1);
        }
        lua_pop(L, 1);
        LogInfo("Spawn position after GameInit: [%d, %d, %d]", cfg.spawnPosX, cfg.spawnPosY, cfg.spawnPosZ);
    }

    while (true) {
        server.tick();
        usleep(1000 * 5);
    }

    return 0;
}