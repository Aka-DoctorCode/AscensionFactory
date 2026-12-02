-------------------------------------------------------------------------------
-- Project: AscensionFactory
-- Author: Aka-DoctorCode
-- File: 14Toast.lua
-------------------------------------------------------------------------------
---@diagnostic disable: undefined-global, undefined-field, inject-field

-------------------------------------------------------------------------------
-- 1. INITIALIZATION & NAMESPACE REGISTRATION
-- Objective: Register the Toast component and ToastManager in AscensionFactory.
-------------------------------------------------------------------------------
local MAJOR = "AscensionFactory"
local lib = LibStub:GetLibrary(MAJOR)
if not lib then return end

local Context = lib.Context
if not Context then return end

-------------------------------------------------------------------------------
-- 2. HELPER FUNCTIONS & VARIANT THEMES
-------------------------------------------------------------------------------

--- Resolves the calling addon name for default toast title.
local function resolveCallerAddonTitle(context)
    if context and context.addonName and context.addonName ~= "" then
        return context.addonName
    end
    if debugstack then
        local stack = debugstack(2, 8, 0) or ""
        local fallbackFolder
        for folder in stack:gmatch("Interface[/\\]AddOns[/\\]([^/\\]+)[/\\]") do
            if folder ~= MAJOR then
                return folder
            end
            fallbackFolder = fallbackFolder or folder
        end
        if fallbackFolder then
            return fallbackFolder
        end
    end
    return MAJOR
end

--- Resolves semantic border color based on toast type or explicit options.
local function resolveBorderColor(styles, toastType, explicitColor)
    if explicitColor then
        return explicitColor
    end
    if toastType == "success" then
        return styles.colors.neonGreen
    elseif toastType == "error" then
        return styles.colors.neonRed
    elseif toastType == "warning" then
        return styles.colors.yellow or { 1, 0.8, 0, 1 }
    elseif toastType == "info" then
        return styles.colors.primary
    end
    return styles.colors.border
end

--- Resolves semantic icon vector or texture configuration.
local function createStatusIcon(self, parent, toastType, customIcon, size, color)
    local container = self:acquireElement("Frame", parent, { width = size, height = size })

    if customIcon then
        local texture = container:CreateTexture(nil, "ARTWORK")
        texture:SetAllPoints()
        if type(customIcon) == "string" and customIcon:find("\\") then
            texture:SetTexture(customIcon)
        elseif type(customIcon) == "string" and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(customIcon) then
            texture:SetAtlas(customIcon)
        else
            texture:SetTexture(customIcon)
        end
        return container
    end

    if toastType == "success" then
        -- Vector Checkmark
        local legShort = container:CreateTexture(nil, "ARTWORK")
        legShort:SetSize(3, size * 0.35)
        legShort:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", size * 0.15, size * 0.3)
        legShort:SetColorTexture(unpack(color))
        legShort:SetRotation(math.rad(-45))

        local legLong = container:CreateTexture(nil, "ARTWORK")
        legLong:SetSize(3, size * 0.7)
        legLong:SetPoint("BOTTOMLEFT", container, "BOTTOMLEFT", size * 0.35, size * 0.25)
        legLong:SetColorTexture(unpack(color))
        legLong:SetRotation(math.rad(45))
    elseif toastType == "error" then
        -- Vector X
        local line1 = container:CreateTexture(nil, "ARTWORK")
        line1:SetSize(size * 0.6, 3)
        line1:SetPoint("CENTER")
        line1:SetColorTexture(unpack(color))
        line1:SetRotation(math.rad(45))

        local line2 = container:CreateTexture(nil, "ARTWORK")
        line2:SetSize(3, size * 0.6)
        line2:SetPoint("CENTER")
        line2:SetColorTexture(unpack(color))
        line2:SetRotation(math.rad(45))
    elseif toastType == "warning" then
        -- Exclamation mark (!)
        local dot = container:CreateTexture(nil, "ARTWORK")
        dot:SetSize(3, 3)
        dot:SetPoint("BOTTOM", container, "BOTTOM", 0, size * 0.2)
        dot:SetColorTexture(unpack(color))

        local bar = container:CreateTexture(nil, "ARTWORK")
        bar:SetSize(3, size * 0.45)
        bar:SetPoint("TOP", container, "TOP", 0, -size * 0.15)
        bar:SetColorTexture(unpack(color))
    elseif toastType == "info" then
        -- Info symbol (i)
        local dot = container:CreateTexture(nil, "ARTWORK")
        dot:SetSize(3, 3)
        dot:SetPoint("TOP", container, "TOP", 0, -size * 0.2)
        dot:SetColorTexture(unpack(color))

        local bar = container:CreateTexture(nil, "ARTWORK")
        bar:SetSize(3, size * 0.4)
        bar:SetPoint("BOTTOM", container, "BOTTOM", 0, size * 0.2)
        bar:SetColorTexture(unpack(color))
    end

    return container
end

-------------------------------------------------------------------------------
-- 3. CONTEXT TOAST MANAGER & QUEUE SYSTEM
-- Objective: Manages automated positioning, stacking, and FIFO queueing.
-------------------------------------------------------------------------------
local managerCounter = 0
local toastCounter = 0

--- Initializes or retrieves the toast manager state and container frame for a context instance.
local function getToastManager(context)
    if not context.toastManager then
        managerCounter = managerCounter + 1
        local mgrName = "AscensionFactoryToastManager" .. managerCounter
        local container = CreateFrame("Frame", mgrName, _G.UIParent)
        container:SetAllPoints(_G.UIParent)
        container:SetFrameStrata("TOOLTIP")
        container:SetFrameLevel(790)

        local pm = lib.PositionManager
        local storageKey = (context.addonName and context.addonName ~= "" and (context.addonName .. "_Toasts")) or mgrName
        local posStorage = nil
        if pm and pm.initPositionStorage then
            posStorage = pm:initPositionStorage(storageKey, {
                point = "TOPRIGHT",
                relativePoint = "TOPRIGHT",
                x = -20,
                y = -80
            })
        end

        context.toastManager = {
            frame = container,
            positionStorage = posStorage,
            config = {
                anchor = (posStorage and posStorage.point) or "TOPRIGHT",
                relativeTo = container,
                xOffset = (posStorage and posStorage.x) or -20,
                yOffset = (posStorage and posStorage.y) or -80,
                direction = "DOWN", -- "DOWN" or "UP"
                spacing = 10,
                maxVisible = 4,
                defaultDuration = 4,
            },
            activeToasts = {},
            queue = {}
        }
        container.positionStorage = posStorage
    end
    return context.toastManager
end

-------------------------------------------------------------------------------
-- 4. TOAST COMPONENT FACTORY
-- Objective: Builds an isolated Obsidian Cyberpunk notification toast widget.
-------------------------------------------------------------------------------

--- Creates an Obsidian Cyberpunk notification toast frame.
--- @param options table|nil Configuration table for title, message, layout, and styling.
--- @return table toast The configured toast frame.
function Context:createToast(options)
    options = options or {}
    assert(type(options) == "table", "options table required for createToast")
    local styles = self.styles
    local mgr = getToastManager(self)
    local parent = options.parent or mgr.frame
    local name = options.name
    if not name or name == "" then
        toastCounter = toastCounter + 1
        name = "AscensionFactoryToast" .. toastCounter
    end
    local minWidth = options.minWidth or 50
    local maxWidth = options.maxWidth or options.width or 200
    local minHeight = options.minHeight or 35
    local padding = options.padding or 4
    local duration = options.duration or 4
    local toastType = options.type
    local borderColor = resolveBorderColor(styles, toastType, options.borderColor)

    -- 3.1 BASE FRAME CONTAINER (Obsidian Cyberpunk styling)
    local toast = self:createFrame({
        name = name,
        parent = parent,
        width = maxWidth,
        height = minHeight,
        strata = options.strata or "TOOLTIP",
        frameLevel = options.frameLevel or 800,
        clamped = true,
        showCloseButton = false,
        movable = false,
        closableWithEscape = false,
        borderColor = borderColor,
        backgroundColor = options.backgroundColor or styles.colors.background,
        borderInset = 1
    })

    toast.duration = duration
    toast.elapsed = 0
    toast.isPaused = false
    toast.isDismissing = false
    toast.onDismiss = options.onDismiss

    -- 3.2 CLOSE BUTTON
    local closeBtnSize = options.closeButtonSize or 14
    local closeBtn = self:createIconButton({
        name = name .. "CloseButton",
        parent = toast,
        size = closeBtnSize,
        iconType = "close",
        tooltip = false,
        point = "TOPRIGHT",
        relativeTo = toast,
        relativePoint = "TOPRIGHT",
        xOffset = -4,
        yOffset = -4,
        onClick = function()
            toast:Dismiss()
        end
    })
    toast.closeButton = closeBtn

    -- 3.3 OPTIONAL STATUS / VECTOR ICON
    local iconOffset = padding
    if toastType or options.icon then
        local iconSize = options.iconSize or 16
        local iconFrame = createStatusIcon(self, toast, toastType, options.icon, iconSize, borderColor)
        iconFrame:SetPoint("TOPLEFT", toast, "TOPLEFT", padding, -padding - 1)
        toast.iconFrame = iconFrame
        iconOffset = padding + iconSize + 6
    end

    -- 3.4 TITLE FONTSTRING
    local titleText
    if type(options.title) == "function" then
        titleText = options.title(toast, self)
    else
        titleText = options.title
    end
    if not titleText or titleText == "" then
        titleText = resolveCallerAddonTitle(self)
    end
    local title = self:acquireElement("FontString", toast, {
        drawLayer = "OVERLAY",
        fontObject = options.titleFont or styles.fonts.text or "GameFontNormal",
    })
    local defaultFontFile = (GameFontNormal and GameFontNormal.GetFont and select(1, GameFontNormal:GetFont())) or "Fonts\\FRIZQT__.TTF"
    local tFontFile, _, tFontFlags = title:GetFont()
    tFontFile = tFontFile or defaultFontFile
    local tFontSize = options.titleFontSize or (styles.fontSizes and styles.fontSizes.label)
    assert(type(tFontSize) == "number", "AscensionFactory: styles.fontSizes.label is required")
    title:SetFont(tFontFile, tFontSize, tFontFlags or "")
    title:SetPoint("TOPLEFT", toast, "TOPLEFT", iconOffset, -padding)
    title:SetPoint("TOPRIGHT", closeBtn, "TOPLEFT", -4, 0)
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    title:SetText(titleText)
    if options.titleColor then
        title:SetTextColor(unpack(options.titleColor))
    else
        title:SetTextColor(unpack(styles.colors.white))
    end
    toast.titleLabel = title

    -- 3.5 MESSAGE FONTSTRING (Multiline)
    local messageText = options.message or ""
    local message = self:acquireElement("FontString", toast, {
        drawLayer = "OVERLAY",
        fontObject = options.messageFont or "GameFontHighlightSmall",
    })
    local mFontFile, _, mFontFlags = message:GetFont()
    mFontFile = mFontFile or defaultFontFile
    local mFontSize = options.messageFontSize or (styles.fontSizes and styles.fontSizes.paragraph)
    assert(type(mFontSize) == "number", "AscensionFactory: styles.fontSizes.paragraph is required")
    message:SetFont(mFontFile, mFontSize, mFontFlags or "")
    message:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    message:SetPoint("TOPRIGHT", closeBtn, "TOPLEFT", -4, 0)
    message:SetJustifyH("LEFT")
    message:SetWordWrap(true)
    message:SetText(messageText)
    if options.messageColor then
        message:SetTextColor(unpack(options.messageColor))
    else
        message:SetTextColor(unpack(styles.colors.white or { 0.922, 0.973, 1.000, 1.00 }))
    end
    toast.messageLabel = message

    -- 3.6 DYNAMIC WIDTH & HEIGHT ADJUSTMENT (Adapts to text content)
    local rightChrome = closeBtnSize + 4 + 4 + padding
    local rawTextWidth = math.max(title:GetStringWidth() or 0, message:GetStringWidth() or 0)
    local calculatedWidth = options.width or math.max(minWidth, math.min(maxWidth, iconOffset + rawTextWidth + rightChrome))
    toast:SetWidth(calculatedWidth)

    -- Force width on fontstrings so GetStringHeight accurately calculates wrapped multiline height
    local textAvailableWidth = math.max(10, calculatedWidth - iconOffset - rightChrome)
    message:SetWidth(textAvailableWidth)

    local titleH = title:GetStringHeight() or 0
    local msgH = (messageText ~= "") and (message:GetStringHeight() or 0) or 0
    local textSpacing = (messageText ~= "" and titleText ~= "") and 4 or 0
    local contentHeight = titleH + textSpacing + msgH
    local iconHeight = (toastType or options.icon) and (options.iconSize or 16) or 0
    local naturalHeight = math.max(iconHeight, contentHeight) + (padding * 2)

    if options.showProgress then
        naturalHeight = naturalHeight + 4
    end

    local calculatedHeight = options.height or math.max(minHeight, naturalHeight)
    toast:SetHeight(calculatedHeight)

    -- 3.7 OPTIONAL PROGRESS BAR (COUNTDOWN)
    if options.showProgress then
        local pBar = self:acquireElement("StatusBar", toast, { height = 2 })
        pBar:SetHeight(2)
        pBar:SetPoint("BOTTOMLEFT", toast, "BOTTOMLEFT", 2, 2)
        pBar:SetPoint("BOTTOMRIGHT", toast, "BOTTOMRIGHT", -2, 2)
        
        local pBg = pBar:CreateTexture(nil, "BACKGROUND")
        pBg:SetAllPoints()
        pBg:SetColorTexture(unpack(styles.colors.surfaceDark or { 0.1, 0.1, 0.1, 0.8 }))
        
        local pFill = pBar:CreateTexture(nil, "ARTWORK")
        pFill:SetColorTexture(unpack(borderColor))
        pBar:SetStatusBarTexture(pFill)
        pBar:SetMinMaxValues(0, duration)
        pBar:SetValue(duration)
        toast.progressBar = pBar
    end

    -- 3.8 OPTIONAL ONCLICK CALLBACK / INTERACTIVITY
    if type(options.onClick) == "function" then
        toast:EnableMouse(true)
        toast:SetScript("OnMouseUp", function(_, button)
            if button == "LeftButton" and not toast.isDismissing then
                options.onClick(toast)
            end
        end)
    end

    -- 3.9 ANIMATIONS (NATIVE ANIMATION GROUP)
    local animGroup = toast:CreateAnimationGroup()
    if animGroup.SetToFinalAlpha then
        animGroup:SetToFinalAlpha(true)
    end
    local fadeIn = animGroup:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0)
    fadeIn:SetToAlpha(1)
    fadeIn:SetDuration(0.2)
    fadeIn:SetOrder(1)
    animGroup:SetScript("OnFinished", function()
        toast:SetAlpha(1)
    end)
    toast.animFadeIn = animGroup

    local animFadeOutGroup = toast:CreateAnimationGroup()
    if animFadeOutGroup.SetToFinalAlpha then
        animFadeOutGroup:SetToFinalAlpha(true)
    end
    local fadeOut = animFadeOutGroup:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1)
    fadeOut:SetToAlpha(0)
    fadeOut:SetDuration(0.25)
    fadeOut:SetOrder(1)
    animFadeOutGroup:SetScript("OnFinished", function()
        toast:Hide()
        toast:SetAlpha(1)
        toast.isDismissing = false
        if type(toast.onDismiss) == "function" then
            toast.onDismiss(toast)
        end
    end)
    toast.animFadeOut = animFadeOutGroup

    -- 3.10 LIFECYCLE SCRIPTS: HOVER PAUSE & AUTO-DISMISS
    toast:HookScript("OnEnter", function()
        toast.isPaused = true
    end)

    toast:HookScript("OnLeave", function()
        toast.isPaused = false
    end)

    toast:SetScript("OnUpdate", function(_, dt)
        if toast.isDismissing or toast.isPaused then return end

        toast.elapsed = toast.elapsed + dt
        local remaining = math.max(0, toast.duration - toast.elapsed)

        if toast.progressBar then
            toast.progressBar:SetValue(remaining)
        end

        if toast.elapsed >= toast.duration then
            toast:Dismiss()
        end
    end)

    -- 3.11 DISMISS METHOD
    function toast:Dismiss()
        if self.isDismissing then return end
        self.isDismissing = true
        if self.animFadeIn and self.animFadeIn:IsPlaying() then
            self.animFadeIn:Stop()
        end
        self.animFadeOut:Play()
    end

    -- Display with fade-in
    toast:SetAlpha(0)
    toast:Show()
    animGroup:Play()

    return toast
end

-------------------------------------------------------------------------------
-- 5. QUEUE DISPATCH & RESTACKING LOGIC
-------------------------------------------------------------------------------

--- Re-anchors all currently active toasts according to the stacking configuration.
local function restackToasts(context)
    local mgr = getToastManager(context)
    local cfg = mgr.config
    local directionMult = (cfg.direction == "UP") and 1 or -1
    local currentY = cfg.yOffset

    for i, activeToast in ipairs(mgr.activeToasts) do
        activeToast:ClearAllPoints()
        activeToast:SetPoint(cfg.anchor, cfg.relativeTo, cfg.anchor, cfg.xOffset, currentY)
        currentY = currentY + ((activeToast:GetHeight() + cfg.spacing) * directionMult)
    end
end

--- Pops the next toast from the queue if slots are available.
local function processQueue(context)
    local mgr = getToastManager(context)
    if #mgr.activeToasts >= mgr.config.maxVisible then
        return
    end

    if #mgr.queue > 0 then
        local nextToastOptions = table.remove(mgr.queue, 1)
        context:showToast(nextToastOptions, true)
    end
end

--- Configures the toast manager layout and stacking rules.
--- @param config table Configuration table overriding anchor, xOffset, yOffset, direction, maxVisible, etc.
function Context:configureToasts(config)
    local mgr = getToastManager(self)
    if not config then return end
    for k, v in pairs(config) do
        mgr.config[k] = v
    end
    if mgr.positionStorage and config.savePosition ~= false then
        if config.anchor then
            mgr.positionStorage.point = config.anchor
            mgr.positionStorage.relativePoint = config.anchor
        end
        if config.xOffset ~= nil then
            mgr.positionStorage.x = config.xOffset
        end
        if config.yOffset ~= nil then
            mgr.positionStorage.y = config.yOffset
        end
    end
    restackToasts(self)
end

--- Dispatches a toast notification, queuing it if the maxVisible limit is reached.
--- @param options table Configuration table for the toast.
--- @param fromQueue boolean|nil Internal flag indicating call from queue.
--- @return table|nil toast The active toast frame, or nil if queued.
function Context:showToast(options, fromQueue)
    options = options or {}
    if not options.title then
        options.title = resolveCallerAddonTitle(self)
    end
    local mgr = getToastManager(self)
    local cfg = mgr.config

    if not fromQueue and #mgr.activeToasts >= cfg.maxVisible then
        table.insert(mgr.queue, options)
        return nil
    end

    -- Inherit context default duration if not specified
    if not options.duration then
        options.duration = cfg.defaultDuration
    end

    local originalOnDismiss = options.onDismiss
    options.onDismiss = function(t)
        for i, active in ipairs(mgr.activeToasts) do
            if active == t then
                table.remove(mgr.activeToasts, i)
                break
            end
        end

        restackToasts(self)

        if type(originalOnDismiss) == "function" then
            originalOnDismiss(t)
        end

        processQueue(self)
    end

    local toast = self:createToast(options)
    table.insert(mgr.activeToasts, toast)
    restackToasts(self)

    return toast
end

-- Global library aliases for immediate access
lib.createToast = function(options)
    local defaultCtx = lib:createContext()
    return defaultCtx:createToast(options)
end

lib.showToast = function(options)
    local defaultCtx = lib:createContext()
    return defaultCtx:showToast(options)
end
