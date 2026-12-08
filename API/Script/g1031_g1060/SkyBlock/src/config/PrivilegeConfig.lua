PrivilegeConfig = {}
PrivilegeConfig.privilege = {}
PrivilegeConfig.item = {}

PrivilegeConfig.priType = {
    block_use_money = 1,	    --魔方方块可用金币买
    extend_area_half = 2,	    --解锁岛屿半价
    pri_of_block = 3,	        --解锁专属方块
    gift_iron_throne = 4,	    --赠送铁王座
    unlock_fly = 5,	            --解锁飞行
    buy_block_half = 6,	        --解锁所有方块打5折
    pri_of_npc = 7,	            --解锁赠送专属矿机
    gift_money = 8,	            --赠送游戏币
    gift_equip_tool = 9,	    --赠送全套紫金装备和工具
    unlock_common_npc = 10,	    --赠送所有普通挖掘机
    up_npc_half = 11,           --所有挖掘机半价升级
    npc_eff_double = 12,        --所有挖掘机产出效率加倍
    un_lock_sky = 13,           --解锁天空
    forever_all_pri = 14 	    --永久解锁所有特权
}

function PrivilegeConfig:initPrivilege(config)
    for i, v in pairs(config) do
        local item = {}
        item.Id = tonumber(v.Id) or 0
        item.Privilege = StringUtil.split(v.Privilege, "#") or ""
        PrivilegeConfig.privilege[item.Id] = item or 0
    end
end

function PrivilegeConfig:initItem(config)
    for i, v in pairs(config) do
        local item = {}
        item.Id = tonumber(v.Id) or 0
        item.PriType = tonumber(v.PriType) or 0
        item.Detail = tostring(v.Detail) or ""
        item.Num = tonumber(v.Num) or 0
        PrivilegeConfig.item[item.Id] = item
    end
end

function PrivilegeConfig:getPrivilege(id)
    for k, v in pairs(PrivilegeConfig.privilege) do
        if v.Id == id then
            return v
        end
    end
end

function PrivilegeConfig:getPrivilegeItem(id)
    for k, v in pairs(PrivilegeConfig.item) do
        if v.Id == id then
            return v
        end
    end
end

function PrivilegeConfig:getPrivilegeItemByType(curType)
    for k, v in pairs(PrivilegeConfig.item) do
        if v.PriType == curType then
            return v
        end
    end
end

function PrivilegeConfig:setplayerPrivilege(player)
    for _, pri in pairs(player.privilege) do
        self:setplayerPrivilegeItem(pri, player)
    end

    local isHaveAllForever = false
    for _, pri in pairs(player.privilege) do
        local cur_pri = PrivilegeConfig:getPrivilege(pri.itemId)
        for k, v in pairs(cur_pri.Privilege) do
            local priItem = PrivilegeConfig:getPrivilegeItem(tonumber(v))
            if priItem.PriType == PrivilegeConfig.priType.forever_all_pri then
                
                isHaveAllForever = true
                break
            end
        end
    end

    if isHaveAllForever then
        local forever_all_pri = self:getPrivilegeItemByType(PrivilegeConfig.priType.forever_all_pri)
        local itmeList = StringUtil.split(forever_all_pri.Detail, "#")
        for _, pri_item in pairs(itmeList) do
            local is_have_pri = false
            for _, pri in pairs(player.privilege) do
                if tonumber(pri_item) == tonumber(pri.id) then
                    is_have_pri = true
                    break
                end
            end

            if is_have_pri == false then
                AppShopConfig:buyPrivilege(player, tonumber(pri_item), 1)
            end
        end
    end

end

function PrivilegeConfig:setplayerPrivilegeItem(pri, player)
    
    local priConfig = self:getPrivilege(pri.itemId)
    if priConfig == nil then
        return 
    end

    for k, v in pairs(priConfig.Privilege) do
        local ishave = false
        local priConfigItem = self:getPrivilegeItem(tonumber(v))
        if priConfigItem then
            for _, have_pri in pairs(player.cur_pri_item) do
                if have_pri.Id == priConfigItem.Id then
                    ishave = true
                    if (pri.forever) then
                        have_pri.Forever = pri.forever
                    end
    
                    if have_pri.Forever == false then
                        have_pri.Time = have_pri.Time >= pri.time and have_pri.Time or pri.time
                    end
                    break
                end
            end
    
            if ishave == false then
                local data = {}
                data.Id = priConfigItem.Id
                data.PriType = priConfigItem.PriType
                data.Detail = priConfigItem.Detail
                data.Forever = pri.forever
                data.Time = pri.time
                table.insert(player.cur_pri_item, data)
            end
        end
    end
    self:checkSpePri(player)
end

function PrivilegeConfig:checkSpePri(player)
    if player:checkIsHAvePri(PrivilegeConfig.priType.unlock_fly) then
        player:setAllowFlying(true)
    else
        player:setAllowFlying(false)
    end

    if player:checkIsHAvePri(PrivilegeConfig.priType.un_lock_sky) then
        player.isSky = true
        HostApi.setCustomSkyOn(player.rakssid, true, true)
    else
        player.isSky = false
        HostApi.setCustomSkyOn(player.rakssid, true, false)
    end
end

return PrivilegeConfig