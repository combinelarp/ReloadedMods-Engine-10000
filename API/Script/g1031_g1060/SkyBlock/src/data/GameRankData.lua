require "Match"

GameRankData = class()
function GameRankData:ctor(config)
    self:init(config)
end

function GameRankData:init(config)
    self.id = tonumber(config.id)
    self.key = config.key
    --self.entityId = EngineWorld:addRankNpc(self.initPos, self.yaw, self.name)
    self.RankData = {}
    self.RankData.forever = {}
    self.sendTick = 0
    self.hasForever = false
end


function GameRankData:getPlayerRankData(player)
    local foreverKey = self:getForeverKey()
    local uid = tostring(player.userId)
    HostApi.ZScore(foreverKey, uid)
end

function GameRankData:sendRankToPlayers()
    self.sendTick = self.sendTick + 1
    if self.sendTick % 2 ~= 0 then
        return
    end
    local players = PlayerManager:getPlayers()
    for i, v in pairs(players) do
        self:getPlayerRankData(v)
    end
end

function GameRankData:savePlayerRankScore(player)
    local foreverKey = self:getForeverKey()
    local uid = tostring(player.userId)
    local addexp = player.exp - player.oldExp
    if addexp ~= 0 then
        HostApi.ZIncrBy(foreverKey, uid, addexp)
        player.oldExp = player.exp
    end
end

function GameRankData:updateRank()
    local foreverKey = self:getForeverKey()
    HostApi.ZRange(foreverKey, 0, 30)
end

function GameRankData:rebuildRank()
    local items = self.RankData.forever or {}
    local key = self:getForeverKey() or ""

    local userIds = {}
    for i, v in pairs(items) do
        userIds[i] = v.userId
    end

    UserInfoCache:GetCacheByUserIds(userIds, function(items)

        for i, v in pairs(items) do
            local info = UserInfoCache:GetCache(v.userId)
            if info ~= nil then
                v.vip = info.vip
                v.name = info.name
            end
        end

        self.RankData.forever = items
        self.hasForever = true
        
        self:sendRankToPlayers()
    end, key, items)
end

function GameRankData:getForeverKey()
    return GameMatch.gameType .. "." .. self.key .. ".rank"
end

function GameRankData:addForeverRank(rank)
    self.RankData.forever[#self.RankData.forever + 1] = rank
end

function GameRankData:buildBaseData()
    local data = {}
    data.ranks = self.RankData
    return data
end

function GameRankData:sendRankData(player, selfdata)
    if self.hasForever then
        local data = {}
        data.ranks = self.RankData.forever
        data.own = selfdata
        HostApi.sendSkyBlockRankData(player.rakssid, json.encode(data))
    end
end