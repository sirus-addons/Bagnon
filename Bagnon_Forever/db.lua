--[[
	Database.lua
		BagnonForever's implementation of BagnonDB
--]]

BagnonDB = CreateFrame('GameTooltip', 'BagnonDB', nil, 'GameTooltipTemplate')
BagnonDB:SetScript('OnEvent', function(self, event, arg1)
	if arg1 == 'Bagnon_Forever' then
		self:UnregisterEvent('ADDON_LOADED')
		self:Initialize()
	end
end)
BagnonDB:RegisterEvent('ADDON_LOADED')

--constants
local L = BAGNON_FOREVER_LOCALS
local CURRENT_VERSION = GetAddOnMetadata('Bagnon_Forever', 'Version')
local NUM_EQUIPMENT_SLOTS = 19

--locals
local currentPlayer = UnitName('player') --the name of the current player that's logged on
local currentRealm = GetRealmName() --what currentRealm we're on
local playerList --a sorted list of players


--[[ Local Functions ]]--

local function ToIndex(bag, slot)
	if tonumber(bag) then
		return (bag < 0 and bag*100 - slot) or bag*100 + slot
	end
	return bag .. slot
end

local function ToBagIndex(bag)
	return (tonumber(bag) and bag*100) or bag
end

--returns the full item link only for items that have enchants/suffixes, otherwise returns the item's ID
local function ToShortLink(link)
	if type(link) ~= 'string' then return end
	local item = link:match('item:([%d:%-]+)') or link:match('^%d+$')
	if not item then return end
	local id, enchant, a, b, c, d, suffix, unique, _, upgrade, extra = strsplit(':', item)
	if not tonumber(id) then return end
	if (tonumber(upgrade) or 0) ~= 0 or (tonumber(extra) or 0) ~= 0 then return 'item:' .. item end
	if (tonumber(enchant) or 0) == 0 and (tonumber(a) or 0) == 0 and (tonumber(b) or 0) == 0
		and (tonumber(c) or 0) == 0 and (tonumber(d) or 0) == 0 and (tonumber(suffix) or 0) == 0 then
		return id
	end
	return format('item:%s:%d:%d:%d:%d:%d:%d:%d', id, tonumber(enchant) or 0, tonumber(a) or 0,
		tonumber(b) or 0, tonumber(c) or 0, tonumber(d) or 0, tonumber(suffix) or 0, tonumber(unique) or 0)
end

local function GetBagSize(bag)
	if bag == KEYRING_CONTAINER then
		return GetKeyRingSize and GetKeyRingSize() or 0
	end
	if bag == 'e' then
		return NUM_EQUIPMENT_SLOTS
	end
	if bag == REAGENTBANK_CONTAINER and not IsReagentBankUnlocked() then
		return 0
	end
	return GetContainerNumSlots(bag)
end


--[[ Addon Loading ]]--

function BagnonDB:Initialize()
	self:LoadSettings()

	self:SetScript('OnEvent', function(self, event, ...)
		if self[event] then
			self[event](self, event, ...)
		end
	end)

	if IsLoggedIn() then
		self:PLAYER_LOGIN()
	else
		self:RegisterEvent('PLAYER_LOGIN')
	end
end

function BagnonDB:LoadSettings()
	if type(BagnonForeverDB) ~= 'table' then BagnonForeverDB = {} end
	if BagnonForeverDB.version ~= CURRENT_VERSION then
		if BagnonForeverDB.version then self:UpdateSettings() end
		BagnonForeverDB.version = CURRENT_VERSION
	end

	self.db = BagnonForeverDB
	if not self.db[currentRealm] then
		self.db[currentRealm] = {}
	end
	self.rdb = self.db[currentRealm]

	if not self.rdb[currentPlayer] then
		self.rdb[currentPlayer] = {}
	end
	self.pdb = self.rdb[currentPlayer]
end

function BagnonDB:UpdateSettings()
end

function BagnonDB:UpdateVersion()
	BagnonForeverDB.version = CURRENT_VERSION
	print(format('BagnonForever: Updated to v%s', BagnonForeverDB.version))
end


--[[  Events ]]--

function BagnonDB:PLAYER_LOGIN()
	self.pdb.class = select(2, UnitClass('player'))
	self:SaveMoney()
	for bag = BACKPACK_CONTAINER, NUM_BAG_SLOTS do self:UpdateBag(bag) end
	if GetKeyRingSize then self:UpdateBag(KEYRING_CONTAINER) end
	self:SaveEquipment()
	self:SaveNumBankSlots()

	self:RegisterEvent('BANKFRAME_OPENED')
	self:RegisterEvent('BANKFRAME_CLOSED')
	self:RegisterEvent('PLAYER_MONEY')
	self:RegisterEvent('BAG_UPDATE')
	self:RegisterEvent('PLAYERBANKSLOTS_CHANGED')
	self:RegisterEvent('UNIT_INVENTORY_CHANGED')
	self:RegisterEvent('PLAYERBANKBAGSLOTS_CHANGED')
	self:RegisterCustomEvent('PLAYERREAGENTBANKSLOTS_CHANGED')
	self:RegisterCustomEvent('REAGENTBANK_PURCHASED')
	self:RegisterCustomEvent('REAGENTBANK_UPDATE')
end

function BagnonDB:PLAYER_MONEY()
	self:SaveMoney()
end

function BagnonDB:BAG_UPDATE(event, bag)
	if type(bag) ~= 'number' or (bag == KEYRING_CONTAINER and not GetKeyRingSize) then return end
	if bag == REAGENTBANK_CONTAINER then
		self:UpdateReagentBank()
	elseif not(bag == BANK_CONTAINER or bag > NUM_BAG_SLOTS) or self.atBank then
		self:OnBagUpdate(bag)
		self:REAGENTBANK_UPDATE()
	end
end

function BagnonDB:PLAYERBANKSLOTS_CHANGED()
	if self.atBank then
		self:UpdateBag(BANK_CONTAINER)
		self:REAGENTBANK_UPDATE()
	end
end

function BagnonDB:PLAYERREAGENTBANKSLOTS_CHANGED(event, slot)
	self:UpdateReagentBank(slot)
end

function BagnonDB:REAGENTBANK_UPDATE()
	if self.atBank and self.reagentBankSize ~= GetBagSize(REAGENTBANK_CONTAINER) then
		self:UpdateReagentBank()
	end
end

function BagnonDB:REAGENTBANK_PURCHASED()
	self:REAGENTBANK_UPDATE()
end

function BagnonDB:PLAYERBANKBAGSLOTS_CHANGED()
	self:SaveNumBankSlots()
end

function BagnonDB:BANKFRAME_OPENED()
	self.atBank = true

	self:SaveNumBankSlots()
	self:UpdateBag(BANK_CONTAINER)
	for i = 1, GetNumBankSlots() do
		self:UpdateBag(i + NUM_BAG_SLOTS)
	end
	self:UpdateReagentBank()
end

function BagnonDB:BANKFRAME_CLOSED()
	self.atBank = nil
	self.reagentBankSize = nil
end

function BagnonDB:UNIT_INVENTORY_CHANGED(event, unit)
	if unit == 'player' then
		self:SaveEquipment()
	end
end


--[[
	Access  Functions
		Bagnon requires all of these functions to be present when attempting to view cached data
--]]

--[[
	BagnonDB:GetPlayerList()
		returns:
			iterator of all players on this realm with data
		usage:
			for playerName, data in BagnonDB:GetPlayers()
--]]
function BagnonDB:GetPlayerList()
	if(not playerList) then
		playerList = {}

		for player in self:GetPlayers() do
			table.insert(playerList, player)
		end

		--sort by currentPlayer first, then alphabetically
		table.sort(playerList, function(a, b)
			if(a == currentPlayer) then
				return true
			elseif(b == currentPlayer) then
				return false
			end
			return a < b
		end)
	end
	return playerList
end

function BagnonDB:GetPlayers()
	return pairs(self.rdb)
end


--[[
	BagnonDB:GetMoney(player)
		args:
			player (string)
				the name of the player we're looking at.  This is specific to the current realm we're on

		returns:
			(number) How much money, in copper, the given player has
--]]
function BagnonDB:GetMoney(player)
	local playerData = self.rdb[player]
	if playerData then
		return playerData.g or 0
	end
	return 0
end

function BagnonDB:GetClass(player)
	local playerData = self.rdb[player]
	if playerData then
		return playerData.class
	end
end



--[[
	BagnonDB:GetNumBankSlots(player)
		args:
			player (string)
				the name of the player we're looking at.  This is specific to the current realm we're on

		returns:
			(number or nil) How many bank slots the current player has purchased
--]]
function BagnonDB:GetNumBankSlots(player)
	local playerData = self.rdb[player]
	if playerData then
		return playerData.numBankSlots
	end
end


--[[
	BagnonDB:GetBagData(bag, player)
		args:
			player (string)
				the name of the player we're looking at.  This is specific to the current realm we're on
			bag (number)
				the number of the bag we're looking at.

		returns:
			size (number)
				How many items the bag can hold (number)
			hyperlink (string)
				The hyperlink of the bag
			count (number)
				How many items are in the bag.  This is used by ammo and soul shard bags
--]]
function BagnonDB:GetBagData(bag, player)
	local playerDB = self.rdb[player]
	if playerDB then
		if bag == 'e' then return NUM_EQUIPMENT_SLOTS end
		local bagInfo = playerDB[ToBagIndex(bag)]
		if bagInfo then
			local size, link, count = strsplit(',', tostring(bagInfo))
			local hyperLink = (link and select(2, GetItemInfo(link))) or nil
			return tonumber(size), hyperLink, tonumber(count) or 1, link and GetItemIcon(link)
		end
	end
end

--[[
	BagnonDB:GetItemData(bag, slot, player)
		args:
			player (string)
				the name of the player we're looking at.  This is specific to the current realm we're on
			bag (number)
				the number of the bag we're looking at.
			itemSlot (number)
				the specific item slot we're looking at

		returns:
			hyperLink (string)
				The hyperLink of the item
			count (number)
				How many of there are of the specific item
			texture (string)
				The filepath of the item's texture
			quality (number)
				The numeric representaiton of the item's quality: from 0 (poor) to 7 (artifcat)
--]]
function BagnonDB:GetItemData(bag, slot, player)
	local playerDB = self.rdb[player]
	if playerDB then
		local itemInfo = playerDB[ToIndex(bag, slot)]
		if itemInfo then
			local link, count = strsplit(',', itemInfo)
			if link then
				local hyperLink, quality = select(2, GetItemInfo(link))
				return hyperLink, tonumber(count) or 1, GetItemIcon(link), tonumber(quality)
			end
		end
	end
end

--[[
	Returns how many of the specific item id the given player has in the given bag
--]]
function BagnonDB:GetItemCount(itemLink, bag, player)
	local key = ToShortLink(itemLink)
	local data = self.rdb[player]
	if not key or not data then return 0 end
	local total = 0
	local size = self:GetBagData(bag, player) or 0
	for slot = 1, size do
		local info = data[ToIndex(bag, slot)]
		if info then
			local link, count = strsplit(',', tostring(info))
			if link == key then total = total + (tonumber(count) or 1) end
		end
	end
	return total
end

--[[
	Storage Functions
		How we store the data (duh)
--]]


--[[  Storage Functions ]]--

function BagnonDB:SaveMoney()
	self.pdb.g = GetMoney()
end

function BagnonDB:SaveNumBankSlots()
	self.pdb.numBankSlots = GetNumBankSlots()
end

--saves all the player's equipment data information
function BagnonDB:SaveEquipment()
	for slot = 0, NUM_EQUIPMENT_SLOTS do
		local link = GetInventoryItemLink('player', slot)
		local index = ToIndex('e', slot)

		if link then
			local link = ToShortLink(link)
			local count =  GetInventoryItemCount('player', slot)
			count = count > 1 and count or nil

			if(link and count) then
				self.pdb[index] = format('%s,%d', link, count)
			else
				self.pdb[index] = link
			end
		else
			self.pdb[index] = nil
		end
	end
end

--saves data about a specific item the current player has
function BagnonDB:SaveItem(bag, slot)
	local texture, count = GetContainerItemInfo(bag, slot)

	local index = ToIndex(bag, slot)

	local reagent = bag == REAGENTBANK_CONTAINER and count and count > 0
	if texture or reagent then
		local link = ToShortLink(GetContainerItemLink(bag, slot))
		if reagent and not link then
			local itemID = GetContainerItemID(bag, slot)
			if not itemID then return end
			link = tostring(itemID)
		end
		count = count > 1 and count or nil

		if(link and count) then
			self.pdb[index] = format('%s,%d', link, count)
		else
			self.pdb[index] = link
		end
	else
		self.pdb[index] = nil
	end
end

--saves all information about the given bag, EXCEPT the bag's contents
function BagnonDB:SaveBag(bag)
	local data = self.pdb
	local size = GetBagSize(bag)
	local index = ToBagIndex(bag)

	if size > 0 then
		local equipSlot = bag > 0 and ContainerIDToInventoryID(bag)
		local link = equipSlot and ToShortLink(GetInventoryItemLink('player', equipSlot))
		local count = equipSlot and GetInventoryItemCount('player', equipSlot)
		if count and count < 1 then count = nil end

		if(size and link and count) then
			self.pdb[index] = format('%d,%s,%d', size, link, count)
		elseif(size and link) then
			self.pdb[index] = format('%d,%s', size, link)
		else
			self.pdb[index] = size
		end
	else
		self.pdb[index] = nil
	end
end

--saves both relevant information about the given bag, and all information about items in the given bag
function BagnonDB:UpdateBag(bag)
	self:SaveBag(bag)
	for slot = 1, GetBagSize(bag) do
		self:SaveItem(bag, slot)
	end
end

function BagnonDB:UpdateReagentBank(slot)
	if not self.atBank then return end
	local bag = REAGENTBANK_CONTAINER
	local size = GetBagSize(bag)
	local previous = self.reagentBankSize
	self.reagentBankSize = size
	if size == 0 then return end
	if previous == size and type(slot) == 'number' and slot >= 1 and slot <= size then
		self:SaveItem(bag, slot)
	else
		self:UpdateBag(bag)
	end
end

function BagnonDB:OnBagUpdate(bag)
	if bag == BACKPACK_CONTAINER or bag == BANK_CONTAINER then self:SaveBag(bag) end
	if self.atBank then
		for i = 1, (NUM_BAG_SLOTS + GetNumBankSlots()) do
			self:SaveBag(i)
		end
	else
		for i = 1, NUM_BAG_SLOTS do
			self:SaveBag(i)
		end
	end

	for slot = 1, GetBagSize(bag) do
		self:SaveItem(bag, slot)
	end
end


--[[ Removal Functions ]]--

--removes all saved data about the given player
function BagnonDB:RemovePlayer(player, realm)
	local realm = realm or currentRealm
	local rdb = self.db[realm]
	if rdb then
		rdb[player] = nil
	end

	if realm == currentRealm and playerList then
		for i,character in pairs(playerList) do
			if(character == player) then
				table.remove(playerList, i)
				break
			end
		end
	end
end