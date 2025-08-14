System.LogAlways("4$ Nightmares: BuffLogic.lua loaded")

function NightmaresWillFollow.GetInferredSleepQuality(adjustedRate)
    if adjustedRate >= 0.9 then
        return "exceptional"
    elseif adjustedRate >= 0.7 then
        return "high"
    elseif adjustedRate >= 0.5 then
        return "medium"
    elseif adjustedRate >= 0.3 then
        return "low"
    else
        return "ground"
    end
end

function NightmaresWillFollow.CalculateNightmareChance()
    local quality = NightmaresWillFollow.lastBedQuality or "ground"
    local baseChance = NightmaresWillFollow.BedQualityChances[quality]

    if not baseChance then
        NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ Unknown bed quality: " .. tostring(quality) .. ", using 50% chance.")
        baseChance = 0.5
    else
        NightmaresWillFollow.Log("4$ [Nightmares] 🎯 Base Nightmare Chance from bed quality (" ..
            quality .. "): " .. tostring(baseChance * 100) .. "%")
    end

    -- Final clamping
    if baseChance > 1 then baseChance = 1 end
    if baseChance < 0 then baseChance = 0 end

    return baseChance
end

function NightmaresWillFollow.PlayerHasNightmareBuff()
    return NightmaresWillFollow.activeNightmareSeverity ~= nil
end

function NightmaresWillFollow.RemoveActiveNightmareBuff()
    local player = NightmaresWillFollow.GetPlayer()
    if not player or not player.soul then return end

    if NightmaresWillFollow.activeNightmareInstanceId then
        local ok, err = pcall(function()
            player.soul:RemoveBuff(NightmaresWillFollow.activeNightmareInstanceId)
            NightmaresWillFollow.Log("4$ [Nightmares] 🧹 Removed active nightmare buff (" ..
                tostring(NightmaresWillFollow.activeNightmareSeverity) .. ")")
        end)

        if not ok then
            NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ Failed to remove nightmare buff: " .. tostring(err))
        end
    else
        NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ No active nightmare buff instance recorded.")
    end

    NightmaresWillFollow.activeNightmareSeverity = nil
    NightmaresWillFollow.activeNightmareInstanceId = nil
end

function NightmaresWillFollow.OnWakeFromSleep(minExhaust, finalExhaust, duration)
    NightmaresWillFollow.Log("4$ Nightmares: ⚠️ Entered OnWakeFromSleep")

    NightmaresWillFollow.TrackSleepEndTimeAndDuration()

    -- Prevent nightmare if slept less than 2 hours
    if NightmaresWillFollow.sleepSession.sleepDurationHours and NightmaresWillFollow.sleepSession.sleepDurationHours < 2 then
        NightmaresWillFollow.Log("4$ [Nightmares] 😌 Short sleep (<2h), skipping nightmare roll.")
        NightmaresWillFollow.GuiltSystem.UpdateCounterAfterSleep()
        NightmaresWillFollow.Log("4$ [Nightmares] ✅ Sleep session completed — no nightmares, no issues.")
        return
    end

    local gain = finalExhaust - minExhaust
    local clampedDuration = math.max(duration, 10)
    local adjustedRate = gain / clampedDuration

    NightmaresWillFollow.Log(string.format(
        "4$ Nightmares: Sleep gain = %.2f, duration = %.2f, adjustedRate = %.4f",
        gain, duration, adjustedRate))

    if not NightmaresWillFollow.lastBedQuality then
        NightmaresWillFollow.lastBedQuality = "medium"
        NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ No bed found — assuming medium quality sleep.")
    end

    -- Calculate all chances
    local finalChance, modifiers = NightmaresWillFollow.CalculateFinalNightmareChance()
    NightmaresWillFollow.LogSleepSessionSummary(modifiers, finalChance)

    -- Delay post-sleep processing slightly
    Script.SetTimer(500, function()
        local debugSeverity = tostring(NightmaresWillFollow.debugSeverityOverride)
        NightmaresWillFollow.Log("4$ [DEBUG] 🧪 debugSeverityOverride = " .. debugSeverity)

        local session = NightmaresWillFollow.sleepSession
        if not session then return end

        NightmaresWillFollow.TryApplyNightmare(finalChance)

        -- ✅ Mark as handled before scheduling secondary effects
        session.nightmareHandled = true
        NightmaresWillFollow.Log("4$ [Nightmares] ✅ Marked nightmareHandled = true")

        local session = NightmaresWillFollow.sleepSession or {}
        NightmaresWillFollow.Log(string.format(
            "4$ [DEBUG] 🏠 Post-sleep state: sleptIndoors = %s | sheltered = %s",
            tostring(session.sleptIndoors), tostring(session.sheltered)
        ))

        NightmaresWillFollow.Log("4$ [DEBUG] 🛏️ Bed quality at wake: " .. tostring(session.bedQuality or "unknown"))

        if not session.bedQuality then
            NightmaresWillFollow.Log("4$ [DEBUG] ❗ No bed quality found — did FindNearbyBed() fail?")
        end

        -- 🌩️ Schedule secondary effects with delay to ensure player is fully awake
        Script.SetTimer(500, function()
            if NightmaresWillFollow.activeNightmareType then
                NightmaresWillFollow.ApplySecondaryEffects(NightmaresWillFollow.activeNightmareType)
                NightmaresWillFollow.Log("4$ [DEBUG] 🧪 Secondary effects applied post-wake.")
            end
        end)

        NightmaresWillFollow.ApplyExhaustionPenaltyFromNightmare()
        NightmaresWillFollow.ApplyGoodSleepBuffIfEligible()
        NightmaresWillFollow.TryApplyPavlenasBlessing()
        NightmaresWillFollow.ApplyWetnessDebuffIfNeeded()

        -- 🌧️ Rain-based unrest penalty
        local rain = session.maxRainDuringSleep or 0
        if not session.sheltered and rain > 0 then
            local unrestPenalty = math.min(math.floor(rain * 50), 30)
            local soul = NightmaresWillFollow.player and NightmaresWillFollow.player.soul
            if soul then
                local currentExhaust = soul:GetState("exhaust") or 100
                local newExhaust = math.max(0, currentExhaust - unrestPenalty)
                soul:SetState("exhaust", newExhaust)

                NightmaresWillFollow.Log(string.format(
                    "4$ [Nightmares] 🌧️ Rain-based unrest penalty applied: -%d exhaustion (rain: %.2f%%)",
                    unrestPenalty, rain * 100))
            else
                NightmaresWillFollow.Log("4$ [Nightmares] ❌ Could not apply unrest penalty (no soul).")
            end
        end

        -- Guilt tracking
        NightmaresWillFollow.GuiltSystem.UpdateCounterAfterSleep()
        NightmaresWillFollow.Log("4$ [Guilt] 🧾 Guilt counter updated post-sleep.")

        -- 🌿 Log peaceful probabilities if no nightmare was applied
        if not NightmaresWillFollow.activeNightmareType then
            local indulgence = NightmaresWillFollow.GuiltSystem.GetIndulgence() or 0
            local sinfulHours = NightmaresWillFollow.sinfulSleepHours or 0
            local weights = NightmaresWillFollow.cachedNightmareWeights or {}
            local roll = NightmaresWillFollow.cachedRollResult
            local selectedType = NightmaresWillFollow.cachedSelectedType or "none"

            NightmaresWillFollow.Log("4$ [Nightmares] 🌿 Peaceful sleep — no nightmare occurred.")
            NightmaresWillFollow.LogNightmareProbabilities(weights, roll, selectedType, indulgence, sinfulHours)
        end

        NightmaresWillFollow.Log("4$ [Nightmares] ✅ Post-sleep effect sequence completed.")
    end)
end

function NightmaresWillFollow.CalculateHealthModifier()
    local player = NightmaresWillFollow.GetPlayer()
    if not player or not player.soul then
        NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ Cannot fetch health, skipping health modifier.")
        return 0
    end

    local health = player.soul:GetState("health") or 100
    NightmaresWillFollow.Log("4$ [Nightmares] ❤️ Player Health: " .. tostring(health))

    local healthModifier = 0

    if health >= 90 then
        healthModifier = -0.10 -- 10% bonus if full health
    elseif health < 30 then
        healthModifier = 0.30  -- big punishment if very low health
    elseif health < 60 then
        healthModifier = 0.20  -- moderate punishment
    else
        healthModifier = 0.05  -- minor effect
    end

    NightmaresWillFollow.Log("4$ [Nightmares] 🎯 Health Modifier to Nightmare Chance: " ..
        tostring(healthModifier * 100) .. "%")

    return healthModifier
end

function NightmaresWillFollow.SafeHasItem(player, uid)
    if not player or not player.inventory then
        return false
    end

    local ok, result = pcall(function()
        if player.inventory.GetCountOfClass then
            return player.inventory:GetCountOfClass(uid) > 0
        else
            return false
        end
    end)

    if not ok then
        NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ SafeHasItem failed: " .. tostring(uid))
        return false
    end

    return result
end

function NightmaresWillFollow.CalculateProtectionBonus()
    NightmaresWillFollow.Log("4$ [Nightmares] 🧪 Entered CalculateProtectionBonus()!")

    local player = NightmaresWillFollow.GetPlayer()
    if not player or not player.inventory then
        NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ No player or inventory found, no sleep item protection applied.")
        return 0
    end

    if not NightmaresWillFollow.sleepProtectionItems then
        NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ No sleepProtectionItems table found!")
        return 0
    end

    local totalBonus = 0
    local bedQuality = NightmaresWillFollow.sleepSession and NightmaresWillFollow.sleepSession.bedQuality or "low"

    local bestNecklace = nil
    local bestBonus = nil

    for itemName, itemData in pairs(NightmaresWillFollow.sleepProtectionItems) do
        if itemData and itemData.uid then
            if NightmaresWillFollow.SafeHasItem(player, itemData.uid) then
                local allowed = NightmaresWillFollow.IsItemEffectiveForBed(bedQuality,
                    itemData.maxBedQuality or "exceptional")

                if allowed then
                    if itemData.isNecklace then
                        if not bestBonus or itemData.bonus < bestBonus then
                            bestNecklace = itemName
                            bestBonus = itemData.bonus
                        end
                    else
                        totalBonus = totalBonus + itemData.bonus
                        NightmaresWillFollow.Log(string.format(
                            "4$ [Nightmares] 🛡 Sleep item '%s' applied: %+d%% (bed: %s)",
                            itemName, itemData.bonus * 100, bedQuality
                        ))
                    end
                else
                    NightmaresWillFollow.Log(string.format(
                        "4$ [Nightmares] 🛡 Sleep item '%s' skipped — ineffective with bed: %s",
                        itemName, bedQuality
                    ))
                end
            end
        end
    end

    if bestNecklace and bestBonus then
        totalBonus = totalBonus + bestBonus
        NightmaresWillFollow.Log(string.format(
            "4$ [Nightmares] 👑 Best necklace '%s' applied: %+d%%",
            bestNecklace, bestBonus * 100
        ))
    end

    -- 🛡 Clamp total bonus to a maximum of -25%
    if totalBonus < -0.25 then
        totalBonus = -0.25
        NightmaresWillFollow.Log("4$ [Nightmares] 🛡 Protection bonus capped at -25%.")
    end

    NightmaresWillFollow.Log("4$ [Nightmares] 🛡 Total sleep protection bonus: " .. tostring(totalBonus * 100) .. "%")

    return totalBonus
end

function NightmaresWillFollow.CalculateRainModifier()
    if not EnvironmentModule or not EnvironmentModule.GetRainIntensity then
        return 0
    end

    local rain = EnvironmentModule.GetRainIntensity() or 0
    local modifier = 0

    if rain >= 60 then
        modifier = 0.15 -- Heavy rain/storm
        NightmaresWillFollow.Log("4$ [Nightmares] ⚡ Heavy rain detected (" ..
            tostring(rain) .. "%), increasing nightmare chance by 15%.")
    elseif rain > 0 then
        modifier = -0.10 -- Light rain / mist
        NightmaresWillFollow.Log("4$ [Nightmares] 🌧 Light rain detected (" ..
            tostring(rain) .. "%), lowering nightmare chance by 10%.")
    else
        NightmaresWillFollow.Log("4$ [Nightmares] ☀️ No rain detected (" .. tostring(rain) .. "%), no modifier.")
    end

    return modifier
end

function NightmaresWillFollow.CalculateIndulgenceModifier()
    local debt = NightmaresWillFollow.GetIndulgenceDebt() or 0
    return debt
end

function NightmaresWillFollow.CalculateDirtinessModifier()
    local player = NightmaresWillFollow.GetPlayer()
    if not player or not player.actor then
        NightmaresWillFollow.Log("4$ [Nightmares] ❌ No player/actor found for dirtiness check.")
        return 0
    end

    if player.actor:IsBodyMoreDirty(0.2) then
        NightmaresWillFollow.Log("4$ [Nightmares] 🛁 Player is dirty! Increasing nightmare chance by 20%.")
        return 0.20
    else
        NightmaresWillFollow.Log("4$ [Nightmares] 🧼 Player is clean, no dirtiness penalty.")
        return 0
    end
end

function NightmaresWillFollow.DetermineNightmareSeverity(nightmareType)
    nightmareType = nightmareType or NightmaresWillFollow.NightmareType.DEFAULT
    local roll = math.random(0, 100)
    NightmaresWillFollow.Log("4$ [Nightmares] 🎯 Initial nightmare severity roll: " .. tostring(roll))

    local bedQuality = NightmaresWillFollow.lastBedQuality or "unknown"
    local mod = NightmaresWillFollow.GetBedQualitySeverityModifier(bedQuality)
    roll = roll + mod

    NightmaresWillFollow.Log("4$ [Nightmares] 🛏️ Bed quality '" ..
        bedQuality .. "' adjusted severity roll by " .. tostring(mod))

    -- Adjust roll based on player health
    local player = NightmaresWillFollow.GetPlayer()
    if player and player.soul then
        local health = player.soul:GetState("health") or 100
        NightmaresWillFollow.Log("4$ [Nightmares] ❤️ Player health during severity check: " .. tostring(health))

        if health >= 90 then
            roll = roll - 10
            NightmaresWillFollow.Log("4$ [Nightmares] ❤️ Very high health, severity roll adjusted by -10")
        elseif health < 30 then
            roll = roll + 20
            NightmaresWillFollow.Log("4$ [Nightmares] ❤️ Critically low health, severity roll adjusted by +20")
        elseif health < 60 then
            roll = roll + 10
            NightmaresWillFollow.Log("4$ [Nightmares] ❤️ Moderately low health, severity roll adjusted by +10")
        else
            roll = roll + 5
            NightmaresWillFollow.Log("4$ [Nightmares] ❤️ Slightly low health, severity roll adjusted by +5")
        end
    else
        NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ No player soul found for health-based severity adjustment.")
    end

    -- 🌩️ Storm-specific severity adjustment
    if nightmareType == NightmaresWillFollow.NightmareType.STORM then
        local rain = NightmaresWillFollow.sleepSession and NightmaresWillFollow.sleepSession.maxRainDuringSleep or 0
        local rainSeverityMod = math.floor(rain * 30) -- up to +30 for 100% rain
        roll = roll + rainSeverityMod

        NightmaresWillFollow.Log(string.format(
            "4$ [Nightmares] 🌧 Storm severity adjusted by +%d due to rain %.1f%%",
            rainSeverityMod, rain * 100
        ))
    end


    -- 🧪 Debug override
    if NightmaresWillFollow.debugSeverityOverride then
        NightmaresWillFollow.Log("4$ [Nightmares] 🧪 Overriding severity: " .. NightmaresWillFollow.debugSeverityOverride)
        return NightmaresWillFollow.debugSeverityOverride
    end

    -- Final severity decision
    NightmaresWillFollow.Log("4$ [Nightmares] 🎯 Final nightmare severity roll after all adjustments: " .. tostring(roll))

    if roll <= 40 then
        NightmaresWillFollow.Log("4$ [Nightmares] 🎯 Nightmare severity determined: LIGHT")
        return NightmaresWillFollow.NightmareSeverity.Light
    elseif roll <= 80 then
        NightmaresWillFollow.Log("4$ [Nightmares] 🎯 Nightmare severity determined: MODERATE")
        return NightmaresWillFollow.NightmareSeverity.Moderate
    else
        NightmaresWillFollow.Log("4$ [Nightmares] 🎯 Nightmare severity determined: SEVERE")
        return NightmaresWillFollow.NightmareSeverity.Severe
    end
end

function NightmaresWillFollow.ChooseNightmareType()
    NightmaresWillFollow.Log("4$ [Nightmares] 🎲 Choosing nightmare type based on weighted system...")

    if NightmaresWillFollow.debugTypeOverride then
        -- Just return normal base weights and let SelectNightmareTypeAndSeverity handle the override
        return NightmaresWillFollow.debugTypeOverride, {
            default = NightmaresWillFollow.BaseNightmareWeights.default,
            guilt = NightmaresWillFollow.BaseNightmareWeights.guilt,
            storm = NightmaresWillFollow.BaseNightmareWeights.storm,
        }, nil
    end

    -- Clone base weights
    local nightmareWeights = {
        default = NightmaresWillFollow.BaseNightmareWeights.default,
        guilt = NightmaresWillFollow.BaseNightmareWeights.guilt,
        storm = NightmaresWillFollow.BaseNightmareWeights.storm,
    }

    -- 🧠 Apply modular guilt weight logic
    NightmaresWillFollow.GuiltSystem.ModifyNightmareWeights(nightmareWeights)

    -- 🌧️ Storm Nightmares — only possible if rain occurred
    local rainDuringSleep = NightmaresWillFollow.sleepSession and NightmaresWillFollow.sleepSession.maxRainDuringSleep or
        0

    if rainDuringSleep > 0 then
        local bonus = math.floor(rainDuringSleep * 100)
        nightmareWeights.storm = nightmareWeights.storm + bonus
        NightmaresWillFollow.Log(string.format("4$ [Nightmares] 🌧 Storm weight scaled by rain: +%d", bonus))
    else
        nightmareWeights.storm = 0
        NightmaresWillFollow.Log("4$ [Nightmares] 🌧 No rain during sleep — storm nightmares disabled.")
    end

    -- Final roll
    local totalWeight = (nightmareWeights.default or 0) + (nightmareWeights.guilt or 0) + (nightmareWeights.storm or 0)
    NightmaresWillFollow.Log(string.format(
        "4$ [Nightmares] 🎯 Final Weights: Default=%d, Guilt=%d, Storm=%d (Total=%d)",
        nightmareWeights.default or 0, nightmareWeights.guilt or 0, nightmareWeights.storm or 0, totalWeight
    ))

    local roll = math.random(1, totalWeight)
    NightmaresWillFollow.Log("4$ [Nightmares] 🎲 Random roll result: " .. tostring(roll))

    local selectedType
    if roll <= nightmareWeights.default then
        selectedType = NightmaresWillFollow.NightmareType.DEFAULT
        NightmaresWillFollow.Log("4$ [Nightmares] 🌙 Default nightmare selected.")
    elseif roll <= (nightmareWeights.default + nightmareWeights.guilt) then
        selectedType = NightmaresWillFollow.NightmareType.GUILT
        NightmaresWillFollow.Log("4$ [Nightmares] 😔 Guilt nightmare selected.")
    else
        selectedType = NightmaresWillFollow.NightmareType.STORM
        NightmaresWillFollow.Log("4$ [Nightmares] 🌩️ Storm nightmare selected.")
    end

    -- Cache
    NightmaresWillFollow.cachedNightmareWeights = nightmareWeights
    NightmaresWillFollow.cachedTotalWeight = totalWeight
    NightmaresWillFollow.cachedSelectedType = selectedType
    NightmaresWillFollow.cachedRollResult = roll

    local indulgence = NightmaresWillFollow.GuiltSystem.GetIndulgence() or 0
    local sinfulHours = NightmaresWillFollow.sinfulSleepHours or 0

    NightmaresWillFollow.LogNightmareProbabilities(nightmareWeights, roll, selectedType, indulgence, sinfulHours)
    return selectedType, nightmareWeights, roll
end

function NightmaresWillFollow.CalculateFinalNightmareChance()
    local baseChance = NightmaresWillFollow.CalculateNightmareChance()
    local healthModifier = NightmaresWillFollow.CalculateHealthModifier()
    local protectionBonus = NightmaresWillFollow.CalculateProtectionBonus()
    local dirtinessModifier = NightmaresWillFollow.CalculateDirtinessModifier()
    local indulgenceDebt = NightmaresWillFollow.GetIndulgenceDebt()

    local rainModifier = NightmaresWillFollow.CalculateRainModifier()

    local finalChance = baseChance + healthModifier + protectionBonus + rainModifier + dirtinessModifier
    finalChance = math.max(0, math.min(finalChance, 1)) -- Clamp

    return finalChance, {
        baseChance = baseChance,
        healthModifier = healthModifier,
        protectionBonus = protectionBonus,
        dirtinessModifier = dirtinessModifier,
        rainModifier = rainModifier,
        indulgenceDebt = indulgenceDebt
    }
end

function NightmaresWillFollow.GetBuffIdForTypeAndSeverity(type, severity)
    -- Handle severity-based types (DEFAULT, STORM, GUILT)
    if type == NightmaresWillFollow.NightmareType.DEFAULT
        or type == NightmaresWillFollow.NightmareType.STORM
        or type == NightmaresWillFollow.NightmareType.GUILT then
        local buffs = NightmaresWillFollow.NightmareBuffs[type]
        if not buffs then return nil end

        -- Normalize severity key to lowercase for safe table lookup
        return buffs[string.lower(severity)]
    end

    -- Fallback: not recognized
    return nil
end

-- 1. Should we apply a nightmare based on chance?
function NightmaresWillFollow.ShouldApplyNightmare(finalChance)
    if math.random() >= finalChance then
        NightmaresWillFollow.Log("4$ Nightmares: 🌿 Peaceful sleep, no nightmare.")
        return false
    end
    NightmaresWillFollow.Log("4$ Nightmares: 🌿 Nightmare roll succeeded, applying buff...")
    return true
end

-- 2. Determine nightmare type and severity
function NightmaresWillFollow.SelectNightmareTypeAndSeverity()
    local ok, result = pcall(function()
        local nType, nWeights, nRoll = NightmaresWillFollow.ChooseNightmareType()

        -- Apply type override
        if NightmaresWillFollow.debugTypeOverride then
            nType = NightmaresWillFollow.debugTypeOverride
            NightmaresWillFollow.Log("4$ [DEBUG] 💀 Forcing debug nightmare type override: " .. tostring(nType))
        end

        -- Determine severity
        local nSeverity
        if NightmaresWillFollow.debugSeverityOverride then
            nSeverity = NightmaresWillFollow.debugSeverityOverride
            NightmaresWillFollow.Log("4$ [DEBUG] 🔥 Forcing debug nightmare severity override: " .. tostring(nSeverity))
        elseif nType == NightmaresWillFollow.NightmareType.GUILT then
            local indulgence = NightmaresWillFollow.GuiltSystem and NightmaresWillFollow.GuiltSystem.GetIndulgence and
                NightmaresWillFollow.GuiltSystem.GetIndulgence() or 0
            local sinfulHours = NightmaresWillFollow.sinfulSleepHours or 0
            nSeverity = NightmaresWillFollow.GuiltSystem.GetGuiltSeverity()
            NightmaresWillFollow.Log("4$ [Guilt] 🔥 Guilt severity based on indulgence: " .. tostring(nSeverity))
        else
            nSeverity = NightmaresWillFollow.DetermineNightmareSeverity(nType)
            NightmaresWillFollow.Log("4$ [DEBUG] 🎯 Standard nightmare severity: " .. tostring(nSeverity))
        end

        -- Final log
        NightmaresWillFollow.Log(string.format(
            "4$ [Nightmares] 🧠 FINAL Nightmare Decision → Type: %s | Severity: %s | Roll: %s",
            tostring(nType), tostring(nSeverity), tostring(nRoll or "n/a")
        ))

        return {
            nightmareType = nType,
            severity = nSeverity,
            weights = nWeights,
            roll = nRoll
        }
    end)

    if not ok then
        NightmaresWillFollow.Log("4$ ❌ [ERROR] SelectNightmareTypeAndSeverity failed: " .. tostring(result))
        return NightmaresWillFollow.NightmareType.DEFAULT, "light", {}, nil, NightmaresWillFollow.NightmareType.DEFAULT
    end

    return result.nightmareType, result.severity, result.weights, result.roll, result.nightmareType
end

-- 3. Apply any secondary effects
function NightmaresWillFollow.ApplySecondaryEffects(nightmareType)
    if nightmareType == NightmaresWillFollow.NightmareType.STORM then
        local fearBuffId = NightmaresWillFollow.commonDebuffs.fear
        if fearBuffId then
            NightmaresWillFollow.Log("4$ [Nightmares] ⏳ Scheduling delayed application of storm fear debuff...")

            -- Delay to ensure wake-up transition is fully complete
            Script.SetTimer(1000, function()
                -- 🛡️ Safety check: ensure nightmare has finished applying
                local session = NightmaresWillFollow.sleepSession
                if not session or not session.nightmareHandled then
                    NightmaresWillFollow.Log("4$ [Nightmares] ⛔ Skipping fear debuff — sleep session not finalized.")
                    return
                end

                -- 🎯 Attempt to apply fear debuff
                local applied = NightmaresWillFollow.ApplyBuff(fearBuffId)
                if applied then
                    NightmaresWillFollow.Log("4$ [Nightmares] 🧊 Storm fear debuff applied (delayed). Buff ID: " ..
                        tostring(fearBuffId))
                else
                    NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ Failed to apply fear debuff after delay.")
                end
            end)
        end
    end
end

-- 4. Apply the nightmare buff and drain exhaustion
function NightmaresWillFollow.ApplyNightmareBuff(nightmareType, severity)
    local player = NightmaresWillFollow.GetPlayer()
    --NightmaresWillFollow.Log("4$ [DEBUG] 👤 Got player: " .. tostring(player))

    local buffId = NightmaresWillFollow.GetBuffIdForTypeAndSeverity(nightmareType, severity)
    NightmaresWillFollow.Log("4$ [DEBUG] 🧾 Buff ID: " .. tostring(buffId))

    if not buffId then
        NightmaresWillFollow.Log("4$ Nightmares: ❌ No buff ID found for type: " .. tostring(nightmareType))
        return
    end

    local ok, err = pcall(function()
        NightmaresWillFollow.Log("4$ [DEBUG] 🧠 Attempting to apply buff...")

        NightmaresWillFollow.activeNightmareSeverity = severity
        NightmaresWillFollow.activeNightmareType = nightmareType

        -- Reset sinful sleep hours after guilt nightmare
        if nightmareType == NightmaresWillFollow.NightmareType.GUILT then
            NightmaresWillFollow.sinfulSleepHours = 0
            NightmaresWillFollow.Log("4$ [Guilt] 😈 Guilt nightmare triggered — sinful hours reset.")
        end

        local soul = player and player.soul
        --NightmaresWillFollow.Log("4$ [DEBUG] 👻 Player soul: " .. tostring(soul))

        local appliedInstance = soul:AddBuff(buffId)
        NightmaresWillFollow.Log("4$ [DEBUG] 🎯 Applied buff instance: " .. tostring(appliedInstance))

        NightmaresWillFollow.activeNightmareInstanceId = appliedInstance

        NightmaresWillFollow.Log("4$ Nightmares: 😱 Nightmare (" ..
            severity .. ", type: " .. nightmareType .. ") buff applied! Instance ID: " .. tostring(appliedInstance))
    end)

    if not ok then
        NightmaresWillFollow.Log("4$ Nightmares: ❌ Failed to apply nightmare buff! Error: " .. tostring(err))
    end
end

-- 5. Final orchestrator (optional replacement for ApplyNightmareIfRolled)
function NightmaresWillFollow.TryApplyNightmare(finalChance)
    -- Always evaluate and cache nightmare type + weights
    local nightmareType, severity, weights, roll, selected = NightmaresWillFollow.SelectNightmareTypeAndSeverity()

    NightmaresWillFollow.cachedNightmareWeights = weights
    NightmaresWillFollow.cachedTotalWeight =
        (weights and ((weights.default or 0) + (weights.guilt or 0) + (weights.storm or 0))) or 0
    NightmaresWillFollow.cachedSelectedType = selected or "none"
    NightmaresWillFollow.cachedRollResult = roll

    if not NightmaresWillFollow.ShouldApplyNightmare(finalChance) then
        NightmaresWillFollow.Log(string.format(
            "4$ [Nightmares] ❌ Nightmare skipped — final chance was %.0f%% and the roll did not pass. " ..
            "Selected type would have been: %s (%s severity).",
            finalChance,
            tostring(nightmareType),
            tostring(severity)
        ))
        return
    end

    NightmaresWillFollow.Log("4$ [DEBUG] ✅ ShouldApplyNightmare passed.")

    if NightmaresWillFollow.PlayerHasNightmareBuff() then
        NightmaresWillFollow.RemoveActiveNightmareBuff()
        NightmaresWillFollow.Log("4$ [DEBUG] 🧽 Removed previous nightmare buff.")
    end

    NightmaresWillFollow.Log("4$ [DEBUG] 🧠 Reusing selected nightmare type and severity.")
    NightmaresWillFollow.Log("4$ [DEBUG] 🎯 Selected type: " ..
        tostring(nightmareType) .. ", severity: " .. tostring(severity))

    -- ✅ Move assignment here to make it available to ApplySecondaryEffects
    NightmaresWillFollow.activeNightmareType = nightmareType
    NightmaresWillFollow.activeNightmareSeverity = severity

    NightmaresWillFollow.ApplyNightmareBuff(nightmareType, severity)
    NightmaresWillFollow.GuiltSystem.UpdateCounterAfterSleep()

    NightmaresWillFollow.Log("4$ [DEBUG] ✅ Nightmare applied successfully.")
end

function NightmaresWillFollow.ApplyGoodSleepBuffIfEligible()
    local session = NightmaresWillFollow.sleepSession
    if not session then return end

    -- Must sleep 7+ hours
    if not session.sleepDurationHours or session.sleepDurationHours < 7 then
        return
    end

    -- Must not have received a nightmare
    if NightmaresWillFollow.activeNightmareType then
        NightmaresWillFollow.Log("4$ [GoodSleep] ❌ Nightmare occurred — skipping good sleep buff.")
        return
    end

    -- Must be dry or indoors
    local rain = session.maxRainDuringSleep or 0
    if not session.sleptIndoors and rain >= 0.10 then
        NightmaresWillFollow.Log("4$ [GoodSleep] ❌ Too wet to feel well-rested.")
        return
    end

    -- 🏠 Debug indoor status
    NightmaresWillFollow.Log("4$ [GoodSleep] 🏠 sleptIndoors = " .. tostring(session.sleptIndoors))

    -- ✅ Must be indoors or good bed
    local quality = session.bedQuality or "low"
    local goodQuality = (quality == "medium" or quality == "mediumplus" or quality == "high" or quality == "exceptional")
    if not session.sleptIndoors and not goodQuality then
        NightmaresWillFollow.Log("4$ [GoodSleep] ❌ Bed was too poor and outdoors — no restful sleep.")
        return
    end

    -- ✅ Calculate again here for log visibility and consistency
    local bonus = NightmaresWillFollow.CalculateProtectionBonus()
    NightmaresWillFollow.Log(string.format("4$ [GoodSleep] ✅ Recalculated protection bonus at wake: %.0f%%", bonus * 100))

    local buffId = NightmaresWillFollow.commonDebuffs.goodnightssleep
    local applied = NightmaresWillFollow.ApplyBuff(buffId)

    if applied then
        NightmaresWillFollow.Log("4$ [GoodSleep] 🌞 You feel rested. Buff applied! ID: " .. buffId)
    else
        NightmaresWillFollow.Log("4$ [GoodSleep] ❌ Failed to apply good sleep buff.")
    end
end

function NightmaresWillFollow.ApplyExhaustionPenaltyFromNightmare()
    local session = NightmaresWillFollow.sleepSession
    if not session or not NightmaresWillFollow.activeNightmareSeverity then return end

    local config = NightmaresWillFollow.ExhaustionDrainConfig
    local severity = NightmaresWillFollow.activeNightmareSeverity
    local baseDrain = config[severity] or 0

    -- Sleep bonus: if player slept long enough, reduce penalty
    local sleepDuration = session.sleepDurationHours or 0
    local bonus = 0
    if sleepDuration >= config.durationBonusThreshold then
        bonus = math.floor(baseDrain * config.durationReductionFactor)
    end

    local finalDrain = math.max(baseDrain - bonus, 0)
    local soul = NightmaresWillFollow.player and NightmaresWillFollow.player.soul
    if not soul then return end

    local oldExhaust = soul:GetState("exhaust") or 100
    local newExhaust = math.max(0, oldExhaust - finalDrain)
    soul:SetState("exhaust", newExhaust)

    NightmaresWillFollow.Log(string.format(
        "4$ [Drain] 😴 Nightmare type: %s, severity: %s, sleep: %.2f hrs",
        NightmaresWillFollow.activeNightmareType, severity, sleepDuration
    ))
    NightmaresWillFollow.Log(string.format(
        "4$ [Drain] 🛏️ Exhaustion drain applied: -%d (bonus reduction: -%d)",
        finalDrain, bonus
    ))
    NightmaresWillFollow.Log(string.format(
        "4$ [Drain] ⚡ Exhaustion before: %.1f → after: %.1f",
        oldExhaust, newExhaust
    ))
end

function NightmaresWillFollow.GetBedQualitySeverityModifier(quality)
    local qualityValue = NightmaresWillFollow.BedQualityChances[quality or "unknown"] or 0.5

    -- Map quality chance to severity roll mod (0.0 = best, 1.0 = worst)
    -- You can tweak the scale (e.g., -30 to +30 range)
    local modifier = math.floor((qualityValue - 0.5) * 100) -- neutral at 0.5
    return modifier
end

function NightmaresWillFollow.TryApplyPavlenasBlessing()
    local session = NightmaresWillFollow.sleepSession or {}
    local player = NightmaresWillFollow.player
    local soul = player and player.soul
    local necklaceData = NightmaresWillFollow.sleepProtectionItems.PavlenaNecklace

    -- 📿 Validate player + item
    if not player or not necklaceData then
        NightmaresWillFollow.Log("4$ [Pavlena] ❌ Player or necklace data missing.")
        return
    end

    local hasNecklace = NightmaresWillFollow.SafeHasItem(player, necklaceData.uid)
    if not hasNecklace then
        NightmaresWillFollow.Log("4$ [Pavlena] ❌ Pavlena's necklace not owned.")
        return
    end

    -- 🛏 Poor bed only (ground, low, bench)
    local quality = session.bedQuality or "ground"
    local poorBed = (quality == "ground" or quality == "low" or quality == "bench")
    if not poorBed then
        NightmaresWillFollow.Log("4$ [Pavlena] ❌ Bed too good (" .. tostring(quality) .. ")")
        return
    end

    -- ☔ No rain during sleep
    local rain = session.maxRainDuringSleep or 0
    if rain > 0 then
        NightmaresWillFollow.Log(string.format("4$ [Pavlena] ❌ Rained during sleep (%.1f%%)", rain * 100))
        return
    end

    -- 😱 No nightmare occurred
    if NightmaresWillFollow.activeNightmareType then
        NightmaresWillFollow.Log("4$ [Pavlena] ❌ Nightmare occurred, blessing skipped.")
        return
    end

    -- 💤 Sleep duration long enough
    if not session.sleepDurationHours or session.sleepDurationHours < 6 then
        NightmaresWillFollow.Log("4$ [Pavlena] ❌ Sleep too short (" .. tostring(session.sleepDurationHours) .. "h)")
        return
    end

    -- ✅ All conditions passed
    NightmaresWillFollow.Log("4$ [Pavlena] ✅ All conditions passed — applying blessing.")
    local buffId = NightmaresWillFollow.commonDebuffs.pavlenasBlessing
    local applied = NightmaresWillFollow.ApplyBuff(buffId)

    -- 🌿 Grant alchemy XP
    local soul = NightmaresWillFollow.player and NightmaresWillFollow.player.soul
    if soul then
        local xp = math.random(10, 25)
        local levelUps = soul:AddSkillXP("alchemy", xp)

        -- 🧠 Safely notify XP gain
        if RPG and type(RPG.NotifyLevelXpGain) == "function" then
            pcall(function()
                RPG.NotifyLevelXpGain("alchemy") -- ✅ No soul param, matches confirmed pattern
            end)
        end

        NightmaresWillFollow.Log("4$ [Pavlena] 🌿 Granted +" .. xp .. " Alchemy XP. Level ups: " .. tostring(levelUps))
    else
        NightmaresWillFollow.Log("4$ [Pavlena] ❌ Could not grant XP — soul missing.")
    end

    if applied then
        NightmaresWillFollow.Log("4$ [Pavlena] 🌿 Pavlena's Blessing applied! ID: " .. buffId)
    else
        NightmaresWillFollow.Log("4$ [Pavlena] ❌ Failed to apply Pavlena's Blessing.")
    end
end
