#pragma once

struct ServerConfig {
    String ip = "0.0.0.0";
    int port = 19130;
    int maxPlayers = 20;
    int onlineMode = 0;
    String mapFolder = "map/m1000";
    String luaGameFolder = "Script/g1001_g1030/JailBreak/src";
    int spawnPosX = 14;
    int spawnPosY = 63;
    int spawnPosZ = 14;
};