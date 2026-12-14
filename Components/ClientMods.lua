-- Bagshui Client Mods
-- Exposes: BsClientMods (and Bagshui.components.ClientMods)
--
-- Optional integration with community client mods. Every feature in here is
-- strictly additive: when a mod is missing, Bagshui behaves exactly as it did
-- before and nothing in this file raises an error (all mod calls are pcall-wrapped).
--
-- Supported mods:
-- - SuperWoW      : file import/export (ImportFile/ExportFile), charges (see Inventory.Cache.lua).
-- - Nampower      : item level via GetItemStatsField(), CustomData file import/export fallback.
-- - ClassicAPI    : quest-starter detection via C_Container.GetContainerItemQuestInfo(), memory report.
-- - UnitXP_SP3    : taskbar flash when bags fill while the game is in the background.
-- - VanillaHelpers: file import/export fallback (ReadFile/WriteFile).
-- - WeirdUtils    : detected via GetWeirdUtilsVersion() (no bag-related Lua API used).

Bagshui:AddComponent(function()
  local ClientMods = {
    -- Detection results. `true` when the mod's Lua surface was found.
    superwow = false,
    nampower = false,
    classicapi = false,
    unitxp = false,
    vanillahelpers = false,
    weirdutils = false,

    -- Human-readable version strings (when the mod exposes one).
    versions = {},

    -- Capability flags. These are what the rest of Bagshui should test.
    canGetItemLevel = false,
    canGetItemLevelNampower = false,
    canGetItemLevelClassicApi = false,
    canGetQuestInfo = false,
    canGetEquipmentSetInfo = false,
    canGetSellPrice = false,
    canGetItemSet = false,
    canDirectMoveItems = false,
    canNotify = false,
    canReadWriteFiles = false,
    canUseNampowerFiles = false,
    postWorldDetected = false,

    -- Caches (item IDs never change level, sell price, or item set).
    itemLevelCache = {},
    sellPriceCache = {},
    itemSetCache = {},

    -- Last time the bags-full notification was sent.
    lastNotifyTime = 0,
  }
  Bagshui.environment.BsClientMods = ClientMods
  Bagshui.components.ClientMods = ClientMods

  -- Seconds between bags-full notifications.
  local NOTIFY_THROTTLE = 60

  --- Call a function inside pcall and return only its first result (or nil on error).
  ---@param func function
  ---@param a1 any?
  ---@param a2 any?
  ---@param a3 any?
  ---@return any
  local function safeCall(func, a1, a2, a3)
    if type(func) ~= "function" then
      return nil
    end
    local ok, result = pcall(func, a1, a2, a3)
    if ok then
      return result
    end
    return nil
  end

  --- Detect which client mods are present. Safe to call repeatedly.
  function ClientMods:Detect()
    -- SuperWoW (DLL injection; re-check globals in case initialization completed late).
    local hasSuperWow = (
      Bagshui.environment.BS_SUPER_WOW_LOADED
      or _G.BS_SUPER_WOW_LOADED
      or (_G.SUPERWOW_VERSION ~= nil)
      or (type(_G.SetAutoloot) == "function")
    ) and true or false
    if hasSuperWow then
      Bagshui.environment.BS_SUPER_WOW_LOADED = true
    end
    self.superwow = hasSuperWow
    self.versions.superwow = self.superwow and tostring(_G.SUPERWOW_VERSION or "?") or nil

    -- Nampower.
    self.nampower = (type(_G.GetNampowerVersion) == "function")
    self.nampowerMajor = 0
    if self.nampower then
      local ok, major, minor, patch = pcall(_G.GetNampowerVersion)
      if ok and major then
        self.nampowerMajor = tonumber(major) or 0
        if self.nampowerMajor >= 9999 then
          self.versions.nampower = "dev build"
        else
          self.versions.nampower = tostring(major) .. "." .. tostring(minor or 0) .. "." .. tostring(patch or 0)
        end
      else
        self.versions.nampower = "?"
      end
    else
      self.versions.nampower = nil
    end

    -- ClassicAPI (CLASSIC_API_VERSION is X*10000 + Y*100 + Z).
    local capiVersion = tonumber(_G.CLASSIC_API_VERSION)
    self.classicapi = (capiVersion ~= nil)
    if capiVersion then
      if capiVersion >= 99999999 then
        self.versions.classicapi = "dev build"
      else
        local major = math.floor(capiVersion / 10000)
        local minor = math.floor((capiVersion - major * 10000) / 100)
        local patch = capiVersion - major * 10000 - minor * 100
        self.versions.classicapi = major .. "." .. minor .. "." .. patch
      end
    else
      self.versions.classicapi = nil
    end

    -- UnitXP_SP3: the mod's documented existence check is pcall(UnitXP, "nop", "nop").
    self.unitxp = false
    self.versions.unitxp = nil
    if type(_G.UnitXP) == "function" then
      local ok = pcall(_G.UnitXP, "nop", "nop")
      self.unitxp = ok and true or false
      if self.unitxp then
        local tagOk, tag = pcall(_G.UnitXP, "version", "tag")
        if tagOk and type(tag) == "string" and tag ~= "" then
          self.versions.unitxp = tag
        end
      end
    end

    -- VanillaHelpers: ReadFile/WriteFile are generic names, so also require a more distinctive function.
    self.vanillahelpers = (
      type(_G.ReadFile) == "function"
      and type(_G.WriteFile) == "function"
      and type(_G.GetItemDisplayID) == "function"
    )

    -- WeirdUtils: exposes GetWeirdUtilsVersion() -> { module = version }.
    self.weirdutils = (type(_G.GetWeirdUtilsVersion) == "function")
    if self.weirdutils then
      local ok, mods = pcall(_G.GetWeirdUtilsVersion)
      if ok and type(mods) == "table" then
        local names = {}
        for modName, _ in pairs(mods) do
          table.insert(names, tostring(modName))
        end
        table.sort(names)
        self.versions.weirdutils = table.getn(names) > 0 and table.concat(names, ", ") or "loaded"
      else
        self.versions.weirdutils = "?"
      end
    else
      self.versions.weirdutils = nil
    end

    -- Capabilities.
    self.canGetItemLevelNampower = self.nampower
      and (type(_G.GetItemStatsField) == "function" or type(_G.GetItemLevel) == "function")
    self.canGetItemLevelClassicApi = self.classicapi
      and type(_G.C_Item) == "table"
      and type(_G.C_Item.GetItemInfo) == "function"
    self.canGetItemLevel = self.canGetItemLevelNampower or self.canGetItemLevelClassicApi
    self.canGetQuestInfo = self.classicapi
      and type(_G.C_Container) == "table"
      and type(_G.C_Container.GetContainerItemQuestInfo) == "function"
      and type(_G.C_Container.GetContainerItemID) == "function"
    self.canGetEquipmentSetInfo = self.classicapi
      and type(_G.C_Container) == "table"
      and type(_G.C_Container.GetContainerItemEquipmentSetInfo) == "function"
      and type(_G.C_Container.GetContainerItemID) == "function"
    self.canGetSellPrice = self.classicapi
      and type(_G.C_Item) == "table"
      and type(_G.C_Item.GetItemSellPriceByID) == "function"
    self.canGetItemSet = self.classicapi
      and type(_G.C_Item) == "table"
      and type(_G.C_Item.GetItemSetIDByID) == "function"
      and type(_G.C_Item.GetItemSetInfo) == "function"
    self.canDirectMoveItems = self.classicapi
      and type(_G.C_Container) == "table"
      and type(_G.C_Container.SwapItems) == "function"
      and type(_G.C_Container.MoveItem) == "function"
    self.canNotify = self.unitxp
    self.canUseNampowerFiles = self.nampower
      and type(_G.WriteCustomFile) == "function"
      and type(_G.ReadCustomFile) == "function"
    self.canReadWriteFiles = (
      (type(_G.ExportFile) == "function" and type(_G.ImportFile) == "function")
      or self.vanillahelpers
      or self.canUseNampowerFiles
    )
  end

  --#region Item level (Nampower / ClassicAPI fallback)

  --- Get an item's item level via Nampower's `GetItemStatsField()` or ClassicAPI's `C_Item.GetItemInfo()`.
  --- Vanilla's own API has no item level.
  ---@param itemId number|string
  ---@return number? itemLevel # `nil` when unavailable (no Nampower/ClassicAPI, unknown item, bad data).
  function ClientMods:GetItemLevel(itemId)
    if not self.canGetItemLevel then
      return nil
    end
    itemId = tonumber(itemId)
    if not itemId or itemId <= 0 then
      return nil
    end
    local cached = self.itemLevelCache[itemId]
    if cached ~= nil then
      -- `false` is stored for items that explicitly returned 0 so we don't keep asking.
      return cached or nil
    end

    local ok, level
    if self.canGetItemLevelNampower then
      -- Nampower v5.0+ GetItemLevel() returns nil on cache miss and queries the server safely;
      -- fall back to GetItemStatsField() for older Nampower builds.
      local rawLevel
      if (self.nampowerMajor or 0) >= 5 and type(_G.GetItemLevel) == "function" then
        ok, rawLevel = pcall(_G.GetItemLevel, itemId)
        level = ok and tonumber(rawLevel) or nil
      end
      if (not level or level <= 0) and type(_G.GetItemStatsField) == "function" then
        ok, rawLevel = pcall(_G.GetItemStatsField, itemId, "itemLevel")
        level = ok and tonumber(rawLevel) or nil
      end
      if level and level > 0 then
        self.itemLevelCache[itemId] = level
        return level
      end
    end

    if self.canGetItemLevelClassicApi then
      -- ClassicAPI C_Item.GetItemInfo returns itemLevel as the 4th value.
      local capiOk, _, _, _, capiLevel = pcall(_G.C_Item.GetItemInfo, itemId)
      local parsed = capiOk and tonumber(capiLevel) or nil
      if parsed and parsed > 0 then
        self.itemLevelCache[itemId] = parsed
        return parsed
      end
      if capiOk and parsed == 0 then
        ok = true
        level = 0
      end
    end

    -- Only cache `false` when a lookup succeeded with 0 (explicitly no item level);
    -- if nil (e.g. uncached item) or pcall failed, allow retrying later.
    if ok and level == 0 then
      self.itemLevelCache[itemId] = false
    end
    return nil
  end

  --#endregion Item level

  --#region Direct container moves (ClassicAPI)

  --- Swap two container slots without touching the cursor.
  ---@param srcBag number
  ---@param srcSlot number
  ---@param dstBag number
  ---@param dstSlot number
  ---@return boolean sent
  function ClientMods:SwapContainerItems(srcBag, srcSlot, dstBag, dstSlot)
    if not self.canDirectMoveItems or not srcBag or not srcSlot or not dstBag or not dstSlot then
      return false
    end
    local ok, sent = pcall(_G.C_Container.SwapItems, srcBag, srcSlot, dstBag, dstSlot)
    return (ok and sent == true) and true or false
  end

  --- Atomically move `count` items from one container slot to another without touching the cursor.
  ---@param srcBag number
  ---@param srcSlot number
  ---@param dstBag number
  ---@param dstSlot number
  ---@param count number
  ---@return boolean sent
  function ClientMods:MoveContainerItem(srcBag, srcSlot, dstBag, dstSlot, count)
    if not self.canDirectMoveItems or not srcBag or not srcSlot or not dstBag or not dstSlot then
      return false
    end
    count = tonumber(count)
    if not count or count < 1 or count > 255 then
      return false
    end
    local ok, sent = pcall(_G.C_Container.MoveItem, srcBag, srcSlot, dstBag, dstSlot, count)
    return (ok and sent == true) and true or false
  end

  --#endregion Direct container moves

  --#region Quest info (ClassicAPI)

  --- Determine whether the item in a bag slot starts a quest the player hasn't accepted.
  --- The slot is validated against the expected item ID so that stale or other-character
  --- data (offline bank, etc.) never produces a false positive.
  ---@param bagNum number
  ---@param slotNum number
  ---@param expectedItemId number? If provided, the live slot must hold this item.
  ---@return boolean? startsQuest # `nil` when unavailable/unknown.
  ---@return boolean? isQuestItem
  function ClientMods:GetQuestStarterInfo(bagNum, slotNum, expectedItemId)
    if not self.canGetQuestInfo or not bagNum or not slotNum then
      return nil
    end
    local liveId = safeCall(_G.C_Container.GetContainerItemID, bagNum, slotNum)
    if not liveId or (expectedItemId and tonumber(expectedItemId) ~= liveId) then
      return nil
    end
    local info = safeCall(_G.C_Container.GetContainerItemQuestInfo, bagNum, slotNum)
    if type(info) ~= "table" then
      return nil
    end
    return (info.questID ~= nil and not info.isActive), (info.isQuestItem and true or false)
  end

  --#endregion Quest info

  --#region Equipment Sets, Sell Price & Item Sets (ClassicAPI)

  --- Determine whether the item in a container slot belongs to any ClassicAPI Equipment Set.
  --- Validated against `expectedItemId` so offline/other-character slots never false-positive.
  ---@param bagNum number
  ---@param slotNum number
  ---@param expectedItemId number?
  ---@return boolean inSet
  ---@return string? setList Comma-separated set names when `inSet` is true.
  function ClientMods:GetEquipmentSetInfo(bagNum, slotNum, expectedItemId)
    if not self.canGetEquipmentSetInfo or not bagNum or not slotNum then
      return false, nil
    end
    local liveId = safeCall(_G.C_Container.GetContainerItemID, bagNum, slotNum)
    if not liveId or (expectedItemId and tonumber(expectedItemId) ~= liveId) then
      return false, nil
    end
    local ok, inSet, setList = pcall(_G.C_Container.GetContainerItemEquipmentSetInfo, bagNum, slotNum)
    if ok and inSet then
      return true, (type(setList) == "string" and setList ~= "") and setList or nil
    end
    return false, nil
  end

  --- Get an item's unit vendor sell price in copper via ClassicAPI `C_Item.GetItemSellPriceByID()`.
  ---@param itemId number|string
  ---@return number? copper # `nil` when unavailable or not yet cached; `0` when unsellable.
  function ClientMods:GetItemSellPrice(itemId)
    if not self.canGetSellPrice then
      return nil
    end
    itemId = tonumber(itemId)
    if not itemId or itemId <= 0 then
      return nil
    end
    local cached = self.sellPriceCache[itemId]
    if cached ~= nil then
      return cached
    end
    local ok, rawPrice = pcall(_G.C_Item.GetItemSellPriceByID, itemId)
    local price = ok and tonumber(rawPrice) or nil
    if price and price >= 0 then
      self.sellPriceCache[itemId] = price
      return price
    end
    return nil
  end

  --- Format a copper value as a readable gold/silver/copper string (e.g. `1g 25s 50c`).
  ---@param copper number
  ---@return string
  function ClientMods:FormatCopper(copper)
    copper = math.floor(tonumber(copper) or 0)
    if copper <= 0 then
      return "0c"
    end
    local g = math.floor(copper / 10000)
    local s = math.floor(math.mod(copper, 10000) / 100)
    local c = math.mod(copper, 100)
    local parts = {}
    if g > 0 then
      table.insert(parts, g .. "g")
    end
    if s > 0 or g > 0 then
      table.insert(parts, s .. "s")
    end
    table.insert(parts, c .. "c")
    return table.concat(parts, " ")
  end

  --- Get an item's DBC Item Set ID and localized name via ClassicAPI.
  ---@param itemId number|string
  ---@return number? setId
  ---@return string? setName
  function ClientMods:GetItemSetInfo(itemId)
    if not self.canGetItemSet then
      return nil, nil
    end
    itemId = tonumber(itemId)
    if not itemId or itemId <= 0 then
      return nil, nil
    end
    local cached = self.itemSetCache[itemId]
    if cached ~= nil then
      if cached == false then
        return nil, nil
      end
      return cached.id, cached.name
    end
    local ok, setId = pcall(_G.C_Item.GetItemSetIDByID, itemId)
    setId = ok and tonumber(setId) or nil
    if setId and setId > 0 then
      local infoOk, info = pcall(_G.C_Item.GetItemSetInfo, setId)
      local setName = (infoOk and type(info) == "table" and type(info.name) == "string") and info.name or nil
      self.itemSetCache[itemId] = { id = setId, name = setName }
      return setId, setName
    end
    -- Only cache `false` when the item itself is already cached in the client WDB.
    if ok and setId == nil and type(_G.GetItemInfo) == "function" and _G.GetItemInfo(itemId) ~= nil then
      self.itemSetCache[itemId] = false
    end
    return nil, nil
  end

  --#endregion Equipment Sets, Sell Price & Item Sets

  --#region File I/O (SuperWoW / VanillaHelpers)

  --- Reduce a user-supplied name to something safe to use as a file name.
  ---@param name string?
  ---@return string? sanitized # `nil` if nothing usable remains.
  function ClientMods:SanitizeFileName(name)
    if type(name) ~= "string" then
      return nil
    end
    name = string.gsub(name, "%.txt$", "")
    if string.len(name) == 0 or string.len(name) > 48 or string.find(name, "[^%w_%-]") then
      return nil
    end
    return "Bagshui_" .. name .. ".txt"
  end

  --- Read a text file using whichever mod provides it.
  ---@param fileName string Already-sanitized file name.
  ---@return string? text
  function ClientMods:ReadTextFile(fileName)
    local text
    if type(_G.ImportFile) == "function" then
      text = safeCall(_G.ImportFile, fileName)
    end
    if (type(text) ~= "string" or text == "") and self.vanillahelpers then
      text = safeCall(_G.ReadFile, fileName)
    end
    if (type(text) ~= "string" or text == "") and self.canUseNampowerFiles then
      text = safeCall(_G.ReadCustomFile, fileName)
    end
    if type(text) == "string" and text ~= "" then
      return text
    end
    return nil
  end

  --- Write a text file using whichever mod provides it, and verify by reading it back.
  ---@param fileName string Already-sanitized file name.
  ---@param text string
  ---@return boolean success
  ---@return string? via Name of the mod that completed the write.
  function ClientMods:WriteTextFile(fileName, text)
    if type(text) ~= "string" or text == "" then
      return false
    end
    if type(_G.ExportFile) == "function" then
      pcall(_G.ExportFile, fileName, text)
      if safeCall(_G.ImportFile, fileName) == text then
        return true, (self.superwow and "SuperWoW" or (self.nampower and "Nampower" or "ExportFile"))
      end
    end
    if self.vanillahelpers then
      -- The write-mode argument isn't documented by VanillaHelpers; "w" is the conventional value.
      pcall(_G.WriteFile, fileName, "w", text)
      if safeCall(_G.ReadFile, fileName) == text then
        return true, "VanillaHelpers"
      end
    end
    if self.canUseNampowerFiles then
      pcall(_G.WriteCustomFile, fileName, text, "w")
      if safeCall(_G.ReadCustomFile, fileName) == text then
        return true, "Nampower"
      end
    end
    return false
  end

  --#endregion File I/O

  --#region Bags-full notification (UnitXP_SP3)

  --- Flash the taskbar icon (only effective while the game is in the background).
  function ClientMods:NotifyBagsFull()
    if not self.canNotify then
      return
    end
    local now = _G.GetTime()
    if now - self.lastNotifyTime < NOTIFY_THROTTLE then
      return
    end
    self.lastNotifyTime = now
    pcall(_G.UnitXP, "notify", "taskbarIcon")
  end

  --#endregion Bags-full notification

  --- Produce lines describing client mod status (used by the game report and `/bagshui mods`).
  ---@return string[] lines
  function ClientMods:Describe()
    local lines = {}
    local function add(label, present, version, usedFor)
      table.insert(
        lines,
        label .. ": " .. (present and ("Yes" .. (version and (" (" .. version .. ")") or "")) or "No") .. usedFor
      )
    end
    add("SuperWoW", self.superwow, self.versions.superwow, " - item charges, file import/export")
    add("Nampower", self.nampower, self.versions.nampower, " - item level rule & tooltip, CustomData file fallback")
    add("ClassicAPI", self.classicapi, self.versions.classicapi, " - quest-starter/equipment-set/item-set/sell-price rules, direct restack/move, ilvl fallback, cache preload, memory report")
    add("UnitXP_SP3", self.unitxp, self.versions.unitxp, " - bags-full taskbar flash")
    add("VanillaHelpers", self.vanillahelpers, nil, " - file import/export fallback")
    add("WeirdUtils", self.weirdutils, self.versions.weirdutils, " - detected (no bag-related API used)")
    return lines
  end

  -- Detect immediately so that rule functions (loaded later) can use the capability
  -- flags in their `conditional` checks.
  ClientMods:Detect()

  --- Event handling: re-detect at login / first world entry (a mod may have finished
  --- initializing late) and watch for the "inventory is full" error.
  ---@param event string WoW API event.
  ---@param arg1 any First event argument.
  function ClientMods:OnEvent(event, arg1)
    if event == "PLAYER_LOGIN" then
      self:Detect()
    elseif event == "PLAYER_ENTERING_WORLD" then
      if not self.postWorldDetected then
        self.postWorldDetected = true
        self:Detect()
      end
    elseif event == "UI_ERROR_MESSAGE" and arg1 and arg1 == _G.ERR_INV_FULL then
      self:NotifyBagsFull()
    end
  end
  Bagshui:RegisterEvent("PLAYER_LOGIN", ClientMods)
  Bagshui:RegisterEvent("PLAYER_ENTERING_WORLD", ClientMods)
  Bagshui:RegisterEvent("UI_ERROR_MESSAGE", ClientMods)

  -- Slash command: /bagshui mods
  BsSlash:AddHandler("Mods", function()
    for _, line in ipairs(ClientMods:Describe()) do
      Bagshui:PrintBare(line)
    end
  end, true)
end)
