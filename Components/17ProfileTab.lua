-------------------------------------------------------------------------------
-- Project: AscensionFactory
-- Author: Aka-DoctorCode
-- File: Components/17ProfileTab.lua
-------------------------------------------------------------------------------
---@diagnostic disable: undefined-global, undefined-field, inject-field

local lib = LibStub("AscensionFactory")
if not lib then return end

local Context = lib.Context

-------------------------------------------------------------------------------
-- 1. MODAL HELPERS (CONFIRMATION & EXPORT/IMPORT)
-------------------------------------------------------------------------------

local function showConfirmModal(ctx, name, title, message, onConfirm)
    local modal = ctx:createMainFrame({
        name = name,
        parent = UIParent,
        width = 380,
        height = 170,
        minWidth = 340,
        minHeight = 150,
        title = title,
        savePosition = false,
        saveSize = false,
        resizable = false,
        strata = "DIALOG",
    })

    local content = modal.content or modal
    local text = ctx:createParagraph({
        name = name .. "Message",
        parent = content,
        text = message,
    })
    text:SetPoint("TOPLEFT", content, "TOPLEFT", 16, -16)
    text:SetPoint("TOPRIGHT", content, "TOPRIGHT", -16, -16)

    local cancelBtn = ctx:createDialogButton({
        name = name .. "CancelBtn",
        parent = content,
        variant = "secondary",
        text = "Cancel",
        tooltip = false,
        onClick = function()
            modal:Hide()
        end,
    })
    cancelBtn:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -16, 14)

    local confirmBtn = ctx:createDialogButton({
        name = name .. "ConfirmBtn",
        parent = content,
        variant = "danger",
        text = "Confirm",
        tooltip = false,
        onClick = function()
            modal:Hide()
            if onConfirm then onConfirm() end
        end,
    })
    confirmBtn:SetPoint("RIGHT", cancelBtn, "LEFT", -10, 0)
    modal:Show()
end

local function showExportModal(ctx, db)
    local modal = ctx:createMainFrame({
        name = "AscensionFactoryProfileExportModal",
        parent = UIParent,
        width = 480,
        height = 300,
        minWidth = 400,
        minHeight = 240,
        title = "Export Profile: " .. tostring(db:GetCurrentProfile()),
        savePosition = false,
        saveSize = false,
        strata = "DIALOG",
    })

    local content = modal.content or modal
    local encoded = db:ExportProfile() or ""

    local input = ctx:createInputField({
        name = "AscensionFactoryProfileExportInput",
        parent = content,
        width = 440,
        height = 180,
        multiLine = true,
        fluidWidth = true,
        tooltip = false,
        text = encoded,
    })
    input:SetPoint("TOPLEFT", content, "TOPLEFT", 16, -16)
    input:SetPoint("TOPRIGHT", content, "TOPRIGHT", -16, -16)

    if input.editBox then
        input.editBox:SetFocus()
        input.editBox:HighlightText()
    end

    local closeBtn = ctx:createDialogButton({
        name = "AscensionFactoryProfileExportClose",
        parent = content,
        variant = "primary",
        text = "Close",
        tooltip = false,
        onClick = function()
            modal:Hide()
        end,
    })
    closeBtn:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -16, 14)
    modal:Show()
end

local function showImportModal(ctx, db, onImported)
    local modal = ctx:createMainFrame({
        name = "AscensionFactoryProfileImportModal",
        parent = UIParent,
        width = 480,
        height = 340,
        minWidth = 400,
        minHeight = 280,
        title = "Import Profile",
        savePosition = false,
        saveSize = false,
        strata = "DIALOG",
    })

    local content = modal.content or modal

    local nameInput = ctx:createInputField({
        name = "AscensionFactoryProfileImportName",
        parent = content,
        width = 440,
        height = 28,
        fluidWidth = true,
        tooltip = false,
        placeholder = "Profile name (leave empty to overwrite current)",
    })
    nameInput:SetPoint("TOPLEFT", content, "TOPLEFT", 16, -14)
    nameInput:SetPoint("TOPRIGHT", content, "TOPRIGHT", -16, -14)

    local dataInput = ctx:createInputField({
        name = "AscensionFactoryProfileImportData",
        parent = content,
        width = 440,
        height = 180,
        multiLine = true,
        fluidWidth = true,
        tooltip = false,
        placeholder = "Paste AF1:... string here",
    })
    dataInput:SetPoint("TOPLEFT", nameInput, "BOTTOMLEFT", 0, -10)
    dataInput:SetPoint("TOPRIGHT", nameInput, "BOTTOMRIGHT", 0, -10)

    local cancelBtn = ctx:createDialogButton({
        name = "AscensionFactoryProfileImportCancel",
        parent = content,
        variant = "secondary",
        text = "Cancel",
        tooltip = false,
        onClick = function()
            modal:Hide()
        end,
    })
    cancelBtn:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -16, 14)

    local importConfirmBtn = ctx:createDialogButton({
        name = "AscensionFactoryProfileImportConfirm",
        parent = content,
        variant = "primary",
        text = "Import",
        tooltip = false,
        onClick = function()
            local targetName = nameInput.getText and nameInput:getText() or ""
            local raw = dataInput.getText and dataInput:getText() or ""
            local ok, res = db:ImportProfile(raw, targetName)
            if ok then
                ctx:showToast({
                    title = "Profile Imported",
                    message = "Profile '" .. tostring(res) .. "' imported successfully.",
                    type = "success",
                })
                modal:Hide()
                if onImported then onImported() end
            else
                ctx:showToast({
                    title = "Import Failed",
                    message = tostring(res or "Invalid format"),
                    type = "error",
                })
            end
        end,
    })
    importConfirmBtn:SetPoint("RIGHT", cancelBtn, "LEFT", -10, 0)
    modal:Show()
end

-------------------------------------------------------------------------------
-- 2. PROFILE TAB CONSTRUCTOR
-------------------------------------------------------------------------------

--- Builds a complete Ace3-style Profiles tab inside the given parent container
--- using AscensionFactory's LayoutModel and ColumnGroup engines.
--- @param options table { name, parent, db }
--- @return table layout
function Context:createProfileTab(options)
    if type(options) ~= "table" or not options.parent or not options.db then
        error("AscensionFactory:createProfileTab requires 'parent' and 'db' (ProfileManager instance)", 2)
    end

    local ctx = self
    local colors = (ctx.styles and ctx.styles.colors) or {}
    local db = options.db
    local parent = options.parent
    local baseName = options.name or "AscensionFactoryProfileTab"

    local function buildProfileOptions(excludeCurrent)
        local list = db:GetProfiles()
        local current = db:GetCurrentProfile()
        local opts = {}
        for _, pName in ipairs(list) do
            if not excludeCurrent or pName ~= current then
                table.insert(opts, { label = pName, value = pName })
            end
        end
        return opts
    end

    local function addSectionLabel(col, id, text)
        local lbl = col:label(baseName .. id .. "Header", text, {
            wordWrap = true,
            elasticWidth = true,
        })
        if lbl and lbl.SetTextColor and colors.primary then
            lbl:SetTextColor(unpack(colors.primary))
        end
        return lbl
    end

    local layout = ctx:createLayoutModel(parent, { verticalGap = 10 })

    -- 1. Full-width Header & Description
    layout:header(baseName .. "Header", "Profiles", {
        wordWrap = true,
        xOffset = 10,
        rightOffset = -10,
    })
    layout:paragraph(baseName .. "Desc", {
        text = "Manage your configuration profiles. Switch between profiles, create new ones, copy, reset, delete, or share them.",
        xOffset = 10,
        rightOffset = -10,
    })

    local selectDropdown, copyDropdown, deleteDropdown, newInput
    local specDropdowns = {}
    local refreshAll

    -- 2. Responsive Two-Column Layout via ColumnGroup (layout:row)
    layout:row({
        name = baseName .. "Columns",
        gap = 20,
        xOffset = 10,
        rightOffset = -10,
        threshold = 500,
        columns = {
            -- LEFT COLUMN: Current Profile, New Profile, Copy From, Delete Profile
            {
                populate = function(col)
                    -- Current Profile
                    addSectionLabel(col, "Current", "Current Profile")
                    col:row({
                        name = baseName .. "CurrentRow",
                        gap = 8,
                        threshold = 0,
                        columns = {
                            {
                                width = 0.70,
                                populate = function(sub)
                                    selectDropdown = ctx:createDropdown({
                                        name = baseName .. "SelectDropdown",
                                        parent = sub.currentParent,
                                        width = 160,
                                        fluidWidth = true,
                                        rightOffset = 0,
                                        tooltip = "Select an existing profile to activate.",
                                        placeholder = "Select profile...",
                                        options = buildProfileOptions(false),
                                        getter = function() return db:GetCurrentProfile() end,
                                        setter = function(val)
                                            db:SetProfile(val)
                                            ctx:showToast({ title = "Profile Changed", message = "Active profile: " .. tostring(val), type = "info" })
                                            refreshAll()
                                        end,
                                    })
                                    sub:add(selectDropdown)
                                end,
                            },
                            {
                                width = 0.30,
                                populate = function(sub)
                                    sub:add(ctx:createButton({
                                        name = baseName .. "ResetBtn",
                                        parent = sub.currentParent,
                                        width = 80,
                                        height = 26,
                                        fluidWidth = true,
                                        rightOffset = 0,
                                        text = "Reset",
                                        tooltip = "Resets the current profile back to its default values.",
                                        onClick = function()
                                            showConfirmModal(
                                                ctx,
                                                baseName .. "ResetModal",
                                                "Reset Profile",
                                                "Are you sure you want to reset '" .. tostring(db:GetCurrentProfile()) .. "' to its default values?",
                                                function()
                                                    db:ResetProfile()
                                                    ctx:showToast({
                                                        title = "Profile Reset",
                                                        message = "Reset '" .. tostring(db:GetCurrentProfile()) .. "' to defaults.",
                                                        type = "info",
                                                    })
                                                end
                                            )
                                        end,
                                    }))
                                end,
                            },
                        },
                    })

                    -- New Profile
                    addSectionLabel(col, "New", "New Profile")
                    col:row({
                        name = baseName .. "NewRow",
                        gap = 8,
                        threshold = 0,
                        columns = {
                            {
                                width = 0.70,
                                populate = function(sub)
                                    newInput = ctx:createInputField({
                                        name = baseName .. "NewInput",
                                        parent = sub.currentParent,
                                        width = 160,
                                        height = 26,
                                        fluidWidth = true,
                                        rightOffset = 0,
                                        tooltip = false,
                                        placeholder = "New profile name...",
                                    })
                                    sub:add(newInput)
                                end,
                            },
                            {
                                width = 0.30,
                                populate = function(sub)
                                    sub:add(ctx:createButton({
                                        name = baseName .. "CreateBtn",
                                        parent = sub.currentParent,
                                        width = 80,
                                        height = 26,
                                        fluidWidth = true,
                                        rightOffset = 0,
                                        text = "Create",
                                        tooltip = "Creates a new profile with the entered name and activates it.",
                                        onClick = function()
                                            local newName = newInput.getText and newInput:getText() or ""
                                            newName = newName:gsub("^%s+", ""):gsub("%s+$", "")
                                            if newName == "" then
                                                ctx:showToast({ title = "Invalid Name", message = "Please enter a profile name.", type = "warning" })
                                                return
                                            end
                                            db:SetProfile(newName)
                                            if newInput.setText then newInput:setText("") end
                                            ctx:showToast({ title = "Profile Created", message = "Active profile: " .. newName, type = "success" })
                                            refreshAll()
                                        end,
                                    }))
                                end,
                            },
                        },
                    })

                    -- Copy From
                    addSectionLabel(col, "Copy", "Copy From")
                    copyDropdown = ctx:createDropdown({
                        name = baseName .. "CopyDropdown",
                        parent = col.currentParent,
                        width = 200,
                        fluidWidth = true,
                        rightOffset = 0,
                        tooltip = "Copy settings from another profile into the current one.",
                        placeholder = "Copy from...",
                        options = buildProfileOptions(true),
                        getter = function() return nil end,
                        setter = function(val)
                            if not val then return end
                            local ok, err = db:CopyProfile(val)
                            if ok then
                                ctx:showToast({ title = "Profile Copied", message = "Copied from '" .. tostring(val) .. "'.", type = "success" })
                                refreshAll()
                            else
                                ctx:showToast({ title = "Error", message = tostring(err), type = "error" })
                            end
                        end,
                    })
                    col:add(copyDropdown)

                    -- Delete a Profile
                    addSectionLabel(col, "Delete", "Delete a Profile")
                    deleteDropdown = ctx:createDropdown({
                        name = baseName .. "DeleteDropdown",
                        parent = col.currentParent,
                        width = 200,
                        fluidWidth = true,
                        rightOffset = 0,
                        tooltip = "Permanently delete an inactive profile.",
                        placeholder = "Delete profile...",
                        options = buildProfileOptions(true),
                        getter = function() return nil end,
                        setter = function(val)
                            if not val then return end
                            showConfirmModal(
                                ctx,
                                baseName .. "DeleteModal",
                                "Delete Profile",
                                "Are you sure you want to permanently delete '" .. tostring(val) .. "'?",
                                function()
                                    local ok, err = db:DeleteProfile(val)
                                    if ok then
                                        ctx:showToast({ title = "Profile Deleted", message = "Deleted '" .. tostring(val) .. "'.", type = "info" })
                                        refreshAll()
                                    else
                                        ctx:showToast({ title = "Error", message = tostring(err), type = "error" })
                                    end
                                end
                            )
                        end,
                    })
                    col:add(deleteDropdown)
                end,
            },
            -- RIGHT COLUMN: Specialization Profiles, Share
            {
                populate = function(col)
                    addSectionLabel(col, "Spec", "Specialization Profiles")

                    col:add(ctx:createToggle({
                        name = baseName .. "SpecToggle",
                        parent = col.currentParent,
                        text = "Enable spec-specific profiles",
                        flexRow = true,
                        rightOffset = 0,
                        tooltip = "Automatically switch profiles when changing specializations.",
                        getter = function() return db:IsSpecProfilesEnabled() end,
                        setter = function(val)
                            db:SetSpecProfilesEnabled(val)
                            refreshAll()
                        end,
                    }))

                    local numSpecs = (GetNumSpecializations and GetNumSpecializations()) or 0
                    for i = 1, numSpecs do
                        local _, specName = GetSpecializationInfo(i)
                        local displaySpec = specName or ("Specialization " .. i)
                        col:row({
                            name = baseName .. "SpecRow" .. i,
                            gap = 8,
                            threshold = 0,
                            columns = {
                                {
                                    width = 0.38,
                                    populate = function(sub)
                                        sub:label(baseName .. "SpecLabel" .. i, displaySpec, {
                                                                                wordWrap = false,
                                            elasticWidth = true,
                                        })
                                    end,
                                },
                                {
                                    width = 0.62,
                                    populate = function(sub)
                                        local specDD = ctx:createDropdown({
                                            name = baseName .. "SpecDropdown" .. i,
                                            parent = sub.currentParent,
                                            width = 140,
                                            fluidWidth = true,
                                            rightOffset = 0,
                                            tooltip = "Profile to load for " .. displaySpec,
                                            placeholder = displaySpec,
                                            options = buildProfileOptions(false),
                                            getter = function() return db:GetSpecProfile(i) or db:GetCurrentProfile() end,
                                            setter = function(val)
                                                db:SetSpecProfile(i, val)
                                                ctx:showToast({
                                                    title = "Spec Profile Updated",
                                                    message = displaySpec .. " -> " .. tostring(val),
                                                    type = "info",
                                                })
                                            end,
                                        })
                                        table.insert(specDropdowns, specDD)
                                        sub:add(specDD)
                                    end,
                                },
                            },
                        })
                    end

                    -- Share (Export / Import)
                    addSectionLabel(col, "Share", "Share")
                    col:row({
                        name = baseName .. "ShareRow",
                        gap = 8,
                        threshold = 0,
                        columns = {
                            {
                                width = 0.50,
                                populate = function(sub)
                                    sub:add(ctx:createButton({
                                        name = baseName .. "ExportBtn",
                                        parent = sub.currentParent,
                                        width = 110,
                                        height = 28,
                                        fluidWidth = true,
                                        rightOffset = 0,
                                        text = "Export Profile",
                                        tooltip = "Generate a shareable string for the current profile.",
                                        onClick = function()
                                            showExportModal(ctx, db)
                                        end,
                                    }))
                                end,
                            },
                            {
                                width = 0.50,
                                populate = function(sub)
                                    sub:add(ctx:createButton({
                                        name = baseName .. "ImportBtn",
                                        parent = sub.currentParent,
                                        width = 110,
                                        height = 28,
                                        fluidWidth = true,
                                        rightOffset = 0,
                                        text = "Import Profile",
                                        tooltip = "Import a profile from an AF1:... string.",
                                        onClick = function()
                                            showImportModal(ctx, db, refreshAll)
                                        end,
                                    }))
                                end,
                            },
                        },
                    })
                end,
            },
        },
    })

    refreshAll = function()
        if selectDropdown and selectDropdown.setOptions then selectDropdown:setOptions(buildProfileOptions(false)) end
        if copyDropdown and copyDropdown.setOptions then copyDropdown:setOptions(buildProfileOptions(true)) end
        if deleteDropdown and deleteDropdown.setOptions then deleteDropdown:setOptions(buildProfileOptions(true)) end

        local specsEnabled = db:IsSpecProfilesEnabled()
        for _, sd in ipairs(specDropdowns) do
            if sd.setOptions then sd:setOptions(buildProfileOptions(false)) end
            if sd.SetEnabled then sd:SetEnabled(specsEnabled) end
            if sd.SetAlpha then sd:SetAlpha(specsEnabled and 1.0 or 0.45) end
        end
    end

    refreshAll()
    return layout
end

lib.createProfileTab = Context.createProfileTab
