
AppShopConfig = {}
AppShopConfig.shopList = {}
AppShopConfig.sortList = {}

AppShopConfig.GoodType = {
    item = 1,
    privilege = 2,
    npc = 3,
}

AppShopConfig.TabType = {
    privilege = 1,
    npc = 2,
    block = 3,
}


AppShopConfig.OperateType = {
    BUY_GOOD = 0,
    UPDATE_DATA = 1,
}

AppShopConfig.ClickType = {
    CLICK_ITEM = 1,
    CLICK_PRI = 2,
    CLICK_LOOK_AD = 3
}

function AppShopConfig:initConfig(config)
    for _, config in pairs(config) do
        local item = {}
        item.Id = tonumber(config.Id) or 0
        item.TabId = tonumber(config.TabId) or 0
        item.Icon = config.Icon == "#" and "" or config.Icon
        item.ItemId = tonumber(config.ItemId) or 0
        item.HaveItem = tostring(config.HaveItem) or ""
        item.Meta = tonumber(config.Meta) or 0
        item.GoodType = tonumber(config.GoodType) or 0
        item.CoinId = tonumber(config.CoinId) or 0
        item.CoinNum1 = tonumber(config.CoinNum1) or 0
        item.CoinNum2 = tonumber(config.CoinNum2) or 0
        item.Time = tonumber(config.Time) or 0
        local ever = tonumber(config.Forever) or 0
        item.Forever = ever == 1 and true or false
        
        local priBlock = tonumber(config.PriBlock) or 0
        item.PriBlock = priBlock == 1 and true or false
        
        local priNpc = tonumber(config.PriNpc) or 0
        item.PriNpc = priNpc == 1 and true or false

        AppShopConfig.shopList[item.Id] = item
    end
end

function AppShopConfig:initSortConfig(config)
    for _, config in pairs(config) do
        local item = {}
        item.Id = tonumber(config.Id) or 0
        item.MinLevel = tonumber(config.MinLevel) or 1
        item.MaxLevel = tonumber(config.MaxLevel) or 1
        item.SortType = tonumber(config.SortType) or 1
        AppShopConfig.sortList[item.Id] = item
    end
end

function AppShopConfig:getItemCfgById(id)
    local data = AppShopConfig.shopList[item.Id]
    if data then
        return data
    end
end

function AppShopConfig:getSortTypeByScore(exp)
    local sortType = 1
    for k, v in pairs(AppShopConfig.sortList) do
        if exp >= v.MinLevel and exp <= v.MaxLevel then
            sortType = v.SortType
            break
        end
    end
    return sortType
end

function AppShopConfig:getPriNpcIdList()
    local data = {}
    for k, v in pairs(AppShopConfig.shopList) do
        if v.PriNpc then
            table.insert(data, v.Id)
        end
    end
    return data
end

function AppShopConfig:BuyGoods(rakssid, indexId, num)
    
    local player = PlayerManager:getPlayerByRakssid(rakssid)
    if player == nil then
        return
    end

    local shopItem = self.shopList[indexId]
    if shopItem == nil then
        return 
    end

    local diamond = player:getDiamond()
    if shopItem.GoodType == AppShopConfig.GoodType.privilege then
        GameAnalytics:design(player.userId, 0, { "buy_privilege", shopItem.Id, diamond})
    else
        GameAnalytics:design(player.userId, 0, { "buy_item", shopItem.Id, diamond})
    end

    local price_id = shopItem.CoinId
    local price_num = shopItem.CoinNum1

    if AppShopConfig.TabType.block == shopItem.TabId then
        if player:checkIsHAvePri(PrivilegeConfig.priType.block_use_money) then
            HostApi.log("block_use_money")
            price_id = Define.Money.MONEY
            price_num = shopItem.CoinNum2
        end

        if shopItem.PriBlock then
            if not player:checkIsHAvePri(PrivilegeConfig.priType.pri_of_block) then
                return
            end
        end

        if player:checkIsHAvePri(PrivilegeConfig.priType.buy_block_half) then
            price_num = price_num / 2
            HostApi.log("buy_block_half"..price_num)
        end
    end

    if AppShopConfig.TabType.npc == shopItem.TabId then        
        if shopItem.priNpc then
            if not player:checkIsHAvePri(PrivilegeConfig.priType.pri_of_npc) then
                return
            end
        end
        
        for k, v in pairs(player.products) do
            if shopItem.ItemId == v.Id and v.Time == -1 then
                return 
            end
        end
    end


    if price_id == Define.Money.DIAMOND then
        if player:getDiamond() >= price_num * num then
            player:consumeDiamonds(1000 + indexId, price_num * num, Define.buyGood .. "#" .. indexId .."@"..num)
        else
            HostApi.sendCommonTip(rakssid, "lack_of_money")
        end
        return
    end
    
    if price_id == Define.Money.MONEY then
        if player:getCurrency() >= price_num * num then
            player.money = player.money - price_num * num
            player:subCurrency(price_num * num)
            self:BuyGoodSuccess(player, indexId, num)
        else
            HostApi.sendCommonTip(rakssid, "lack_of_money")
        end
        return
    end
end

function AppShopConfig:BuyGoodSuccess(player, index, num)
    local shopItem = self.shopList[index]
    if shopItem == nil then
        return 
    end

    HostApi.notifyGetGoodsByItemId(player.rakssid, shopItem.ItemId, shopItem.Meta, num, shopItem.Icon)
    if shopItem.GoodType == AppShopConfig.GoodType.item then
        player:addItem(shopItem.ItemId, num, shopItem.Meta)  
    end

    if shopItem.GoodType == AppShopConfig.GoodType.npc then
        self:unLockNpc(player, index, num)
    end

    if shopItem.GoodType == AppShopConfig.GoodType.privilege then
        self:buyPrivilege(player, index, num)
    end
end

function AppShopConfig:buyPrivilege(player, index, num)
    
    local shopItem = self.shopList[index]
    if shopItem == nil then
        return 
    end
    HostApi.log("buyPrivilege")

    local cur_pri = PrivilegeConfig:getPrivilege(shopItem.ItemId)

    if cur_pri == nil then
        return 
    end

    for k, v in pairs(cur_pri.Privilege) do
        local priItem = PrivilegeConfig:getPrivilegeItem(tonumber(v))
        if priItem then
            if (priItem.PriType == PrivilegeConfig.priType.gift_iron_throne) then
                HostApi.log("gift_iron_throne")
                player:addItem(tonumber(priItem.Detail), priItem.Num, 0)
            end
    
            if (priItem.PriType == PrivilegeConfig.priType.gift_money) then
                player.money = player.money + tonumber(priItem.Detail)
                player:setCurrency(player.money)
                HostApi.log("gift_money")
            end
    
            if (priItem.PriType == PrivilegeConfig.priType.gift_equip_tool) then
                
                HostApi.log("gift_equip_tool")
                local itmeList = StringUtil.split(priItem.Detail, "#")
                for _, item_id in pairs(itmeList) do    
                    player:addItem(tonumber(item_id), 1, 0)
                end
            end
    
            if (priItem.PriType == PrivilegeConfig.priType.pri_of_npc) then
                HostApi.log("pri_of_npc")
                local priNpcList = self:getPriNpcIdList()
                for _, npcId in pairs(priNpcList) do   
                    self:unLockNpc(player, tonumber(npcId), 1)
                end
            end

            if (priItem.PriType == PrivilegeConfig.priType.unlock_common_npc) then
                HostApi.log("unlock_common_npc") 
                local itmeList = StringUtil.split(priItem.Detail, "#")
                for _, item_id in pairs(itmeList) do
                    self:unLockNpc(player, tonumber(item_id), 1)
                end
            end

            if (priItem.PriType== PrivilegeConfig.priType.forever_all_pri) then
                HostApi.log("forever_all_pri")
                player.privilege = {}
                
                local data ={
                    id = shopItem.Id,
                    itemId = shopItem.ItemId,
                    forever = shopItem.Forever,
                    time = os.time() + shopItem.Time * num
                }
                table.insert(player.privilege, data)
                PrivilegeConfig:setplayerPrivilegeItem(data, player)
    
                local itmeList = StringUtil.split(priItem.Detail, "#")
                for _, item_id in pairs(itmeList) do
                    self:buyPrivilege(player, tonumber(item_id), 1)
                end
            end
        end
    end

    for k, v in pairs(player.privilege) do
        if shopItem.Id == v.id then
            if shopItem.Forever == false then
                if v.time < os.time() then
                    v.time = os.time()
                end
                v.time = v.time + shopItem.Time * num
            else
                v.forever = shopItem.Forever
            end
            PrivilegeConfig:setplayerPrivilegeItem(v, player)
            player:sendSkyBlockShopInfo()
            return 
        end
    end

    local data ={
        id = shopItem.Id,
        itemId = shopItem.ItemId,
        forever = shopItem.Forever,
        time = os.time() + shopItem.Time * num
    }
    
    table.insert(player.privilege, data)
    PrivilegeConfig:setplayerPrivilegeItem(data, player)
    player:sendSkyBlockShopInfo()
end

function AppShopConfig:unLockNpc(player, index, num)
    local shopItem = self.shopList[index]
    if shopItem == nil then
        return 
    end
    
    for k, v in pairs(player.products) do
        if shopItem.ItemId == v.Id and v.Time == -1 then
            return 
        end
    end    
    player:insertProductsInfo(shopItem.ItemId, shopItem.Id, num)
    player:sendSkyBlockShopInfo()
    player.taskController:packingProgressData(player, Define.TaskType.have_products, GameMatch.gameType, shopItem.ItemId, 1, 0)
end

return AppShopConfig