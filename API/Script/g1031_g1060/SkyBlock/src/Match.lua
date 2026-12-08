--Match.lua
require "util.DbUtil"
require "util.BackHallManager"

GameMatch = {}

GameMatch.gameType = "g1048"
GameMatch.curTick = 0
GameMatch.userManorInfo = {}
GameMatch.callOnTarget = {}
GameMatch.errorTarget = {}
GameMatch.treeTime = {}
GameMatch.dirtTime = {}

function GameMatch:initMatch()
    GameTimeTask:start()
end

function GameMatch:onTick(ticks)
    self.curTick = ticks
    self:updateCallOnTargetTime()
    self:updateErrorTargetTime()
    -- self:updateManorTime()
    self:kickOutErrorPlayer()
    self:updateAllPlayer()
    self:ifSaveRankData()
    self:ifUpdateRank()
    DbUtil:saveAllPlayerData()
    BackHallManager:onTick()
    local players = PlayerManager:getPlayers()
    for _, player in pairs(players) do
        player:onTick()
    end

end

function GameMatch:updateAllPlayer()
    for k, v in pairs(self.userManorInfo) do
        v:update()
        v:updateAttachBlock()
    end
end

function GameMatch:onPlayerQuit(player)
    local manor = GameMatch.userManorInfo[tostring(player.userId)]
    if manor ~= nil then
    	manor:masterLogout()
    end
    GameAnalytics:design(player.userId, 0, { "g1048StayTime", RewardManager:getGameRunningTime()} )
    RankConfig:savePlayerRankScore(player)
    DbUtil:savePlayerData(player, true)
    DBManager:removeCache(player.userId, {DbUtil.TAG_PLAYER})
    DBManager:removeCache(player.userId, {DbUtil.TAG_SHAREDATA})
    DBManager:removeCache(player.userId, {DbUtil.TAG_MIAN_LINE})
end

function GameMatch:initUserManorInfo(userId, manorInfo)
    GameMatch.userManorInfo[tostring(userId)] = manorInfo
    HostApi.log("==== LuaLog: GameMatch:initUserManorInfo : [".. tostring(userId) .. "] 's information init")
end

function GameMatch:isMaster(userId)
    if self.callOnTarget[tostring(userId)] then
        return tostring(self.callOnTarget[tostring(userId)].userId) == tostring(userId)
    end
    return false
end

function GameMatch:initCallOnTarget(userId, targetUserId)
    self.callOnTarget[tostring(userId)] = {}
    self.callOnTarget[tostring(userId)].userId = targetUserId
    self.callOnTarget[tostring(userId)].time = 0
end

function GameMatch:getCallonUserId(targetUserId)
    for userId, callon in pairs(self.callOnTarget) do
        if callon.userId == tostring(targetUserId) then
            return userId
        end
    end
    return 0
end

function GameMatch:initErrorTarget(userId)
    self.errorTarget[tostring(userId)] = {}
    self.errorTarget[tostring(userId)].userId = userId
    self.errorTarget[tostring(userId)].time = 0
end

function GameMatch:deleteManorInfo(userId)
    GameMatch.userManorInfo[tostring(userId)] = nil
    HostApi.log("==== LuaLog: GameMatch:deleteManorInfo : [".. tostring(userId) .. "] 's information delete")
end

function GameMatch:deleteCallOnTarget(userId)
    self.callOnTarget[tostring(userId)] = nil
end

function GameMatch:deleteErrorTarget(userId)
    self.errorTarget[tostring(userId)] = nil
end

function GameMatch:getUserManorInfo(userId)
    return self.userManorInfo[tostring(userId)]
end

function GameMatch:getUserManorInfoByIndex(manorIndex)
    for key, manor in pairs(self.userManorInfo) do
        if manor.manorIndex == manorIndex then
            return manor
        end
    end
    return nil 
end

function GameMatch:getTargetByUid(userId)
    if self.callOnTarget[tostring(userId)] ~= nil then
        return self.callOnTarget[tostring(userId)].userId
    end

    return nil
end

function GameMatch:getTargetManorByUid(userId)
    local targetUserId = GameMatch:getTargetByUid(userId)
    if targetUserId ~= nil then
        local targetManorInfo = GameMatch:getUserManorInfo(targetUserId)
        return targetManorInfo
    end
    return nil
end

function GameMatch:getCallOnTargets()
    return self.callOnTarget
end

function GameMatch:getErrorTarget(userId)
    if self.errorTarget[tostring(userId)] ~= nil then
        return self.errorTarget[tostring(userId)].userId
    end

    return nil
end

function GameMatch:getErrorTargets()
    return self.errorTarget
end

function GameMatch:releaseManor(userId)
    local manorInfo = GameMatch:getUserManorInfo(userId)
    if manorInfo ~= nil then
        manorInfo:removeFromWorld()
        manorInfo:clearBlockDb()
    end

    GameMatch:deleteManorInfo(userId)

    if GameMatch.treeTime[tostring(userId)] then
        for _, timer in pairs(GameMatch.treeTime) do
            LuaTimer:cancel(timer)
            timer = nil
        end
        GameMatch.treeTime = nil
    end

    if GameMatch.dirtTime[tostring(userId)] then
        for _, timer in pairs(GameMatch.dirtTime) do
            LuaTimer:cancel(timer)
            timer = nil
        end
        GameMatch.dirtTime = nil
    end
    HostApi.sendReleaseManor(userId)
    DBManager:removeCache(userId)
end

function GameMatch:kickOutErrorPlayer()
    for _, errorTarget in pairs(self.errorTarget) do
        local callOnTargets = self.callOnTarget
        for playerId, target in pairs(callOnTargets) do
            if tostring(target.userId) == tostring(errorTarget.userId) then
                local player = PlayerManager:getPlayerByUserId(playerId)
                if player ~= nil then
                    HostApi.log("player[", tostring(playerId),"] has been tick out")
                    HostApi.sendGameover(player.rakssid, IMessages:msgGameOverByDBDataError(), GameOverCode.LoadDBDataError)
                end
            end
        end
    end
end

function GameMatch:updateManorTime()
    for i, manor in pairs(self.userManorInfo) do
        if manor:getMasterState() then
            manor:refreshTime()
        else
            manor:checkVisitor()

            if manor:isEmptyVisitor() then
                manor:addTime(1)
            else
                manor:refreshTime()
            end

            if manor:getTime() >= 60 then
                HostApi.log("GameMatch:releaseManor " .. tostring(manor.userId))
                GameMatch:releaseManor(manor.userId)

                local player = PlayerManager:getPlayerByUserId(manor.userId)
                if player then
                    HostApi.sendGameover(player.rakssid, IMessages:msgGameOverByDBDataError(), GameOverCode.LoadDBDataError)
                end
            end
        end
    end
end

function GameMatch:updateCallOnTargetTime()
    for userId, v in pairs(self.callOnTarget) do
        local player = PlayerManager:getPlayerByUserId(userId)
        if player == nil then
            v.time = v.time + 1
        else
            v.time = 0
        end

        if v.time >= 60 then
            HostApi.log("GameMatch:deleteCallOnTarget " .. tostring(userId))
            self:deleteCallOnTarget(userId)
            -- DBManager:removeCache(userId, {DbUtil.TAG_PLAYER})
            -- DBManager:removeCache(userId, {DbUtil.TAG_SHAREDATA})
            if player then
                HostApi.sendGameover(player.rakssid, IMessages:msgGameOverByDBDataError(), GameOverCode.LoadDBDataError)
            end
        end
    end
end

function GameMatch:updateErrorTargetTime()
    for userId, v in pairs(self.errorTarget) do
        local player = PlayerManager:getPlayerByUserId(userId)
        if player == nil then
            -- ExpConfig("errorTarget : userId[".. tostring(userId) .."]  --  time[".. v.time .."] ")
            v.time = v.time + 1
        else
            v.time = 0
        end
        if v.time > 10 then
            self:deleteErrorTarget(userId)
        end
    end
end

function GameMatch:getPlayerByPos(vec3)
    -- just master not vistor
    for k, v in pairs(self.userManorInfo) do
        if v:isIn(vec3) then
            return PlayerManager:getPlayerByUserId(k)
        end
    end
    return nil
end

function GameMatch:ifSaveRankData()
    if self.curTick == 0 or self.curTick % 30 ~= 0 then
        return
    end
    local players = PlayerManager:getPlayers()
    for _, player in pairs(players) do
        RankConfig:savePlayerRankScore(player)
    end
end

function GameMatch:ifUpdateRank()
    if self.curTick % 600 == 0 and PlayerManager:isPlayerExists() then
        RankConfig:updateRank()
    end
end

return GameMatch