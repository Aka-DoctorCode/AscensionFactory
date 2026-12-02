-------------------------------------------------------------------------------
-- Project: AscensionFactory
-- Author: Aka-DoctorCode
-- File: ContextMenu.lua
-------------------------------------------------------------------------------
---@diagnostic disable: undefined-global, undefined-field, inject-field

-------------------------------------------------------------------------------
-- 1. INITIALIZATION & NAMESPACE REGISTRATION
-- Objective: Register ContextMenu component in Context and UX namespaces.
-- Variables:
-- MAJOR (string): Namespace identifier for addon library.
-- lib (table): Resolved library instance.
-- Context (table): Object factory table.
-- UX (table): User experience helper table.
-------------------------------------------------------------------------------
local MAJOR = "AscensionFactory"
local lib = LibStub:GetLibrary(MAJOR)
if not lib then return end

local Context = lib.Context
if not Context then return end

local UX = lib.UX or {}
lib.UX = UX

-------------------------------------------------------------------------------
-- 2. CONTEXT MENU FACTORY
-- Objective: Obsidian Cyberpunk styled pop-up context menu for right-click interactions.
-- Variables:
-- options (table): Configuration table (items, minWidth, itemHeight, parent).
-- menu (table): Pop-up frame container.
-------------------------------------------------------------------------------

--- Creates an Obsidian Cyberpunk context menu instance.
--- @param options table Configuration parameters (items array, parent, etc.).
--- @return table menu The created context menu frame.
function Context:createContextMenu(options)
    assert(type(options) == "table", "options table required for createContextMenu")
    assert(options.parent, "options.parent is required for createContextMenu")
    assert(options.name, "options.name is required for createContextMenu")
    assert(type(options.items) == "table" and #options.items > 0, "options.items non-empty table is required for createContextMenu")
    local styles = self.styles
    local ux = lib.UX
    local items = options.items
    local itemHeight = options.itemHeight or 22
    local minWidth = options.minWidth or 160
    local maxWidthLimit = options.maxWidth or 280
    local separatorHeight = 8
    local padX = 5

    -- 2.1 BASE FRAME (REUSING 01FRAME.LUA + UX/Closable)
    local menu = self:createFrame({
        name = options.name,
        parent = options.parent,
        width = minWidth,
        height = 40,
        strata = "TOOLTIP",
        clamped = true,
        showCloseButton = false,
        movable = false,
        closableWithEscape = (options.closableWithEscape ~= false),
        borderColor = styles.colors.border,
        backgroundColor = styles.colors.background,
        borderInset = 1
    })
    menu:SetFrameLevel(700)
    menu:Hide()

    -- Auto-dismiss on click outside
    if ux and ux.registerClickOutside then
        ux:registerClickOutside(menu, function()
            menu:Hide()
        end)
    end

    -- 2.2 POPULATE ITEMS & MEASURE REAL WIDTHS
    local menuLayout = self:createLayoutModel(menu, {
        verticalGap = 2,
        startY = 4,
        bottomPadding = 4,
        responsive = false,
    })
    local createdEntries = {}
    local maxMeasuredWidth = minWidth

    for idx, item in ipairs(items) do
        if item.text == "---" then
            local sepFrame = self:acquireElement("Frame", menu, {
                width = minWidth - (padX * 2),
                height = separatorHeight,
            })
            local line = sepFrame:CreateTexture(nil, "ARTWORK")
            line:SetHeight(1)
            line:SetPoint("LEFT", sepFrame, "LEFT", 1, 0)
            line:SetPoint("RIGHT", sepFrame, "RIGHT", -1, 0)
            line:SetColorTexture(unpack(styles.colors.border or { 0.078, 0.102, 0.141, 1.0 }))
            table.insert(createdEntries, { isSeparator = true, frame = sepFrame })
        else
            local btn = self:createButton({
                name = options.name .. "Item" .. tostring(idx),
                parent = menu,
                width = minWidth - (padX * 2),
                height = itemHeight,
                text = item.text,
                tooltip = item.tooltip,
                trackColors = {
                    normal = { 0, 0, 0, 0 },
                    hover = styles.colors.surfaceHover or { 0.055, 0.075, 0.110, 0.95 },
                    active = styles.colors.primaryActive or { 0.700, 0.220, 0.000, 1.00 },
                    disabled = { 0, 0, 0, 0 }
                },
                borderColors = {
                    normal = { 0, 0, 0, 0 },
                    hover = styles.colors.primary or { 1.0, 0.38, 0.0, 1.0 },
                    active = styles.colors.primaryActive or { 0.700, 0.220, 0.000, 1.00 },
                    disabled = { 0, 0, 0, 0 }
                },
                onClick = function()
                    menu:Hide()
                    local callback = item.func or item.onClick
                    if callback then
                        callback()
                    end
                end
            })

            local btnLabel = btn.label or (btn.GetFontString and btn:GetFontString())
            if btnLabel then
                btnLabel:ClearAllPoints()
                btnLabel:SetPoint("LEFT", btn, "LEFT", 8, 0)
                btnLabel:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
                btnLabel:SetJustifyH("LEFT")
                if btnLabel.SetWordWrap then
                    btnLabel:SetWordWrap(true)
                end
                if item.color then
                    btnLabel:SetTextColor(unpack(item.color))
                end
                local textW = btnLabel:GetStringWidth() or 0
                local neededW = math.ceil(textW) + (padX * 2) + 20
                if neededW > maxMeasuredWidth then
                    maxMeasuredWidth = neededW
                end
            end

            table.insert(createdEntries, { isSeparator = false, frame = btn, label = btnLabel })
        end
    end

    -- 2.3 APPLY FINAL WIDTH, ADAPT HEIGHTS FOR WORD-WRAP & STACK VIA LAYOUTMODEL
    local finalWidth = math.max(minWidth, math.min(maxWidthLimit, maxMeasuredWidth))
    menu:SetWidth(finalWidth)

    local contentWidth = finalWidth - (padX * 2)
    for _, entry in ipairs(createdEntries) do
        entry.frame:SetWidth(contentWidth)
        if not entry.isSeparator and entry.label then
            entry.label:SetWidth(contentWidth - 16)
            local textH = entry.label:GetStringHeight() or 0
            local actualH = math.max(itemHeight, math.ceil(textH) + 8)
            entry.frame:SetHeight(actualH)
        end
        menuLayout:add(entry.frame, { xOffset = padX, gap = 2 })
    end

    menuLayout:recalculateAccumulatedHeight()
    menu:SetHeight(math.max(20, menuLayout.accumulatedHeight))

    return menu
end

Context.CreateContextMenu = Context.createContextMenu

-------------------------------------------------------------------------------
-- 3. UX HELPERS & SHORTCUT API
-- Objective: Quick-display context menus at mouse cursor with standard action helpers.
-------------------------------------------------------------------------------

--- Displays a context menu at the current cursor position.
--- @param parent table The parent frame requesting the menu.
--- @param items table Array of item tables ({ text = "...", func = function() end }).
--- @param config table|nil Optional persistence config (locked, point, x, y) for auto-adding Lock/Reset actions.
--- @return table menu The active context menu frame.
function UX:showContextMenu(parent, items, config)
    local menuItems = {}

    -- 1. Add user-provided items
    if items then
        for _, it in ipairs(items) do
            table.insert(menuItems, it)
        end
    end

    -- 2. Add standard actions if config table is passed
    if config then
        if #menuItems > 0 then
            table.insert(menuItems, { text = "---" })
        end

        UX:addLockButton(menuItems, parent, config)
        UX:addResetPositionButton(menuItems, parent, config)
    end

    -- Close previous active menu if still shown
    if UX.activeContextMenu and UX.activeContextMenu.Hide then
        UX.activeContextMenu:Hide()
    end

    local uiContext = (parent and parent.uiContext) or lib.Context or lib:createContext()
    local menu = uiContext:createContextMenu({
        name = "AscensionFactoryActiveContextMenu",
        parent = _G.UIParent,
        items = menuItems
    })

    UX.activeContextMenu = menu

    -- Position at mouse cursor
    local cursorX, cursorY = GetCursorPosition()
    local scale = _G.UIParent:GetEffectiveScale()
    local posX = (cursorX / scale) + 4
    local posY = (cursorY / scale) - 4

    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", _G.UIParent, "BOTTOMLEFT", posX, posY)
    menu:Show()

    return menu
end

--- Adds a Lock/Unlock Position toggle item to a context menu items table.
--- @param items table The menu items array.
--- @param targetFrame table The frame being locked or unlocked.
--- @param config table|nil Table with a `.locked` boolean property (defaults to targetFrame.positionStorage).
function UX:addLockButton(items, targetFrame, config)
    local pm = lib.PositionManager
    local storage = config or (targetFrame and targetFrame.positionStorage)
    if type(storage) == "string" and pm then
        storage = pm:initPositionStorage(storage)
    end
    if not storage then return end
    table.insert(items, {
        text = storage.locked and "Unlock Position" or "Lock Position",
        tooltip = "",
        func = function()
            storage.locked = not storage.locked
            if targetFrame and targetFrame.SetMovable then
                targetFrame:SetMovable(not storage.locked)
                if targetFrame.EnableMouse then
                    targetFrame:EnableMouse(not storage.locked)
                end
            end
        end
    })
end

--- Adds a Reset Position action item to a context menu items table.
--- Delegates coordinate resetting and application to Core/PositionManager.lua.
--- @param items table The menu items array.
--- @param targetFrame table The frame to reset.
--- @param config table|nil Table with coordinates (.point, .x, .y), defaults to targetFrame.positionStorage.
function UX:addResetPositionButton(items, targetFrame, config)
    local pm = lib.PositionManager
    local storage = config or (targetFrame and targetFrame.positionStorage)
    if type(storage) == "string" and pm then
        storage = pm:initPositionStorage(storage)
    end
    if not storage then return end
    table.insert(items, {
        text = "Reset Position",
        tooltip = "",
        func = function()
            if pm and pm.resetPosition then
                pm:resetPosition(targetFrame, storage, storage.defaults)
            else
                storage.point = "CENTER"
                storage.relativePoint = "CENTER"
                storage.x = 0
                storage.y = 0
                if targetFrame then
                    targetFrame:ClearAllPoints()
                    targetFrame:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 0)
                end
            end
        end
    })
end

--- Adds an Options button to a context menu items table.
--- @param items table The menu items array.
--- @param onClick function Callback function to open addon options.
function UX:addOptionsButton(items, onClick)
    table.insert(items, {
        text = "Options",
        func = onClick
    })
end

UX.ShowContextMenu = UX.showContextMenu
UX.AddLockButton = UX.addLockButton
UX.AddResetPositionButton = UX.addResetPositionButton
UX.AddOptionsButton = UX.addOptionsButton

-------------------------------------------------------------------------------
-- 4. EXTENSION & EXPANSION NOTES
-- Objective: Guidelines for sub-menus, icons on items, and radio/checkbox menu options.
--
-- How to expand:
-- 1. Context Sub-Menus:
--    Add a `.submenu` property to an item to open a secondary cascading menu on hover.
-- 2. Toggle Checkmarks:
--    Add `.checked` property to render a vector checkmark alongside the item text.
-------------------------------------------------------------------------------
