--[[
	sortButton.lua
		Sorting options button
--]]

local Bagnon = LibStub('AceAddon-3.0'):GetAddon('Bagnon')
local L = LibStub('AceLocale-3.0'):GetLocale('Bagnon')
local SortButton =  Bagnon.Classy:New('CheckButton')
Bagnon.SortButton = SortButton

local SIZE = 20
local NORMAL_TEXTURE_SIZE = 64 * (SIZE/36)


--[[ Constructor ]]--

function SortButton:New(parent)
	local b = self:Bind(CreateFrame('CheckButton', nil, parent))
	b:RegisterForClicks('anyUp')
	b:SetSize(SIZE, SIZE)

	local nt = b:CreateTexture()
	nt:SetTexture([[Interface\Buttons\UI-Quickslot2]])
	nt:SetSize(NORMAL_TEXTURE_SIZE, NORMAL_TEXTURE_SIZE)
	nt:SetPoint('CENTER', 0, -1)
	b:SetNormalTexture(nt)

	local pt = b:CreateTexture()
	pt:SetTexture([[Interface\Buttons\UI-Quickslot-Depress]])
	pt:SetAllPoints(b)
	b:SetPushedTexture(pt)

	local ht = b:CreateTexture()
	ht:SetTexture([[Interface\Buttons\ButtonHilight-Square]])
	ht:SetAllPoints(b)
	b:SetHighlightTexture(ht)

	local icon = b:CreateTexture()
	icon:SetTexture([[Interface\Icons\ACHIEVEMENT_GUILDPERK_QUICK-AND-DEAD]])
	icon:SetAllPoints(b)

	b:SetScript('OnClick', b.OnClick)
	b:SetScript('OnEnter', b.OnEnter)
	b:SetScript('OnLeave', b.OnLeave)

	return b
end


--[[ Interaction ]]--

function SortButton:OnClick(button)
	local frame = self:GetParent()
	if InCombatLockdown() or Bagnon.PlayerInfo:IsCached(frame:GetSettings():GetPlayerFilter()) then return end
	if frame:GetFrameID() == 'bank' then
		if not Bagnon.PlayerInfo:AtBank() or not IsReagentBankUnlocked() then return end
		if button == 'RightButton' then
			SortReagentBankBags()
		else
			DepositReagentBank()
		end
	elseif frame:GetFrameID() == 'inventory' and button == 'LeftButton' then
		C_Container.SortBags()
	end
end

function SortButton:OnEnter()
	local frameID = self:GetParent().frameID
	if frameID == 'bank' then
		GameTooltip:SetOwner(self, self:GetRight() > (GetScreenWidth() / 2) and 'ANCHOR_LEFT' or 'ANCHOR_RIGHT')
	--	GameTooltip:SetText(L.TipManageBank)
		GameTooltip:AddLine(L.TipDepositReagents, 1,1,1)
		GameTooltip:AddLine(L.TipSortReagents, 1,1,1)
		GameTooltip:Show()
	end
end

function SortButton:OnLeave()
	if GameTooltip:IsOwned(self) then
		GameTooltip:Hide()
	end
end