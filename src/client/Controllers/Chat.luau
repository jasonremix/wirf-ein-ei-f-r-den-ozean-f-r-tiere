--!strict
-- Chat: Spieler mit VIP-Gamepass bekommen im Chat einen goldenen [VIP]-Tag vor ihrem Namen.
-- Der Server setzt das Spieler-Attribut "VIP" (MonetizationService); Attribute replizieren an
-- alle Clients, deshalb sieht jeder Spieler den Tag auch bei anderen.

local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")

local Chat = {}

Chat.VipTag = '<font color="#FFD54A"><b>[VIP]</b></font> '

-- Ergänzt das Präfix einer Nachricht, wenn der Absender VIP ist. Gibt nil zurück, wenn sich
-- nichts ändert.
function Chat.prefixFor(userId: number?, prefixText: string): string?
	if not userId then
		return nil
	end
	local player = Players:GetPlayerByUserId(userId)
	if player and player:GetAttribute("VIP") == true then
		return Chat.VipTag .. prefixText
	end
	return nil
end

function Chat.onIncomingMessage(message: TextChatMessage): TextChatMessageProperties?
	local source = message.TextSource
	local prefix = Chat.prefixFor(source and source.UserId or nil, message.PrefixText)
	if not prefix then
		return nil
	end
	local props = Instance.new("TextChatMessageProperties")
	props.PrefixText = prefix
	return props
end

function Chat.init()
	TextChatService.OnIncomingMessage = Chat.onIncomingMessage
end

return Chat
