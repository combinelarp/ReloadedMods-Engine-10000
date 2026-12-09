#include "MobileProtocol.h"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <iomanip>
#include <sstream>

#include "Core.h"
#include "Server.h"
#include "Network/C2SPacketHandles/C2SInitPacketHandles.h"
#include "Api/PluginManager.h"
#include "Api/ChestGUI/ChestGUI.h"
#include "Network/protocol/S2CPackets.h"

namespace {

    // ---------------------------------------------------------------------------
    // Game packet ids (same values as the Python responder / mobile client v34_1)
    // ---------------------------------------------------------------------------
    constexpr ui8 ID_LOGIN                 = 0x01; // C2S/S2C login + spawn info
    constexpr ui8 ID_POSITION              = 0x05; // C2S position/rotation
    constexpr ui8 ID_PLAYER_ACTION         = 0x04; // C2S player action
    constexpr ui8 ID_BLOCK_BREAK           = 0x10; // C2S block break
    constexpr ui8 ID_BLOCK_ACTION          = 0x03; // C2S block action (attack/break/place)
    constexpr ui8 ID_CHAT                  = 0x14; // C2S chat
    constexpr ui8 ID_BLOCK_UPDATE          = 0x0b; // S2C spawned block update
    constexpr ui8 ID_PLAYER_SPAWN          = 0x0c; // S2C create another player entity
    constexpr ui8 ID_POSITION_UPDATE       = 0x08; // S2C move an existing entity
    constexpr ui8 ID_CHAT_S2C              = 0x19; // S2C chat line
    constexpr ui8 ID_PING_C2S              = 0x19; // C2S keepalive (direction-specific)
    constexpr ui8 ID_LOGIN_SUCC            = 34;   // S2C LoginSuccEvent (raw int32)
    constexpr ui8 ID_CHAT_NOTIFICATION     = 0x25; // S2C ChatMessageNotification (chatType + ChatComponentNotification)

    // 1/32 block fixed point used by the mobile S2C position packets.
    constexpr float POS_SCALE   = 32.0f;
    // 360 / 256: the client converts the raw short with (raw * 360) / 256.
    constexpr float ANGLE_SCALE = 1.40625f;

    // ---------------------------------------------------------------------------
    // Convert server color markers (▢AARRGGBB▥) to client format (^RRGGBB)
    // The client's GUIRenderText::ParseEscapeChar expects ^XXXXXX format
    // (caret + 6 hex digits for RGB), not the server's ▢AARRGGBB▥ format.
    std::string convertColorMarkers(const std::string& in)
    {
        std::string out;
        out.reserve(in.size());
        for (size_t i = 0; i < in.size();)
        {
            if (i + 2 < in.size()
                && (ui8)in[i] == 0xE2 && (ui8)in[i + 1] == 0x96)
            {
                const ui8 third = (ui8)in[i + 2];
                if (third == 0xA2) // colour start: convert ▢AARRGGBB to ^RRGGBB
                {
                    i += 3; // skip marker
                    // Read 8 hex digits (AARRGGBB), convert to ^RRGGBB (drop alpha)
                    if (i + 8 <= in.size())
                    {
                        bool allHex = true;
                        for (size_t n = 0; n < 8; ++n)
                        {
                            const char c = in[i + n];
                            if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')))
                            {
                                allHex = false;
                                break;
                            }
                        }
                        if (allHex)
                        {
                            out.push_back('^');
                            // Skip first 2 hex digits (alpha), use remaining 6 (RRGGBB)
                            out.append(in.substr(i + 2, 6));
                            i += 8;
                            continue;
                        }
                    }
                    // If not valid hex, just skip the marker
                    continue;
                }
                if (third == 0xA5) // colour end: remove
                {
                    i += 3;
                    continue;
                }
            }
            out.push_back(in[i++]);
        }
        return out;
    }

    // ---------------------------------------------------------------------------
    // varint helpers (mirroring encode_uvarint / encode_svarint from the python)
    // ---------------------------------------------------------------------------
    void putUvarint(std::vector<ui8>& out, ui32 value)
    {
        for (;;)
        {
            ui8 b = (ui8)(value & 0x7f);
            value >>= 7;
            if (value != 0)
                out.push_back((ui8)(b | 0x80));
            else
            {
                out.push_back(b);
                break;
            }
        }
    }

    void putSvarint(std::vector<ui8>& out, i32 value)
    {
        // zigzag(n) = (n << 1) ^ (n >> 31), then plain uvarint
        ui32 zigzag = ((ui32)value << 1) ^ (ui32)(value >> 31);
        putUvarint(out, zigzag);
    }

    // Every string in this protocol is length * 2 (the client shifts the length
    // right by one bit when reading), followed by raw UTF-8 bytes.
    void putString(std::vector<ui8>& out, const std::string& text)
    {
        putUvarint(out, (ui32)text.size() * 2);
        out.insert(out.end(), text.begin(), text.end());
    }

    bool getUvarint(const ui8* data, size_t len, size_t& offset, ui32& value)
    {
        value = 0;
        int shift = 0;
        while (offset < len)
        {
            ui8 b = data[offset++];
            value |= (ui32)(b & 0x7f) << shift;
            if ((b & 0x80) == 0)
                return true;
            shift += 7;
            if (shift > 28)
                return false; // longer than 32 bits, malformed for this protocol
        }
        return false;
    }

    bool getSvarint(const ui8* data, size_t len, size_t& offset, i32& value)
    {
        ui32 zigzag;
        if (!getUvarint(data, len, offset, zigzag))
            return false;
        value = (i32)(zigzag >> 1) ^ -(i32)(zigzag & 1);
        return true;
    }

    bool getString(const ui8* data, size_t len, size_t& offset, std::string& value)
    {
        ui32 rawLen;
        if (!getUvarint(data, len, offset, rawLen))
            return false;
        ui32 stringLen = rawLen >> 1; // low bit is reserved, always 0 for lengths
        if (offset + stringLen > len)
            return false;
        value.assign((const char*)data + offset, stringLen);
        offset += stringLen;
        return true;
    }

    std::string hexDump(const ui8* data, size_t len)
    {
        if (!data || len == 0)
            return "(empty)";
        std::ostringstream out;
        for (size_t i = 0; i < len; ++i)
        {
            out << std::hex << std::setw(2) << std::setfill('0') << (int)data[i];
            if (i + 1 < len)
                out << ' ';
        }
        return out.str();
    }

    bool isPrintable(ui8 c)
    {
        return c >= 32 && c < 127;
    }

    std::string printablePrefix(const ui8* data, size_t len)
    {
        size_t end = 0;
        while (end < len && isPrintable(data[end]))
            ++end;
        return std::string((const char*)data, end);
    }

    // ---------------------------------------------------------------------------
    // ChatComponentString
    //   extra: uvarint list count (0 for plain chat)
    //   flag:  svarint
    //   text:  uvarint(len * 2) + UTF-8
    //   textB: uvarint(len * 2) + UTF-8
    // ---------------------------------------------------------------------------
    struct MobileChatComponent
    {
        ui32 extraCount = 0;
        i32 flag = 0;
        std::string text;
        std::string textB;
    };

    bool readChatComponent(const ui8* data, size_t len, size_t& offset, MobileChatComponent& chat)
    {
        if (!getUvarint(data, len, offset, chat.extraCount))
            return false;
        if (!getSvarint(data, len, offset, chat.flag))
            return false;
        if (!getString(data, len, offset, chat.text))
            return false;
        if (!getString(data, len, offset, chat.textB))
            return false;
        return true;
    }

    void writeChatComponent(std::vector<ui8>& out, const MobileChatComponent& chat)
    {
        putUvarint(out, chat.extraCount);
        putSvarint(out, chat.flag);
        putString(out, chat.text);
        putString(out, chat.textB);
    }

    // ---------------------------------------------------------------------------
    // Packet builders
    // ---------------------------------------------------------------------------

    // S2CPacketType1: entityId, spawn[x,y,z], playerNames, flag
    std::vector<ui8> buildLoginResponse(int entityId, const int spawn[3],
                                        const std::vector<std::string>& playerNames)
    {
        std::vector<ui8> out;
        out.push_back(ID_LOGIN);

        putSvarint(out, entityId);
        for (int i = 0; i < 3; ++i)
            putSvarint(out, spawn[i]);

        putUvarint(out, (ui32)playerNames.size() * 2); // vector count is also * 2
        for (const std::string& name : playerNames)
            putString(out, name);

        putUvarint(out, 1); // flag
        return out;
    }

    // S2CPacketType12: creates EntityOtherPlayerMP on the client.
    // entityId, name, nameB, x*32, y*32, z*32, yaw, pitch, flag
    std::vector<ui8> buildPlayerSpawn(int entityId, const std::string& name,
                                      float x, float y, float z,
                                      float yaw, float pitch, ui8 flag)
    {
        std::vector<ui8> out;
        out.push_back(ID_PLAYER_SPAWN);

        putSvarint(out, entityId);
        putString(out, name);
        putString(out, ""); // second string, decoded but unused by the client
        putSvarint(out, (i32)std::lround(x * POS_SCALE));
        putSvarint(out, (i32)std::lround(y * POS_SCALE));
        putSvarint(out, (i32)std::lround(z * POS_SCALE));
        putSvarint(out, (i32)std::lround(yaw / ANGLE_SCALE));
        putSvarint(out, (i32)std::lround(pitch / ANGLE_SCALE));
        putUvarint(out, flag);
        return out;
    }

    // S2CPacketType8: moves an EntityOtherPlayerMP that already exists.
    std::vector<ui8> buildPositionUpdate(int entityId, float x, float y, float z,
                                         float yaw, float pitch)
    {
        std::vector<ui8> out;
        out.push_back(ID_POSITION_UPDATE);

        putSvarint(out, entityId);
        putSvarint(out, (i32)std::lround(x * POS_SCALE));
        putSvarint(out, (i32)std::lround(y * POS_SCALE));
        putSvarint(out, (i32)std::lround(z * POS_SCALE));
        putSvarint(out, (i32)std::lround(yaw / ANGLE_SCALE));
        putSvarint(out, (i32)std::lround(pitch / ANGLE_SCALE));
        return out;
    }

    // Block update / block break confirmation (mobile client pid 0x0b).
    std::vector<ui8> buildBlockUpdate(int x, int y, int z, int blockId, int blockData)
    {
        std::vector<ui8> out;
        out.push_back(ID_BLOCK_UPDATE);

        putSvarint(out, x);
        putSvarint(out, y);
        putSvarint(out, z);
        putUvarint(out, (ui32)blockId);
        putUvarint(out, (ui32)blockData);
        return out;
    }

} // namespace

MobileProtocol::MobileProtocol(Sender sender)
: m_send(std::move(sender))
{
}

void MobileProtocol::getSpawn(int& x, int& y, int& z) const
{
    Server* server = Server::Instance();
    if (server && server->m_cfg)
    {
        x = server->m_cfg->spawnPosX;
        y = server->m_cfg->spawnPosY;
        z = server->m_cfg->spawnPosZ;
        return;
    }

    // Fallback used by the standalone python responder (verified map spawn).
    x = 14;
    y = 63;
    z = 14;
}

void MobileProtocol::send(ui64 sid, const std::vector<ui8>& packet, bool ordered)
{
    if (!m_send || packet.empty())
        return;
    m_send(sid, packet.data(), packet.size(), ordered);
}

void MobileProtocol::onDisconnect(ui64 sid)
{
    m_peers.erase(sid);
}

void MobileProtocol::handlePacket(ui64 sid, const ui8* data, size_t len)
{
    if (!data || len == 0)
        return;

    const ui8 pid = data[0];
    const ui8* body = data + 1;
    const size_t bodyLen = len - 1;

    switch (pid)
    {
        case ID_LOGIN:
            handleLogin(sid, body, bodyLen);
            break;
        case ID_POSITION:
            handlePosition(sid, body, bodyLen);
            break;
        case ID_CHAT:
            handleChat(sid, body, bodyLen);
            break;
        case ID_PLAYER_ACTION:
            handlePlayerAction(sid, body, bodyLen);
            break;
        case ID_BLOCK_BREAK:
            handleBlockBreak(sid, body, bodyLen);
            break;
        case ID_BLOCK_ACTION:
            handleBlockAction(sid, body, bodyLen);
            break;
        case 0x16:
            handleChestOpen(sid, body, bodyLen);
            break;
        case ID_PING_C2S:
            // Client keepalive. It happens to share 0x19 with the S2C chat id;
            // inbound 0x19 is a ping, so swallow it instead of logging it.
            break;
        default:
            LogDebug("[MobileGame] unhandled C2S 0x%02x from %llu (%zu bytes)",
                     (unsigned)pid, (unsigned long long)sid, len);
            break;
    }
}

// ---------------------------------------------------------------------------
// Login
//   [marker '@'][32 byte openId][name length byte][name ascii][tail]
// ---------------------------------------------------------------------------
void MobileProtocol::handleLogin(ui64 sid, const ui8* body, size_t len)
{
    Peer& peer = m_peers[sid];

    // Layout needs at least marker + 32 byte openId + 1 length byte.
    if (len < 34)
    {
        LogInfo("[MobileGame] short login packet from %llu (%zu bytes): %s",
                (unsigned long long)sid, len, hexDump(body, len).c_str());
        return;
    }

    const ui8 marker = body[0];
    const std::string openId((const char*)body + 1, 32);
    const ui8 nameLen = body[33];
    const std::string name = printablePrefix(body + 34, len - 34);

    peer.openId = openId;
    peer.name = name.empty() ? "Player" : name;

    if (peer.entityId == 0)
        peer.entityId = m_nextEntityId++;

    std::vector<std::string> otherNames;
    for (const auto& entry : m_peers)
    {
        if (entry.first != sid && entry.second.entityId != 0)
            otherNames.push_back(entry.second.name);
    }

    LogInfo("[MobileGame] login from %llu: openId=%s name=%s entityId=%d"
    " (marker=0x%02x nameLenByte=%u realNameLen=%zu)",
            (unsigned long long)sid, openId.c_str(), peer.name.c_str(),
            peer.entityId, (unsigned)marker, (unsigned)nameLen, peer.name.size());

    if (nameLen != peer.name.size())
    {
        LogWarn("[MobileGame] login name length byte (%u) does not match parsed name"
        " length (%zu) for %s", (unsigned)nameLen, peer.name.size(),
                peer.name.c_str());
    }

    sendLoginResponse(sid, peer, otherNames);

    // Tell the players that were already connected about the newcomer, and
    // tell the newcomer about everyone that was already connected.
    broadcastNewPlayer(sid, peer);
    notifyNewPeerOfExistingPlayers(sid);

    // Register the player with the Lua game layer as well, otherwise scripts
    // never see them and none of their messages/timers target this session.
    ui64 platformUserId = 1469598103934665603ull;
    for (unsigned char c : openId)
    {
        platformUserId ^= c;
        platformUserId *= 1099511628211ull;
    }
    C2SInitPacketHandles::handleMobileLogin(sid, String(peer.name.c_str()), platformUserId);
}

void MobileProtocol::sendLoginResponse(ui64 sid, Peer& peer,
                                       const std::vector<std::string>& playerNames)
{
    int spawn[3];
    getSpawn(spawn[0], spawn[1], spawn[2]);

    std::vector<ui8> login = buildLoginResponse(peer.entityId, spawn, playerNames);
    send(sid, login, true);
    LogInfo("[MobileGame] -> login response to %llu (entityId=%d spawn=%d,%d,%d players=%zu)",
            (unsigned long long)sid, peer.entityId, spawn[0], spawn[1], spawn[2],
            playerNames.size());

    // S2CPacketType34: LoginSuccEvent, a single raw int32 (0 = success).
    // The python responder writes it little endian, not as a varint.
    std::vector<ui8> loginSucc;
    loginSucc.push_back(ID_LOGIN_SUCC);
    loginSucc.push_back(0);
    loginSucc.push_back(0);
    loginSucc.push_back(0);
    loginSucc.push_back(0);
    send(sid, loginSucc, true);
    LogInfo("[MobileGame] -> LoginSuccEvent to %llu", (unsigned long long)sid);
}

void MobileProtocol::broadcastNewPlayer(ui64 newSid, Peer& newPeer)
{
    int spawn[3];
    getSpawn(spawn[0], spawn[1], spawn[2]);

    const int x = newPeer.hasPosition ? (int)std::lround(newPeer.x) : spawn[0];
    const int y = newPeer.hasPosition ? (int)std::lround(newPeer.y) : spawn[1];
    const int z = newPeer.hasPosition ? (int)std::lround(newPeer.z) : spawn[2];
    const float yaw = newPeer.hasPosition ? newPeer.yaw : 0.f;
    const float pitch = newPeer.hasPosition ? newPeer.pitch : 0.f;

    for (auto& entry : m_peers)
    {
        if (entry.first == newSid || entry.second.entityId == 0)
            continue;

        std::vector<ui8> packet = buildPlayerSpawn(
            newPeer.entityId, newPeer.name,
            (float)x, (float)y, (float)z, yaw, pitch, 1);
        send(entry.first, packet, true);
        newPeer.introducedTo.insert(entry.first);

        LogInfo("[MobileGame] -> spawn of %s (entityId=%d) to %llu",
                newPeer.name.c_str(), newPeer.entityId,
                (unsigned long long)entry.first);
    }
}

void MobileProtocol::notifyNewPeerOfExistingPlayers(ui64 newSid)
{
    int spawn[3];
    getSpawn(spawn[0], spawn[1], spawn[2]);

    for (auto& entry : m_peers)
    {
        Peer& other = entry.second;
        if (entry.first == newSid || other.entityId == 0)
            continue;

        const int x = other.hasPosition ? (int)std::lround(other.x) : spawn[0];
        const int y = other.hasPosition ? (int)std::lround(other.y) : spawn[1];
        const int z = other.hasPosition ? (int)std::lround(other.z) : spawn[2];
        const float yaw = other.hasPosition ? other.yaw : 0.f;
        const float pitch = other.hasPosition ? other.pitch : 0.f;

        std::vector<ui8> packet = buildPlayerSpawn(
            other.entityId, other.name,
            (float)x, (float)y, (float)z, yaw, pitch, 1);
        send(newSid, packet, true);
        other.introducedTo.insert(newSid);

        LogInfo("[MobileGame] -> existing player %s (entityId=%d) to %llu",
                other.name.c_str(), other.entityId, (unsigned long long)newSid);
    }
}

// ---------------------------------------------------------------------------
// Position / rotation
//   [unknown 0x00][x][y][z][yaw][pitch] as little endian float32
// ---------------------------------------------------------------------------
void MobileProtocol::handlePosition(ui64 sid, const ui8* body, size_t len)
{
    // body[0] is the unidentified 0x00 byte that follows the pid, then 5 floats.
    if (len < 21)
    {
        LogInfo("[MobileGame] short position packet from %llu (%zu bytes)",
                (unsigned long long)sid, len);
        return;
    }

    float values[5];
    std::memcpy(values, body + 1, sizeof(values));
    const float x = values[0];
    const float y = values[1];
    const float z = values[2];
    const float yaw = values[3];
    const float pitch = values[4];

    Peer& peer = m_peers[sid];

    // The client sometimes emits x=y=z=0 in the middle of valid movement.
    // Storing that would teleport the player to the world origin for everyone.
    if (x == 0.f && y == 0.f && z == 0.f)
        return;

    peer.x = x;
    peer.y = y;
    peer.z = z;
    peer.yaw = yaw;
    peer.pitch = pitch;
    peer.hasPosition = true;

    if (peer.entityId == 0)
        return; // not logged in yet

        // First time another peer sees this player, send S2CPacket<12> (create
        // entity). Later updates use S2CPacket<8> (move entity) to avoid spawning
        // duplicate ghost players.
        for (auto& entry : m_peers)
        {
            if (entry.first == sid || entry.second.entityId == 0)
                continue;
            if (peer.introducedTo.count(entry.first) != 0)
                continue;

            std::vector<ui8> spawnPacket = buildPlayerSpawn(
                peer.entityId, peer.name, x, y, z, yaw, pitch, 1);
            send(entry.first, spawnPacket, true);
            peer.introducedTo.insert(entry.first);
        }

        broadcastPositionUpdate(sid, peer);
}

void MobileProtocol::broadcastPositionUpdate(ui64 movingSid, Peer& movingPeer)
{
    if (movingPeer.entityId == 0 || !movingPeer.hasPosition)
        return;

    std::vector<ui8> packet = buildPositionUpdate(
        movingPeer.entityId,
        movingPeer.x, movingPeer.y, movingPeer.z,
        movingPeer.yaw, movingPeer.pitch);

    for (auto& entry : m_peers)
    {
        if (entry.first == movingSid || entry.second.entityId == 0)
            continue;
        if (movingPeer.introducedTo.count(entry.first) == 0)
            continue; // no spawn packet sent to this peer yet
            send(entry.first, packet, true);
    }
}

// ---------------------------------------------------------------------------
// Chat: [i32 leading id][ChatComponentString]
// ---------------------------------------------------------------------------
void MobileProtocol::handleChat(ui64 sid, const ui8* body, size_t len)
{
    size_t offset = 0;
    i32 leadingInt = 0;
    MobileChatComponent chat;

    if (!getSvarint(body, len, offset, leadingInt) ||
        !readChatComponent(body, len, offset, chat))
    {
        LogWarn("[MobileGame] failed to parse chat from %llu (%zu bytes): %s",
                (unsigned long long)sid, len, hexDump(body, len).c_str());
        return;
    }

    Peer& peer = m_peers[sid];
    const int senderEntityId = peer.entityId != 0 ? peer.entityId : 1;

    LogInfo("[MobileGame] chat from %s: \"%s\" (leading=%d flag=%d textB=\"%s\")",
            peer.name.c_str(), chat.text.c_str(), leadingInt, chat.flag,
            chat.textB.c_str());

    MobileChatComponent outChat;
    outChat.extraCount = 0;
    outChat.flag = 0;
    outChat.text = chat.text;
    // The client builds "<%s> %s" with textB as the name when the sender entity
    // is not found in its player list.
    outChat.textB = peer.name;

    std::vector<ui8> packet;
    packet.push_back(ID_CHAT_S2C);
    putSvarint(packet, senderEntityId);
    writeChatComponent(packet, outChat);

    for (auto& entry : m_peers)
    {
        if (entry.second.entityId == 0)
            continue;
        send(entry.first, packet, true);
    }

    LogInfo("[MobileGame] -> chat \"%s\" relayed to %zu peer(s)",
            chat.text.c_str(), m_peers.size());
}

// ---------------------------------------------------------------------------
// System chat relay to all mobile peers
// ---------------------------------------------------------------------------
void MobileProtocol::sendChatRelay(const std::string& senderName, const std::string& message)
{
    MobileChatComponent outChat;
    outChat.extraCount = 0;
    outChat.flag = 0;
    outChat.text = convertColorMarkers(message);  // Convert color markers for client GUI
    // Empty sender = server message: leave the name empty so the client does
    // not prefix it with "<SERVER>".
    outChat.textB = senderName;

    std::vector<ui8> packet;
    packet.push_back(ID_CHAT_S2C);
    putSvarint(packet, 0);
    writeChatComponent(packet, outChat);

    for (auto& entry : m_peers)
    {
        if (entry.second.entityId == 0)
            continue;
        send(entry.first, packet, true);
    }

    LogInfo("[MobileGame] -> chat relay \"%s\" from %s to %zu peer(s)",
            message.c_str(), senderName.c_str(), m_peers.size());
}

bool MobileProtocol::hasPeer(ui64 sid) const
{
    auto it = m_peers.find(sid);
    return it != m_peers.end() && it->second.entityId != 0;
}

void MobileProtocol::sendChatRelayTo(ui64 sid, const std::string& senderName, const std::string& message)
{
    if (!hasPeer(sid))
        return;

    MobileChatComponent outChat;
    outChat.extraCount = 0;
    outChat.flag = 0;
    outChat.text = convertColorMarkers(message);  // Convert color markers for client GUI
    // Empty sender = server message: leave the name empty so the client does
    // not prefix it with "<SERVER>".
    outChat.textB = senderName;

    std::vector<ui8> packet;
    packet.push_back(ID_CHAT_S2C);
    putSvarint(packet, 0);
    writeChatComponent(packet, outChat);
    send(sid, packet, true);

    LogInfo("[MobileGame] -> chat relay \"%s\" from %s to %llu",
            message.c_str(), senderName.c_str(), (unsigned long long)sid);
}

// ---------------------------------------------------------------------------
// System notification to mobile clients
//   chatType: 0 = chat message (shown in chat),
//           1 = top notification, 2 = bottom notification,
//           3 = center notification.
//   These appear in the GUI notification area, not in the chat.
// ---------------------------------------------------------------------------
void MobileProtocol::sendSystemNotification(ui64 sid, i32 chatType, const std::string& message)
{
    if (!hasPeer(sid))
        return;

    // Find the peer name for logging (or use empty string)
    const std::string& peerNameStr = m_peers[sid].name;

    // The mobile client's ChatComponentNotification format (pid 0x25) is:
    //   chatType (i32 zigzag varint)  -- m_chatType
    //   siblings count (uvarint, count*2) -- 0 for empty
    //   type (u8 * 2, uvarint)         -- TIMING_TOP/BOTTOM/CENTER
    //   keepTime (i32 zigzag varint)
    //   msgContext (string, len*2 + bytes)
    std::vector<ui8> packet;
    packet.push_back(ID_CHAT_NOTIFICATION);
    putSvarint(packet, chatType);  // m_chatType (0 = chat, but we use 1/2/3)
    putUvarint(packet, 0);          // siblings count (0)
    putUvarint(packet, (ui32)chatType * 2);  // type (TIMING_TOP=1, BOTTOM=2, CENTER=3)
    putSvarint(packet, 5);          // keepTime (5 seconds)
    putString(packet, message);     // msgContext
    send(sid, packet, true);

    LogInfo("[MobileGame] -> system notification chatType=%d to %s: %s",
            chatType, peerNameStr.c_str(), message.c_str());
}

void MobileProtocol::sendSystemNotificationToAll(i32 chatType, const std::string& message)
{
    for (auto& entry : m_peers)
    {
        if (entry.second.entityId == 0)
            continue;
        sendSystemNotification(entry.first, chatType, message);
    }
}

// ---------------------------------------------------------------------------
// Player action (0x04)
// ---------------------------------------------------------------------------
void MobileProtocol::handlePlayerAction(ui64 sid, const ui8* body, size_t len)
{
    if (len < 1)
        return;

    const ui8 actionType = body[0];
    Peer& peer = m_peers[sid];

    LogInfo("[MobileGame] player action %s: type=0x%02x",
            peer.name.c_str(), (unsigned)actionType);

    // 0x00 / 0x02 look like break completion in this client revision.
    if (actionType == 0x00 || actionType == 0x02)
    {
        if (peer.hasPosition)
            confirmBlockBreak(sid, peer);
    }
}

// ---------------------------------------------------------------------------
// Block break (0x10) and block action (0x03)
// ---------------------------------------------------------------------------
void MobileProtocol::handleBlockBreak(ui64 sid, const ui8* body, size_t len)
{
    Peer& peer = m_peers[sid];
    LogInfo("[MobileGame] block break from %s (%zu bytes): %s",
            peer.name.c_str(), len, hexDump(body, len).c_str());
}

void MobileProtocol::handleBlockAction(ui64 sid, const ui8* body, size_t len)
{
    Peer& peer = m_peers[sid];
    // The python responder referenced handle_block_action() but never defined
    // it, so this subtype was effectively unhandled. Log it until the real
    // payload layout is known, instead of guessing a block update that could
    // roll back legitimate placements.
    LogInfo("[MobileGame] block action from %s (%zu bytes): %s",
            peer.name.c_str(), len, hexDump(body, len).c_str());
}

// Mobile C2S 0x16: Chest open packet (19 bytes total: 1 pid + 18 body)
// Format: [x varint][y varint][z varint][face varint] or similar
// Used to open chests on mobile clients
void MobileProtocol::handleChestOpen(ui64 sid, const ui8* body, size_t len)
{
    Peer& peer = m_peers[sid];
    size_t offset = 0;

    // Try to parse position varints (x, y, z)
    i32 x = 0, y = 0, z = 0;
    if (getSvarint(body, len, offset, x) &&
        getSvarint(body, len, offset, y) &&
        getSvarint(body, len, offset, z))
    {
        LogInfo("[MobileGame] chest open from %s: pos=(%d,%d,%d) len=%zu",
                peer.name.c_str(), x, y, z, len);

        // Find chest items by position
        // Get ChestGUI plugin (returns shared_ptr)
        std::shared_ptr<ChestGUI> chestGUI = PluginManager::Instance()->getPlugin<ChestGUI>("ChestGUI");
        if (!chestGUI)
        {
            LogWarn("[MobileGame] ChestGUI plugin not found, sending empty chest");
            // Send empty chest inventory
            sendEmptyChestInventory(sid, x, y, z);
            return;
        }

        // Get chest items for this position
        std::vector<ChestGUIItem> chestItems;
        if (!chestGUI->getChestItems(x, y, z, chestItems))
        {
            LogInfo("[MobileGame] no chest found at (%d,%d,%d)", x, y, z);
            sendEmptyChestInventory(sid, x, y, z);
            return;
        }

        // Create S2CPacketChestInventory packet
        auto chestPkt = std::make_shared<S2CPacketChestInventory>();
        chestPkt->entityId = -1;
        chestPkt->blockPosX = (i16)x;
        chestPkt->blockPosY = (i16)y;
        chestPkt->blockPosZ = (i16)z;
        chestPkt->face = 0;
        chestPkt->hitPos = {0, 0, 0};

        // Convert chest items to network format
        std::vector<NETWORK_DEFINE::ItemStackInfo> networkItems;
        for (const auto& item : chestItems)
        {
            networkItems.push_back(chestGUI->makeItemStack(item));
        }
        chestPkt->chestInventory = networkItems;

        // Encode the packet to get serialized bytes
        chestPkt->encode();

        // Get the serialized data and number of bytes used
        const ui8* serializedData = chestPkt->GetData();
        size_t numBytes = chestPkt->GetNumberOfBytesUsed();

        // Build mobile packet: 1-byte pid (32 = ChestInventory) + serialized data
        std::vector<ui8> mobilePacket;
        mobilePacket.push_back(0x20); // pid = 32 = S2CPacketType::ChestInventory
        mobilePacket.insert(mobilePacket.end(), serializedData, serializedData + numBytes);

        // Send via mobile protocol
        send(sid, mobilePacket, true);

        LogInfo("[MobileGame] -> chest inventory to %llu at (%d,%d,%d) with %zu items",
                (unsigned long long)sid, x, y, z, networkItems.size());
    }
    else
    {
        LogInfo("[MobileGame] failed to parse chest open from %s (%zu bytes)",
                peer.name.c_str(), len);
    }
}

void MobileProtocol::sendEmptyChestInventory(ui64 sid, i32 x, i32 y, i32 z)
{
    // Send empty chest inventory to mobile client
    std::vector<ui8> mobilePacket;
    mobilePacket.push_back(0x20); // pid = 32 = S2CPacketType::ChestInventory
    // No items in inventory
    send(sid, mobilePacket, true);

    LogInfo("[MobileGame] -> empty chest inventory to %llu at (%d,%d,%d)",
            (unsigned long long)sid, x, y, z);
}

void MobileProtocol::confirmBlockBreak(ui64 sid, const Peer& peer)
{
    const int x = (int)std::lround(peer.x);
    const int y = (int)std::lround(peer.y);
    const int z = (int)std::lround(peer.z);

    // Python used iy - 1 (block under the player) and air (id 0).
    std::vector<ui8> packet = buildBlockUpdate(x, y - 1, z, 0, 0);
    send(sid, packet, true);

    LogInfo("[MobileGame] -> block update (%d,%d,%d) = air for %s",
            x, y - 1, z, peer.name.c_str());
}
