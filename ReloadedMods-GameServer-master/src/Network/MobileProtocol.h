#pragma once
#ifndef __MOBILE_PROTOCOL_H__
#define __MOBILE_PROTOCOL_H__

#include <cstddef>
#include <functional>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

#include "TypeDef.h"

// Game layer for the Blockman GO mobile client (v34_1), ported from
// raknet_offline_responder_celular_34_1.py.
//
// The transport (offline handshake, ACKs, splitting, reliability) is handled by
// the real RakNet library. This class only implements the application packets
// that the Python responder was handling manually:
//
//   <0x87> <pid> <payload>
//
// 0x87 is RaknetInstance::emNormalData (ID_USER_PACKET_ENUM + 1), i.e. it is the
// RakNet application packet id, not a second wrapper. RaknetInstance strips it
// before calling handlePacket() and re-adds it in sendGame(), so the bytes this
// class reads/writes start at <pid>. The legacy C++ protocol also uses 0x87 but
// writes the pid as two bytes (big endian); the mobile client writes one byte.
// RaknetInstance detects which one a session speaks and routes accordingly.
class MobileProtocol {
public:
    // data/len point at "<pid> <payload>" (the 0x87 wrapper is added by RakNet).
    using Sender = std::function<void(ui64 sid, const ui8* data, size_t len, bool ordered)>;

    explicit MobileProtocol(Sender sender);

    // Called for every game packet of a session that uses the mobile framing.
    void handlePacket(ui64 sid, const ui8* data, size_t len);

    // Drops per-player state (entity id, position, open id...).
    void onDisconnect(ui64 sid);

    // Relay a chat/system message to all mobile peers.
    void sendChatRelay(const std::string& senderName, const std::string& message);

    // Relay a chat/system message to one mobile peer.
    void sendChatRelayTo(ui64 sid, const std::string& senderName, const std::string& message);

    // Send a system notification (top/bottom/center) to a mobile peer.
    // chatType: 0 = chat message (shown in chat),
    //           1 = top notification, 2 = bottom notification,
    //           3 = center notification.
    void sendSystemNotification(ui64 sid, i32 chatType, const std::string& message);

    // Send a system notification to all mobile peers.
    void sendSystemNotificationToAll(i32 chatType, const std::string& message);
    void sendChestInventory(ui64 sid, i32 x, i32 y, i32 z);
    void sendEmptyChestInventory(ui64 sid, i32 x, i32 y, i32 z);

    // True once the peer has completed login (so it can receive chat).
    bool hasPeer(ui64 sid) const;
private:
    struct Peer {
        std::string name = "Player";
        std::string openId;
        int entityId = 0;               // 0 == has not logged in yet
        bool hasPosition = false;
        float x = 0.f;
        float y = 0.f;
        float z = 0.f;
        float yaw = 0.f;
        float pitch = 0.f;
        // Peers to which the initial S2CPacket<12> spawn of this player was sent.
        // Re-sending it on every movement tick creates ghost/duplicate players.
        std::unordered_set<ui64> introducedTo;
    };

    // pid handlers (body starts after <pid>)
    void handleLogin(ui64 sid, const ui8* body, size_t len);
    void handlePosition(ui64 sid, const ui8* body, size_t len);
    void handleChat(ui64 sid, const ui8* body, size_t len);
    void handlePlayerAction(ui64 sid, const ui8* body, size_t len);
    void handleBlockBreak(ui64 sid, const ui8* body, size_t len);
    void handleBlockAction(ui64 sid, const ui8* body, size_t len);
    void handleChestOpen(ui64 sid, const ui8* body, size_t len);

    // outgoing packets
    void sendLoginResponse(ui64 sid, Peer& peer, const std::vector<std::string>& playerNames);
    void broadcastNewPlayer(ui64 newSid, Peer& newPeer);
    void notifyNewPeerOfExistingPlayers(ui64 newSid);
    void broadcastPositionUpdate(ui64 movingSid, Peer& movingPeer);
    void confirmBlockBreak(ui64 sid, const Peer& peer);

    // expected MTU / position fallbacks
    void getSpawn(int& x, int& y, int& z) const;

    void send(ui64 sid, const std::vector<ui8>& packet, bool ordered = true);

private:
    Sender m_send;
    std::unordered_map<ui64, Peer> m_peers;
    int m_nextEntityId = 1;             // entity ids are handed out per login
};

#endif // __MOBILE_PROTOCOL_H__
