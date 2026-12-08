require "Match"
ChestListener = {}

function ChestListener:init()
    ChestOpenEvent.registerCallBack(function(vec3, inv, rakssid)
        self:onChestOpen(vec3, inv, rakssid)
    end)
    FurnaceOpenEvent.registerCallBack(function(vec3, inv, rakssid)
        self:onFurnaceOpen(vec3, inv, rakssid)
    end)
    ChestOpenSpHandleEvent.registerCallBack(self.onChestOpenSpHandle)
    FurnaceOpenSpHandleEvent.registerCallBack(self.onFurnaceOpenSpHandle)
end

function ChestListener:onChestOpen(vec3, inv, rakssid) 
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return
    end
    HostApi.log("onChestOpen " .. vec3.x .. " " .. vec3.y .. " " .. vec3.z)

    if not GameMatch:isMaster(player.userId) then
        MsgSender.sendCenterTipsToTarget(player.rakssid, 1, Messages:msgCannotOperatorVistor())
        return
    end

    local targetManorInfo = GameMatch:getUserManorInfo(player.userId)
    if targetManorInfo ~= nil then
        targetManorInfo:fillOpenChest(vec3, inv)
    end

    -- player:fillOpenChest(vec3, inv)
end

function ChestListener:onFurnaceOpen(vec3, inv, rakssid) 
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return
    end

    HostApi.log("onFurnaceOpen " .. vec3.x .. " " .. vec3.y .. " " .. vec3.z)

    if not GameMatch:isMaster(player.userId) then
        MsgSender.sendCenterTipsToTarget(player.rakssid, 1, Messages:msgCannotOperatorVistor())
        return
    end

    local targetManorInfo = GameMatch:getUserManorInfo(player.userId)
    if targetManorInfo ~= nil then
        targetManorInfo:fillFurnace(vec3, inv)
    end

    -- player:fillFurnace(vec3, inv)
end

function ChestListener.onChestOpenSpHandle(vec3, entityId)
    local player = PlayerManager:getPlayerByEntityId(entityId)
    if player == nil then
        return false
    end

    if not GameMatch:isMaster(player.userId) then
        -- HostApi.log("onChestOpenSpHandle")
        MsgSender.sendCenterTipsToTarget(player.rakssid, 1, Messages:msgCannotOperatorVistor())
        return false
    end
    return true
end

function ChestListener.onFurnaceOpenSpHandle(vec3, entityId)
    local player = PlayerManager:getPlayerByEntityId(entityId)
    if player == nil then
        return false
    end

    if not GameMatch:isMaster(player.userId) then
        -- HostApi.log("onFurnaceOpenSpHandle")
        MsgSender.sendCenterTipsToTarget(player.rakssid, 1, Messages:msgCannotOperatorVistor())
        return false
    end
    return true
end

return ChestListener