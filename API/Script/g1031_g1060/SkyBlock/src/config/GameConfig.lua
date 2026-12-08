---
--- Created by Jimmy.
--- DateTime: 2018/1/25 0025 10:16
---

require "base.util.tinyyaml"
require "base.util.VectorUtil"
require "base.util.CsvUtil"
require "config.TreeSectionConfig"
require "config.BlockSettingConfig"
require "config.ToolDurableConfig"
require "config.IslandLevelConfig"
require "config.IslandAreaConfig"
require "config.TaskConfig"
require "config.RewardConfig"
require "config.BoneMealConfig"
require "config.CropsConfig"
require "config.SkillConfig"
require "config.SkyConfig"
require "config.Define"
require "config.AppShopConfig"
require "config.SellItemConfig"
require "config.ProductConfig"
require "config.RankConfig"
require "config.PrivilegeConfig"
require "config.GunConfig"

GameConfig = {}
GameConfig.RootPath = ""

function GameConfig:init(config)

    self.initHP = tonumber(config.initHP or 20)
    self.hungerValue = tonumber(config.hungerSubHP[1] or 1)
    self.hungerInterval = tonumber(config.hungerSubHP[2] or 2)
    self.maxFoodAddHp = config.maxFoodAddHp
    self.deathLineY = tonumber(config.deathLineY or 2) 
    self.dirtTime = tonumber(config.dirtTime or 20)
    self.maxBook = tonumber(config.maxBook or 8)
    self.lavaFireTime = tonumber(config.lavaFireTime or 4)
    self.manorMax = tonumber(config.manorMax) or 100
    self.manorChunk = tonumber(config.manorChunk) or 20
    self.manorStart = config.manorStart
    self.manorNear = tonumber(config.manorNear) or 3
    self.manorHandleBlockMax = tonumber(config.manorHandleBlockMax) or 2000
    self.boxLimit = tonumber(config.boxLimit)
    self.boxInit = config.boxInit
    self.furnaceTime = tonumber(config.furnaceTime)
    self.furnaceLimit = tonumber(config.furnaceLimit)
    self.refreshDareTask = config.refreshDareTask[1]
    self.buyDaretask = config.buyDaretask[1]
    self.initSchemetic = tostring(config.initSchemetic)
    self.initSchematicOffset = tonumber(config.initSchematicOffset)
    self.homeCD = tonumber(config.homeCD or 5)
    self.miningAreaCD = tonumber(config.miningAreaCD or 5)
    self.productCD = tonumber(config.productCD or 5)
    self.invinciblyCD = tonumber(config.invinciblyCD or 5)
    self.moonName = tostring(config.moonName) or "moon_phases.png"
    self.sunName = tostring(config.sunName) or "sun.png"
    self.ranks = config.ranks
    self.OtherSchmetic = config.OtherSchmetic
    self.airWall_MaxY = tonumber(config.airWall_MaxY or 254)
    self.monetaryUnit = tonumber(config.monetaryUnit or 200)
    
    RankConfig:init(self.ranks)
    IslandAreaConfig:init(FileUtil.getConfigFromCsv("IslandAreaConfig.csv"))
    IslandLevelConfig:init(FileUtil.getConfigFromCsv("IslandLevelConfig.csv"))
    TreeSectionConfig:init(FileUtil.getConfigFromCsv("TreeSectionConfig.csv"))
    BoneMealConfig:init(FileUtil.getConfigFromCsv("BoneMealConfig.csv"))
    CropsConfig:init(FileUtil.getConfigFromCsv("CropsConfig.csv"))
    SkillConfig:init(FileUtil.getConfigFromCsv("SkillConfig.csv"))
    SkyConfig:init(FileUtil.getConfigFromCsv("SkySetting.csv"))
    ProductConfig:init(FileUtil.getConfigFromCsv("ProductConfig.csv"))
    SellItemConfig:init(FileUtil.getConfigFromCsv("setting/SellItem.csv", 3))
    BlockSettingConfig:initConfig(FileUtil.getConfigFromCsv("setting/BlockSetting.csv", 3))
    ToolDurableConfig:initConfig(FileUtil.getConfigFromCsv("ToolDurable.csv"))
    TaskConfig:initConfig(FileUtil.getConfigFromCsv("setting/SkyBlockTaskSetting.csv", 3))
    TaskConfig:initPossibleConfig(FileUtil.getConfigFromCsv("TaskPossible.csv", 3))

    RewardConfig:initConfig(FileUtil.getConfigFromCsv("setting/SkyBlockTaskRewardSetting.csv", 3))
    AppShopConfig:initConfig(FileUtil.getConfigFromCsv("setting/AppShopSetting.csv", 3))
    AppShopConfig:initSortConfig(FileUtil.getConfigFromCsv("setting/AppShopSortSetting.csv", 3))
    PrivilegeConfig:initPrivilege(FileUtil.getConfigFromCsv("PrivilegeConfig.csv"))
    PrivilegeConfig:initItem(FileUtil.getConfigFromCsv("PrivilegeItemConfig.csv"))
    GunConfig:init(FileUtil.getConfigFromCsv("GunConfig.csv"))
end


function GameConfig:getInitPosByManorIndex(index)
    for _, manor in pairs(self.manorStart) do
        if tonumber(manor.index) == tonumber(index) then
            return VectorUtil.newVector3i(tonumber(manor.init_pos[1]), tonumber(manor.init_pos[2]), tonumber(manor.init_pos[3]))
        end
    end
    return nil
end

function GameConfig:getOriginPosByManorIndex(index)
    for _, manor in pairs(self.manorStart) do
        if tonumber(manor.index) == tonumber(index) then
            return VectorUtil.newVector3i(tonumber(manor.origin_pos[1]), tonumber(manor.origin_pos[2]), tonumber(manor.origin_pos[3]))
        end
    end
    return nil
end

function GameConfig:getChunkMax()
    return math.floor(self.manorMax / self.manorChunk)
end

function GameConfig:checkChunk(chunkIndex)
    local result = chunkIndex
    if result < 0 then
        result = 0
    end
    if result >= self:getChunkMax() then
        result = self:getChunkMax() - 1
    end
    return result
end

function GameConfig:checkManorIndexLimit(index)
    if index < 0 then
        return false
    end

    if index >= math.ceil(self.manorMax / self.manorStart) - 1 then
        return false
    end
end

function GameConfig:getInitBox(vec3)
    if self.boxInit then
        for k, v in pairs(self.boxInit) do
            if vec3.x == tonumber(v.pos[1]) and vec3.y == tonumber(v.pos[2]) and tonumber(v.pos[3]) then
                return v.items
            end
        end
    end

    return nil
end

function GameConfig:decodeHash(hash)
    local hashString = StringUtil.split(hash, ":")
    if hashString then
        return tonumber(hashString[1]), tonumber(hashString[2]), tonumber(hashString[3])
    end
    return 0, 0, 0
end

function GameConfig:decodeValue(value)
    local valueString = StringUtil.split(value, ":")
    if valueString then
        return tonumber(valueString[1]), tonumber(valueString[2])
    end
    return 0, 0
end

function GameConfig:isDoorItemBlock(id)
    return id == 324 or id == 330 or id == 510
end

function GameConfig:isTool(id)
    return id == ItemID.HOE_WOOD
     or id == ItemID.HOE_PURPLE
     or id == ItemID.HOE_STONE
     or id == ItemID.HOE_IRON
     or id == ItemID.HOE_DIAMOND
     or id == ItemID.HOE_GOLD
     or id == ItemID.SHOVEL_IRON
     or id == ItemID.SHOVEL_WOOD
     or id == ItemID.SHOVEL_STONE
     or id == ItemID.SHOVEL_DIAMOND
     or id == ItemID.SHOVEL_GOLD
     or id == ItemID.SHOVEL_PURPLE
     or id == ItemID.AXE_IRON
     or id == ItemID.AXE_WOOD
     or id == ItemID.AXE_STONE
     or id == ItemID.AXE_DIAMOND
     or id == ItemID.AXE_GOLD
     or id == ItemID.AXE_PURPLE
     or id == ItemID.PICKAXE_IRON
     or id == ItemID.PICKAXE_WOOD
     or id == ItemID.PICKAXE_STONE
     or id == ItemID.PICKAXE_DIAMOND
     or id == ItemID.PICK_AXE_GOLD
     or id == ItemID.PICKAXE_PURPLE
end

function GameConfig:isAttachmentBlock(id)
    return id == BlockID.LADDER
     or id == BlockID.WOOL_CARPET
     or id == BlockID.TORCH_WOOD
end

return GameConfig