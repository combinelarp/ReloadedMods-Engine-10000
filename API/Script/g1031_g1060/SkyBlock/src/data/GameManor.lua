GameManor = class()


function GameManor:ctor(manorIndex, userId)
    self.userId = userId
    self.manorIndex = manorIndex 
    self:reset()
end

function GameManor:reset()
    self.time = 0
    self.isMasterInGame = false
    self.visitor = {}
    self.score = 0
    self.manorBlock = {}
    self.updateBlock = {}
    self.furnace = {}
    self.furnaceFill = {}
    self.furnaceNum = 0
    self.chest = {}
    self.chestIsFill = {}
    self.boxNum = 0
    self.isInitBox = false
    self.treeInfo = {}
    self.dirtInfo = {}
    self.cropsInfo = {}
    self.posOriginX = 0
    self.posOriginY = 0
    self.posOriginZ = 0
    -- self:initChunkIndex()
    self.flowingHigh = {}
    self.waterSource = {}
    self.OtherSchmetic = nil
    self.attachUpdateBlock = {}
    self.is_need_syn_block = false
end

function GameManor:initDataFromDB(data)
    self.score = tonumber(data.score or 1)
end

function GameManor:prepareDataSaveToDB()
    local data = {
        score = self.score,
    }
    return data
end

function GameManor:addTime(time)
    self.time = self.time + time
end

function GameManor:refreshTime()
    self.time = 0
end

function GameManor:getTime()
    return self.time
end

function GameManor:masterLogin()
    self.isMasterInGame = true
end

function GameManor:masterLogout()
    self.isMasterInGame = false
end

function GameManor:getMasterState()
    return self.isMasterInGame
end

function GameManor:visitorInHouse(userId)
    self.visitor[userId] = userId
end

function GameManor:visitorLeaveHouse(userId)
    self.visitor[userId] = nil
end

function GameManor:checkVisitor()
    for _, userId in pairs(self.visitor) do
        local player = PlayerManager:getPlayerByUserId(userId)
        if player == nil then
            self:visitorLeaveHouse(userId)
        else
            if ManorConfig:isInManor(self.manorIndex, player:getPosition()) == false then
                self:visitorLeaveHouse(userId)
            end
        end
    end
end

function GameManor:isEmptyVisitor()
    return next(self.visitor) == nil
end

-- pos start 

function GameManor:initChunkIndex()
    local target_pos = GameConfig:getInitPosByManorIndex(self.manorIndex)
    local origin_pos = GameConfig:getOriginPosByManorIndex(self.manorIndex)
    if origin_pos and target_pos then
        self.posOriginX = origin_pos.x - GameConfig.manorMax / 2
        self.posOriginY = origin_pos.y - GameConfig.manorMax / 2
        self.posOriginZ = origin_pos.z - GameConfig.manorMax / 2
    end

    origin_pos.x = origin_pos.x - GameConfig.initSchematicOffset
    origin_pos.y = origin_pos.y - GameConfig.initSchematicOffset
    origin_pos.z = origin_pos.z - GameConfig.initSchematicOffset

    -- HostApi.log("GameManor initChunkIndex 111" .. self.manorIndex .. " " .. origin_pos.x .. " " .. origin_pos.y .. " " .. origin_pos.z)
    -- HostApi.log("GameManor initChunkIndex 222" .. self.posOriginX .. " " .. self.posOriginY .. " " .. self.posOriginZ)

    EngineWorld:getWorld():createOrDestroyHouseFromSchematic(GameConfig.initSchemetic, origin_pos, false, false, true, true, self.manorIndex, 0, 0, 0)

    self.OtherSchmetic = TableUtil.copyTable(GameConfig.OtherSchmetic)
end

function GameManor:isIn(vec3)
    local rPos = self:aPosToRPos(vec3)
    return rPos.x >= 0 and rPos.x <= GameConfig.manorMax
        and rPos.y >= 0 and rPos.y <= GameConfig.manorMax
        and rPos.z >= 0 and rPos.z <= GameConfig.manorMax
end

-- pos end

-- GameManorUtil start

function GameManor:rPosToAPos(vec3)
    local x = self.posOriginX + vec3.x
    local y = self.posOriginY + vec3.y
    local z = self.posOriginZ + vec3.z

    -- HostApi.log("rPosToAPos444 " .. vec3.x .. " " .. vec3.y .. " " .. vec3.z)
    -- HostApi.log("rPosToAPos555 " .. self.posOriginX .. " " .. self.posOriginY .. " " .. self.posOriginZ)
    -- HostApi.log("rPosToAPos666 " .. x .. " " .. y .. " " .. z)

    return VectorUtil.newVector3i(x, y, z)
end

function GameManor:aPosToRPos(vec3)
    local x = vec3.x - self.posOriginX
    local y = vec3.y - self.posOriginY
    local z = vec3.z - self.posOriginZ

     --HostApi.log("aPosToRPos111 " .. vec3.x .. " " .. vec3.y .. " " .. vec3.z)
     --HostApi.log("aPosToRPos222 " .. self.posOriginX .. " " .. self.posOriginY .. " " .. self.posOriginZ)
     --HostApi.log("aPosToRPos333 " .. x .. " " .. y .. " " .. z)

    return VectorUtil.newVector3i(x, y, z)
end


-- GameManorUtil end

-- block start

function GameManor:update()
    if not DbUtil:CanSavePlayerData(self, DbUtil.TAG_MANOR) then
        return
    end
    local player = PlayerManager:getPlayerByUserId(self.userId)
    if player == nil then
        return
    end
    local count = 0
    self.is_need_syn_block = false
    for _, block in pairs(self.updateBlock) do
        if block.sync == false and DbUtil:CanSavePlayerData(player, DbUtil.TAG_MIAN_LINE) and DbUtil:CanSavePlayerData(player, DbUtil.TAG_SHAREDATA) then
            local aPos = self:rPosToAPos(block.pos)
            if GameConfig:isAttachmentBlock(block.id) then
                local item = {}
                item.pos = aPos
                item.id = block.id
                item.meta = block.meta
                table.insert(self.attachUpdateBlock, item)
            else
                if not CropsConfig:checkCropsByBlockId(block.id) then
                    EngineWorld:setBlock(aPos, block.id, block.meta, 3)
                end
                self:recordBlock(aPos, block.id, block.meta)
            end

            count = count + 1
            if block.id == BlockID.SAPLING then
                self:initTreeTimeByPos(block.pos, block.meta)
            end
            if block.id == BlockID.DIRT then
                self:initDirtTimeByPos(block.pos)
            end

            if CropsConfig:checkCropsByBlockId(block.id) then
                self:initCropsTime()
            end
            if (block.id == BlockID.WATER_MOVING or block.id == BlockID.WATER_STILL) and block.meta == 0 then
                -- HostApi.log("recordWaterSource 2")
                self:recordWaterSource(aPos)
            end

            block.sync = true
            if count >= GameConfig.manorHandleBlockMax then
                return
            end
            self.is_need_syn_block = true
        end
    end
    self.updateBlock = TableUtil.removeElementByFun(self.updateBlock, function (key, value)
        return value.sync == true
    end)

    local target_pos = GameConfig:getInitPosByManorIndex(self.manorIndex)
    if self.OtherSchmetic and target_pos then
        for key, island in pairs(self.OtherSchmetic) do
            if island.init == nil then
                local pos = VectorUtil.newVector3i(tonumber(island.pos[1]), tonumber(island.pos[2]), tonumber(island.pos[3]))
                pos.x = pos.x + target_pos.x - tonumber(island.offset)
                pos.y = pos.y + target_pos.y - tonumber(island.offset)
                pos.z = pos.z + target_pos.z - tonumber(island.offset)
                EngineWorld:getWorld():createOrDestroyHouseFromSchematic(island.file, pos, false, false, true, true, self.manorIndex, 0, 0, 0)
                island.init = true
                break
            end
        end
    end
end

function GameManor:updateAttachBlock()
    if self.is_need_syn_block == false then
        for _, block in pairs(self.attachUpdateBlock) do
            EngineWorld:setBlock(block.pos, block.id, block.meta, 3)
            self:recordBlock(block.pos, block.id, block.meta)
        end
    end
end

function GameManor:initBlockFromDB(data)
    if not data.__first then
        HostApi.log("initBlockFromDB")
        for _, block in pairs(data.block) do
            local dataString = StringUtil.split(block, ":")
            if dataString then
                local x = tonumber(dataString[1])
                local y = tonumber(dataString[2])
                local z = tonumber(dataString[3])
                local blockId = tonumber(dataString[4])
                local blockMeta = tonumber(dataString[5])
                local key = x .. ":" .. y .. ":" .. z
                local value = blockId .. ":" .. blockMeta
                local vec3 = VectorUtil.newVector3i(x, y, z)
                local item = {}
                item.pos = vec3
                item.id = blockId
                item.meta = blockMeta
                item.sync = false
                table.insert(self.updateBlock, item)
            end
        end
    end
end

function GameManor:recordBlock(vec3, blockId, blockMeta)
    local rPos = self:aPosToRPos(vec3)
    local hash = rPos.x .. ":" .. rPos.y .. ":" .. rPos.z
    -- local hash = vec3.x .. ":" .. vec3.y .. ":" .. vec3.z
    local value = blockId .. ":" .. blockMeta

    -- HostApi.log("recordBlock " .. vec3.x .. " " .. vec3.y .. " " .. vec3.z)
    -- HostApi.log("recordBlock rPos " .. rPos.x .. " " .. rPos.y .. " " .. rPos.z)
    self.manorBlock[hash] = value

    if blockMeta == 0 and (blockId == BlockID.WATER_MOVING or 
        blockId == BlockID.WATER_STILL or 
        blockId == BlockID.LAVA_MOVING or 
        blockId == BlockID.LAVA_STILL) then
        
        self.flowingHigh[hash] = true
    end
end

function GameManor:recordWaterSource(vec3)
    local rPos = self:aPosToRPos(vec3)
    local hash = rPos.x .. ":" .. rPos.y .. ":" .. rPos.z

    HostApi.log("recordWaterSource " .. hash)
    -- HostApi.log("recordBlock rPos " .. rPos.x .. " " .. rPos.y .. " " .. rPos.z)
    self.waterSource[hash] = true
end

function GameManor:checkNewWaterSource(vec3)
    local rPos = self:aPosToRPos(vec3)
    local hash = rPos.x .. ":" .. rPos.y .. ":" .. rPos.z
    HostApi.log("checkNewWaterSource " .. hash)

    if self.waterSource[hash] == true then
        return false
    end

    return true
end

function GameManor:checkFlowHigh(vec3)
    local rPos = self:aPosToRPos(vec3)

    for x = rPos.x - 1, rPos.x + 1 do
        for y = rPos.y, rPos.y + 1 do
            for z = rPos.z - 1, rPos.z + 1 do
                local hash = x .. ":" .. y .. ":" .. z
                if self.flowingHigh[hash] == true then
                    return true
                end
            end
        end
    end
    return false
end

function GameManor:clearBlockDb()
    local origin_pos = GameConfig:getOriginPosByManorIndex(self.manorIndex)
    local startPos = VectorUtil.newVector3i(origin_pos.x - GameConfig.manorMax / 2, origin_pos.y - GameConfig.manorMax / 2, origin_pos.z - GameConfig.manorMax / 2)
    local endPos = VectorUtil.newVector3i(origin_pos.x + GameConfig.manorMax / 2, origin_pos.y + GameConfig.manorMax / 2, origin_pos.z + GameConfig.manorMax / 2)
    EngineWorld:getWorld():fillAreaByBlockIdAndMate(VectorUtil.newVector3i(startPos.x ,startPos.y, startPos.z),
            VectorUtil.newVector3i(endPos.x, endPos.y, endPos.z) , 0, 0)
    self:reset()
end

-- block end

-- chest start

function GameManor:initChestDataFromDB(data)
    if not data.__first then
        self.chest = data.chest or {}
        self.isInitBox = data.isInitBox or false
    end

    if self.isInitBox == false then
        self:initBox()
        self.isInitBox = true
    end
end

function GameManor:recordChest(vec3)
    if self:checkBoxLimit() then
        return
    end
    local rPos = self:aPosToRPos(vec3)
    local hash = rPos.x .. ":" .. rPos.y .. ":" .. rPos.z
    if self.chest[hash] == nil then
        self.chest[hash] = {}
        self.boxNum = self.boxNum + 1
    end
end

function GameManor:removeChest(vec3)
    local rPos = self:aPosToRPos(vec3)
    local hash = rPos.x .. ":" .. rPos.y .. ":" .. rPos.z
    if self.chest[hash] ~= nil then
        self.chest[hash] = {}
        self.boxNum = self.boxNum - 1
    end
end

function GameManor:checkBoxLimit()
    return self.boxNum >= GameConfig.boxLimit
end

function GameManor:initBox()
    local initInfo = GameConfig.boxInit
    if initInfo then
        for _, info in pairs(initInfo) do
            local hash = tonumber(info.pos[1]) .. ":" .. tonumber(info.pos[2]) .. ":" .. tonumber(info.pos[3])
            local items = info.items
            if self.chest[hash] == nil and items then
                self.chest[hash] = {}
                for k, v in pairs(items) do
                    local item = {}
                    item.id = tonumber(v.id)
                    item.num = tonumber(v.num)
                    item.meta = tonumber(v.meta)
                    table.insert(self.chest[hash], item)
                end
            end
        end
    end
end

function GameManor:fillOpenChest(vec3, inv)
    if inv == nil then
        return
    end

    if not DbUtil:CanSavePlayerData(self, DbUtil.TAG_CHEST) then
        return
    end

    local rPos = self:aPosToRPos(vec3)
    local hash = rPos.x .. ":" .. rPos.y .. ":" .. rPos.z
    HostApi.log("fillOpenChest " .. hash)

    if self.chest[hash] == nil then
        return
    end

    if self.chestIsFill[hash] ~= nil then
        return
    end

    inv:clearChest()
    local itemSlot = 0
    for i, v in pairs(self.chest[hash]) do
        if v.id ~= nil and v.num ~= nil and v.id > 0  and v.num > 0 then
            inv:initByItem(itemSlot, v.id, v.num, v.meta)
            itemSlot = itemSlot + 1
        end
    end
    self.chestIsFill[hash] = true
end

function GameManor:updateAllChestData()
    if not DbUtil:CanSavePlayerData(self, DbUtil.TAG_CHEST) then
        return
    end

    local hashTable = {}
    for hash, info in pairs(self.chest) do
        if self.chestIsFill[hash] == nil then
            hashTable[hash] = info
        else
            hashTable[hash] = {}
        end
    end

    self.chest = {}

    for hash, hashInfo in pairs(hashTable) do
        local x, y, z = GameConfig:decodeHash(hash)
        local aPos = self:rPosToAPos(VectorUtil.newVector3i(x, y, z))
        local inv = EngineWorld:getWorld():getInventory(BlockID.CHEST, aPos)
        if inv then
            local empty = next(hashInfo)
            if empty == nil then
                local info = {}
                for i = 0, 35 do
                    local itemInfo = inv:getItemStackInfo(i)
                    if itemInfo and itemInfo.id > 0 and itemInfo.num > 0 then
                        local item = {}
                        item.id = tonumber(itemInfo.id)
                        item.num = tonumber(itemInfo.num)
                        item.meta = tonumber(itemInfo.meta)
                        table.insert(info, item)
                    end
                end
                self.chest[hash] = info
            else
                self.chest[hash] = hashInfo
            end
        end
    end
end

-- chest end

-- furnace start

function GameManor:initFurnaceDataFromDB(data)
    if not data.__first then
        self.furnace = data.furnace or {}
    end
end

function GameManor:checkFurnaceLimit()
    return self.furnaceNum >= GameConfig.furnaceLimit
end

function GameManor:recordFurnace(vec3)
    if self:checkFurnaceLimit() then
        return
    end
    local rPos = self:aPosToRPos(vec3)
    local hash = rPos.x .. ":" .. rPos.y .. ":" .. rPos.z
    if self.furnace[hash] == nil then
        self.furnace[hash] = {}
        self.furnaceNum = self.furnaceNum + 1
    end
end

function GameManor:removeFurnace(vec3)
    local rPos = self:aPosToRPos(vec3)
    local hash = rPos.x .. ":" .. rPos.y .. ":" .. rPos.z
    if self.furnace[hash] ~= nil then
        self.furnace[hash] = {}
        self.furnaceNum = self.furnaceNum - 1
    end
end

function GameManor:fillFurnace(vec3, inv)
    if inv == nil then
        return
    end

    if not DbUtil:CanSavePlayerData(self, DbUtil.TAG_FURNACE) then
        return
    end

    local rPos = self:aPosToRPos(vec3)
    local hash = rPos.x .. ":" .. rPos.y .. ":" .. rPos.z
    HostApi.log("fillFurnace " .. hash)

    if self.furnace[hash] == nil then
        return
    end

    if self.furnaceFill[hash] ~= nil then
        return
    end

    inv:clearFurnace()
    -- local itemSlot = 0
    for i, v in pairs(self.furnace[hash]) do
        if v.id ~= nil and v.num ~= nil and v.id > 0 and v.num > 0 and v.index >= 0 and v.index <= 2 then
            inv:initByItem(v.index, v.id, v.num, v.meta)
            -- itemSlot = itemSlot + 1
        end
    end
    self.furnaceFill[hash] = true
end

function GameManor:updateAllFurnaceData()
    if not DbUtil:CanSavePlayerData(self, DbUtil.TAG_FURNACE) then
        return
    end

    local hashTable = {}
    for hash, info in pairs(self.furnace) do
        if self.furnaceFill[hash] == nil then
            hashTable[hash] = info
        else
            hashTable[hash] = {}
        end
    end
    self.furnace = {}

    for hash, hashInfo in pairs(hashTable) do
        local x, y, z = GameConfig:decodeHash(hash)
        local aPos = self:rPosToAPos(VectorUtil.newVector3i(x, y, z))
        local inv = EngineWorld:getWorld():getInventory(BlockID.FURNACE_IDLE, aPos)
        if inv then
            local empty = next(hashInfo)
            if empty == nil then
                local info = {}
                for i = 0, 2 do
                    local itemInfo = inv:getItemStackInfo(i)
                    if itemInfo and itemInfo.id > 0 and itemInfo.num > 0 then
                        local item = {}
                        item.id = tonumber(itemInfo.id)
                        item.num = tonumber(itemInfo.num)
                        item.meta = tonumber(itemInfo.meta)
                        item.index = i
                        table.insert(info, item)
                    end
                end
                self.furnace[hash] = info
            else
                self.furnace[hash] = hashInfo
            end
        end
    end
end

-- furnace end

-- manorinfo start

function GameManor:initManorInfoFromDB(data)
    if not data.__first then
        self.treeInfo = data.treeInfo or {}
        self.dirtInfo = data.dirtInfo or {}
        self.cropsInfo = data.cropsInfo or {}
    end
end

function GameManor:initTreeTimeByPos(vec3, bMeta)
    local hash = vec3.x .. ":" .. vec3.y .. ":" .. vec3.z
    local dataString = StringUtil.split(hash, ":")
    if dataString then
        local x = tonumber(dataString[1])
        local y = tonumber(dataString[2])
        local z = tonumber(dataString[3])

        local vec3 = VectorUtil.newVector3i(x, y, z)
        vec3 = self:rPosToAPos(vec3)
        local vec3Hash = vec3.x .. ":" .. vec3.y .. ":" .. vec3.z
        local blockMeta = bMeta
        local time = TreeSectionConfig:getTimeByBlockMeta(blockMeta)
        if GameMatch.treeTime[tostring(self.userId)] then

            if GameMatch.treeTime[tostring(self.userId)][vec3Hash] == nil then
                GameMatch.treeTime[tostring(self.userId)][vec3Hash] = LuaTimer:scheduleTimer(function(userId)
                    local player = PlayerManager:getPlayerByUserId(userId)
                    if player then
                        TreeSectionConfig:theSchematicReplaceBlock(player.rakssid, blockMeta, vec3)
                        LuaTimer:cancel(GameMatch.treeTime[tostring(player.userId)][vec3Hash])
                        GameMatch.treeTime[tostring(player.userId)][vec3Hash] = nil
                        self:removeTreeInfo(vec3)
                    end
                end, time, 1, tostring(self.userId))
            end
        else
            GameMatch.treeTime[tostring(self.userId)] = {}
            GameMatch.treeTime[tostring(self.userId)][vec3Hash] = LuaTimer:scheduleTimer(function(userId)
                local player = PlayerManager:getPlayerByUserId(userId)
                if player then
                    TreeSectionConfig:theSchematicReplaceBlock(player.rakssid, blockMeta, vec3)
                    LuaTimer:cancel(GameMatch.treeTime[tostring(player.userId)][vec3Hash])
                    GameMatch.treeTime[tostring(player.userId)][vec3Hash] = nil
                    self:removeTreeInfo(vec3)
                end
            end, time, 1, tostring(self.userId))
        end
    end
end

function GameManor:initDirtTimeByPos(vec3)
    local hash = vec3.x .. ":" .. vec3.y .. ":" .. vec3.z
    GameMatch.dirtTime[tostring(self.userId)] = {}
        local dataString = StringUtil.split(hash, ":")
    if dataString then
        local x = tonumber(dataString[1])
        local y = tonumber(dataString[2])
        local z = tonumber(dataString[3])

        local vec3 = VectorUtil.newVector3i(x, y, z)
        vec3 = self:rPosToAPos(vec3)
        local time = GameConfig.dirtTime
        if GameMatch.dirtTime[tostring(self.userId)] then
            if GameMatch.dirtTime[tostring(self.userId)][vec3] == nil then
                GameMatch.dirtTime[tostring(self.userId)][vec3] =  LuaTimer:scheduleTimer(function(userId)
                    local player = PlayerManager:getPlayerByUserId(userId)
                    if player then
                        EngineWorld:setBlock(vec3, BlockID.GRASS, 0, 0, true)
                        player:recordBlock(vec3, BlockID.GRASS, 0)
                        LuaTimer:cancel(GameMatch.dirtTime[tostring(player.userId)][vec3])
                        GameMatch.dirtTime[tostring(player.userId)][vec3] = nil
                        self:removeDirtInfo(vec3)
                    end
                end, time, 1, self.userId)
            else
                GameMatch.dirtTime[tostring(player.userId)] = {}
                GameMatch.dirtTime[tostring(self.userId)][vec3] =  LuaTimer:scheduleTimer(function(userId)
                    local player = PlayerManager:getPlayerByUserId(userId)
                    if player then
                        EngineWorld:setBlock(vec3, BlockID.GRASS, 0, 0, true)
                        player:recordBlock(vec3, BlockID.GRASS, 0)
                        LuaTimer:cancel(GameMatch.dirtTime[tostring(player.userId)][vec3])
                        GameMatch.dirtTime[tostring(player.userId)][vec3] = nil
                        self:removeDirtInfo(vec3)
                    end
                end, time, 1, self.userId)
            end
        end

    end
end

function GameManor:initCropsTime()
    for hash , value in pairs(self.cropsInfo) do
        local dataString = StringUtil.split(hash, ":")
        local data = StringUtil.split(value, ":")
        if dataString then
            local x = tonumber(dataString[1])
            local y = tonumber(dataString[2])
            local z = tonumber(dataString[3])
            local vec3 = VectorUtil.newVector3i(x, y, z)
            vec3 = self:rPosToAPos(vec3)
            local player = PlayerManager:getPlayerByUserId(self.userId)
            if player then
                if data then
                    local blockId = tonumber(data[1])
                    local state = tonumber(data[2])
                    local lastUpdateTime = tonumber(data[3])
                    EngineWorld:getWorld():setCropsBlock(self.userId, vec3, blockId, state, 0, 0, lastUpdateTime, 1)

                end
            end
        end
    end
end

function GameManor:insertTreeInfo(vec3, meta)
    local rPos = self:aPosToRPos(vec3)
    local hash = rPos.x .. ":" .. rPos.y .. ":" .. rPos.z
    if self.treeInfo[hash] == nil then
        self.treeInfo[hash] = meta
    end
end

function GameManor:removeTreeInfo(vec3)
    local rPos = self:aPosToRPos(vec3)
    local hash = rPos.x .. ":" .. rPos.y .. ":" .. rPos.z
    if self.treeInfo[hash] ~= nil then
        self.treeInfo[hash] = nil
    end
end

function GameManor:insertDirtInfo(vec3, blockId)
    local rPos = self:aPosToRPos(vec3)
    local hash = rPos.x .. ":" .. rPos.y .. ":" .. rPos.z
    if self.dirtInfo[hash] == nil then
        self.dirtInfo[hash] = blockId
    end
end

function GameManor:removeDirtInfo(vec3)
    local rPos = self:aPosToRPos(vec3)
    local hash = rPos.x .. ":" .. rPos.y .. ":" .. rPos.z
    if self.dirtInfo[hash] ~= nil then
        self.dirtInfo[hash] = nil
    end
end

function GameManor:insertCropsInfo(vec3, blockId, blockMeta, lastUpdateTime)
    local rPos = self:aPosToRPos(vec3)
    local hash = rPos.x .. ":" .. rPos.y .. ":" .. rPos.z
    local value = blockId .. ":" .. blockMeta.. ":" .. lastUpdateTime

    self.cropsInfo[hash] = value
end

function GameManor:removeCropsInfo(vec3)
    local rPos = self:aPosToRPos(vec3)
    local hash = rPos.x .. ":" .. rPos.y .. ":" .. rPos.z
    if self.cropsInfo[hash] ~= nil then
        self.cropsInfo[hash] = nil
    end
end

-- manorinfo end

