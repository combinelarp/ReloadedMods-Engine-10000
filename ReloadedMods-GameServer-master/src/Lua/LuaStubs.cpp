#include "LuaStubs.h"
#include "Log/Logger.h"
#include "Network/ServerNetwork.h"
#include "Server.h"
#include "Network/protocol/S2CPackets.h"
#include "Chat/ChatComponent.h"
#include "Entity/Entity.h"
#include "DB/SqliteDB.h"
#include "Setting/MultiLanTipSetting.h"

extern "C" {
#include <lua.h>
#include <lauxlib.h>
#include <lualib.h>
}

// A no-op C function that returns nothing (0 results).
static int lua_nop(lua_State* L) { return 0; }

// The 1.2.4 client has no RequestResult/GameTipNotification handlers.  System
// tips are delivered through ChatMessageNotification instead; the outbound
// protocol shim maps its 2018 id (39) down to the client's id (37).
static void sendTipNotification(ui64 rakssId, const String& msg, i32 keepTime = 5)
{
    auto notification = std::make_shared<ChatComponentNotification>(msg, keepTime, ChatComponentNotification::Type::NATURE);
    if (rakssId == 0)
        Server::Instance()->getNetwork()->getSender()->sendNotification(notification);
    else
        Server::Instance()->getNetwork()->getSender()->sendNotification(rakssId, notification);
}

// HostApi message sending functions
// sendCommonTip(rakssId, msg) - shows a common tip to player
static int sendCommonTip(lua_State* L) {
    if (!lua_isnumber(L, 1) || !lua_isstring(L, 2)) return 0;
    ui64 rakssId = (ui64)lua_tointeger(L, 1);
    const char* msg = lua_tostring(L, 2);
    sendTipNotification(rakssId, String(msg));
    return 0;
}

// sendCommonTipByType(rakssId, type, msg)
static int sendCommonTipByType(lua_State* L) {
    if (!lua_isnumber(L, 1) || !lua_isnumber(L, 2) || !lua_isstring(L, 3)) return 0;
    ui64 rakssId = (ui64)lua_tointeger(L, 1);
    const char* msg = lua_tostring(L, 3);
    sendTipNotification(rakssId, String(msg));
    return 0;
}

// broadcastMsg(targetId, type, time, msg) - broadcasts notification to players
// BMGO: creates ChatComponentNotification(msg, time, chatType) and sends notification
// sendGameStatus(rakssId, status) - sends game status to client
static int sendGameStatus(lua_State* L) {
    if (!lua_isnumber(L, 1) || !lua_isnumber(L, 2)) return 0;
    ui64 rakssId = (ui64)lua_tointeger(L, 1);
    i32 status = (i32)lua_tointeger(L, 2);
    auto packet = std::make_shared<S2CPacketGameStatus>();
    packet->m_status = status;
    if (rakssId == 0) {
        for (auto& [sid, peer] : Server::Instance()->getNetwork()->getPlayers()) {
            Server::Instance()->getNetwork()->sendPacket(packet, peer->getRakssid(), true);
        }
    } else {
        Server::Instance()->getNetwork()->sendPacket(packet, rakssId, true);
    }
    return 0;
}

static int broadcastMsg(lua_State* L) {
    if (!lua_isstring(L, 4)) return 0;
    const char* msg = lua_tostring(L, 4);
    i32 type = 0;  // default NATURE
    i32 time = 5;  // default 5 seconds
    ui64 targetId = 0;
    
    if (lua_isnumber(L, 1)) {
        targetId = (ui64)lua_tointeger(L, 1);
    }
    if (lua_isnumber(L, 2)) {
        type = (i32)lua_tointeger(L, 2);
    }
    if (lua_isnumber(L, 3)) {
        time = (i32)lua_tointeger(L, 3);
    }

    auto chatNotification = std::make_shared<ChatComponentNotification>(String(msg), time, static_cast<ChatComponentNotification::Type>(type));

    if (targetId == 0) {
        Server::Instance()->getNetwork()->getSender()->sendNotification(chatNotification);
    } else {
        Server::Instance()->getNetwork()->getSender()->sendNotification(targetId, chatNotification);
    }
    return 0;
}

// broadcastMsgByType(targetId, type, time, msgType, args) - BMGO style with ResultCode
// In Lua, called as: HostApi.broadCastMsgByType(rakssid, chatType, time, msg, args)
// where msg can be a number (message ID) or a string (message text)
static int broadcastMsgByType(lua_State* L) {
    // Arg 1: targetId (rakssid)
    // Arg 2: chat type (notification type)
    // Arg 3: time (duration in seconds)
    // Arg 4: msg - can be number (message ID) or string (message text)
    // Arg 5: args - optional string for request result
    
    ui64 targetId = 0;
    i32 chatType = 0;
    i32 time = 5;
    
    if (lua_isnumber(L, 1)) {
        targetId = (ui64)lua_tointeger(L, 1);
    }
    if (lua_isnumber(L, 2)) {
        chatType = (i32)lua_tointeger(L, 2);
    }
    if (lua_isnumber(L, 3)) {
        time = (i32)lua_tointeger(L, 3);
    }

    // Check if arg 4 is a number (message ID) or a string (message text)
    if (lua_isnumber(L, 4)) {
        // Message is a number (message ID) - send GameTipNotification like BMGO
        i32 msgType = (i32)lua_tointeger(L, 4);
        const char* args = "";
        if (lua_isstring(L, 5)) {
            args = lua_tostring(L, 5);
        }
        // The 1.2.4 client cannot localise via GameTipNotification (141), so
        // localise the id server-side and deliver plain system notifications.
        auto sendLocalized = [&](ui64 rakssId, const String& language) {
            std::string text = MultiLanTipSetting::getMessage(language, msgType, args);
            if (text.empty())
                text = args;
            auto chatNotification = std::make_shared<ChatComponentNotification>(String(text.c_str()), time, static_cast<ChatComponentNotification::Type>(chatType));
            Server::Instance()->getNetwork()->getSender()->sendNotification(rakssId, chatNotification);
        };

        if (targetId == 0) {
            for (auto& [sid, peer] : Server::Instance()->getNetwork()->getPlayers()) {
                sendLocalized(peer->getRakssid(), peer->getLanguage());
            }
        } else {
            String language = "en";
            auto peer = Server::Instance()->getNetwork()->findPlayerByRakssid(targetId);
            if (peer) language = peer->getLanguage();
            sendLocalized(targetId, language);
        }
    } else if (lua_isstring(L, 4)) {
        // Message is a string - send as chat notification
        const char* msg = lua_tostring(L, 4);
        auto chatNotification = std::make_shared<ChatComponentNotification>(String(msg), time, static_cast<ChatComponentNotification::Type>(chatType));
        if (targetId == 0) {
            Server::Instance()->getNetwork()->getSender()->sendNotification(chatNotification);
        } else {
            Server::Instance()->getNetwork()->getSender()->sendNotification(targetId, chatNotification);
        }
    }
    return 0;
}

// resetPos(rakssId, x, y, z) - teleport player
static int resetPos(lua_State* L) {
    if (!lua_isnumber(L, 1) || !lua_isnumber(L, 2) || !lua_isnumber(L, 3) || !lua_isnumber(L, 4)) return 0;
    ui64 rakssId = (ui64)lua_tointeger(L, 1);
    float x = (float)lua_tonumber(L, 2);
    float y = (float)lua_tonumber(L, 3);
    float z = (float)lua_tonumber(L, 4);
    auto cp = Server::Instance()->getNetwork()->findPlayerByRakssid(rakssId);
    if (cp && cp->getEntityPlayer()) {
        cp->teleportPlayer(cp->getEntityPlayer()->entityId, Vec3(x, y, z));
    }
    return 0;
}

// sendGameover(rakssId, msgType, code)
static int sendGameover(lua_State* L) {
    ui64 rakssId = 0;
    int msgType = 0;
    int code = 0;
    if (lua_isnumber(L, 1)) rakssId = (ui64)lua_tointeger(L, 1);
    if (lua_isnumber(L, 2)) msgType = (int)lua_tointeger(L, 2);
    if (lua_isnumber(L, 3)) code = (int)lua_tointeger(L, 3);

    String language = "en";
    auto peer = Server::Instance()->getNetwork()->findPlayerByRakssid(rakssId);
    if (peer) language = peer->getLanguage();
    String message(MultiLanTipSetting::getMessage(language, msgType, "").c_str());

    Server::Instance()->getNetwork()->getSender()->sendGameover(rakssId, message, code);
    return 0;
}

// sendSettlement(rakssId, gameType, result)
static int sendSettlement(lua_State* L) {
    if (!lua_isnumber(L, 1)) return 0;
    ui64 rakssId = (ui64)lua_tointeger(L, 1);
    String gameType = lua_isstring(L, 2) ? String(lua_tostring(L, 2)) : String("");
    String result = lua_isstring(L, 3) ? String(lua_tostring(L, 3)) : String("");
    Server::Instance()->getNetwork()->getSender()->sendSettlement(rakssId, gameType, result);
    return 0;
}

// sendKillMsg(rakssId, data)
static int sendKillMsg(lua_State* L) {
    ui64 rakssId = 0;
    const char* data = "";
    if (lua_isnumber(L, 1)) rakssId = (ui64)lua_tointeger(L, 1);
    if (lua_isstring(L, 2)) data = lua_tostring(L, 2);
    auto notification = std::make_shared<ChatComponentNotification>(String(data), 5, ChatComponentNotification::Type::NATURE);
    if (rakssId == 0) {
        Server::Instance()->getNetwork()->getSender()->sendNotification(notification);
    } else {
        Server::Instance()->getNetwork()->getSender()->sendNotification(rakssId, notification);
    }
    return 0;
}

// sendStartGame(curPlayers)
static int sendStartGame(lua_State* L) {
    int curPlayers = 0;
    if (lua_isnumber(L, 1)) curPlayers = (int)lua_tointeger(L, 1);
    auto packet = std::make_shared<S2CPacketGameStatus>();
    packet->m_status = 2; // started
    for (auto& [sid, peer] : Server::Instance()->getNetwork()->getPlayers()) {
        Server::Instance()->getNetwork()->sendPacket(packet, peer->getRakssid(), true);
    }
    return 0;
}

// sendPlaySound(rakssId, soundType)
static int sendPlaySound(lua_State* L) {
    if (!lua_isnumber(L, 1) || !lua_isnumber(L, 2)) return 0;
    ui64 rakssId = (ui64)lua_tointeger(L, 1);
    uint soundType = (uint)lua_tointeger(L, 2);
    if (rakssId == 0) {
        for (auto& [sid, peer] : Server::Instance()->getNetwork()->getPlayers()) {
            Server::Instance()->getNetwork()->getSender()->sendPlaySoundByType(peer->getRakssid(), soundType);
        }
    } else {
        Server::Instance()->getNetwork()->getSender()->sendPlaySoundByType(rakssId, soundType);
    }
    return 0;
}

// resetPosWithYaw(rakssId, x, y, z, yaw)
static int resetPosWithYaw(lua_State* L) {
    if (!lua_isnumber(L, 1) || !lua_isnumber(L, 2) || !lua_isnumber(L, 3) || !lua_isnumber(L, 4)) return 0;
    ui64 rakssId = (ui64)lua_tointeger(L, 1);
    float x = (float)lua_tonumber(L, 2);
    float y = (float)lua_tonumber(L, 3);
    float z = (float)lua_tonumber(L, 4);
    auto cp = Server::Instance()->getNetwork()->findPlayerByRakssid(rakssId);
    if (cp && cp->getEntityPlayer()) {
        cp->teleportPlayer(cp->getEntityPlayer()->entityId, Vec3(x, y, z));
    }
    return 0;
}


static void ensureSqliteInit() {
    SqliteDB::getInstance()->init("gameData/game.db");
}

static int startDBService(lua_State* L) {
    ensureSqliteInit();
    return 0;
}

static int startDBServiceByGameType(lua_State* L) {
    ensureSqliteInit();
    return 0;
}

static int setDBData(lua_State* L) {
    if (!lua_isnumber(L, 1) || !lua_isnumber(L, 2)) return 0;
    long long userId = (long long)lua_tointeger(L, 1);
    int subKey = (int)lua_tointeger(L, 2);
    std::string data;
    if (lua_isstring(L, 3)) data = lua_tostring(L, 3);
    else if (lua_isboolean(L, 3)) data = lua_toboolean(L, 3) ? "true" : "false";
    else if (lua_isnumber(L, 3)) data = std::to_string(lua_tonumber(L, 3));
    ensureSqliteInit();
    SqliteDB::getInstance()->setDBData("default", userId, subKey, data);
    return 0;
}

static void deliverDBData(lua_State* L, long long userId, int subKey, const std::string& data) {
    if (luaEventBegin(L, "GetDataFromDBEvent")) {
        lua_pushinteger(L, (lua_Integer)userId);
        lua_pushinteger(L, (lua_Integer)subKey);
        lua_pushstring(L, data.c_str());
        luaEventEnd(L, 3);
    }
}

static int getDBData(lua_State* L) {
    if (!lua_isnumber(L, 1) || !lua_isnumber(L, 2)) return 0;
    long long userId = (long long)lua_tointeger(L, 1);
    int subKey = (int)lua_tointeger(L, 2);
    ensureSqliteInit();
    bool found = false;
    std::string data = SqliteDB::getInstance()->getDBData("default", userId, subKey, found);
    if (!found) data = "";
    deliverDBData(L, userId, subKey, data);
    return 0;
}

static int getDBDataByGameType(lua_State* L) {
    std::string gameType = "default";
    if (lua_isstring(L, 1)) gameType = lua_tostring(L, 1);
    if (!lua_isnumber(L, 2) || !lua_isnumber(L, 3)) return 0;
    long long userId = (long long)lua_tointeger(L, 2);
    int subKey = (int)lua_tointeger(L, 3);
    ensureSqliteInit();
    bool found = false;
    std::string data = SqliteDB::getInstance()->getDBData(gameType, userId, subKey, found);
    if (!found) data = "";
    deliverDBData(L, userId, subKey, data);
    return 0;
}

void registerLuaStubs(lua_State* L) {
    // HostApi table
    lua_newtable(L);

    // log function
    lua_pushcclosure(L, [](lua_State* L) -> int {
        const char* s = lua_tostring(L, 1);
        LogInfo("[HostApi.log] %s", s ? s : "");
        return 0;
    }, 0);
    lua_setfield(L, -2, "log");

    // Register HostApi functions so scripts can send messages
    lua_pushcclosure(L, sendCommonTip, 0);
    lua_setfield(L, -2, "sendCommonTip");
    lua_pushcclosure(L, sendCommonTipByType, 0);
    lua_setfield(L, -2, "sendCommonTipByType");
    lua_pushcclosure(L, broadcastMsg, 0);
    lua_setfield(L, -2, "broadCastMsg");
    lua_pushcclosure(L, broadcastMsgByType, 0);
    lua_setfield(L, -2, "broadCastMsgByType");
    lua_pushcclosure(L, sendGameStatus, 0);
    lua_setfield(L, -2, "sendGameStatus");
    lua_pushcclosure(L, broadcastMsg, 0);
    lua_setfield(L, -2, "sendResetGame");
    lua_pushcclosure(L, resetPos, 0);
    lua_setfield(L, -2, "resetPos");
    lua_pushcclosure(L, resetPosWithYaw, 0);
    lua_setfield(L, -2, "resetPosWithYaw");
    lua_pushcclosure(L, sendPlaySound, 0);
    lua_setfield(L, -2, "sendPlaySound");
    lua_pushcclosure(L, sendStartGame, 0);
    lua_setfield(L, -2, "sendStartGame");
    lua_pushcclosure(L, sendGameover, 0);
    lua_setfield(L, -2, "sendGameover");
    lua_pushcclosure(L, sendSettlement, 0);
    lua_setfield(L, -2, "sendSettlement");
    lua_pushcclosure(L, sendKillMsg, 0);
    lua_setfield(L, -2, "sendKillMsg");

    lua_pushcclosure(L, startDBService, 0);
    lua_setfield(L, -2, "startDBService");
    lua_pushcclosure(L, startDBServiceByGameType, 0);
    lua_setfield(L, -2, "startDBServiceByGameType");
    lua_pushcclosure(L, setDBData, 0);
    lua_setfield(L, -2, "setDBData");
    lua_pushcclosure(L, getDBData, 0);
    lua_setfield(L, -2, "getDBData");
    lua_pushcclosure(L, getDBDataByGameType, 0);
    lua_setfield(L, -2, "getDBDataByGameType");

    // Additional no-op functions that scripts might call
    const char* noop_funcs[] = {
        "stopServer", "addCoinMapping",
        "setServerGameType", "sendPlayerTeamInfo", "setMaxInventorySize",
        "setGunSetting", "setPlayerKnockBackCoefficient", "setBulletClipSetting",
        "sendSelectRoleData", "setSneakShowName",
        "setBreakBlockSoon", "setCanDamageItem", "showBuyRespawn", "setBlockAttr",
        "setToolAttr", "showGoNpcMerchant", "ZScore", "ZIncrBy", "ZRange",
        "ZExpireat", "ZRemove", "startRedisDBService", "setRedisDBHost",
        "sendRankData", "syncSetBlock", "setAttackCoefficientX", "sendChangeAircraftUI",
        "setFallingSpeed", "setMedichineHealAmount", "sendMemberLeftAndKill",
        "changeSkillType", "sendShowHideAndSeekBtnStatus", "syncGameTimeShowUi",
        "createArrowTipMark", "setDBLogData", "setDisableSelectEntity",
        "sendPickUpItemOrder", "refreshActor", "changePlayerPerspece",
        "setNeedFoodStats", "updateManorInfo", "showPlayerOperation",
        "updateRealTimeRankInfo", "updateMonsterInfo", "updateBossBloodStrip",
        "setGunFireIsNeedBullet", "addMonsterSetting", "addSkillEffect",
        "showUpgradeResourceUI", "sendChangeAircraftUI", "setAllowHeadshot",
        "sendCallOnManorResetClient", "sendRanchGain", "showRanchExTip",
        "showRanchExCurrentItemInfo", "showRanchExItem", "sendRanchOrderHelpResult",
        "sendGotoOtherGame", "sendRanchUnlockItem", "sendMailReceiveResult",
        "sendGiveGiftResult", "sendOpenChest", "sendReleaseManor",
        "platformOrderDispose", "sendRanchWarehouseResult", "sendAppExpResult",
        "setBlockmanEmptyHitTimes", "sendOccupationUnlock", "sendBuyFlying",
        "sendKeepItemTip", "showBuildGrade", "showBuildGuessResult",
        "showBuildGuessUi", "sendGameSettlementExtra", "closeBGM",
        "updateTeamResources", "setHideClouds", "showConsumeCoinTip",
        "updateBuildProgress", "setFoodHeal", "setEntityItemLife",
        "setCanCloseChest", "setShowGunEffectWithSingle", "sendEnterOtherGame",
        "showPersonalShop", "setAutoShootEnable", "setDisarmament",
        "setPlayerOpacity", "sendOpenPixelLvUp", "sendOpenPixelResult",
        "sendPlayerCurrentSeasonInfo", "sendPlayerLastSeasonInfo",
        "thirdPersonDistance", "sendBirdAddScore", "sendBirdReceiveTaskResult",
        "sendBirdSimulatorStoreItem", "sendBirdSimulatorTaskItem",
        "sendBirdSimulatorPersonStoreTab", "random", "changeGuideArrowStatus",
        NULL
    };
    for (int i = 0; noop_funcs[i] != NULL; i++) {
        lua_pushcclosure(L, lua_nop, 0);
        lua_setfield(L, -2, noop_funcs[i]);
    }

    // Missing methods must resolve to a callable no-op closure.  Setting
    // __index to lua_nop directly would return nil (0 results), so any
    // unregistered HostApi call from a game script would abort the script.
    lua_newtable(L);
    lua_pushcclosure(L, [](lua_State* L) -> int {
        lua_pushcclosure(L, lua_nop, 0);
        return 1;
    }, 0);
    lua_setfield(L, -2, "__index");
    lua_setmetatable(L, -2);

    lua_setglobal(L, "HostApi");

    // Create an event callback registry and real event tables whose
    // registerCallBack stores the Lua callback under the event name.
    lua_newtable(L);
    lua_setglobal(L, "__event_callbacks");

    const char* eventNames[] = {
        "GameInitEvent", "PlayerLoginEvent", "PlayerLogoutEvent", "PlayerDieEvent",
        "PlayerAttackedEvent", "PlayerMoveEvent", "PlayerDynamicAttrEvent",
        "PlayerDynamicAttrAndManorInfoEvent", "ChestOpenEvent", "BlockBreakEvent",
        "BlockBreakWithMetaEvent", "BlockBreakWithGunEvent", "BlockStartBreakEvent",
        "BlockAbortBreakEvent", "BlockTNTExplodeEvent", "BlockTNTExplodeBreakBlockEvent",
        "PlayerPlaceBlockEvent", "PlayerFirstSpawnEvent", "PlayerRespawnEvent",
        "PlayerExchangeItemEvent", "PlayerChangeItemInHandEvent",
        "PlayerUseThrowableItemEvent", "PlayerReadyEvent", "GetDataFromDBEvent",
        "GetDataFromDBErrorEvent", "HttpResponseEvent", "CustomTipMsgEvent", NULL
    };
    for (int ei = 0; eventNames[ei]; ei++) {
        lua_newtable(L);
        lua_pushstring(L, eventNames[ei]);
        lua_pushcclosure(L, [](lua_State* L) -> int {
            const char* ev = lua_tostring(L, lua_upvalueindex(1));
            lua_getglobal(L, "__event_callbacks");
            if (lua_istable(L, -1)) {
                lua_pushvalue(L, 1);
                lua_setfield(L, -2, ev);
            }
            lua_pop(L, 1);
            return 0;
        }, 1);
        lua_setfield(L, -2, "registerCallBack");
        lua_setglobal(L, eventNames[ei]);
    }

    // Set up a global metatable on _G so ANY undefined global returns a stub table
    // with registerCallBack available.
    lua_pushvalue(L, LUA_GLOBALSINDEX);  // _G
    lua_newtable(L);                       // metatable for _G
    lua_pushcclosure(L, [](lua_State* L) -> int {
        // __index metamethod: called when a global is accessed and is nil.
        // Return a stub table with registerCallBack available.
        lua_newtable(L);                    // the stub table
        lua_pushcclosure(L, lua_nop, 0);
        lua_setfield(L, -2, "registerCallBack");
        // Make missing methods no-op functions via __index.
        lua_newtable(L);
        lua_pushcclosure(L, [](lua_State* L) -> int {
            lua_pushcclosure(L, lua_nop, 0);
            return 1;
        }, 0);
        lua_setfield(L, -2, "__index");
        lua_setmetatable(L, -2);
        // memoize in the parent table so identity stays stable
        lua_pushvalue(L, 2);               // key
        lua_pushvalue(L, -2);              // stub (copy)
        lua_settable(L, 1);                // parent[key] = stub
        return 1;
    }, 0);
    lua_setfield(L, -2, "__index");
    lua_setmetatable(L, -2);
    lua_pop(L, 1);
}

// Message handler for lua_pcall: converts the error object into a traceback
// while the failing frames are still on the stack.
static int luaTracebackHandler(lua_State* L) {
    lua_getglobal(L, "debug");
    if (lua_istable(L, -1)) {
        lua_getfield(L, -1, "traceback");
        lua_remove(L, -2);
        if (lua_isfunction(L, -1)) {
            lua_pushvalue(L, 1);
            lua_pushinteger(L, 1);
            lua_call(L, 2, 1);
            return 1;
        }
        lua_pop(L, 1);
    } else {
        lua_pop(L, 1);
    }
    lua_settop(L, 1);
    return 1;
}

bool luaEventBegin(lua_State* L, const char* eventName) {
    lua_getglobal(L, "__event_callbacks");
    if (!lua_istable(L, -1)) {
        lua_pop(L, 1);
        return false;
    }
    lua_getfield(L, -1, eventName);
    lua_remove(L, -2);
    if (!lua_isfunction(L, -1)) {
        lua_pop(L, 1);
        return false;
    }
    // Push a traceback message handler underneath the callback so luaEventEnd
    // can report the failing script line.
    lua_pushcclosure(L, luaTracebackHandler, 0);
    lua_insert(L, -2);
    return true;
}

void luaEventEnd(lua_State* L, int nargs, int nresults, const char* eventName) {
    // luaEventBegin left the traceback handler right below the callback.
    int msgh = -(nargs + 2);
    int rc = lua_pcall(L, nargs, nresults, msgh);
    // The message handler stays on the stack below the results/error.
    lua_remove(L, (rc == 0) ? -(nresults + 1) : -2);
    if (rc != 0) {
        const char* err = lua_tostring(L, -1);
        if (eventName)
            LogError("[Lua event %s] %s", eventName, err ? err : "unknown");
        else
            LogError("[Lua event] %s", err ? err : "unknown");
        lua_pop(L, 1);
    }
}