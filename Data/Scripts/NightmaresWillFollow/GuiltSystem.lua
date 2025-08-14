-- GuiltSystem.lua
-- Phase 1: Indulgence-based guilt nightmare weighting and severity selection
NightmaresWillFollow.GuiltSystem = {}

-- Update this counter every time sleep ends
function NightmaresWillFollow.GuiltSystem.UpdateCounterAfterSleep()
    NightmaresWillFollow.Log("4$ [Guilt] 🔍 Entered UpdateCounterAfterSleep")
    local indulgence = NightmaresWillFollow.CalculateIndulgenceModifier() or 0
    local threshold = NightmaresWillFollow.IndulgenceThresholds.guilt_min or 500
    local duration = NightmaresWillFollow.sleepSession.sleepDurationHours or 0

    if indulgence > threshold then
        NightmaresWillFollow.sinfulSleepHours = (NightmaresWillFollow.sinfulSleepHours or 0) + duration

        NightmaresWillFollow.Log("4$ [Guilt] ⏱ Sinful sleep recorded: +" .. tostring(duration) ..
            "h → total = " .. tostring(NightmaresWillFollow.sinfulSleepHours) .. "h")
    else
        NightmaresWillFollow.sinfulSleepHours = 0
        NightmaresWillFollow.Log("4$ [Guilt] 🙏 Indulgence low — resetting sinful sleep hours.")
    end
end

function NightmaresWillFollow.GuiltSystem.GetIndulgence()
    return NightmaresWillFollow.CalculateIndulgenceModifier() or 0
end

function NightmaresWillFollow.GuiltSystem.ModifyNightmareWeights(weights)
    local guiltWeight = NightmaresWillFollow.GuiltSystem.CalculateFinalGuiltWeight()
    if guiltWeight > 0 then
        weights.guilt = (weights.guilt or 0) + guiltWeight
        NightmaresWillFollow.Log("4$ [Guilt] 🎭 Guilt weight added: " .. guiltWeight)
    else
        NightmaresWillFollow.Log("4$ [Guilt] 🕊️ Guilt weight = 0 (indulgence or modifiers too low)")
    end
end

function NightmaresWillFollow.GuiltSystem.GetGuiltSeverity()
    local indulgence = NightmaresWillFollow.GuiltSystem.GetIndulgence()
    local thresholds = NightmaresWillFollow.IndulgenceThresholds

    if indulgence > thresholds.severe then
        NightmaresWillFollow.Log("4$ [Guilt] 😱 Severity: SEVERE (indulgence = " .. indulgence .. ")")
        return NightmaresWillFollow.NightmareSeverity.Severe
    elseif indulgence > thresholds.moderate then
        NightmaresWillFollow.Log("4$ [Guilt] 😨 Severity: MODERATE (indulgence = " .. indulgence .. ")")
        return NightmaresWillFollow.NightmareSeverity.Moderate
    elseif indulgence > thresholds.guilt_min then
        NightmaresWillFollow.Log("4$ [Guilt] 😐 Severity: LIGHT (indulgence = " .. indulgence .. ")")
        return NightmaresWillFollow.NightmareSeverity.Light
    else
        NightmaresWillFollow.Log("4$ [Guilt] 🕊️ No guilt severity (indulgence = " .. indulgence .. ")")
        return nil
    end
end

function NightmaresWillFollow.GuiltSystem.CalculateFinalGuiltWeight()
    local indulgence = NightmaresWillFollow.GuiltSystem.GetIndulgence()
    local thresholds = NightmaresWillFollow.IndulgenceThresholds
    if indulgence < thresholds.guilt_min then return 0 end

    local baseWeight = math.min(thresholds.guilt_weight_max,
        math.floor(indulgence / thresholds.guilt_weight_step))

    -- Sleep condition bonuses
    if NightmaresWillFollow.sleptOnGround then
        baseWeight = baseWeight + 5
        NightmaresWillFollow.Log("4$ [Guilt] 🛏️ Guilt weight +5 (slept on ground)")
    end

    if NightmaresWillFollow.sleepSession and NightmaresWillFollow.sleepSession.maxRainDuringSleep > 0.1 then
        baseWeight = baseWeight + 5
        NightmaresWillFollow.Log("4$ [Guilt] 🌧️ Guilt weight +5 (rain exposure)")
    end

    if NightmaresWillFollow.playerIsDirty then
        baseWeight = baseWeight + 5
        NightmaresWillFollow.Log("4$ [Guilt] 🧼 Guilt weight +5 (dirty)")
    end

    local health = NightmaresWillFollow.GetPlayerHealth and NightmaresWillFollow.GetPlayerHealth()
    if health and health < 60 then
        baseWeight = baseWeight + 5
        NightmaresWillFollow.Log("4$ [Guilt] ❤️ Guilt weight +5 (low health)")
    end

    local final = math.min(baseWeight, thresholds.guilt_weight_max + 20) -- Clamp if needed
    NightmaresWillFollow.Log("4$ [Guilt] 🎭 Final guilt weight (with modifiers): " .. final)
    return final
end
