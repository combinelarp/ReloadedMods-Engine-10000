---
--- Created by Jimmy.
--- DateTime: 2018/3/8 0008 11:43
---
require "config.RankConfig"

RankListener = {}

function RankListener:init()
    ZScoreFromRedisDBEvent.registerCallBack(self.onZScoreFromRedisDB)
    ZRangeFromRedisDBEvent.registerCallBack(self.onZRangeFromRedisDB)
end

function RankListener.onZScoreFromRedisDB(key, userId, score, rank)
    local player = PlayerManager:getPlayerByUserId(userId)
    if player == nil then
        return
    end
    local npc = RankConfig:getRankNpcByForeverKey(key)
    if npc then
        HostApi.log(" npc.id  ="..npc.id.." rank =  "..rank.." score =  "..score)
        player:setForeverRank(npc.id, rank, score)
        return
    end
end

function RankListener.onZRangeFromRedisDB(key, data)
    local ranks = StringUtil.split(data, "#")
    local npc = RankConfig:getRankNpcByForeverKey(key)
    if npc then
        npc.RankData.forever = {}
        for i, v in ipairs(ranks) do
            local rank = {}
            local item = StringUtil.split(v, ":")
            rank.rank = i
            rank.userId = tonumber(item[1])
            rank.score = tonumber(item[2])
            rank.name = "Steve" .. rank.rank
            --rank.vip = 0
            npc:addForeverRank(rank)
        end
        npc:rebuildRank()
        return
    end
end

return RankListener