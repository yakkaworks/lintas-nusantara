local engineDrafts = {}
local wagonDrafts = {}
local selectedDraftID = nil
local lastSpawnedTrain = nil

-- Filter drafts based on meta tags
local function updateDraftLists()
    engineDrafts = {}
    wagonDrafts = {}
    
    local allDrafts = Draft.getDrafts()
    for _, d in ipairs(allDrafts) do
        local meta = d:getMeta()
        if meta and meta.tags then
            -- Categorize based on your specific tags
            if meta.tags.short_distance_passenger_train then
                table.insert(engineDrafts, d)
            elseif meta.tags.freight_train then
                table.insert(wagonDrafts, d)
            end
        end
    end
    
    -- Default selection to the first engine found
    if #engineDrafts > 0 then selectedDraftID = engineDrafts[1]:getId() end
end

local function showConsistDialog()
    updateDraftLists()
    
    local dialog = GUI.createDialog{
        icon = Icon.TRAIN,
        title = 'Auto Consist Builder',
        width = 250,
        height = 300
    }

    local layout = dialog.content:addLayout{vertical = true, spacing = 5}
    local scroll = layout:addListBox{h = 200}

    -- Helper to add selectable items to the list
    local function addDraftToUI(draft, labelPrefix)
        local row = scroll:addLayout{height = 30}
        row:addButton{
            text = labelPrefix .. ": " .. draft:getTitle(),
            width = -1,
            onClick = function() selectedDraftID = draft:getId() end,
            isPressed = function() return selectedDraftID == draft:getId() end
        }
    end

    scroll:addLabel{text = "--- Engines ---", h = 20}
    for _, d in ipairs(engineDrafts) do addDraftToUI(d, "ENG") end

    scroll:addLabel{text = "--- Wagons ---", h = 20}
    for _, d in ipairs(wagonDrafts) do addDraftToUI(d, "WGN") end

    layout:addButton{
        text = "Clear Selection",
        onClick = function() lastSpawnedTrain = nil end
    }
end

function script:earlyTap(x, y)
    if not Tile.isRail(x, y) or not selectedDraftID then return false end

    local draft = Draft.getDraft(selectedDraftID)
    local meta = draft:getMeta()
    
    -- Logic: If it's a passenger train tag, treat as engine/starter
    if meta.tags.short_distance_passenger_train then
        lastSpawnedTrain = Car.spawn(draft, x, y, x + 15, y, nil, {})
        Debug.toast("Train Started")
    else
        if lastSpawnedTrain and lastSpawnedTrain:isValid() then
            lastSpawnedTrain:addTail(draft)
            Debug.toast("Wagon Attached")
        else
            Debug.toast("Select an Engine first")
        end
    end

    return true
end

function script:event(_, _, _, event)
    if event == Script.EVENT_TOOL_ENTER then
        GUI.get('cmdCloseTool'):click()
        showConsistDialog()
    end
end