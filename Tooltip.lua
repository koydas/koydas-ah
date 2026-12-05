-- Koydas - AH: "Auction" line in item tooltips, below the game's
-- own "Sell price". The price is the lowest unit buyout from your last AH
-- scan, times the stack size when the tooltip is for a stack (bags, bank,
-- mail...). No line when the item was never scanned or had no auctions.
--
-- Same rule as the rest of the addon (ADR 0002, ADR 0010): the tooltip is
-- only given an extra line from a post-hook, after the game has filled it.
-- It is never shown, hidden, moved or resized from here.
local _, ns = ...

local LABEL = "Auction: "
local GetContainerItemInfo = (C_Container and C_Container.GetContainerItemInfo) or GetContainerItemInfo

-- Size of the stack the tooltip is about, read from the item button that
-- owns the tooltip (bags, bank, mail, merchant...). 1 when unknown, for
-- example for an item link from the chat.
local function StackSize(tooltip, id)
	local ok, owner = pcall(tooltip.GetOwner, tooltip)
	if not ok or type(owner) ~= "table" or (owner.IsForbidden and owner:IsForbidden()) then return 1 end
	local n = tonumber(owner.count)
	if n and n > 1 then return n end
	-- Bag slot: the button's ID is the slot, its parent's ID the bag. Only
	-- trusted when that slot holds this very item (other buttons have IDs too).
	local parent = owner.GetParent and owner:GetParent()
	if GetContainerItemInfo and owner.GetID and parent and parent.GetID then
		local info = { pcall(GetContainerItemInfo, parent:GetID(), owner:GetID()) }
		if info[1] then
			local itemID
			if type(info[2]) == "table" then
				n, itemID = info[2].stackCount, info[2].itemID
			else
				n, itemID = info[3], info[11] -- texture, count, ..., itemID
			end
			n = tonumber(n)
			if itemID == id and n and n > 1 then return n end
		end
	end
	return 1
end

local function AddPrice(tooltip, id)
	if not id or not ns.db or not tooltip.AddLine then return end
	local ah = ns.db.prices[id]
	if not ah or not ah.p then return end
	tooltip:AddLine(LABEL .. ns.Money(ah.p * StackSize(tooltip, id)), 1, 1, 1)
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
	-- Modern tooltip data: one call per item tooltip, after its lines.
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
		AddPrice(tooltip, data and data.id)
	end)
else
	-- Older clients: OnTooltipSetItem may fire more than once for one item:
	-- one line per item until the tooltip is cleared.
	local done = {}
	local function Hook(tooltip)
		if not tooltip or not tooltip.HookScript then return end
		tooltip:HookScript("OnTooltipSetItem", function(self)
			if done[self] then return end
			local _, link = self:GetItem()
			local id = link and ns.ItemIDFromLink(link)
			if id then
				done[self] = true
				AddPrice(self, id)
			end
		end)
		tooltip:HookScript("OnTooltipCleared", function(self) done[self] = nil end)
	end
	Hook(GameTooltip)
	Hook(ItemRefTooltip)
end
