#pragma once
#include <vector>
#include <memory>
#include <RakNetTypes.h>

class DataPacket;

struct Session {
    RakNet::SystemAddress addr;
    bool disconnected = false;
    // true for sessions that speak the mobile v34_1 framing (single byte pid).
    bool mobile = false;
    std::vector<std::shared_ptr<DataPacket>> sendQueue;
};