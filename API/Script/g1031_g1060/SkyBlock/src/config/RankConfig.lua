require "data.GameRankData"
require "data.GamePlayer"

RankConfig = {}
RankConfig.rankData = {}
function RankConfig:init(config)
    for i, npc in pairs(config) do
        self.rankData[i] = GameRankData.new(npc)
    end
end

function RankConfig:getPlayerRankData(player)
    for i, npc in pairs(self.rankData) do
        npc:getPlayerRankData(player)
    end
end

function RankConfig:savePlayerRankScore(player)
    for i, npc in pairs(self.rankData) do
        npc:savePlayerRankScore(player)
    end
end

function RankConfig:updateRank()
    for i, npc in pairs(self.rankData) do
        npc:updateRank()
    end
end

function RankConfig:getRankNpc(id)
    for i, npc in pairs(self.rankData) do
        if npc.id == id then
            return npc
        end
    end
    return nil
end

function RankConfig:getRankNpcByForeverKey(key)
    for i, npc in pairs(self.rankData) do
        if npc:getForeverKey() == key then
            return npc
        end
    end
    return nil
end

