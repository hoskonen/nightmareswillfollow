System.LogAlways("4$ Nightmares: Utils.lua loaded")

function NightmaresWillFollow.Log(msg)
    if NightmaresWillFollow.debug then
        System.LogAlways(msg)
    end
end

function NightmaresWillFollow.GetPlayer()
    return System.GetEntityByName("Henry") or System.GetEntityByName("dude")
end

function NightmaresWillFollow.FindNearbyBed()
    NightmaresWillFollow.Log("4$ [DEBUG] 🔍 Running FindNearbyBed()...")

    local player = NightmaresWillFollow.GetPlayer()
    if not player then
        NightmaresWillFollow.Log("4$ [Nightmares] ❗ Player missing for bed scan.")
        NightmaresWillFollow.lastBedQuality = "unknown"
        NightmaresWillFollow.sleptOnGround = true
        return
    end

    -- Get game time when starting sleep
    NightmaresWillFollow.TrackSleepStartTime()

    if player and player.GetTimeOfDayHour then
        local time = player:GetTimeOfDayHour()
        NightmaresWillFollow.Log("4$ [Nightmares] ⏰ Current in-game time: " .. tostring(time))
    else
        NightmaresWillFollow.Log("4$ [Nightmares] ❌ Failed to get in-game time: player or method missing.")
    end

    local pos = player:GetWorldPos() or player:GetPos()
    local radius = 7.0

    -- 🛰 Entity debug scan
    -- NightmaresWillFollow.LogNearbyEntities(pos, 8)

    -- 🏕 Tent detection
    NightmaresWillFollow.sleepSession.tentShelter = NightmaresWillFollow.CheckIfTentShelterNearby(pos, 6)

    -- 🛏️ Primary: BedTrigger
    local bedTrigger = System.GetNearestEntityByClass(pos, radius, "BedTrigger")
    if bedTrigger then
        NightmaresWillFollow.Log("4$ [Nightmares] 🛏️ BedTrigger found nearby: " .. tostring(bedTrigger:GetName()))
        local linkedBed = bedTrigger:GetLinkedSmartObject()
        if linkedBed and linkedBed.Properties and linkedBed.Properties.Bed then
            local quality = linkedBed.Properties.Bed.esSleepQuality or "unknown"
            -- 🔧 Normalize quality
            quality = string.lower(string.match(quality, "^%s*(.-)%s*$"))
            if not NightmaresWillFollow.BedQualityChances[quality] then
                NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ Unrecognized bed quality key: " .. tostring(quality))
                quality = "unknown"
            end

            NightmaresWillFollow.Log("4$ [Nightmares] 🛏️ Linked Bed Name: " .. tostring(linkedBed:GetName()))
            NightmaresWillFollow.Log("4$ [Nightmares] 🛏️ Bed Sleep Quality Property: " .. tostring(quality))

            NightmaresWillFollow.lastBedQuality = quality
            NightmaresWillFollow.sleepSession.bedQuality = quality
            NightmaresWillFollow.sleptOnGround = false

            local isIndoors = NightmaresWillFollow.CheckIfBedIsIndoors(linkedBed)
            NightmaresWillFollow.sleepSession.sleptIndoors = isIndoors
            NightmaresWillFollow.sleptIndoors = isIndoors -- for global reference
            NightmaresWillFollow.sleepSession.sheltered = isIndoors

            return
        else
            NightmaresWillFollow.Log(
                "4$ [Nightmares] ⚠️ BedTrigger found but no valid linked Bed or missing properties.")
        end
    else
        NightmaresWillFollow.Log("4$ [Nightmares] ❗ No BedTrigger found nearby.")
    end

    -- 🔄 Fallback: SmartObject
    local fallbackBed = System.GetNearestEntityByClass(pos, radius, "SmartObject")
    if fallbackBed and fallbackBed.Properties and fallbackBed.Properties.Bed then
        local quality = fallbackBed.Properties.Bed.esSleepQuality or "ground"
        local bedType = fallbackBed.Properties.Script and fallbackBed.Properties.Script.esBedTypes or "unknown"
        local isHome = fallbackBed.Properties.bOwnedByHome or false

        -- 🔧 Normalize quality
        quality = string.lower(string.match(quality, "^%s*(.-)%s*$"))
        if not NightmaresWillFollow.BedQualityChances[quality] then
            NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ Unrecognized bed quality key: " .. tostring(quality))
            quality = "unknown"
        end

        NightmaresWillFollow.Log("4$ [Nightmares] 🛏️ Fallback SmartObject bed found: " .. tostring(fallbackBed:GetName()))
        NightmaresWillFollow.Log("4$ [Nightmares] 🛏️ esSleepQuality: " .. quality ..
            " | esBedTypes: " .. bedType .. " | bOwnedByHome: " .. tostring(isHome))

        NightmaresWillFollow.lastBedQuality = quality
        NightmaresWillFollow.sleepSession.bedQuality = quality
        NightmaresWillFollow.sleptOnGround = (bedType == "ground" or bedType == "bench")
        NightmaresWillFollow.sleepSession.sleptIndoors = isHome
        NightmaresWillFollow.sleptIndoors = isHome
        NightmaresWillFollow.sleepSession.sheltered = isHome
    else
        NightmaresWillFollow.Log("4$ [Nightmares] ❗ No valid fallback SmartObject — treating as open ground.")

        NightmaresWillFollow.lastBedQuality = "ground"
        NightmaresWillFollow.sleptOnGround = true
        NightmaresWillFollow.sleptIndoors = false
        NightmaresWillFollow.sleepSession.bedQuality = "ground"
        NightmaresWillFollow.sleepSession.sheltered = false
    end
end

function NightmaresWillFollow.GetSleepingItem(itemKey)
    local player = NightmaresWillFollow.GetPlayer()
    if not player or not player.inventory then
        NightmaresWillFollow.Log("4$ [Nightmares] ❌ Player or inventory not found.")
        return
    end

    if not itemKey then
        NightmaresWillFollow.Log("4$ [Nightmares] ❌ No item key provided.")
        return
    end

    local itemData = NightmaresWillFollow.sleepProtectionItems[itemKey]
    if not itemData then
        NightmaresWillFollow.Log("4$ [Nightmares] ❌ No sleep item data found for: " .. tostring(itemKey))
        return
    end

    NightmaresWillFollow.Log("4$ [Nightmares] 🧩 Using UID: " .. tostring(itemData.uid))

    local success = player.inventory:CreateItem(itemData.uid, 100, 1)
    if success then
        NightmaresWillFollow.Log("4$ [Nightmares] 🎯 Spawned sleep item: " .. itemKey)
    else
        NightmaresWillFollow.Log("4$ [Nightmares] ❌ Failed to spawn sleep item: " .. itemKey)
    end
end

function NightmaresWillFollow.BuildLocationLookup()
    NightmaresWillFollow.locationsByName = {}

    local locations = RPG.GetLocations()

    if not locations then
        NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ RPG.GetLocations() returned NIL!")
        return
    end

    if #locations == 0 then
        NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ RPG.GetLocations() returned an EMPTY list!")
        return
    end

    NightmaresWillFollow.Log("4$ [Nightmares] 🗺️ Building location lookup...")

    for _, location in ipairs(locations) do
        if location.GetName then
            local locName = location:GetName()
            NightmaresWillFollow.locationsByName[locName] = location
            NightmaresWillFollow.Log("4$ [Nightmares] 📍 Location Name: " .. tostring(locName))
        else
            NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ Location missing GetName method!")
        end
    end

    NightmaresWillFollow.Log("4$ [Nightmares] 🗺️ Total locations found: " .. tostring(#locations))
end

function NightmaresWillFollow.SafeGetPlayerLocationId()
    local player = NightmaresWillFollow.GetPlayer()
    if not player then
        return nil
    end
    return NightmaresWillFollow.GetPlayerCurrentLocationId()
end

function NightmaresWillFollow.GetPlayerCurrentLocationId()
    local location = RPG.GetCurrentLocation()

    if location then
        if location.GetName then
            local locName = location:GetName()
            NightmaresWillFollow.Log("4$ [Nightmares] 🏘️ Player is currently in location: " .. tostring(locName))
            return locName
        else
            NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ Location object exists but has no GetName() method!")
            return nil
        end
    else
        NightmaresWillFollow.Log("4$ [Nightmares] 🏕️ No location detected (wilderness).")
        return nil
    end
end

function NightmaresWillFollow.CheckBodyDirtiness()
    local player = NightmaresWillFollow.GetPlayer()
    if player and player.actor then
        local isDirty = player.actor:IsBodyMoreDirty(0.2)
        NightmaresWillFollow.Log("4$ [Nightmares] 🛁 Dirtiness check: " .. tostring(isDirty))
        return isDirty
    end
    NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ No player or actor found for dirtiness check.")
    return false
end

-- For debugging how fast we will get dirty
function NightmaresWillFollow.TrackBodyDirtiness()
    Script.SetTimer(30000, function() -- every 30s
        local player = NightmaresWillFollow.GetPlayer()
        if player and player.actor then
            if player.actor:IsBodyMoreDirty(0.8) then
                NightmaresWillFollow.Log("4$ [Nightmares] 🛁 Player extremely dirty! (80%+)")
            elseif player.actor:IsBodyMoreDirty(0.6) then
                NightmaresWillFollow.Log("4$ [Nightmares] 🛁 Player very dirty (60%+)")
            elseif player.actor:IsBodyMoreDirty(0.4) then
                NightmaresWillFollow.Log("4$ [Nightmares] 🛁 Player getting dirty (40%+)")
            elseif player.actor:IsBodyMoreDirty(0.2) then
                NightmaresWillFollow.Log("4$ [Nightmares] 🛁 Player starting to get dirty (20%+)")
            else
                NightmaresWillFollow.Log("4$ [Nightmares] 🛁 Player still clean.")
            end
        end
        NightmaresWillFollow.TrackBodyDirtiness() -- continue polling
    end)
end

function NightmaresWillFollow.GetIndulgenceDebt()
    if RPG and RPG.GetIndulgencePrice then
        local indulgencePrice = RPG.GetIndulgencePrice() or 0
        NightmaresWillFollow.Log("4$ [Nightmares] 💰 Indulgence debt (decigroschen): " .. tostring(indulgencePrice))
        return indulgencePrice
    else
        NightmaresWillFollow.Log("4$ [Nightmares] ❗ RPG.GetIndulgencePrice not available!")
        return 0
    end
end

function NightmaresWillFollow.CheckIfBedIsIndoors(bedEntity)
    if not bedEntity or not bedEntity.id then
        NightmaresWillFollow.Log("4$ [Nightmares] ❌ No bed entity provided for indoor check.")
        return false
    end

    local isInside = bedEntity:IsEntityInside() or 0
    local isHome = bedEntity.Properties and bedEntity.Properties.bOwnedByHome == true

    NightmaresWillFollow.Log(string.format(
        "4$ [Nightmares] 🛏️ Indoor volume check: %.2f | bOwnedByHome: %s",
        isInside, tostring(isHome)
    ))

    if isHome then
        NightmaresWillFollow.Log("4$ [Nightmares] 🏡 Bed confirmed as indoors (via Properties.bOwnedByHome).")
        return true
    else
        NightmaresWillFollow.Log("4$ [Nightmares] 🏕️ Bed is not fully sheltered — applying outdoor logic.")
        return false
    end
end

local qualityOrder = { low = 1, medium = 2, good = 3, exceptional = 4 }
function NightmaresWillFollow.IsItemEffectiveForBed(currentBed, maxAllowed)
    return (qualityOrder[currentBed] or 0) <= (qualityOrder[maxAllowed] or 4)
end

function NightmaresWillFollow.DumpTable(t, indent)
    indent = indent or ""
    for k, v in pairs(t) do
        local key = tostring(k)
        local val = tostring(v)

        if type(v) == "table" then
            NightmaresWillFollow.Log(indent .. key .. " = {")
            NightmaresWillFollow.DumpTable(v, indent .. "  ")
            NightmaresWillFollow.Log(indent .. "}")
        else
            NightmaresWillFollow.Log(indent .. key .. " = " .. val)
        end
    end
end

function NightmaresWillFollow.LogSleepSessionSummary(modifiers, finalChance)
    NightmaresWillFollow.Log("4$ [Nightmares] 🛏️ Final Sleep Summary:")
    NightmaresWillFollow.Log("4$ [Nightmares] ─────────────────────────────────────────")
    NightmaresWillFollow.Log(string.format("4$ [Nightmares] 🛌 Bed Quality Base Chance: %.0f%%",
        modifiers.baseChance * 100))
    NightmaresWillFollow.Log(string.format("4$ [Nightmares] ❤️ Health Modifier: %.0f%%", modifiers.healthModifier * 100))
    NightmaresWillFollow.Log(string.format("4$ [Nightmares] 🛡️ Sleep Item Protection: %.0f%%",
        modifiers.protectionBonus * 100))
    NightmaresWillFollow.Log(string.format("4$ [Nightmares] 🌧️ Rain Modifier: %.0f%%", modifiers.rainModifier * 100))
    NightmaresWillFollow.Log(string.format("4$ [Nightmares] 🛁 Dirtiness Modifier: %.0f%%",
        modifiers.dirtinessModifier * 100))
    NightmaresWillFollow.Log(string.format("4$ [Nightmares] ⚖️ Indulgence Debt (sins): %d", modifiers.indulgenceDebt))
    NightmaresWillFollow.Log(string.format("4$ [Nightmares] 🎯 Final Nightmare Chance: %.0f%%", finalChance * 100))
    NightmaresWillFollow.Log("4$ [Nightmares] ─────────────────────────────────────────")

    NightmaresWillFollow.Log("✅ Nightmare lifecycle complete [v0.9.4-" .. tostring(os.time()) .. "]")
end

function NightmaresWillFollow.LogNearbyEntities(playerPos, radius, filterClass)
    local allEntities = System.GetEntitiesInSphere(playerPos, radius)
    if not allEntities then
        NightmaresWillFollow.Log("4$ [Nightmares] ❌ Failed to get nearby entities (nil result)")
        return
    end

    NightmaresWillFollow.Log("4$ [Nightmares] 🛰 Nearby entities (" ..
        tostring(#allEntities) .. ") within " .. radius .. "m:")

    for _, entity in ipairs(allEntities) do
        if entity then
            local class = entity.class or "unknown"
            if not filterClass or class == filterClass then
                local name = entity.GetName and entity:GetName() or "unknown"
                NightmaresWillFollow.Log("4$ [Nightmares] 🔍 Entity: " .. name .. " (Class: " .. class .. ")")
            end
        else
            NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ Null entity found in list")
        end
    end
end

function NightmaresWillFollow.CheckIfTentShelterNearby(pos, radius)
    local entities = System.GetEntitiesInSphere(pos, radius)
    if not entities then return false end

    for _, entity in ipairs(entities) do
        if entity then
            local name = entity.GetName and entity:GetName():lower() or ""
            local class = entity.class or ""

            -- Match tent trigger or smart object
            if name:find("tent") and (
                    class == "ActionTrigger" or
                    class == "SmartObjectHolder" or
                    class == "StanceSmartObject"
                ) then
                NightmaresWillFollow.Log("4$ [Nightmares] 🏕️ Tent-like shelter detected: " ..
                    name .. " (" .. class .. ")")
                return true
            end
        end
    end

    return false
end

function NightmaresWillFollow.ApplyBuff(buffId)
    local soul = NightmaresWillFollow.player and NightmaresWillFollow.player.soul
    if soul then
        return soul:AddBuff(buffId)
    else
        NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ Cannot apply buff — player or soul is nil.")
    end
    return nil
end

function NightmaresWillFollow.TrackSleepStartTime()
    local player = NightmaresWillFollow.GetPlayer()
    if not (player and player.GetTimeOfDayHour) then
        NightmaresWillFollow.Log("4$ [Nightmares] ❌ Cannot record sleep start — missing player or time function.")
        return
    end

    NightmaresWillFollow.sleepSession.sleepStartTime = player:GetTimeOfDayHour()
    NightmaresWillFollow.Log("4$ [Nightmares] ⏰ Sleep started at hour: " ..
        NightmaresWillFollow.sleepSession.sleepStartTime)
end

function NightmaresWillFollow.TrackSleepEndTimeAndDuration()
    local player = NightmaresWillFollow.GetPlayer()
    if not (player and player.GetTimeOfDayHour) then
        NightmaresWillFollow.Log("4$ [Nightmares] ❌ Cannot record sleep end — missing player or time function.")
        return
    end

    local endTime = player:GetTimeOfDayHour()
    local startTime = NightmaresWillFollow.sleepSession.sleepStartTime or 0

    local duration = endTime >= startTime
        and (endTime - startTime)
        or ((24 - startTime) + endTime)

    NightmaresWillFollow.sleepSession.sleepEndTime = endTime
    NightmaresWillFollow.sleepSession.sleepDurationHours = duration

    NightmaresWillFollow.Log(string.format(
        "4$ [Nightmares] ⏰ Sleep started at %.2f, ended at %.2f, total duration: %.2f hours",
        startTime, endTime, duration
    ))
end

function NightmaresWillFollow.DebugPreviewExhaustionDrain(severity, hoursSlept)
    local config = NightmaresWillFollow.ExhaustionDrainConfig
    local base = config[severity] or 0
    local bonus = (hoursSlept >= config.durationBonusThreshold)
        and math.floor(base * config.durationReductionFactor)
        or 0
    local final = math.max(base - bonus, 0)

    NightmaresWillFollow.Log(string.format(
        "4$ [DebugDrain] Severity: %s, Sleep: %.2f hrs → Base: %d, Bonus Reduction: %d, Final Drain: %d",
        severity, hoursSlept, base, bonus, final
    ))
end

function NightmaresWillFollow.LogNightmareProbabilities(weights, roll, selectedType, indulgence, sinfulHours)
    NightmaresWillFollow.Log("4$ [Nightmares] 🎯 Nightmare Probability Breakdown")

    if indulgence ~= nil then
        NightmaresWillFollow.Log("4$   ⚖️ Indulgence debt: " .. tostring(indulgence))
    end

    if sinfulHours ~= nil then
        NightmaresWillFollow.Log("4$   ⏱ Sinful sleep hours: " .. string.format("%.2f", sinfulHours))
    end

    local total = weights.default + weights.guilt + weights.storm

    if NightmaresWillFollow.sleepSession and NightmaresWillFollow.sleepSession.maxRainDuringSleep then
        local rain = NightmaresWillFollow.sleepSession.maxRainDuringSleep
        NightmaresWillFollow.Log("4$   🌧 Max rain during sleep: " .. string.format("%.1f%%", rain * 100))
    end

    NightmaresWillFollow.Log("4$   🔢 Final Weights:")
    NightmaresWillFollow.Log(string.format("4$     - storm: %d (%.1f%%)", weights.storm, weights.storm / total * 100))
    NightmaresWillFollow.Log(string.format("4$     - default: %d (%.1f%%)", weights.default,
        weights.default / total * 100))
    NightmaresWillFollow.Log(string.format("4$     - guilt: %d (%.1f%%)", weights.guilt, weights.guilt / total * 100))
    NightmaresWillFollow.Log("4$   🧮 Total Weight: " .. tostring(total))

    if roll and selectedType and selectedType ~= "none" then
        NightmaresWillFollow.Log("4$   🎲 Roll Result: " .. roll .. " → Selected: " .. selectedType)
    else
        NightmaresWillFollow.Log("4$   🎲 No nightmare occurred — roll was not within threshold.")
    end
end

function NightmaresWillFollow.IsPlayerSheltered()
    local session = NightmaresWillFollow.sleepSession
    if not session then return false end
    return session.sheltered or NightmaresWillFollow.sleptIndoors
end
