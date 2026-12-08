#include "C2SInitPacketHandles.h"
#include "Network/ClientPeer.h"
#include "Network/ServerNetwork.h"
#include "Core.h"
#include "Network/protocol/S2CPackets.h"
#include "Server.h"
#include "Entity/Entity.h"
#include "World/World.h"

#include "Lua/LuaEngine.h"
#include "Lua/LuaStubs.h"

extern "C" {
#include <lua.h>
#include <lauxlib.h>
#include <lualib.h>
}

#define I64FMT "%lld"
#define U64FMT "%llu"

static int lua_nop(lua_State* L) { return 0; }

static void pushInventoryProxy(lua_State* L) {
    lua_newtable(L);
    lua_newtable(L);
    lua_pushcclosure(L, lua_nop, 0);
    lua_setfield(L, -2, "__index");
    lua_setmetatable(L, -2);
    const char* methods[] = {
        "clear", "getItemNum", "removeItem", "addItem", "getInventoryEnderChest", NULL
    };
    for (int i = 0; methods[i]; i++) {
        lua_pushcclosure(L, lua_nop, 0);
        lua_setfield(L, -2, methods[i]);
    }
}

static void pushEntityProxy(lua_State* L, ui64 rakssid) {
    lua_newtable(L);
    lua_newtable(L);
    lua_pushcclosure(L, lua_nop, 0);
    lua_setfield(L, -2, "__index");
    lua_setmetatable(L, -2);

    // getInventory
    lua_pushcclosure(L, [](lua_State* L) -> int {
        pushInventoryProxy(L);
        return 1;
    }, 0);
    lua_setfield(L, -2, "getInventory");

    // getInventoryEnderChest
    lua_pushcclosure(L, [](lua_State* L) -> int {
        pushInventoryProxy(L);
        return 1;
    }, 0);
    lua_setfield(L, -2, "getInventoryEnderChest");

    // getFoodStats
    lua_pushcclosure(L, [](lua_State* L) -> int {
        lua_newtable(L);
        lua_pushcclosure(L, lua_nop, 0);
        lua_setfield(L, -2, "setFoodLevel");
        lua_pushcclosure(L, [](lua_State* L) -> int { lua_pushinteger(L, 20); return 1; }, 0);
        lua_setfield(L, -2, "getFoodLevel");
        return 1;
    }, 0);
    lua_setfield(L, -2, "getFoodStats");

    // hashCode / entityId
    lua_pushinteger(L, (lua_Integer)rakssid);
    lua_pushcclosure(L, [](lua_State* L) -> int {
        lua_pushinteger(L, (lua_Integer)lua_tointeger(L, lua_upvalueindex(1)));
        return 1;
    }, 1);
    lua_setfield(L, -2, "hashCode");

    // generic no-op methods
    const char* methods[] = {
        "addNightVisionPotionEffect", "addItem", "addGunItem", "equipArmor",
        "removeItem", "clearInv", "setEntityHealth", "heal", "updateExp",
        "getPosition", "getYaw", "setPositionAndRotation", "getSex",
        "isWatchMode", "setAllowFlying", "changeMaxHealth", "getMaxHealth",
        "getCurrency", "getDiamond", "getGold", "setCurrency", "addCurrency",
        "subCurrency", "setUnlockedCommodities", "addBackpackCapacity",
        "subBackpackCapacity", "resetBackpack", "setArmItem", "fillInvetory",
        "fillEnderInvetory", "addEffect", "removeEffect", "clearEffects",
        "setRespawnPos", "teleportPos", "teleportPosWithYaw", "changeClothes",
        "resetClothes", "playSkillEffect", "sendSkillEffect", "getDefence",
        "getAttack", "addVehicles", "leaveVehicle", "consumeDiamonds",
        "isVisitor", "setPersonalShopArea", "setOnFrozen", "setOnFire",
        "addCustomEffect", "getRanch", "getBirdSimulator", "setBagInfo",
        "setBirdConvert", "addEchantmentItem", "addEchantmentsItem",
        "replaceItem", "addGunDamage", "addGunBulletNum", "subGunRecoil",
        "changeHeart", "setSpeedAddition", "getItemNumById", "getHeldItemId",
        "getFoodLevel", "setFoodLevel", "setShowName", NULL
    };
    for (int i = 0; methods[i]; i++) {
        lua_pushcclosure(L, lua_nop, 0);
        lua_setfield(L, -2, methods[i]);
    }

    // getPosition returns a table
    lua_pushcclosure(L, [](lua_State* L) -> int {
        lua_newtable(L);
        lua_pushinteger(L, 0); lua_setfield(L, -2, "x");
        lua_pushinteger(L, 0); lua_setfield(L, -2, "y");
        lua_pushinteger(L, 0); lua_setfield(L, -2, "z");
        return 1;
    }, 0);
    lua_setfield(L, -2, "getPosition");
}

static void pushClientPeer(lua_State* L, ui64 rakssid) {
    lua_newtable(L);

    // getRakssid
    lua_pushinteger(L, (lua_Integer)rakssid);
    lua_pushcclosure(L, [](lua_State* L) -> int {
        lua_pushinteger(L, lua_tointeger(L, lua_upvalueindex(1)));
        return 1;
    }, 1);
    lua_setfield(L, -2, "getRakssid");

    // getPlatformUserId
    lua_pushinteger(L, (lua_Integer)rakssid);
    lua_pushcclosure(L, [](lua_State* L) -> int {
        ui64 id = (ui64)lua_tointeger(L, lua_upvalueindex(1));
        auto cp = Server::Instance()->getNetwork()->findPlayerByRakssid(id);
        if (cp) lua_pushinteger(L, (lua_Integer)cp->getPlatformUserId());
        else lua_pushinteger(L, 0);
        return 1;
    }, 1);
    lua_setfield(L, -2, "getPlatformUserId");

    // getName
    lua_pushinteger(L, (lua_Integer)rakssid);
    lua_pushcclosure(L, [](lua_State* L) -> int {
        ui64 id = (ui64)lua_tointeger(L, lua_upvalueindex(1));
        auto cp = Server::Instance()->getNetwork()->findPlayerByRakssid(id);
        if (cp) lua_pushstring(L, cp->getName().c_str());
        else lua_pushstring(L, "");
        return 1;
    }, 1);
    lua_setfield(L, -2, "getName");

    // getEntityPlayer
    lua_pushinteger(L, (lua_Integer)rakssid);
    lua_pushcclosure(L, [](lua_State* L) -> int {
        ui64 id = (ui64)lua_tointeger(L, lua_upvalueindex(1));
        pushEntityProxy(L, id);
        return 1;
    }, 1);
    lua_setfield(L, -2, "getEntityPlayer");

    // sendLoginResult
    lua_pushinteger(L, (lua_Integer)rakssid);
    lua_pushcclosure(L, [](lua_State* L) -> int {
        ui64 id = (ui64)lua_tointeger(L, lua_upvalueindex(1));
        auto cp = Server::Instance()->getNetwork()->findPlayerByRakssid(id);
        if (cp) {
            bool suc = lua_toboolean(L, 1);
            int teamId = (int)luaL_optinteger(L, 2, 0);
            const char* teamName = luaL_optstring(L, 3, "");
            int curPlayer = (int)luaL_optinteger(L, 4, 0);
            int maxPlayer = (int)luaL_optinteger(L, 5, 16);
            cp->sendLoginResult(suc, teamId, teamName, curPlayer, maxPlayer);
        }
        return 0;
    }, 1);
    lua_setfield(L, -2, "sendLoginResult");

    // setShowName
    lua_pushinteger(L, (lua_Integer)rakssid);
    lua_pushcclosure(L, [](lua_State* L) -> int {
        ui64 id = (ui64)lua_tointeger(L, lua_upvalueindex(1));
        auto cp = Server::Instance()->getNetwork()->findPlayerByRakssid(id);
        if (cp) {
            const char* name = luaL_optstring(L, 1, "");
            ui64 targetId = (ui64)luaL_optinteger(L, 2, 0);
            cp->setShowName(name, targetId);
        }
        return 0;
    }, 1);
    lua_setfield(L, -2, "setShowName");

    // setRespawnPos (no-op to avoid crash)
    lua_pushcclosure(L, lua_nop, 0);
    lua_setfield(L, -2, "setRespawnPos");
}

void C2SInitPacketHandles::handlePacket(std::shared_ptr<ClientPeer>& clientPeer, std::shared_ptr<C2SPacketLogin>& packet)
{
    if (!clientPeer) {
        LogError("C2SPacketLogin clientPeer is nullptr, platform uid " U64FMT ", name %s",
            packet->m_platformUserId, packet->m_gameToken.c_str());
        return;
    }

    if (clientPeer->hasLogon() && clientPeer->getPlatformUserId() == packet->m_platformUserId) {
        LogError("C2SPacketLogin , recv same login packet twice, session id " U64FMT ", platform uid " U64FMT ", name %s",
            clientPeer->getRakssid(), packet->m_platformUserId, packet->m_gameToken.c_str());
        return;
    }

    {
        clientPeer->setPlatformUserId(packet->m_platformUserId);
        if (!packet->m_language.empty())
            clientPeer->setLanguage(packet->m_language);
        clientPeer->setShowName(packet->m_gameToken);
        clientPeer->setName(packet->m_gameToken);

        EntityPlayerMP *pPlayer = new EntityPlayerMP(packet->m_gameToken.c_str(), clientPeer->getPlatformUserId(), clientPeer->getRakssid());
        auto cfg = Server::Instance()->m_cfg;
        auto world = Server::Instance()->getWorld();
        pPlayer->position.set(cfg->spawnPosX, cfg->spawnPosY, cfg->spawnPosZ);
        pPlayer->world = world;
        world->addEntity(pPlayer);

        world->updatePlayerChunks(pPlayer);
        clientPeer->setEntityPlayer(pPlayer);
        if (pPlayer->firstSpawn) {
            pPlayer->clearLoadedChunks();
            pPlayer->firstSpawn = false;
        }
        Server::Instance()->getEntityTracker()->trackEntity(pPlayer);
        auto sender = Server::Instance()->getNetwork()->getSender();
        sender->sendGameInfo(clientPeer->getRakssid(), pPlayer->entityId, { cfg->spawnPosX, cfg->spawnPosY, cfg->spawnPosZ },
            false, 0, Server::Instance()->getGameType(), 0);
        LogInfo("C2SPacketLogin token correct, session id " U64FMT ", platform uid " U64FMT ", name %s",
            clientPeer->getRakssid(), packet->m_platformUserId, packet->m_gameToken.c_str());

        clientPeer->login();

        // Trigger Lua dynamic attr + login + first spawn, matching the 2018 flow
        // where ClientPeer::login() invokes PlayerLoginEvent and the handler then
        // fires PlayerFirstSpawnEvent.
        {
            lua_State* L = LuaEngine::getInstance()->getLuaState();
            int team = (Server::Instance()->getNetwork()->getPlayers().size() % 2) + 1;

            if (luaEventBegin(L, "PlayerDynamicAttrEvent")) {
                lua_pushinteger(L, (lua_Integer)packet->m_platformUserId);
                lua_pushinteger(L, 0);
                lua_pushinteger(L, team);
                lua_pushinteger(L, 1001);
                lua_pushboolean(L, 1);
                lua_pushinteger(L, 0);
                luaEventEnd(L, 6);
            }

            if (luaEventBegin(L, "PlayerLoginEvent")) {
                pushClientPeer(L, clientPeer->getRakssid());
                luaEventEnd(L, 1);
            }

            if (luaEventBegin(L, "PlayerFirstSpawnEvent")) {
                pushClientPeer(L, clientPeer->getRakssid());
                luaEventEnd(L, 1);
            }

            // Without Lua scripts nothing would ever confirm the login.
            if (!LuaEngine::getInstance()->isLoadSuc()) {
                sender->sendLoginResult(clientPeer->getRakssid(), 0);
            }
        }

        auto gs = std::make_shared<S2CPacketGameStatus>();
        gs->m_status = 1;
        ServerNetwork::Instance()->sendPacket(gs, clientPeer->getRakssid(), true);
        auto af = std::make_shared<S2CPacketSetAllowFlying>();
        af->allowFlying = 1;
        ServerNetwork::Instance()->sendPacket(af, clientPeer->getRakssid(), true);
    }
}

void C2SInitPacketHandles::handleMobileLogin(ui64 rakssid, const String& name, ui64 platformUserId)
{
    auto clientPeer = Server::Instance()->getNetwork()->findPlayerByRakssid(rakssid);
    if (!clientPeer || clientPeer->hasLogon())
        return;

    clientPeer->setPlatformUserId(platformUserId);
    clientPeer->setShowName(name);
    clientPeer->setName(name);

    if (!clientPeer->getEntityPlayer())
    {
        EntityPlayerMP* pPlayer = new EntityPlayerMP(name.c_str(), platformUserId, rakssid);
        auto cfg = Server::Instance()->m_cfg;
        auto world = Server::Instance()->getWorld();
        pPlayer->position.set(cfg->spawnPosX, cfg->spawnPosY, cfg->spawnPosZ);
        pPlayer->world = world;
        world->addEntity(pPlayer);
        world->updatePlayerChunks(pPlayer);
        clientPeer->setEntityPlayer(pPlayer);
        if (pPlayer->firstSpawn) {
            pPlayer->clearLoadedChunks();
            pPlayer->firstSpawn = false;
        }
        Server::Instance()->getEntityTracker()->trackEntity(pPlayer);
    }

    // Deliberately no ClientPeer::login(): it would send C++ login/spawn
    // packets to a mobile session that speaks a different wire format.
    clientPeer->markLogon();
    LogInfo("mobile login registered in game layer, sid " U64FMT ", name %s", rakssid, name.c_str());

    lua_State* L = LuaEngine::getInstance()->getLuaState();
    int team = (Server::Instance()->getNetwork()->getPlayers().size() % 2) + 1;

    if (luaEventBegin(L, "PlayerDynamicAttrEvent")) {
        lua_pushinteger(L, (lua_Integer)platformUserId);
        lua_pushinteger(L, 0);
        lua_pushinteger(L, team);
        lua_pushinteger(L, 1001);
        lua_pushboolean(L, 1);
        lua_pushinteger(L, 0);
        luaEventEnd(L, 6, 0, "PlayerDynamicAttrEvent");
    }

    if (luaEventBegin(L, "PlayerLoginEvent")) {
        pushClientPeer(L, rakssid);
        luaEventEnd(L, 1, 0, "PlayerLoginEvent");
    }

    if (luaEventBegin(L, "PlayerFirstSpawnEvent")) {
        pushClientPeer(L, rakssid);
        luaEventEnd(L, 1, 0, "PlayerFirstSpawnEvent");
    }
}

void C2SInitPacketHandles::handlePacket(std::shared_ptr<ClientPeer>& clientPeer,
    std::shared_ptr<C2SPacketRebirth>& packet)
{
    if (!clientPeer)
        return;

    EntityPlayerMP* player = clientPeer->getEntityPlayer();
    if (!player) {
        LogError("recv C2SPacketRebirth before login, session id " U64FMT, clientPeer->getRakssid());
        return;
    }

    auto cfg = Server::Instance()->m_cfg;
    player->setPosition(cfg->spawnPosX, cfg->spawnPosY, cfg->spawnPosZ);

    lua_State* L = LuaEngine::getInstance()->getLuaState();
    if (luaEventBegin(L, "PlayerRespawnEvent")) {
        pushClientPeer(L, clientPeer->getRakssid());
        luaEventEnd(L, 1);
    }
}

void C2SInitPacketHandles::handlePacket(std::shared_ptr<ClientPeer>& clientPeer,
    std::shared_ptr<C2SPacketCheckCSVersion>& packet)
{
    if (!clientPeer) {
        LogError("C2SPacketCheckCSVersion clientPeer is nullptr, return");
        return;
    }

    int curVersion = 10039;
    bool bIsSameVersion = true;
    auto resultPacket = std::make_shared<S2CPacketCheckCSVersionResult>();
    resultPacket->m_success = bIsSameVersion;
    resultPacket->m_serverVersion = curVersion;
    ServerNetwork::Instance()->sendPacket(resultPacket, clientPeer->getRakssid(), true);
}