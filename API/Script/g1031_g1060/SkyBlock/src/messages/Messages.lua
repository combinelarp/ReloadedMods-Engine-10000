---
--- Created by Jimmy.
--- DateTime: 2018/1/25 0025 10:11
---
require "base.messages.TextFormat"

Messages = {}

function Messages:gamename()
    return TextFormat:getTipType(1048001)
end

function Messages:msgBlockPlaceTip()
    return 1048002
end

function Messages:msgExtendAreaTip()
    return 1048003
end

function Messages:msgNotEnoughMoneyTip()
    return 1048004
end

function Messages:msgIsUsingFurnace()
    return 1048005
end

function Messages:msgForbidSetHome()
    return 1048006
end

function Messages:msgCannotBackHome()
    return 1048007
end

function Messages:msgCannotOperatorVistor()
    return 1048008
end

function Messages:msgUIButtonCountDown(seconds)
    return 1048009, seconds
end

return Messages