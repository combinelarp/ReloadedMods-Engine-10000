--region *.lua
--Date
--此文件由[BabeLua]插件自动生成

require "Match"
require "messages.Messages"

BlockListener = {}

function BlockListener:init()
    BlockBreakWithMetaEvent.registerCallBack(self.onBlockBreakWithMeta)
    PlayerPlaceBlockEvent.registerCallBack(self.onBlockPlace)
    BlockTNTExplodeEvent.registerCallBack(self.onBlockTNTExplode)
    DamageOnFireByLavaTimeEvent.registerCallBack(self.onDamageOnFireByLavaTime)
    BlockStationaryNotStationaryEvent.registerCallBack(self.onBlockStationaryNotStationary)
    SchemeticPlaceBlockEvent.registerCallBack(self.onSchemeticPlaceBlock)
    BlockCropsPlaceEvent.registerCallBack(self.onBlockCropsPlace)
    BlockCropsUpdateEvent.registerCallBack(self.onBlockCropsUpdate)
    PlaceDoorBlockEvent.registerCallBack(self.onPlaceDoorBlock)
    BlockFLowingHighControlEvent.registerCallBack(self.onBlockFLowingHighControl)
    BlockNeighborChangeEvent.registerCallBack(self.onBlockNeighborChange)
    PlaceSlabBlockEvent.registerCallBack(self.onPlaceSlabBlock)
    BlockCropsNotDropEvent.registerCallBack(self.onBlockCropsNotDrop)
    PlaceFarmlandEvent.registerCallBack(self.onPlaceFarmland)
end

function BlockListener.onBlockBreakWithMeta(rakssid, blockId, blockMeta, vec3, itemID)
    local integral = BlockSettingConfig:getIntegralByBlockId(blockId)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return false
    end

    if blockId == BlockID.BEDROCK then
        return false
    end

    --HostApi.log("blockId == "..blockId.."  blockMeta == "..blockMeta)
    GameAnalytics:design(player.userId, 0, {"g1048blockbreak", blockId, blockMeta})
    if not GameMatch:isMaster(player.userId) then
        MsgSender.sendCenterTipsToTarget(rakssid, 1, Messages:msgCannotOperatorVistor())
        return false
    end

    if CropsConfig:checkCropsByBlockId(blockId) then
        local targetManorInfo = GameMatch:getTargetManorByUid(player.userId)
        if targetManorInfo then
            targetManorInfo:removeCropsInfo(vec3)
        end
    end

    player:addExp(-integral)
    BlockSettingConfig:BreakBlockDropItem(player, blockId, blockMeta, vec3)
    player:recordBlock(vec3, 0, 0)
    if blockId == BlockID.CHEST then
        local targetManorInfo = GameMatch:getUserManorInfo(player.userId)
        if targetManorInfo ~= nil then
            targetManorInfo:removeChest(vec3)
        end
        -- player:removeChest(vec3)
    end
    if blockId == BlockID.FURNACE_IDLE or blockId == BlockID.FURNACE_BURNING then
        local targetManorInfo = GameMatch:getUserManorInfo(player.userId)
        if targetManorInfo ~= nil then
            targetManorInfo:removeFurnace(vec3)
        end
        -- player:removeFurnace(vec3)
    end
    --HostApi.log("onBlockBreak " .. blockId .. " " .. vec3.x .. " " .. vec3.y .. " " .. vec3.z)
    if blockId == BlockID.SAPLING  then
        local vec3Hash = vec3.x .. ":" .. vec3.y .. ":" .. vec3.z
        LuaTimer:cancel(GameMatch.treeTime[tostring(player.userId)][vec3Hash])
        GameMatch.treeTime[tostring(player.userId)][vec3Hash] = nil
        local targetManorInfo = GameMatch:getTargetManorByUid(player.userId)
        if targetManorInfo then
            targetManorInfo:removeTreeInfo(vec3)
        end
    end

    player:moveHome(vec3, false)
    return true
end

function BlockListener.onBlockPlace(rakssid, blockId, blockMeta, vec3, yaw)
    local integral = BlockSettingConfig:getIntegralByBlockId(blockId)
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return false
    end

    if GameConfig:isTool(blockId) then
        return true
    end

    GameAnalytics:design(player.userId, 0, {"g1048blockplace", blockId, blockMeta})

    if not GameMatch:isMaster(player.userId) then
        MsgSender.sendCenterTipsToTarget(rakssid, 1, Messages:msgCannotOperatorVistor())
        return false
    end

    -- HostApi.log("onBlockPlace 111" .. blockId .. " " .. blockMeta)

    -- door
    if GameConfig:isDoorItemBlock(blockId) then
        return true
    end


    local isInArea = player:checkBlockInArea(vec3)
    if isInArea == false then
        MsgSender.sendCenterTipsToTarget(player.rakssid, 1, Messages:msgBlockPlaceTip())
        return false
    end
    -- BoneMeal for the moment blockId is 1500
    if blockId == BlockID.BONEMEAL + 1000 then
        local item = LotteryUtil:get(BoneMealConfig.ORDINARY_WEIGHTS_GROUP)
        local blockNewId = BoneMealConfig:getFlowerBlockIDById(item)
        local blockNewMeta = BoneMealConfig:getFlowerBlockMetaById(item)
        LuaTimer:scheduleTimer(function(rakssid)
            EngineWorld:setBlock(vec3, blockNewId, blockNewMeta)
        end, 1, 1, rakssid)
        player:recordBlock(vec3, blockNewId, blockNewMeta)
        return true
    end

    if blockId == BlockID.BLOCK_ID_PRISMARINE + 1000
        or blockId == BlockID.BLOCK_ID_PRISMARINE_BRICK + 1000
        or blockId == BlockID.BLOCK_ID_DARK_PRISMARINE + 1000
        or blockId == BlockID.BLOCK_ID_STARRY_SKY + 1000
        or blockId == BlockID.BLOCK_ID_STAIRS_PRISMARINE + 1000
        or blockId == BlockID.BLOCK_ID_STAIRS_PRISMARINE_BRICK + 1000
        or blockId == BlockID.BLOCK_ID_STAIRS_DARK_PRISMARINE + 1000
        or blockId == BlockID.BLOCK_ID_STAIRS_RED_NETHER_BRICK + 1000
        or blockId == BlockID.BLOCK_ID_PRISMARINE_DOUBLE_SLAB + 1000
        or blockId == BlockID.BLOCK_ID_PRISMARINE_SINGLE_SLAB + 1000
        or blockId == BlockID.BONEMEAL + 1000
            or blockId == BlockID.ALLIUM + 1000
            or blockId == BlockID.BLUE_ORCHID + 1000
            or blockId == BlockID.HOUSTONIA + 1000
            or blockId == BlockID.OXEYE_DAISY + 1000
            or blockId == BlockID.PAEONIA + 1000
            or blockId == BlockID.TULIP_PINK + 1000
            or blockId == BlockID.TULIP_RED + 1000
            or blockId == BlockID.TULIP_WHITE + 1000 then
        player:recordBlock(vec3, blockId - 1000, blockMeta)
        return true
    end

    if CropsConfig:checkCropsByItemId(blockId) then
        return true
    end

    LuaTimer:scheduleTimer(function(rakssid)
        local player = PlayerManager:getPlayerByRakssid(rakssid)
        if player then
            local num = player:getItemNumById(blockId, blockMeta)
            player.taskController:packingProgressData(player, Define.TaskType.collect, GameMatch.gameType, blockId, num, blockMeta)
        end
    end, 1, 1, rakssid)

    player:addExp(integral)
    --HostApi.log("onBlockPlace " .. blockId .. " " .. vec3.x .. " " .. vec3.y .. " " .. vec3.z)
    if blockId == BlockID.SAPLING then
        
        local num = player:getItemNumById(blockId, blockMeta)        
        local time = TreeSectionConfig:getTimeByBlockMeta(blockMeta)

        local vec3Hash = vec3.x .. ":" .. vec3.y .. ":" .. vec3.z
        if GameMatch.treeTime[tostring(player.userId)] then
            if GameMatch.treeTime[tostring(player.userId)][vec3Hash] == nil then
                GameMatch.treeTime[tostring(player.userId)][vec3Hash] = LuaTimer:scheduleTimer(function(rakssid)
                    local player = PlayerManager:getPlayerByRakssid(rakssid)
                    if player then
                        TreeSectionConfig:theSchematicReplaceBlock(player.rakssid, blockMeta, vec3)
                        LuaTimer:cancel(GameMatch.treeTime[tostring(player.userId)][vec3Hash])
                        GameMatch.treeTime[tostring(player.userId)][vec3Hash] = nil

                        local targetManorInfo = GameMatch:getTargetManorByUid(player.userId)
                        if targetManorInfo then
                            targetManorInfo:removeTreeInfo(vec3)
                        end
                        -- player:removeTreeInfo(vec3)
                    end
                end, time, 1, rakssid)

                local targetManorInfo = GameMatch:getTargetManorByUid(player.userId)
                if targetManorInfo then
                    targetManorInfo:insertTreeInfo(vec3, blockMeta)
                end
                -- player:insertTreeInfo(vec3, blockMeta)
            end
        else
            GameMatch.treeTime[tostring(player.userId)] = {}
            GameMatch.treeTime[tostring(player.userId)][vec3Hash] = LuaTimer:scheduleTimer(function(rakssid)
                local player = PlayerManager:getPlayerByRakssid(rakssid)
                if player then
                    TreeSectionConfig:theSchematicReplaceBlock(player.rakssid, blockMeta, vec3)
                    LuaTimer:cancel(GameMatch.treeTime[tostring(player.userId)][vec3Hash])
                    GameMatch.treeTime[tostring(player.userId)][vec3Hash] = nil
                    local targetManorInfo = GameMatch:getTargetManorByUid(player.userId)
                    if targetManorInfo then
                        targetManorInfo:removeTreeInfo(vec3)
                    end
                    -- player:removeTreeInfo(vec3)
                end
            end, time, 1, rakssid)

            local targetManorInfo = GameMatch:getTargetManorByUid(player.userId)
            if targetManorInfo then
                targetManorInfo:insertTreeInfo(vec3, blockMeta)
            end
            -- player:insertTreeInfo(vec3, blockMeta)
        end

    end

    if blockId == BlockID.DIRT then
        local time = GameConfig.dirtTime

        if GameMatch.dirtTime[tostring(player.userId)] then
            if GameMatch.dirtTime[tostring(player.userId)][vec3] == nil then
                GameMatch.dirtTime[tostring(player.userId)][vec3] =  LuaTimer:scheduleTimer(function(rakssid)
                    local player = PlayerManager:getPlayerByRakssid(rakssid)
                    if player then
                        EngineWorld:setBlock(vec3, BlockID.GRASS)
                        player:recordBlock(vec3, BlockID.GRASS, 0)
                        LuaTimer:cancel(GameMatch.dirtTime[tostring(player.userId)][vec3])
                        GameMatch.dirtTime[tostring(player.userId)][vec3] = nil

                        local targetManorInfo = GameMatch:getTargetManorByUid(player.userId)
                        if targetManorInfo then
                            targetManorInfo:removeDirtInfo(vec3)
                        end
                        -- player:removeDirtInfo(vec3)
                    end
                end, time, 1, rakssid)

                local targetManorInfo = GameMatch:getTargetManorByUid(player.userId)
                if targetManorInfo then
                    targetManorInfo:insertDirtInfo(vec3, blockId)
                end
                -- player:insertDirtInfo(vec3, blockId)
            end
        else
            GameMatch.dirtTime[tostring(player.userId)] = {}
            GameMatch.dirtTime[tostring(player.userId)][vec3] =  LuaTimer:scheduleTimer(function(rakssid)
                local player = PlayerManager:getPlayerByRakssid(rakssid)
                if player then
                    EngineWorld:setBlock(vec3, BlockID.GRASS)
                    player:recordBlock(vec3, BlockID.GRASS, 0)
                    LuaTimer:cancel(GameMatch.dirtTime[tostring(player.userId)][vec3])
                    GameMatch.dirtTime[tostring(player.userId)][vec3] = nil

                    local targetManorInfo = GameMatch:getTargetManorByUid(player.userId)
                    if targetManorInfo then
                        targetManorInfo:removeDirtInfo(vec3)
                    end
                    -- player:removeDirtInfo(vec3)
                end
            end, time, 1, rakssid)

            local targetManorInfo = GameMatch:getTargetManorByUid(player.userId)
            if targetManorInfo then
                targetManorInfo:insertDirtInfo(vec3, blockId)
            end
            -- player:insertDirtInfo(vec3, blockId)

        end
    end

    local new_meta = blockMeta

    if blockId == BlockID.FURNACE_IDLE then
        local new_yaw = math.floor(yaw)
        while new_yaw < 0 do
            new_yaw = new_yaw + 360
        end

        while new_yaw > 360 do
            new_yaw = new_yaw - 360
        end

        -- HostApi.log("FURNACE_IDLE " .. new_yaw)

        if new_yaw >= 45 and new_yaw < 135 then
            new_meta = 5
        elseif new_yaw >= 135 and new_yaw < 225 then
            new_meta = 3
        elseif new_yaw >= 225 and new_yaw < 315 then
            new_meta = 4
        else
            new_meta = 2
        end

        local targetManorInfo = GameMatch:getUserManorInfo(player.userId)
        if targetManorInfo ~= nil then
            targetManorInfo:recordFurnace(vec3)
        end

        -- player:recordFurnace(vec3)
    end

    player:recordBlock(vec3, blockId, new_meta)

    if blockId == BlockID.CHEST then
        local targetManorInfo = GameMatch:getUserManorInfo(player.userId)
        if targetManorInfo ~= nil then
            targetManorInfo:recordChest(vec3)
        end

        -- player:recordChest(vec3)
    end
    player:moveHome(vec3, true)
    return true
end

function BlockListener.onBlockCropsPlace(userId, blockId, vec3, residueHarvestNum)

    local player = PlayerManager:getPlayerByUserId(userId)
    if player == nil then
        return false
    end

    if not GameMatch:isMaster(player.userId) then
        MsgSender.sendCenterTipsToTarget(player.rakssid, 1, Messages:msgCannotOperatorVistor())
        return false
    end

    local lastUpdateTime = os.time()

    player:recordBlock(vec3, blockId, 1)


    local targetManorInfo = GameMatch:getTargetManorByUid(player.userId)
    if targetManorInfo then
        targetManorInfo:insertCropsInfo(vec3, blockId, 1, lastUpdateTime)
    end
    return true

end

function BlockListener.onBlockCropsUpdate(userId, blockId, curState, curStateTime, fruitNum, vec3, residueHarvestNum)

    local player = PlayerManager:getPlayerByUserId(userId)
    if player == nil then
        return false
    end

    local lastUpdateTime = os.time()

    local targetManorInfo = GameMatch:getTargetManorByUid(player.userId)
    if targetManorInfo then
        targetManorInfo:insertCropsInfo(vec3, blockId, curState, lastUpdateTime)
        player:recordBlock(vec3, blockId, curState)
    end

end

function BlockListener.onBlockTNTExplode(entityId, pos, attr)
    attr.isBreakBlock = false
    return false
end

function BlockListener.onDamageOnFireByLavaTime(entityId, num)
    local player = PlayerManager:getPlayerByEntityId(entityId)
    if player ~= nil then
        num.value = GameConfig.lavaFireTime
    end
    return true
end

function BlockListener.onBlockStationaryNotStationary(blockId)
    return false
end

function BlockListener.onSchemeticPlaceBlock(vec3, blockId, meta, placeBlockParam, rakssid)
    -- init schmetic
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        -- HostApi.log("onSchemeticPlaceBlock " .. blockId .. " " .. meta .. " " .. placeBlockParam)
        if (blockId == BlockID.WATER_MOVING or blockId == BlockID.WATER_STILL) and meta == 0 then
            local targetManorInfo = GameMatch:getUserManorInfoByIndex(placeBlockParam)
            if targetManorInfo ~= nil then
                -- HostApi.log("recordWaterSource 1 ")
                targetManorInfo:recordWaterSource(vec3)
            end
        end
        return true
    end


    player:recordBlock(vec3, blockId, meta)
    return true
end

function BlockListener.onPlaceDoorBlock(userId, blockId, blockMeta, vec3)
    local player = PlayerManager:getPlayerByUserId(userId)
    if not player then
        return
    end

    if not GameMatch:isMaster(player.userId) then
        MsgSender.sendCenterTipsToTarget(player.rakssid, 1, Messages:msgCannotOperatorVistor())
        return
    end

    player:recordBlock(vec3, blockId, blockMeta)
end

function BlockListener.onBlockFLowingHighControl(blockId, pos, posDown)

    for k, v in pairs(GameMatch.userManorInfo) do
        if v:isIn(pos) then
            if v:checkFlowHigh(pos) then
                return true
            end
        end
    end

    return false
end

function BlockListener.onBlockNeighborChange(vec3, id, meta)
    -- door clear
    local player = GameMatch:getPlayerByPos(VectorUtil.toVector3(vec3))
    if player then
        player:recordBlock(vec3, 0, 0)
    end
end

function BlockListener.onPlaceSlabBlock(userId, blockId, blockMeta, vec3)
    local player = PlayerManager:getPlayerByUserId(userId)
    if not player then
        return
    end

    player:recordBlock(vec3, blockId, blockMeta)
    player:recordBlock(VectorUtil.newVector3i(vec3.x, vec3.y + 1, vec3.z), 0, 0)
end

function BlockListener.onBlockCropsNotDrop(rakssid, blockId, meta, vec3)
    return false
end

function BlockListener.onPlaceFarmland(userId, blockId, blockMeta, vec3)
    local player = PlayerManager:getPlayerByUserId(userId)
    if not player then
        return
    end

    player:recordBlock(vec3, blockId, blockMeta)
end

return BlockListener
--endregion
