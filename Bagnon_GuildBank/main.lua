--[[
	main.lua
		The bagnon driver thingy
--]]

local Bagnon = LibStub('AceAddon-3.0'):GetAddon('Bagnon')
local GuildBank = Bagnon:NewModule('GuildBank', 'AceEvent-3.0')

function GuildBank:OnEnable()
	Bagnon.GuildFrame:New('guildbank')

	self:RegisterEvent('GUILDBANKFRAME_CLOSED')
end

function GuildBank:GUILDBANKFRAME_OPENED()
	Bagnon.FrameSettings:Get('guildbank'):Show()
	QueryGuildBankTab(GetCurrentGuildBankTab())
end

function GuildBank:GUILDBANKFRAME_CLOSED()
	local owner = StackSplitFrame.owner
	if owner and owner.guildBankSplit then owner:HideStackSplitFrame() end
	if GuildBankPopupFrame then GuildBankPopupFrame:Hide() end
	StaticPopup_Hide('GUILDBANK_DEPOSIT')
	StaticPopup_Hide('GUILDBANK_WITHDRAW')
	Bagnon.FrameSettings:Get('guildbank'):Hide()
end
