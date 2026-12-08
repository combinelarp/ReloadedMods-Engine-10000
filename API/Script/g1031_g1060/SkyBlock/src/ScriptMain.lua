--GameMain
package.path = package.path ..';..\\?.lua';

require "Match"
require "task.GameTimeTask"
require "listener.GameListener"
require "listener.DBDataListener"
require "listener.PlayerListener"
require "listener.BlockListener"
require "listener.LogicListener"
require "listener.ChestListener"
require "listener.CustomListener"
require "listener.RankListener"
ScriptMain = {}

function ScriptMain.init()
    HostApi.log("ScriptMain.init")
    GameListener:init()
    PlayerListener:init()
    DBDataListener:init()
    BlockListener:init()
    LogicListener:init()
    ChestListener:init()
    CustomListener:init()
    RankListener:init()
    BaseMain:setGameType(GameMatch.gameType)
    HostApi.setNeedFoodStats(false)
    HostApi.setFoodHeal(false)
    HostApi.setGunFireIsNeedBullet(false)
    HostApi.setBreakBlockSoon(false)
    HostApi.setHideArmor(true)
    DBManager:disableAutoCache()
end

ScriptMain:init()