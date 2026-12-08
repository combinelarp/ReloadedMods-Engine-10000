---
--- Created by Jimmy.
--- DateTime: 2018/1/25 0025 10:20
---
require "base.util.class"
require "data.GameManor"
require "base.data.BasePlayer"
require "data.TaskController"
require "config.IslandAreaConfig"
require "config.ProductConfig"
require "Match"

GamePlayer = class("GamePlayer", BasePlayer)

function GamePlayer:init()
    self:initStaticAttr(0)
    self.manorIndex = 0
    self.curXChunkIndex = 0
    self.curYChunkIndex = 0
    self.curZChunkIndex = 0
    self.lastXChunkIndex = 0
    self.lastYChunkIndex = 0
    self.lastZChunkIndex = 0
    self.posOriginX = 0
    self.posOriginY = 0
    self.posOriginZ = 0
    self.mainline_tasks = {}
	self.progressesLevel = 0
	
    self.dare_tasks = {}
    self.money = 0
	self.respawnPos = nil
	self.isHome = true
	self.target_user_id = 0
	self.oldExp = 0
	self.dareIsUnLock = false

	local manorIndex = 0
    local targetUserId = GameMatch:getTargetByUid(self.userId)
    if targetUserId ~= nil then
        local targetManorInfo = GameMatch:getUserManorInfo(targetUserId)
        if targetManorInfo ~= nil then
            manorIndex = targetManorInfo.manorIndex
            local pos = GameConfig:getInitPosByManorIndex(targetManorInfo.manorIndex)
            if pos then
                if GameMatch:isMaster(self.userId) then
                	self.respawnPos = self:aPosToRPos(pos)
                	HostApi.log("respawnPos aPos  " .. tostring(self.userId) .. " " .. pos.x .. " " .. pos.y .. " " .. pos.z )                	
                	HostApi.log("respawnPos rPos  " .. tostring(self.userId) .. " " .. self.respawnPos.x .. " " .. self.respawnPos.y .. " " .. self.respawnPos.z )
                end
                self:setRespawnPos(pos)
                self.manorIndex = targetManorInfo.manorIndex
                self.target_user_id = targetUserId
                HostApi.sendCanUseItemBucket(self.rakssid, GameMatch:isMaster(self.userId))
                DbUtil:getPlayerData(targetUserId, DbUtil.TAG_MANOR)
            end
        end
    end
    self.isLife = true
    self.maxHp = GameConfig.initHP 
    self.hp = self.maxHp
    self:changeMaxHealth(self.maxHp)
    self:setFoodLevel(20)
    self.foodLevel = 20
    self.isMaxFood = false
    self.backHomeTime = os.time() - GameConfig.homeCD 
    self.backMiningAreaTime = os.time() - GameConfig.miningAreaCD 
    self.backProductTime = os.time() - GameConfig.productCD 
    self.invinciblyTime = os.time()
    self.inventory = {}
    self.inHandItemId = 0
    self.score = 0
    self.exp = 0
    self.level = 1
	self.area = "20*20*20"
    self:initChunkIndex()
    self.taskController = TaskController.new(self)
	self.books = {}
	self.off_lineTime = 0
	self.products = {}
    self.chest = {}
    self.chestIsFill = {}
    self.boxNum = 0
	self.isInitBox = false
	
	self.maxDareTimes = tonumber(GameConfig.buyDaretask.initCount) or 0
	self.curDareTimes = 0
	self.nextTaskTime = os.time() + tonumber(GameConfig.refreshDareTask.nextTime)
	self.LastLoginDate = ""

	self.free_refresh_times = 0
	self.privilege = {}
    self.other_unlockTime = 0
	self.isSky = false
	self.cur_pri_item = {}
end


function GamePlayer:initDataFromDB(data)
	if not data.__first then
        if data.respawnPos ~= nil and data.respawnPos.x and data.respawnPos.y and data.respawnPos.z then
        	-- HostApi.log("initDataFromDB respawnPos " .. data.respawnPos.x .. " " .. data.respawnPos.y .. " " .. data.respawnPos.z)
			self.respawnPos = VectorUtil.newVector3(data.respawnPos.x, data.respawnPos.y, data.respawnPos.z)

			HostApi.log("respawnPos GamePlayer  " .. tostring(self.userId) .. " " .. self.respawnPos.x .. " " .. self.respawnPos.y .. " " .. self.respawnPos.z )
			if GameMatch:isMaster(self.userId) then
				if self.entityPlayerMP then
					local aPos_v3i = self:rPosToAPos(self.respawnPos)
					local aPos = VectorUtil.newVector3(aPos_v3i.x + 0.5, aPos_v3i.y, aPos_v3i.z + 0.5)			        self.entityPlayerMP:setPositionAndUpdate(aPos.x, aPos.y, aPos.z)
			        self:setRespawnPos(aPos)
			    end
			end  	
        end
        self.oldExp = data.oldExp or 0
	end
	
end

function GamePlayer:initShareDataFromDB(data)
    if not data.__first then
    	self.hp = data.hp or self.maxHp
    	self:setHealth(self.hp)
    	self.foodLevel = data.foodLevel or 20
    	self:setFoodLevel(self.foodLevel )
        self.inventory = data.inventory or {}
        self:fillInvetoryBySlot(self.inventory)
		self.money = data.money or 0
		self.score = data.score or 0
        self.exp = data.exp or 0
        self.level = data.level or 1
		self.area = data.area or "20*20*20"
		self.books = data.books or {}
		self.off_lineTime = data.off_lineTime or 0
		self.products = data.products or {}
		self.privilege = data.privilege or {}
        self.other_unlockTime = data.other_unlockTime or 0
        self.backMiningAreaTime = data.backMiningAreaTime 
    	self.backProductTime = data.backProductTime 
    	self.isSky = data.isSky or false
    else
    	HostApi.log("initShareDataFromDB the data.__first is true ")
	end

	if self.isSky then
		HostApi.setCustomSkyOn(self.rakssid, true, true)
	else
		HostApi.setCustomSkyOn(self.rakssid, true, false)
	end
	
	self:syncListInfo()
	self:setCurrency(self.money)
	PrivilegeConfig:setplayerPrivilege(self)
end

function GamePlayer:initMainLineDataFromDB(data)
    HostApi.log("initMainLineDataFromDB")
	if not data.__first then
		self.progressesLevel = data.progressesLevel or 0
		self.mainline_tasks = data.mainline_tasks or {}
		self.dare_tasks = data.dare_tasks or {}
		self.maxDareTimes = data.maxDareTimes or 0
		self.curDareTimes = data.curDareTimes or 0
		self.nextTaskTime = data.nextTaskTime or 0
		self.LastLoginDate = data.LastLoginDate or ""
		self.free_refresh_times = data.free_refresh_times or 0
		self.dareIsUnLock = data.dareIsUnLock or false
	end
	self:IsTodayFirstLogin()
	self:sendDareTaskInfo()
end

function GamePlayer:IsTodayFirstLogin()
    local data = DateUtil.getDate()
	if data ~= self.LastLoginDate then
		self.LastLoginDate = data
		self:initDareTaskInfo()
    end
end

function GamePlayer:initDareTaskInfo()
	self.maxDareTimes = tonumber(GameConfig.buyDaretask.initCount) or 0
	self.curDareTimes = self.maxDareTimes
end

function GamePlayer:setInventory()
	if not DbUtil:CanSavePlayerData(self, DbUtil.TAG_SHAREDATA) then
        return
    end

    self.inventory = InventoryUtil:getPlayerInventoryInfo(self, true)
    local hotBar = {}
    local invPlayer = self:getInventory()
    if self.inventory and  self.inventory.item then
        for k, stack in pairs(self.inventory.item) do
            if invPlayer then
                self.inventory.item[k].hotBarIndex = 1000
                for i = 0, 8 do
                    local data = invPlayer:getHotBarInventory(i)
                    if data and hotBar[i] == nil and data.id == stack.id  and data.num == stack.num and data.meta == stack.meta then
                        hotBar[i] = true
                        self.inventory.item[k].hotBarIndex = i
                        break
                    end
                end
            end
        end
    end 

    table.sort(self.inventory.item, function (a, b)
        if a.hotBarIndex ~= b.hotBarIndex then
            return a.hotBarIndex < b.hotBarIndex
        end
    end)
end

function GamePlayer:fillInvetoryBySlot(inventory)
	if not DbUtil:CanSavePlayerData(self, DbUtil.TAG_SHAREDATA) then
        return
    end

    self:clearInv()
    if inventory == nil then
        return
    end
    local armors = inventory.armor
    if armors then
	    for i, armor in pairs(armors) do
	        if armor.id > 0 and armor.id < 10000 then
	        	if self.entityPlayerMP then
	            	self.entityPlayerMP:replaceArmorItemWithEnchant(armor.id, 1, armor.meta, {})
	            end
	        end
	    end
	end
    
    local guns = inventory.gun
    if guns then
        for i, gun in pairs(guns) do
            if gun.id > 0 then
                self:addGunItem(gun.id, gun.num, gun.meta, gun.bullets)
            end
        end
    end

    local items = inventory.item
    if items then
	    for i, item in pairs(items) do
	        if item.id > 0 and item.id < 10000 then
	            self:addItem(item.id, item.num, item.meta)
	        end
	    end
	end

end

function GamePlayer:teleInitPos()
	if not GameMatch:isMaster(self.userId) then
        local targetUserId = GameMatch:getTargetByUid(self.userId)
	    if targetUserId ~= nil then
	        local targetManorInfo = GameMatch:getUserManorInfo(targetUserId)
	        if targetManorInfo ~= nil then

	            local pos = GameConfig:getInitPosByManorIndex(targetManorInfo.manorIndex)
	            if pos then
	            	if self.entityPlayerMP then
				        self.entityPlayerMP:setPositionAndUpdate(pos.x, pos.y, pos.z)
				    end
				    self:setRespawnPos(pos)
	            	HostApi.log("teleInitPos " .. pos.x .. " " .. pos.y .. " " .. pos.z)
	            end
	        end
	    end
    else
    	self:backHome()
    end
end

function GamePlayer:teleHomeWithYaw()
	if self.respawnPos then
		local aPos_v3i = self:rPosToAPos(self.respawnPos)
		local aPos = VectorUtil.newVector3(aPos_v3i.x + 0.5, aPos_v3i.y, aPos_v3i.z + 0.5)
		HostApi.log("teleHomeWithYaw ： aPos is : " .. aPos.x .. " " .. aPos.y .. " " .. aPos.z .. " " .. self.manorIndex)
	    if self.entityPlayerMP then
	        self.entityPlayerMP:setPositionAndUpdate(aPos.x, aPos.y, aPos.z)
	        GameMatch:initCallOnTarget(self.userId, self.userId)
	        HostApi.sendCanUseItemBucket(self.rakssid, GameMatch:isMaster(self.userId))
	        self:setRespawnPos(aPos)

	        local targetUserId = GameMatch:getTargetByUid(self.userId)
		    if targetUserId ~= nil then
		        local targetManorInfo = GameMatch:getUserManorInfo(targetUserId)
		        if targetManorInfo ~= nil then
		        	self.manorIndex = targetManorInfo.manorIndex
		        end
		    end
	    end
	end
end

function GamePlayer:aPosToRPos(vec3)

	local manorInfo = GameMatch:getUserManorInfo(self.userId)
    if manorInfo then
    	return manorInfo:aPosToRPos(vec3)
    end

    HostApi.log("error GamePlayer:aPosToRPos " .. vec3.x .. " ")
    return vec3
end

function GamePlayer:rPosToAPos(vec3)
	local manorInfo = GameMatch:getUserManorInfo(self.userId)
    if manorInfo then
    	return manorInfo:rPosToAPos(vec3)
    end
end

function GamePlayer:backHome()
    local aPos =  self:rPosToAPos(self.respawnPos)
    local resPos = VectorUtil.newVector3i(math.floor(aPos.x), math.floor(aPos.y), math.floor(aPos.z))
    local resBlockId = EngineWorld:getBlockId(resPos)
    local resPos1 = VectorUtil.newVector3i(math.floor(aPos.x), math.floor(aPos.y + 1), math.floor(aPos.z))
    local resBlockId1 = EngineWorld:getBlockId(resPos1) 
    if resBlockId1 ~= BlockID.AIR then
         self:moveHome(resPos1, true)
    elseif resBlockId ~= BlockID.AIR then
         self:moveHome(resPos, true)
    end
    local newPos = self:rPosToAPos(self.respawnPos)
    local underBlockPos = VectorUtil.newVector3i(math.floor(newPos.x), math.floor(newPos.y - 1), math.floor(newPos.z))
    local blockId = EngineWorld:getBlockId(underBlockPos)
    if blockId == BlockID.LAVA_MOVING or blockId == BlockID.LAVA_STILL or blockId == BlockID.WATER_MOVING or blockId == BlockID.WATER_STILL then
        self:moveHome(underBlockPos, false)
    end
    self:teleHomeWithYaw()
end

function GamePlayer:moveHome(vec3, isBlock)
	if not DbUtil:CanSavePlayerData(self, DbUtil.TAG_PLAYER) then
        return
    end
    local aPos = self:rPosToAPos(self.respawnPos)
	local pos1 = VectorUtil.toVector3i(vec3)
	local pos2 = VectorUtil.newVector3i(math.floor(aPos.x), math.floor(aPos.y), math.floor(aPos.z))
	local pos3 = VectorUtil.newVector3i(math.floor(aPos.x), math.floor(aPos.y - 1), math.floor(aPos.z))
	local pos4 = VectorUtil.newVector3i(math.floor(aPos.x), math.floor(aPos.y + 1), math.floor(aPos.z))
	local basePos = VectorUtil.newVector3i(0,0,0)
   	if isBlock then
   		if VectorUtil.equal(pos1, pos2) or VectorUtil.equal(pos1, pos4) then
	        basePos = pos1
	        HostApi.log("Home has been occupied ")
 		else
			return
	    end
	else
	    if VectorUtil.equal(pos1, pos3) then
        	basePos = GameConfig:getOriginPosByManorIndex(self.manorIndex)
        	HostApi.log("Home has been destroyed and manorIndex is : "..self.manorIndex)
            HostApi.log("OriginPos is : " .. tostring(self.userId) .. " " .. basePos.x .. " " .. basePos.y .. " " .. basePos.z)
		else
			return
    	end
    end
	local posY = basePos.y
    local bodyPos_1 = VectorUtil.newVector3i(basePos.x, posY + 1, basePos.z)
    local bodyPos_2 = VectorUtil.newVector3i(basePos.x, posY + 2, basePos.z)
    local blockId_1 = EngineWorld:getBlockId(bodyPos_1)
    local blockId_2 = EngineWorld:getBlockId(bodyPos_2)
    print("original  blockId_1 : " .. blockId_1.. "  blockId_2 : " .. blockId_2)
    local is_airWall = false
    local posY_upperLimit = GameConfig.airWall_MaxY - 2--252--basePos.y + math.ceil(GameConfig.manorMax)
    --正常情况用不到（万一复活点腿部被空气墙占用）
    if blockId_1 == 916 then 
    	posY_upperLimit = bodyPos_1.y
    	bodyPos_2 = VectorUtil.newVector3i(blockId_1.x, blockId_1 - 1, blockId_1.z)
    	bodyPos_1 = VectorUtil.newVector3i(blockId_1.x, blockId_1 - 2, blockId_1.z)
    	EngineWorld:setBlockToAir(bodyPos_1)
    	EngineWorld:setBlockToAir(bodyPos_2)
    	is_airWall = true
    end
    --while ((blockId == BlockID.AIR or pos1.y == blockPos.y or blockId == 916) and posY_upperLimit > basePos.y) do
   	local x = 0
    while is_airWall == false and (blockId_1 ~= BlockID.AIR or blockId_2 ~= BlockID.AIR) and posY <= posY_upperLimit do
        posY = posY + 1
	    bodyPos_1 = VectorUtil.newVector3i(basePos.x, posY + 1, basePos.z)
	  	bodyPos_2 = VectorUtil.newVector3i(basePos.x, posY + 2, basePos.z)
	    blockId_1 = EngineWorld:getBlockId(bodyPos_1)
	    blockId_2 = EngineWorld:getBlockId(bodyPos_2)
        if not isBlock then
        	if VectorUtil.equal(pos1, bodyPos_1) then
        		blockId_1 = BlockID.AIR
        	end
        	if VectorUtil.equal(pos1, bodyPos_2) then
        		blockId_2 = BlockID.AIR
        	end
        end
        x = x + 1
        print("while times : "..x)
        HostApi.log("blockId_1 ~= BlockID.AIR " .. bodyPos_1.x.. " " .. bodyPos_1.y .. " " .. bodyPos_1.z.. " id : " .. blockId_1)
        --正常情况用不到（万一复活点头部被空气墙占用）
	    if blockId_2 == 916 then
	    	posY_upperLimit = bodyPos_2.y
	    	print("cahnge the posY_upperLimit is : "..posY_upperLimit)
	    	bodyPos_2 = bodyPos_1
	    	bodyPos_1 = VectorUtil.newVector3i(blockId_1.x, blockId_1 - 1, blockId_1.z)
	    	EngineWorld:setBlockToAir(bodyPos_1)
	    	EngineWorld:setBlockToAir(bodyPos_2)
	    	break
	    end
    end
   	HostApi.log("blockId_2 ~= BlockID.AIR " .. bodyPos_2.x.. " " .. bodyPos_2.y .. " " .. bodyPos_2.z.. " id : " .. blockId_2)
	self.respawnPos = self:aPosToRPos(VectorUtil.newVector3(bodyPos_1.x + 0.5, bodyPos_1.y, bodyPos_1.z + 0.5)) 
    HostApi.log("respawnPos moveHome  " .. tostring(self.userId) .. " " .. bodyPos_1.x + 0.5 .. " " .. bodyPos_1.y .. " " .. bodyPos_1.z + 0.5)
end

function GamePlayer:addExp(exp)
    self.exp = self.exp + exp
    if self.exp < 0 then
        self.exp = 0
    end
	self.level = IslandLevelConfig:getLevelByExp(self.exp)
	if self.level >= 2  and self.dareIsUnLock == false then
		self.dareIsUnLock = true
		self.taskController:randomDareTask()
		self.taskController:sendMainAndDareTaskToClient()
	end
	GameAnalytics:design(self.userId, 0, {"g1048explevel", self.level})
	self:syncListInfo()
end

function GamePlayer:initChunkIndex()
	local target_pos = GameConfig:getInitPosByManorIndex(self.manorIndex)
	local origin_pos = GameConfig:getOriginPosByManorIndex(self.manorIndex)
	if origin_pos and target_pos then
		self.posOriginX = origin_pos.x - GameConfig.manorMax / 2
		self.posOriginY = origin_pos.y - GameConfig.manorMax / 2
		self.posOriginZ = origin_pos.z - GameConfig.manorMax / 2

		self.curXChunkIndex = math.floor((target_pos.x - self.posOriginX) / GameConfig.manorChunk)
		self.curYChunkIndex = math.floor((target_pos.y - self.posOriginY) / GameConfig.manorChunk)
		self.curZChunkIndex = math.floor((target_pos.z - self.posOriginZ) / GameConfig.manorChunk)

		local subKey = DbUtil.TAG_BLOCK_PRE .. "_" .. self.curXChunkIndex .. "_" .. self.curYChunkIndex .. "_" .. self.curZChunkIndex

		HostApi.log("initChunkIndex " .. tostring(self.target_user_id))
		HostApi.log("initChunkIndex " .. subKey)
		-- DbUtil:getPlayerData(self.userId, subKey)
		if self.target_user_id ~= 0 then
			DbUtil:getPlayerData(self.target_user_id, subKey)
		end
	end
end

function GamePlayer:checkBlockInArea(vec3)
	local Vector3i = GameConfig:getOriginPosByManorIndex(self.manorIndex)
	--print("Vector3i"  .. self.manorIndex .. " ".. Vector3i.x .. " " .. Vector3i.y .. " " .. Vector3i.z)
	local radius = IslandAreaConfig:getRadiusByArea(self.area)
	return vec3.x >= Vector3i.x - radius and vec3.x <= Vector3i.x + (radius - 1)
			and vec3.y >= Vector3i.y - radius and vec3.y <= Vector3i.y + (radius - 1)
			and vec3.z >= Vector3i.z - radius and vec3.z <= Vector3i.z + (radius - 1)
end

function GamePlayer:recordBlock(vec3, blockId, blockMeta)
	local targetManorInfo = GameMatch:getUserManorInfo(self.userId)
    if targetManorInfo ~= nil then
        targetManorInfo:recordBlock(vec3, blockId, blockMeta)
    end
end


function GamePlayer:generateSubKey(hash, value)
	local posX, posY, posZ = GameConfig:decodeHash(hash)
	local blockId, blockMeta = GameConfig:decodeValue(value)

	-- local curXChunkIndex = math.floor((posX - self.posOriginX) / GameConfig.manorChunk)
	-- local curYChunkIndex = math.floor((posY - self.posOriginY) / GameConfig.manorChunk)
	-- local curZChunkIndex = math.floor((posZ - self.posOriginZ) / GameConfig.manorChunk)
	local curXChunkIndex = math.floor(posX / GameConfig.manorChunk)
	local curYChunkIndex = math.floor(posY / GameConfig.manorChunk)
	local curZChunkIndex = math.floor(posZ / GameConfig.manorChunk)
	-- HostApi.log("generateSubKey posX: " .. posX .. " posY: " .. posY .. " posZ: " .. posZ .. " blockId: "
	 	-- .. blockId .. " blockMeta: " .. blockMeta .. " curXChunkIndex: " .. curXChunkIndex .. " curYChunkIndex: "
	 	-- .. curYChunkIndex .. " curZChunkIndex: " .. curZChunkIndex .. " manorIndex: " .. self.manorIndex)

	return DbUtil.TAG_BLOCK_PRE .. "_" .. curXChunkIndex .. "_" .. curYChunkIndex .. "_" .. curZChunkIndex
end

function GamePlayer:checkNewKey(key, subKey)
	if self.manorBlock and self.manorBlock[key] ~= nil then
		local data = {}
		DBManager:addCache(self.userId, subKey, data)
		return true
	end
	return false
end

function GamePlayer:onMove(x, y, z)
	local playerPos = VectorUtil.newVector3i(math.floor(self:getPosition().x), math.floor(self:getPosition().y), math.floor(self:getPosition().z))
	self.curXChunkIndex = math.floor((playerPos.x - self.posOriginX) / GameConfig.manorChunk)
	self.curYChunkIndex = math.floor((playerPos.y - self.posOriginY) / GameConfig.manorChunk)
	self.curZChunkIndex = math.floor((playerPos.z - self.posOriginZ) / GameConfig.manorChunk)
	if self.curXChunkIndex ~= self.lastXChunkIndex
		or self.curYChunkIndex ~= self.lastYChunkIndex
		or self.curZChunkIndex ~= self.lastZChunkIndex then
		self:checkNeedLoadData()
	end
	self.lastXChunkIndex = self.curXChunkIndex
	self.lastYChunkIndex = self.curYChunkIndex
	self.lastZChunkIndex = self.curZChunkIndex
end

function GamePlayer:checkNeedLoadData()
	local manorNear = GameConfig.manorNear
	local x_down = GameConfig:checkChunk(self.curXChunkIndex - manorNear)
	local x_up = GameConfig:checkChunk(self.curXChunkIndex + manorNear)
	local y_down = GameConfig:checkChunk(self.curYChunkIndex - manorNear)
	local y_up = GameConfig:checkChunk(self.curYChunkIndex + manorNear)
	local z_down = GameConfig:checkChunk(self.curZChunkIndex - manorNear)
	local z_up = GameConfig:checkChunk(self.curZChunkIndex + manorNear)

	for x = x_down, x_up do
		for y = y_down, y_up do
			for z = z_down, z_up do
				local subKey = DbUtil.TAG_BLOCK_PRE .. "_" .. x .. "_" .. y .. "_" .. z
				if not DbUtil:CanSavePlayerData(self, subKey) then
					-- HostApi.log("checkNeedLoadData " .. tostring(self.target_user_id))
					-- HostApi.log("checkNeedLoadData " .. subKey)
					if self.target_user_id ~= 0 then
						DbUtil:getPlayerData(self.target_user_id, subKey)
					end
				end
			end
		end
	end
end

function GamePlayer:getExtendArea()
	local prices = IslandAreaConfig:getPriceByArea(self.area)
	if (self:checkIsHAvePri(PrivilegeConfig.priType.extend_area_half)) then
		prices = prices / 2
	end
	local number = IslandAreaConfig:getIdByArea(self.area)
	if number < 5 then
		self:subCurrency(prices)
		self.area = IslandAreaConfig:getAreaById(number + 1)
		
		self.taskController:unLockMainlineTask()
		self.taskController:packingProgressData(self, Define.TaskType.expand_islands, GameMatch.gameType)
		MsgSender.sendCenterTipsToTarget(self.rakssid, 1, Messages:msgExtendAreaTip())
	end
	GameAnalytics:design(self.userId, 0, {"g1048area", self.area})
	self:syncListInfo()
	return self.area
end

function GamePlayer:checkExtendArea()
	local tips = IslandAreaConfig:getTipByArea(self.area)
	local prices = IslandAreaConfig:getPriceByArea(self.area)
	if (self:checkIsHAvePri(PrivilegeConfig.priType.extend_area_half)) then
		prices = prices / 2
	end
	if IslandAreaConfig:getIdByArea(self.area) == 5 then
		HostApi.sendCustomTip(self.rakssid, tips, "BuyExArea".. "#" .. tostring(self.rakssid))
	else
		HostApi.showConsumeCoinTip(self.rakssid, tips, 3, prices, "BuyExArea".. "#" .. tostring(self.rakssid))
	end
end

function GamePlayer:getListInfo()
	local lv = self.level or 1
	local cur_exp = self.exp or 0
	local max_exp, is_max = IslandLevelConfig:getMaxExp(self.level)
	local area = self.area or "20*20*20"
	local sortType =  AppShopConfig:getSortTypeByScore(self.exp)
	local island_lv = IslandAreaConfig:getIdByArea(self.area)
	return lv, cur_exp, max_exp, island_lv, area, is_max, sortType
end

function GamePlayer:syncListInfo()
	local lv, cur_exp, max_exp, island_lv, area, is_max, sortType = self:getListInfo()
	HostApi.sendShowSkyBlockInfo(self.rakssid, lv, cur_exp, max_exp, island_lv, area, is_max, sortType)
	self:sendSkyBlockShopInfo()
end

function GamePlayer:sendSkyBlockShopInfo()
	local data = {}
	data.priData = self:getpriData()
	data.npcData = self:getnpcData()
	data.priItemData = self:getPriItemData()
	local sortType =  AppShopConfig:getSortTypeByScore(self.exp)
	
	PrivilegeConfig:checkSpePri(self)
	HostApi.sendSkyBlockShopInfo(self.rakssid, sortType, self.level, json.encode(data))
end

function GamePlayer:getPriItemData()
	local priItemData = {}
	for k, v in pairs(self.cur_pri_item) do
		local data = {}
		data.id = v.Id
		data.priType = v.PriType
		data.detail = v.Detail
		data.have = v.Forever
		if v.Time >= os.time() then
			data.have = true
		end

		table.insert(priItemData, data)
	end
	return priItemData
end

function GamePlayer:getpriData()
	local priData = {}
	for k, v in pairs(self.privilege) do
		local data ={}
		data = {
			id = v.id,
			itemId = v.itemId,
			forever = v.forever,
			time = v.time,
		}
		table.insert(priData, data)
	end

	for k, v in pairs(priData) do
		v.time = v.time - os.time()
		if v.time < 0 then
			v.time = 0
		end
	end
	return  priData
end

function GamePlayer:getnpcData()
	local npcdata = {}
	for k, v in pairs(self.products) do
		local data ={}
		data = {
			id = v.ShopId,
			itemId = v.Id,
			forever = v.Time == -1 and true or false,
			time = v.EndTime
		}
		table.insert(npcdata, data)
	end

	for k, v in pairs(npcdata) do
		v.time = v.time - os.time()
		if v.time < 0 then
			v.time = 0
		end
	end
	return npcdata
end

function GamePlayer:checkBookInfo(itemId)
	for i, v in pairs(self.books) do
		if v == itemId then
			return
		end
	end
	table.insert(self.books, itemId)
	for i, v in pairs(self.books) do
		if i == GameConfig.maxBook then
			-- HostApi.setCustomSkyOn(self.rakssid, true)
			-- self.isSky = true
			HostApi.log("the star has come on !!!")
		end
	end
end

function GamePlayer:refreshDareTask()
	HostApi.log("refreshDareTask")
	local lackNum = tonumber(GameConfig.refreshDareTask.coinNum) or 0
	if self:getDiamond() >= lackNum then
		self:consumeDiamonds(1000, lackNum, Define.dareTaskTip.Refresh.. "#" .. tostring(self.rakssid))
	end
end

function GamePlayer:refreshDareTaskSuccess()
	HostApi.log("refreshDareTaskSuccess")
	self.taskController:ResetDareTask()
	self.taskController:sendDareTaskToClient()
	self:sendDareTaskInfo()
end

function GamePlayer:addDareTaskTimes()
	HostApi.log("addDareTaskTimes")
	local lackNum = tonumber(GameConfig.buyDaretask.coinNum) or 0
	if self:getDiamond() >= lackNum then
		self:consumeDiamonds(1001, lackNum, Define.dareTaskTip.AddTimes.. "#" .. tostring(self.rakssid))
	end
end

function GamePlayer:addDareTaskTimesSuccess()
	HostApi.log("addDareTaskTimesSuccess")
	self.curDareTimes = self.curDareTimes + 1
	self:sendDareTaskInfo()
end

function GamePlayer:checkTaskTimes()
	return self.curDareTimes > 0
end

function GamePlayer:checkTaskTimesIsFull()
	return self.curDareTimes >= self.maxDareTimes
end

function GamePlayer:onTick()
	if self.nextTaskTime - os.time() <= 0 and DbUtil:CanSavePlayerData(self, DbUtil.TAG_MIAN_LINE) then
		if self.free_refresh_times < 0 then
			self.free_refresh_times = 0
		end

		if self.free_refresh_times < GameConfig.refreshDareTask.freeTimes then
			self.free_refresh_times = self.free_refresh_times + 1
		end
		
		self.nextTaskTime = os.time() + tonumber(GameConfig.refreshDareTask.nextTime)
		self:sendDareTaskInfo()
	end
end
function GamePlayer:sendDareTaskInfo()
	local data = { }
	local addcfg = GameConfig.buyDaretask
	local reCfg =  GameConfig.refreshDareTask
	data.curTimes = self.curDareTimes
	data.maxTimes = self.maxDareTimes
	data.addCoinId = addcfg.coinId
	data.addCoinNum = addcfg.coinNum
	data.refreshCoinId = reCfg.coinId
	data.refreshCoinNum = reCfg.coinNum
	data.curFreeTimes = self.free_refresh_times
	data.maxFreeTimes = reCfg.freeTimes
	data.nextTime = self.nextTaskTime - os.time()
	HostApi.sendSkyBlockDareTaskInfo(self.rakssid, json.encode(data))
end

function GamePlayer:insertProductsInfo(Id, shopId, num)
    self.other_unlockTime = os.time()
    for i, v in pairs(self.products) do
        if v.Id == Id then
            --v.Time = ProductConfig:getTimeByNpcLevel(v.Id, v.level)
            local buyTime = ProductConfig:getTimeByNpcLevel(v.Id, v.level) * num
            v.Time = v.Time + buyTime

            if v.EndTime < os.time() then
				v.EndTime = os.time()
			end

			v.EndTime = v.EndTime + buyTime
            return
        end
    end
    --local Time = ProductConfig:getTimeByNpcLevel(Id, 1)
    local Time = ProductConfig:getTimeByNpcLevel(Id, 1) * num
    table.insert(self.products, {
        Id = tonumber(Id),
        ShopId = tonumber(shopId),
        level = 1,
        Time = tonumber(Time),
        First = false,
        EndTime = os.time() + Time,
        pre_product_list = {},
        had_product_list = {}
    })
	
	local level = 0
	for i, v in pairs(self.products) do
		level = level + v.level
	end
    self.taskController:packingProgressData(self, Define.TaskType.products_level, GameMatch.gameType, 0, level, 0)
end

function GamePlayer:setForeverRank(id, curRank, curScore)
    local npc = RankConfig:getRankNpc(id)
	if npc then
		local data = {
			rank = tonumber(curRank),
			name = tostring(self.name),
			userId = tonumber(tostring(self.userId)),
			score = tonumber(curScore)

		}
		npc:sendRankData(self, data)
    end
end


function GamePlayer:checkIsHAvePri(priId)
	for k, pri in pairs(self.cur_pri_item) do
		if priId == pri.PriType then
			if pri.Forever then
				return true
			elseif pri.Time >= os.time() then
				return true
			else
				return false
			end
		end
	end
	
	return false
end

return GamePlayer

--endregion
