--region *.lua
--Date
--此文件由[BabeLua]插件自动生成
require "base.messages.IMessages"
require "base.util.MsgSender"
require "base.util.VectorUtil"
require "base.code.GameOverCode"
require "messages.Messages"
require "data.GamePlayer"
require "Match"

PlayerListener = {}

function PlayerListener:init()

    BaseListener.registerCallBack(PlayerLoginEvent, self.onPlayerLogin)
    BaseListener.registerCallBack(PlayerLogoutEvent, self.onPlayerLogout)
    BaseListener.registerCallBack(PlayerReadyEvent, self.onPlayerReady)
    BaseListener.registerCallBack(PlayerRespawnEvent, self.onPlayerRespawn)
    PlayerDieEvent.registerCallBack(self.onPlayerDied)
    PlayerAttackedEvent.registerCallBack(self.onPlayerHurt)
    PlayerMoveEvent.registerCallBack(self.onPlayerMove)
    PlayerDynamicAttrAndManorInfoEvent.registerCallBack(self.onDynamicAttrInitAndManorInfo)
    PlayerCallOnTargetManorEvent.registerCallBack(self.onPlayerCallOnTargetManor)
    PlayerChangeItemInHandEvent.registerCallBack(self.onChangeItemInHandEvent)
    BlockStationaryNotStationaryEvent.registerCallBack(self.onBlockStationaryNotStationary)
    PlayerPlaceBlockBoxJudgeEvent.registerCallBack(self.onPlayerPlaceBlockBoxJudgeEvent)
    SkyBlockReceiveTaskRewardEvent.registerCallBack(self.onReceiveTaskReward)
    PlayerPickupItemEndEvent.registerCallBack(self.onPlayerPickupItemEnd)
    PlayerBackHallEvent.registerCallBack(self.onPlayerLeaveForMiningArea)
    SkyBlockPlayerClickResourceIslandEvent.registerCallBack(self.onPlayerClickResourceIsland)
    SkyBlockDareTaskOperateEvent.registerCallBack(self.SkyBlockDareTaskOperateEvent)
    PlayerDropItemEvent.registerCallBack(self.onPlayerDropItem)
    PlayerExtendAreaEvent.registerCallBack(self.onPlayerExtendArea)
    PlayerNotEnoughMoneyEvent.registerCallBack(self.onPlayerNotEnoughMoney)
    PlayerExchangeItemEvent.registerCallBack(self.onPlayerExchangeItem)
    SkyBlockPlayerSetHomeEvent.registerCallBack(self.onPlayerSetHome)
    SkyBlockPlayerBackHomeEvent.registerCallBack(self.onPlayerBackHome)
    PlayerCloseContainerEvent.registerCallBack(self.onPlayerCloseContainer)
    SkyBlocShopOperateEvent.registerCallBack(self.SkyBlocBuyGoodsEvent)
    SellItemEvent.registerCallBack(self.onSellItem)
    PlayAdResultEvent.registerCallBack(self.onPlayAdResult)
    PlayerDieTipEvent.registerCallBack(self.onPlayerDiedTip)
    AnalicsDataEvent.registerCallBack(self.AnalicsData)
    
end

function PlayerListener.onPlayerLogin(clientPeer)
    local player = GamePlayer.new(clientPeer)
    player:init()
    return GameOverCode.Success, player, 1
end

function PlayerListener.onPlayerLogout(player)
    GameMatch:onPlayerQuit(player)
end

function PlayerListener.onPlayerReady(player)
    if player == nil then
        return 0
    end

    -- HostApi.syncSetBlock()

    -- master login
    local manorInfo = GameMatch:getUserManorInfo(player.userId)
    if manorInfo ~= nil then
        manorInfo:masterLogin()
        DbUtil:getPlayerData(player.userId, DbUtil.TAG_CHEST)
        DbUtil:getPlayerData(player.userId, DbUtil.TAG_FURNACE)
        -- DbUtil:getPlayerData(player.userId, DbUtil.TAG_MANOR)
    end

    DbUtil:getPlayerData(player.userId, DbUtil.TAG_SHAREDATA)
    DbUtil:getPlayerData(player.userId, DbUtil.TAG_PLAYER)
    DbUtil:getPlayerData(player.userId, DbUtil.TAG_MIAN_LINE)
    
    RankConfig:getPlayerRankData(player)
    
    HostApi.sendPlaySound(player.rakssid, 10041)
    MsgSender.sendMsgToTarget(player.rakssid, IMessages:msgWelcomePlayer(Messages:gamename()))
    return 0
end

function PlayerListener.onPlayerHurt(hurtPlayer, hurtFrom, damageType, hurtValue)
    if damageType == "fall" 
        or damageType == "player" then
        return false
    end
    -- print("damageType is " .. damageType .. " " .. hurtValue.value)
    local hurter = PlayerManager:getPlayerByPlayerMP(hurtPlayer)
    if hurter == nil then
        return false
    end
    if os.time() - hurter.invinciblyTime < GameConfig.invinciblyCD then
        return false
    end
    return true
end

function PlayerListener.onPlayerDied(diePlayer, iskillByPlayer, killPlayer)
    local dier = PlayerManager:getPlayerByPlayerMP(diePlayer)
    HostApi.sendRespawnCountDown(dier.rakssid, 0)
    dier.isLife = false
    dier:setInventory()
    return true
end

function PlayerListener.onPlayerRespawn(player)
    player.isLife = true    
    player.invinciblyTime = os.time()
    player:changeMaxHealth(player.maxHp)
    player:setFoodLevel(20)
    player:fillInvetoryBySlot(player.inventory)
    player:teleInitPos()
    PrivilegeConfig:checkSpePri(player)
    return 43200
end

function PlayerListener.onPlayerMove(movePlayer, x, y, z)
    if x == 0 and y == 0 and z == 0 then
        return false
    end
    local player = PlayerManager:getPlayerByPlayerMP(movePlayer)
    if player == nil then
        return false
    end
    if y <= GameConfig.deathLineY then
        -- print("deathLineY" .. GameConfig.deathLineY)
        player.isLife = true    
        player.invinciblyTime = os.time()
        player:changeMaxHealth(player.maxHp)
        player:setFoodLevel(20)
        -- player:setInventory()
        -- player:fillInvetoryBySlot(player.inventory)
        player:teleInitPos()
        return false
    end
    player:onMove(x, y, z)
    return true
end

function PlayerListener.onDynamicAttrInitAndManorInfo(platformId, targetUserId, manorIndex, class, team, region, pioneer, vip)
    HostApi.log("==== LuaLog: PlayerListener.onDynamicAttrInitAndManorInfo  --- start --- : platformId = " .. tostring(platformId) .. ", targetUserId = " .. tostring(targetUserId) .. ", manorIndex = " .. manorIndex)
    if tostring(targetUserId) ~= "0" and manorIndex > 0 then
        GameMatch:initCallOnTarget(platformId, targetUserId)

        local userManorInfo = GameMatch.userManorInfo[tostring(targetUserId)]
        if userManorInfo == nil then

            HostApi.log("==== LuaLog: GameManor.new : " .. tostring(targetUserId))
            local manorInfo = GameManor.new(manorIndex, targetUserId)
            GameMatch:initUserManorInfo(targetUserId, manorInfo)
            manorInfo:initChunkIndex()
            -- DbUtil:getPlayerData(targetUserId, DbUtil.TAG_MANOR)

        else
            HostApi.log("==== LuaLog: userManorInfo:refreshTime : " .. tostring(targetUserId))

            userManorInfo:refreshTime()
        end
    else
        HostApi.log("==== LuaLog: PlayerListener.onDynamicAttrInitAndManorInfo [targetUserId == 0] or [manorIndex <= 0] ")
    end
end

function PlayerListener.onPlayerCallOnTargetManor(userId, targetId, from, isFriend, score)
    local player = PlayerManager:getPlayerByUserId(userId)
    if not player then
        return true
    end

    local manorInfo = GameMatch:getUserManorInfo(targetId)
    if not manorInfo then
        -- vistor is not in this server
        EngineUtil.sendEnterOtherGame(player.rakssid, "g1048", targetId)
        return true
    end

    -- vistor is in this server
    local manorIndex = 0
    -- local targetUserId = GameMatch:getTargetByUid(player.userId)
    -- if targetUserId ~= nil then
    local targetManorInfo = GameMatch:getUserManorInfo(targetId)
    if targetManorInfo ~= nil then
        manorIndex = targetManorInfo.manorIndex

        local pos = GameConfig:getInitPosByManorIndex(targetManorInfo.manorIndex)
        if pos then
            GameMatch:initCallOnTarget(userId, targetId)
            HostApi.sendCanUseItemBucket(player.rakssid, GameMatch:isMaster(player.userId))
            if player.entityPlayerMP then
                player.entityPlayerMP:setPositionAndUpdate(pos.x, pos.y, pos.z)
            end
            player:setRespawnPos(pos)
        end
    end
    -- end

    return true

end

function PlayerListener.onChangeItemInHandEvent(rakssid, itemId, itemMeta)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player ~= nil then
        player.inHandItemId = itemId
    end
end

function PlayerListener.onBlockStationaryNotStationary(blockId)
    return false
end

function PlayerListener.onPlayerPlaceBlockBoxJudgeEvent(blockId)
    return false
end

function PlayerListener.onReceiveTaskReward(rakssid, taskId, status)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return
    end
    if DbUtil:CanSavePlayerData(player, DbUtil.TAG_MIAN_LINE) then
        HostApi.log(" taskId =   "..taskId.." status = "..status)
        player.taskController:receiveTaskReward(player, taskId, status)
    end
end

function PlayerListener.onPlayerPickupItemEnd(rakssid, itemId, itemNum, meta)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return false
    end    
    if itemId == ItemID.CURRENCY_MONEY then 
        player.money = player:getCurrency() + itemNum * GameConfig.monetaryUnit
        player:setCurrency(player.money)
        player:removeItem(itemId, itemNum)
    end

    LuaTimer:scheduleTimer(function(rakssid)
        local player = PlayerManager:getPlayerByRakssid(rakssid)
        if player then
            local num = player:getItemNumById(itemId, meta)
            player.taskController:packingProgressData(player, Define.TaskType.collect, GameMatch.gameType, itemId, num, meta)
        end
    end, 1, 1, rakssid)

    return true
end

function PlayerListener.onPlayerLeaveForMiningArea(rakssid)
    HostApi.log("onPlayer leave for SkyBlockMiningArea")
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return
    end
    local interval = os.time() - player.backMiningAreaTime
    if  interval < GameConfig.miningAreaCD then
        MsgSender.sendTopTipsToTarget(rakssid, 1, Messages:msgUIButtonCountDown(GameConfig.miningAreaCD - interval))
        HostApi.log("GameConfig.miningAreaCD - interval :"..GameConfig.miningAreaCD - interval)
        return
    end
    player.backMiningAreaTime = os.time() 
    BackHallManager.nextGameType = "g1049"
    BackHallManager:addPlayer(player)
end

function PlayerListener.onPlayerClickResourceIsland(rakssid)
    HostApi.log("onPlayer leave for ResourceIsland")
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return
    end
    local interval = os.time() - player.backProductTime
    if  interval < GameConfig.productCD then
        MsgSender.sendTopTipsToTarget(rakssid, 1, Messages:msgUIButtonCountDown(GameConfig.productCD - interval))
        HostApi.log("GameConfig.productCD - interval :"..GameConfig.productCD - interval)
        return
    end
    player.backProductTime = os.time() 
    BackHallManager.nextGameType = "g1050"
    BackHallManager:addPlayer(player)
end

function PlayerListener.SkyBlockDareTaskOperateEvent(rakssid, type)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return false
    end

    if DbUtil:CanSavePlayerData(player, DbUtil.TAG_MIAN_LINE) then
        if type == Define.dareTaskOperate.AddTimes then
            if (player:checkTaskTimesIsFull()) then
                HostApi.sendCommonTip(rakssid, "check_task_times_is_full")
            else
                local cfg = GameConfig.buyDaretask
                HostApi.showConsumeCoinTip(rakssid, cfg.buyMsg, tonumber(cfg.coinId), tonumber(cfg.coinNum), Define.dareTaskTip.AddTimes.. "#" .. tostring(rakssid))
            end
        elseif type == Define.dareTaskOperate.Refresh then
            if player.free_refresh_times > 0 then
                player.free_refresh_times = player.free_refresh_times - 1
                player:refreshDareTaskSuccess()
            else
                local cfg = GameConfig.refreshDareTask
                HostApi.showConsumeCoinTip(rakssid, cfg.msg, tonumber(cfg.coinId), tonumber(cfg.coinNum), Define.dareTaskTip.Refresh.. "#" .. tostring(rakssid))
            end
        elseif type == Define.dareTaskOperate.Updata then
            player:sendDareTaskInfo()
        end
    end
    return true
end

function PlayerListener.onPlayerNotEnoughMoney(rakssid)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return
    end
    MsgSender.sendCenterTipsToTarget(player.rakssid, 1, Messages:msgNotEnoughMoneyTip())
end

function PlayerListener.onPlayerExtendArea(rakssid)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return
    end
    player:checkExtendArea()
end

function PlayerListener.onPlayerDropItem(rakssid, itemId, itemMeta)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return true
    end

    LuaTimer:scheduleTimer(function(rakssid)
        local player = PlayerManager:getPlayerByRakssid(rakssid)
        if player then
            local num = player:getItemNumById(itemId, itemMeta)
            player.taskController:packingProgressData(player, Define.TaskType.collect, GameMatch.gameType, itemId, num, itemMeta)
        end
    end, 1, 1, rakssid)
    
    return true
end

function PlayerListener.onPlayerExchangeItem(rakssid, type, itemId, itemMeta, itemNum, bullets, vec3)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return false
    end

    LuaTimer:scheduleTimer(function(rakssid)
        local player = PlayerManager:getPlayerByRakssid(rakssid)
        if player then
            local num = player:getItemNumById(itemId, itemMeta)
            player.taskController:packingProgressData(player, Define.TaskType.collect, GameMatch.gameType, itemId, num, itemMeta)
        end
    end, 1, 1, rakssid)
    
    return true
end

function PlayerListener.onPlayerSetHome(rakssid)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return 
    end

    if not DbUtil:CanSavePlayerData(player, DbUtil.TAG_PLAYER) then
        return
    end

    if not GameMatch:isMaster(player.userId) then
        MsgSender.sendCenterTipsToTarget(rakssid, 1, Messages:msgCannotOperatorVistor())
        return
    end

    if player:getEntityPlayer() ~= nil then  
        if not player:getEntityPlayer():canFall() then
            local Pos = player:getPosition()
            local underBlockPos = VectorUtil.newVector3i(math.floor(Pos.x), math.floor(Pos.y - 1), math.floor(Pos.z))
            local blockId = EngineWorld:getBlockId(underBlockPos)
            if blockId ~= BlockID.AIR and blockId ~= 916 then
                player.respawnPos = player:aPosToRPos(VectorUtil.newVector3(underBlockPos.x + 0.5, underBlockPos.y + 1, underBlockPos.z + 0.5)) 
                player.yaw = player:getYaw()
                return
            end        
        end 
    end
    MsgSender.sendCenterTipsToTarget(rakssid, 1, Messages:msgForbidSetHome())
end

function PlayerListener.onPlayerBackHome(rakssid)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return
    end

    local manorInfo = GameMatch:getUserManorInfo(player.userId)
    if not manorInfo then
        -- home is not in this server
        EngineUtil.sendEnterOtherGame(player.rakssid, "g1048", player.userId)
        return
    end

    if player:getEntityPlayer() ~= nil then  
        local newPos = player:getPosition()
        local underBlockPos = VectorUtil.newVector3i(math.floor(newPos.x), math.floor(newPos.y - 1), math.floor(newPos.z))
        local blockId = EngineWorld:getBlockId(underBlockPos)
        if not player:getEntityPlayer():canFall() or blockId == 916 then
            local interval = os.time() - player.backHomeTime
            if  interval < GameConfig.homeCD then
                MsgSender.sendTopTipsToTarget(rakssid, 1, Messages:msgUIButtonCountDown(GameConfig.homeCD - interval))
                HostApi.log("GameConfig.homeCD - interval :"..GameConfig.homeCD - interval)
            else
                player:backHome()
                player.backHomeTime = os.time() 
            end
        else
            MsgSender.sendCenterTipsToTarget(rakssid, 1, Messages:msgCannotBackHome())
        end
    end
end

function PlayerListener.onPlayerCloseContainer(rakssid, vec3)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return false
    end

    local targetManorInfo = GameMatch:getUserManorInfo(userId)
    if targetManorInfo ~= nil then
        targetManorInfo:updateAllChestData()
        targetManorInfo:updateAllFurnaceData()
    end

    -- player:updateAllChestData()
    -- player:updateAllFurnaceData()
    return true
end

function PlayerListener.SkyBlocBuyGoodsEvent(rakssid, num, indexId, type)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return false
    end

    if not DbUtil:CanSavePlayerData(player, DbUtil.TAG_SHAREDATA) then
        return false
    end

    if type == AppShopConfig.OperateType.BUY_GOOD then
        AppShopConfig:BuyGoods(rakssid, indexId, num)
        HostApi.log("goodId == "..indexId)
    elseif type == AppShopConfig.OperateType.UPDATE_DATA then
        player:sendSkyBlockShopInfo()
    end
    return true
end

function PlayerListener.onSellItem(rakssid, selectIndex, itemId, itemMeta, num)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return
    end

    local item = SellItemConfig:getSellItem(itemId, itemMeta)

    -- HostApi.log("onSellItem " .. selectIndex .. " " .. itemId .. " " .. itemMeta .. " " .. num)

    if item then
        local inv = player:getInventory()
        inv:decrStackSize(selectIndex, num)
        player.money = player.money + num * item.money
        player:setCurrency(player.money)
        HostApi.notifyGetItem(rakssid, 10000, 0, num * item.money)

        LuaTimer:scheduleTimer(function (rakssid)
            HostApi.refreshSellItemSuc(rakssid)
        end, 1, 1, rakssid)

    end
    
end

function PlayerListener.onPlayAdResult(rakssid, param, type)
    HostApi.log("onPlayAdResult")
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return
    end
    HostApi.log("param =="..param.."  type == "..type )
    if type == 1 then
        local info = StringUtil.split(param, "#")
        if #info == 2 then
            local param1 = tostring(info[1])
            local param2 = tonumber(info[2])
            if param1 == "TaskAd" then 
                HostApi.log("onPlayAdResult_task_suc")
                GameAnalytics:design(player.userId, 0, { "task_lookAd_success", param2})
                player.taskController:packingProgressData(player, Define.TaskType.look_ad, GameMatch.gameType, 0, 1, -1, param2)
            end
        end
    end
end

function PlayerListener.onPlayerDiedTip(diePlayer, killPlayer)
    return false
end


function PlayerListener.AnalicsData(rakssid, clickType, id, num)
    HostApi.log("AnalicsData")
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return
    end 

    local diamond = player:getDiamond()
    if clickType == AppShopConfig.ClickType.CLICK_ITEM then
        GameAnalytics:design(player.userId, 0, { "click_item", id})
    end

    if clickType == AppShopConfig.ClickType.CLICK_PRI then
        GameAnalytics:design(player.userId, 0, { "click_privilege", id, diamond})
    end

    if clickType == AppShopConfig.ClickType.CLICK_LOOK_AD then
        GameAnalytics:design(player.userId, 0, { "task_click_lookAd", id})
    end
end




return PlayerListener
--endregion
