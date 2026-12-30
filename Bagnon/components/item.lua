--[[
	item.lua
		An item slot button
--]]

local Bagnon = LibStub('AceAddon-3.0'):GetAddon('Bagnon')
local ItemSlot = Bagnon.Classy:New('Button')
ItemSlot:Hide()
Bagnon.ItemSlot = ItemSlot

local ItemSearch = LibStub('LibItemSearch-1.0')

local function hasBlizzQuestHighlight()
	return GetContainerItemQuestInfo and true or false
end

--[[
	The item widget
--]]


--[[ ItemSlot Constructor ]]--

function ItemSlot:New(bag, slot, frameID, parent)
	local holder = self:GetDummyBag(parent, bag)
	local item = self:Restore() or self:Create(holder)

	item:SetParent(holder)
	item:SetBagID(bag)
	item:SetID(slot)
	item:SetFrameID(frameID)

	if item:IsVisible() then
		item:Update()
	else
		item:Show()
	end

	return item
end

--constructs a brand new item slot
function ItemSlot:Create(parent)
	local id = self:GetNextItemSlotID()
	local item = self:Bind(self:ConstructNewItemSlot(id, parent))
	item:Hide()

	--add a quality border texture
	item.questBorder = _G[item:GetName() .. 'IconQuestTexture']

	local border = item:CreateTexture(nil, 'OVERLAY')
	border:SetWidth(67)
	border:SetHeight(67)
	border:SetPoint('CENTER', item)
	border:SetTexture([[Interface\Buttons\UI-ActionButton-Border]])
	border:SetBlendMode('ADD')
	border:Hide()
	item.border = border

	--hack, make sure the cooldown model stays visible
	item.cooldown = _G[item:GetName() .. 'Cooldown']

	item:SetScript('OnEnter', item.OnEnter)
	item:SetScript('OnLeave', item.OnLeave)
	item:SetScript('OnShow', item.OnShow)
	item:SetScript('OnHide', item.OnHide)
	item:HookScript('PostClick', ItemSlot.AfterClick)
	item.UpdateTooltip = nil

	return item
end

--creates a new item slot for <id>
function ItemSlot:ConstructNewItemSlot(id, parent)
	return CreateFrame('Button', 'BagnonItemSlot' .. id, parent, 'ContainerFrameItemButtonTemplate')
end

--returns the next available item slot
function ItemSlot:Restore()
	local item = ItemSlot.unused and next(ItemSlot.unused)
	if item then
		ItemSlot.unused[item] = nil
		return item
	end
end

--gets the next unique item slot id
do
	local id = 1
	function ItemSlot:GetNextItemSlotID()
		local nextID = id
		id = id + 1
		return nextID
	end
end



--[[ ItemSlot Destructor ]]--

function ItemSlot:Free()
	self:Hide()
	self:SetParent(ItemSlot)
	self:UnregisterAllEvents()
	self:UnregisterAllMessages()

	ItemSlot.unused = ItemSlot.unused or {}
	ItemSlot.unused[self] = true
end


--[[ Events ]]--

function ItemSlot:ITEM_SLOT_UPDATE(msg, bag, slot)
	self:Update()
end

function ItemSlot:ITEM_LOCK_CHANGED(event, bag, slot)
	self:UpdateLocked()
end

function ItemSlot:ITEM_SLOT_UPDATE_COOLDOWN(msg, bag, slot)
	self:UpdateCooldown()
end

function ItemSlot:TEXT_SEARCH_UPDATE(msg, frameID, search)
	self:UpdateSearch()
end

function ItemSlot:BAG_SEARCH_UPDATE(msg, frameID, search)
	if self:GetFrameID() == frameID then
		self:UpdateBagSearch()
	end
end

function ItemSlot:ITEM_HIGHLIGHT_QUALITY_UPDATE(msg, enable)
	self:UpdateBorder()
end

function ItemSlot:ITEM_HIGHLIGHT_QUEST_UPDATE(msg, enable)
	self:UpdateBorder()
end

function ItemSlot:ITEM_HIGHLIGHT_OPACITY_UPDATE(msg, opacity)
	self:UpdateBorder()
end

function ItemSlot:SHOW_EMPTY_ITEM_SLOT_TEXTURE_UPDATE(msg, enable)
	self:Update()
end

function ItemSlot:SHOW_ITEM_LEVEL_UPDATE(msg, enable)
	self:UpdateItemLevel()
end

function ItemSlot:ITEM_SLOT_COLOR_ENABLED_UPDATE(msg, type, r, g, b)
	self:Update()
end

function ItemSlot:ITEM_SLOT_COLOR_UPDATE(msg, type, r, g, b)
	self:Update()
end

function ItemSlot:QUEST_ACCEPTED()
	self:UpdateBorder()
end

function ItemSlot:UNIT_QUEST_LOG_CHANGED()
	self:UpdateBorder()
end

function ItemSlot:HandleEvent(msg, ...)
	local action = self[msg]
	if action then
		action(self, msg, ...)
	end
end


--[[ Frame Events ]]--

local deposit = CreateFrame('Button')

local function HideNewItemEffects(item)
	item.BattlepayItemTexture:Hide()
	item.NewItemTexture:Hide()
	if item.flashAnim:IsPlaying() or item.newitemglowAnim:IsPlaying() then
		item.flashAnim:Stop()
		item.newitemglowAnim:Stop()
	end
end

function ItemSlot:OnShow()
	self:Update()
end

function ItemSlot:OnHide()
	if deposit.owner == self then
		deposit.owner = nil
		deposit:Hide()
	end
	HideNewItemEffects(self)
	self:CancelConfirmation()
	self:HideStackSplitFrame()
end

function ItemSlot:OnDragStart()
	if self:IsCached() and CursorHasItem() then
		ClearCursor()
	end
end

local confirmation = CreateFrame('Frame')
local confirmationDialogs = {}

local function ClearConfirmation(dialog)
	if confirmation.dialog == dialog then
		confirmation:UnregisterAllEvents()
		confirmation.dialog, confirmation.owner, confirmation.itemGUID = nil, nil, nil
	end
end

function ItemSlot:CancelConfirmation()
	if confirmation.owner == self then
		local dialog = confirmation.dialog
		ClearConfirmation(dialog)
		if dialog == StaticPopup_FindVisible('ATTENTION_ON_USE_CONFIRM') then dialog:Hide() end
	end
end

function ItemSlot:CheckConfirmation()
	if confirmation.owner == self and (self:IsCached() or not self:IsSlot(confirmation.bag, confirmation.slot)
		or GetContainerItemGUID(confirmation.bag, confirmation.slot) ~= confirmation.itemGUID) then
		self:CancelConfirmation()
	end
end

confirmation:SetScript('OnEvent', function(self, event, bag, slot)
	if not self.owner then return end
	if event == 'ITEM_LOCKED' then
		if bag == self.bag and slot == self.slot then self.owner:CancelConfirmation() end
	else
		self.owner:CheckConfirmation()
	end
end)

local function WatchConfirmation(owner)
	local dialog = StaticPopup_FindVisible('ATTENTION_ON_USE_CONFIRM')
	if not dialog then return end
	if not confirmationDialogs[dialog] then
		confirmationDialogs[dialog] = true
		dialog:HookScript('OnHide', ClearConfirmation)
	end
	confirmation.dialog, confirmation.owner = dialog, owner
	confirmation.bag, confirmation.slot = owner:GetBag(), owner:GetID()
	confirmation.itemGUID = GetContainerItemGUID(confirmation.bag, confirmation.slot)
	if not confirmation.itemGUID then return owner:CancelConfirmation() end
	confirmation:RegisterEvent('BAG_UPDATE')
	confirmation:RegisterEvent('PLAYERBANKSLOTS_CHANGED')
	if not owner:IsEventRegistered('ITEM_LOCKED') then confirmation:RegisterEvent('ITEM_LOCKED') end
end

function ItemSlot:AfterClick()
	if self:IsEventRegistered('ITEM_LOCKED') or (SpellCanTargetItem() and GetContainerItemID(self:GetBag(), self:GetID())) then
		WatchConfirmation(self)
	end
end

function ItemSlot:OnModifiedClick(button)
	local link = self:IsCached() and self:GetItem()
	if link then
		HandleModifiedItemClick(link)
	end
end

deposit:Hide()
deposit:RegisterForClicks('RightButtonUp')

local function ReagentSlot(owner)
	if not owner or not owner:IsVisible() or not owner:AtBank() or owner:IsCached() or not IsReagentBankUnlocked()
		or BankFrame:IsShown() or MerchantFrame:IsShown() or IsModifiedClick() or IsShiftKeyDown()
		or SpellCanTargetItem() or SpellIsTargeting() or (AuctionHouseFrame and AuctionHouseFrame:IsShown())
		or (ItemUpgradeFrame and ItemUpgradeFrame:IsShown()) then return end

	local bag, slot = owner:GetBag(), owner:GetID()
	if bag < BACKPACK_CONTAINER or bag > NUM_BAG_SLOTS then return end
	local id = GetContainerItemID(bag, slot)
	if id and IsReagentItem(id) then return bag, slot end
end

local function UpdateDeposit()
	local owner = deposit.owner
	if not ReagentSlot(owner) then
		deposit:Hide()
		return
	end
	if deposit:GetParent() ~= owner then
		deposit:Hide()
		deposit:SetParent(owner)
		deposit:ClearAllPoints()
		deposit:SetAllPoints(owner)
	end
	deposit:Show()
end

deposit:SetScript('OnMouseDown', function(self, button)
	local bag, slot = ReagentSlot(self.owner)
	self.guid = button == 'RightButton' and bag and GetContainerItemGUID(bag, slot)
end)
deposit:SetScript('OnHide', function(self) self.guid = nil end)
deposit:SetScript('OnClick', function(self, button)
	local guid = self.guid
	self.guid = nil
	local owner = self.owner
	local bag, slot = ReagentSlot(owner)
	local bank = Bagnon:GetFrame('bank')
	if button == 'RightButton' and bag and guid and bank and bank:IsVisible()
		and GetContainerNumSlots(REAGENTBANK_CONTAINER) > 0 and guid == GetContainerItemGUID(bag, slot)
		and not IsItemLockedByGUID(guid) and not owner:IsLocked() then
		UseContainerItem(bag, slot, nil, true)
		owner:HideStackSplitFrame()
	end
end)
deposit:SetScript('OnEvent', UpdateDeposit)
deposit:SetMouseClickEnabled(true)
deposit:SetMouseMotionEnabled(false)
deposit:SetPassThroughButtons('LeftButton')
deposit:RegisterEvent('MODIFIER_STATE_CHANGED')
deposit:RegisterEvent('CURRENT_SPELL_CAST_CHANGED')
deposit:RegisterCustomEvent('REAGENTBANK_PURCHASED')
Bagnon.BagEvents:Listen(deposit, 'BANK_OPENED', UpdateDeposit)
Bagnon.BagEvents:Listen(deposit, 'BANK_CLOSED', UpdateDeposit)

function ItemSlot:OnEnter()
	local dummySlot = self:GetDummyItemSlot()

	if self:IsCached() then
		dummySlot:SetParent(self)
		dummySlot:SetAllPoints(self)
		dummySlot:Show()
	else
		dummySlot:Hide()
		deposit.owner = self
		UpdateDeposit()

		if self:IsBank() or self:IsReagentBank() then
			if self:GetItem() then
				self:AnchorTooltip()
				GameTooltip:SetInventoryItem('player', self:GetInventorySlot())
				GameTooltip:Show()
				CursorUpdate(self)
				self:UpdateBorder()
			end
		else
			ContainerFrameItemButton_OnEnter(self)
		end
	end
end

function ItemSlot:OnLeave()
	if deposit.owner == self then
		deposit.owner = nil
		deposit:Hide()
	end
	GameTooltip:Hide()
	ResetCursor()
end


function ItemSlot:GetInventorySlot()
	if self:IsReagentBank() then
		return ReagentBankButtonIDToInvSlotID(self:GetID())
	else
		return BankButtonIDToInvSlotID(self:GetID())
	end
end

--[[ Update Methods ]]--


-- Update the texture, lock status, and other information about an item
function ItemSlot:Update()
	if not self:IsVisible() then return end
	self:SetMouseClickEnabled(not self:IsCached())
	if deposit.owner == self then UpdateDeposit() end

	local texture, count, locked, quality, readable, lootable, link = self:GetItemSlotInfo()

	self:UpdateStoredItem(link)
	self:SetTexture(texture)
	self:SetCount(count)
	self:SetLocked(locked)
	self:SetReadable(readable)
	self:SetBorderQuality(quality)
	self:UpdateItemLevel()
	self:UpdateCooldown()
	self:UpdateSlotColor()
	self:UpdateSearch()
	self:UpdateBagSearch()

	local bag = self:GetBag()
	if texture and bag >= BACKPACK_CONTAINER and bag <= NUM_BAG_SLOTS and not self:IsCached() then
		self:UpdateNewItem(quality)
	else
		HideNewItemEffects(self)
	end

	if GameTooltip:IsOwned(self) then
		self:UpdateTooltip()
	end
end

--item link
function ItemSlot:UpdateStoredItem(itemLink)
	if self:GetItem() ~= itemLink then self:CancelConfirmation() else self:CheckConfirmation() end
	self:SetItem(itemLink)
	self:SetHasItem(itemLink)
end

--item texture
function ItemSlot:SetTexture(texture)
	SetItemButtonTexture(self, texture or self:GetEmptyItemTexture())
end

function ItemSlot:GetEmptyItemTexture()
	if self:ShowingEmptyItemSlotTexture() then
		return [[Interface\PaperDoll\UI-Backpack-EmptySlot]]
	end
	return nil
end

--item slot color
function ItemSlot:UpdateSlotColor()
	if (not self:GetItem()) and self:ColoringBagSlots() then
		if self:IsKeyRingSlot() then
			local r, g, b = self:GetKeyringSlotColor()
			SetItemButtonTextureVertexColor(self, r, g, b)
			if self:GetNormalTexture() then
				self:GetNormalTexture():SetVertexColor(r, g, b)
			end
			return
		end

		if self:IsAmmoBagSlot() then
			local r, g, b = self:GetAmmoSlotColor()
			SetItemButtonTextureVertexColor(self, r, g, b)
			if self:GetNormalTexture() then
				self:GetNormalTexture():SetVertexColor(r, g, b)
			end
			return
		end

		if self:IsTradeBagSlot() then
			local r, g, b = self:GetTradeSlotColor()
			SetItemButtonTextureVertexColor(self, r, g, b)
			if self:GetNormalTexture() then
				self:GetNormalTexture():SetVertexColor(r, g, b)
			end
			return
		end

		if self:IsShardBagSlot() then
			local r, g, b = self:GetShardSlotColor()
			SetItemButtonTextureVertexColor(self, r, g, b)
			if self:GetNormalTexture() then
				self:GetNormalTexture():SetVertexColor(r, g, b)
			end
			return
		end
	end

	SetItemButtonTextureVertexColor(self, 1, 1, 1)
	if self:GetNormalTexture() then
		self:GetNormalTexture():SetVertexColor(1, 1, 1)
	end
end

--item count
function ItemSlot:SetCount(count)
	SetItemButtonCount(self, count)
end

--readable status
function ItemSlot:SetReadable(readable)
	self.readable = readable
end

--locked status
function ItemSlot:SetLocked(locked)
	SetItemButtonDesaturated(self, locked)
end

function ItemSlot:UpdateLocked()
	self:SetLocked(self:IsLocked())
end

--returns true if the slot is locked, and false otherwise
function ItemSlot:IsLocked()
	return Bagnon.ItemSlotInfo:IsLocked(self:GetPlayer(), self:GetBag(), self:GetID())
end

--colors the item border based on the quality of the item.  hides it for common/poor items
if hasBlizzQuestHighlight() then
	function ItemSlot:SetBorderQuality(quality)
		local border = self.border
		local qBorder = self.questBorder

		if self:HighlightingQuestItems() then
			local isQuestItem, isQuestStarter = self:IsQuestItem()
			if isQuestItem then
				qBorder:SetTexture(TEXTURE_ITEM_QUEST_BORDER)
				qBorder:SetAlpha(self:GetHighlightAlpha())
				qBorder:Show()
				border:Hide()
				return
			end

			if isQuestStarter then
				qBorder:SetTexture(TEXTURE_ITEM_QUEST_BANG)
				qBorder:SetAlpha(self:GetHighlightAlpha())
				qBorder:Show()
				border:Hide()
				return
			end
		end

		if self:HighlightingItemsByQuality() then
			if self:GetItem() and quality and quality > 1 then
				local r, g, b = GetItemQualityColor(quality)
				border:SetVertexColor(r, g, b, self:GetHighlightAlpha())
				border:Show()
				qBorder:Hide()
				return
			end
		end

		qBorder:Hide()
		border:Hide()
	end
else
	function ItemSlot:SetBorderQuality(quality)
		local border = self.border

		if self:HighlightingItemsByQuality() then
			if self:GetItem() and quality and quality > 1 then
				local r, g, b = GetItemQualityColor(quality)
				border:SetVertexColor(r, g, b, self:GetHighlightAlpha())
				border:Show()
				return
			end
		end

		if self:HighlightingQuestItems() then
			if self:IsQuestItem() then
				border:SetVertexColor(1, 1, 0, self:GetHighlightAlpha())
				border:Show()
				return
			end
		end

		border:Hide()
	end
end

function ItemSlot:UpdateBorder()
	local texture, count, locked, quality = self:GetItemSlotInfo()
	self:SetBorderQuality(quality)
end

function ItemSlot:UpdateItemLevel()
	local text = self.itemLevel
	local link = Bagnon.Settings:ShowingItemLevel() and self:GetItem()

	if link then
		local _, _, quality, level, _, _, _, _, _, _, _, _, classID = GetItemInfoEx(link)
		if level and (classID == LE_ITEM_CLASS_WEAPON or classID == LE_ITEM_CLASS_ARMOR) then
			if not text then
				text = self:CreateFontString(nil, 'OVERLAY', 'NumberFontNormal')
				text:SetPoint('TOPLEFT', 2, -2)
				self.itemLevel = text
			end

			local r, g, b = GetItemQualityColor(quality)
			text:SetTextColor(r, g, b)
			text:SetText(level)
			text:Show()
			return
		end
	end

	if text then
		text:Hide()
	end
end

--cooldown
function ItemSlot:UpdateCooldown()
	if self:GetItem() and (not self:IsCached()) then
		ContainerFrame_UpdateCooldown(self:GetBag(), self, true)
	else
		ContainerFrame_UpdateCooldown(self:GetBag(), self, false)
		SetItemButtonTextureVertexColor(self, 1, 1, 1)
	end
end

--stack split frame
function ItemSlot:HideStackSplitFrame()
	if StackSplitFrame.owner == self and self.hasStackSplit == 1 then
		StackSplitFrame:Hide()
	end
end

--tooltip methods
ItemSlot.UpdateTooltip = ItemSlot.OnEnter

function ItemSlot:AnchorTooltip()
	if self:GetRight() >= (GetScreenWidth() / 2) then
		GameTooltip:SetOwner(self, 'ANCHOR_LEFT')
	else
		GameTooltip:SetOwner(self, 'ANCHOR_RIGHT')
	end
end

--search
function ItemSlot:UpdateSearch()
	local shouldFade = false
	local search = self:GetItemSearch()

	if search and search ~= '' then
		local itemLink = self:GetItem()
		shouldFade = not(itemLink and ItemSearch:Find(itemLink, search))
	end

	if shouldFade then
		self:SetAlpha(0.4)
		SetItemButtonDesaturated(self, true)
		self.border:Hide()
	else
		self:SetAlpha(1)
		self:UpdateLocked()
		self:UpdateBorder()
		self:UpdateSlotColor()
	end
end

function ItemSlot:GetItemSearch()
	return Bagnon.Settings:GetTextSearch()
end

--bag search
function ItemSlot:UpdateBagSearch()
	local search = self:GetBagSearch()
	if self:GetBag() == search then
		self:LockHighlight()
	else
		self:UnlockHighlight()
	end
end

function ItemSlot:GetBagSearch()
	return self:GetSettings():GetBagSearch()
end



--[[ Accessor Methods ]]--

function ItemSlot:SetFrameID(frameID)
	if self:GetFrameID() ~= frameID then
		self.frameID = frameID
		self:Update()
	end
end

function ItemSlot:GetFrameID()
	return self.frameID
end

function ItemSlot:GetSettings()
	return Bagnon.FrameSettings:Get(self:GetFrameID())
end

function ItemSlot:GetPlayer()
	return self:GetSettings():GetPlayerFilter()
end

function ItemSlot:GetBag()
	return self:GetParent() and self:GetParent():GetID() or 1
end

function ItemSlot:IsSlot(bag, slot)
	return self:GetBag() == bag and self:GetID() == slot
end

function ItemSlot:IsCached()
	return Bagnon.BagSlotInfo:IsCached(self:GetPlayer(), self:GetBag())
end

function ItemSlot:IsBank()
	return Bagnon.BagSlotInfo:IsBank(self:GetBag())
end

function ItemSlot:IsBankSlot()
	local bag = self:GetBag()
	return Bagnon.BagSlotInfo:IsBank(bag) or Bagnon.BagSlotInfo:IsBankBag(bag)
end

function ItemSlot:IsReagentBank()
	return Bagnon.BagSlotInfo:IsReagents(self:GetBag())
end

function ItemSlot:AtBank()
	return Bagnon.PlayerInfo:AtBank()
end

function ItemSlot:GetItemSlotInfo()
	local texture, count, locked, quality, readable, lootable, link = Bagnon.ItemSlotInfo:GetItemInfo(self:GetPlayer(), self:GetBag(), self:GetID())
	return texture, count, locked, quality, readable, lootable, link
end


--[[ Item Type Highlighting ]]--

function ItemSlot:HighlightingItemsByQuality()
	return Bagnon.Settings:HighlightingItemsByQuality()
end

function ItemSlot:HighlightingQuestItems()
	return Bagnon.Settings:HighlightingQuestItems()
end

function ItemSlot:GetHighlightAlpha()
	return Bagnon.Settings:GetHighlightOpacity()
end

--returns true if the item is a quest item or not
--in 3.3, includes a second return to determine if the item is a quest starter for a quest the player lacks
local QUEST_ITEM_SEARCH = string.format('t:%s|%s', GetItemClassInfo(12) or 'quest', 'quest')

if hasBlizzQuestHighlight() then
	function ItemSlot:IsQuestItem()
		local itemLink = self:GetItem()
		if not itemLink then
			return false, false
		end

		if self:IsCached() then
			return ItemSearch:Find(itemLink, QUEST_ITEM_SEARCH), false
		else
			local isQuestItem, questID, isActive = GetContainerItemQuestInfo(self:GetBag(), self:GetID())
			return isQuestItem, (questID and not isActive)
		end
	end
else
	function ItemSlot:IsQuestItem()
		local itemLink = self:GetItem()
		if not itemLink then
			return false
		end

		return ItemSearch:Find(itemLink, QUEST_ITEM_SEARCH)
	end
end


--[[ Item Slot Coloring ]]--

function ItemSlot:IsAmmoBagSlot()
	return Bagnon.BagSlotInfo:IsAmmoBag(self:GetPlayer(), self:GetBag())
end

function ItemSlot:GetAmmoSlotColor()
	return Bagnon.Settings:GetItemSlotColor('ammo')
end

function ItemSlot:IsTradeBagSlot()
	return Bagnon.BagSlotInfo:IsTradeBag(self:GetPlayer(), self:GetBag())
end

function ItemSlot:GetTradeSlotColor()
	return Bagnon.Settings:GetItemSlotColor('trade')
end

function ItemSlot:IsShardBagSlot()
	return Bagnon.BagSlotInfo:IsShardBag(self:GetPlayer(), self:GetBag())
end

function ItemSlot:GetShardSlotColor()
	return Bagnon.Settings:GetItemSlotColor('shard')
end

function ItemSlot:IsKeyRingSlot()
	return Bagnon.BagSlotInfo:IsKeyRing(self:GetBag())
end

function ItemSlot:GetKeyringSlotColor()
	return Bagnon.Settings:GetItemSlotColor('keyring')
end

function ItemSlot:ColoringBagSlots()
	return Bagnon.Settings:ColoringBagSlots()
end


--[[ Empty Slot Visibility ]]--

function ItemSlot:ShowingEmptyItemSlotTexture()
	return Bagnon.Settings:ShowingEmptyItemSlotTextures()
end


--[[ Delicious Hacks ]]--

-- dummy slot - A hack, used to provide a tooltip for cached items without tainting other item code
function ItemSlot:GetDummyItemSlot()
	ItemSlot.dummySlot = ItemSlot.dummySlot or ItemSlot:CreateDummyItemSlot()
	return ItemSlot.dummySlot
end

function ItemSlot:CreateDummyItemSlot()
	local slot = CreateFrame('Button')
	slot:RegisterForClicks('anyUp')
	slot:SetToplevel(true)
	slot:Hide()

	local function Slot_OnEnter(self)
		local parent = self:GetParent()
		parent:LockHighlight()

		if parent:IsCached() and parent:GetItem() then
			ItemSlot.AnchorTooltip(self)
			GameTooltip:SetHyperlink(parent:GetItem())
			GameTooltip:Show()
		end
	end

	local function Slot_OnLeave(self)
		GameTooltip:Hide()
		self:Hide()
	end

	local function Slot_OnHide(self)
		local parent = self:GetParent()
		if parent then
			parent:UnlockHighlight()
		end
	end

	local function Slot_OnClick(self, button)
		self:GetParent():OnModifiedClick(button)
	end

	slot.UpdateTooltip = Slot_OnEnter
	slot:SetScript('OnClick', Slot_OnClick)
	slot:SetScript('OnEnter', Slot_OnEnter)
	slot:SetScript('OnLeave', Slot_OnLeave)
	slot:SetScript('OnShow', Slot_OnEnter)
	slot:SetScript('OnHide', Slot_OnHide)

	return slot
end


--dummy bag, a hack to enforce the internal blizzard rule that item:GetParent():GetID() == bagID
function ItemSlot:GetDummyBag(parent, bag)
	local dummyBags = parent.dummyBags

	--metatable magic to create a new frame on demand
	if not dummyBags then
		dummyBags = setmetatable({}, {
			__index = function(t, k)
				local f = CreateFrame('Frame', nil, parent)
				f:SetID(k)
				t[k] = f
				return f
			end
		})
		parent.dummyBags = dummyBags
	end

	return dummyBags[bag]
end