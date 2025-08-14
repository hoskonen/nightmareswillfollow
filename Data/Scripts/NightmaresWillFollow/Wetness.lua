NightmaresWillFollow.WetnessThresholds = {
    light = 0.10,    -- 10% rain triggers "damp" status
    moderate = 0.30, -- 30% triggers "soaked"
    heavy = 0.60     -- 60% triggers "drenched"
}

function NightmaresWillFollow.ApplyWetnessDebuff(rainAmount)
    local thresholds = NightmaresWillFollow.WetnessThresholds
    local severity = nil

    if rainAmount >= thresholds.heavy then
        severity = "severe"
    elseif rainAmount >= thresholds.moderate then
        severity = "moderate"
    elseif rainAmount >= thresholds.light then
        severity = "light"
    end

    if not severity then
        NightmaresWillFollow.Log("4$ [Nightmares] ☀️ Rain intensity too low during sleep, no wetness buff applied.")
        return
    end

    local wetnessBuffId = NightmaresWillFollow.commonDebuffs.wetness[severity]
    if not wetnessBuffId then
        NightmaresWillFollow.Log("4$ [Nightmares] ❌ No wetness buff ID defined for severity: " .. severity)
        return
    end

    local applied = NightmaresWillFollow.ApplyBuff(wetnessBuffId)
    if applied then
        NightmaresWillFollow.Log("4$ [Nightmares] 🧊 Wetness buff (" ..
            severity .. ") applied successfully! Buff ID: " .. wetnessBuffId)
    else
        NightmaresWillFollow.Log("4$ [Nightmares] ⚠️ Failed to apply wetness buff (" .. severity .. ")")
    end
end

function NightmaresWillFollow.ApplyWetnessDebuffIfNeeded()
    NightmaresWillFollow.Log("4$ [Nightmares] Checking for outdoor wetness after sleep...")

    local session = NightmaresWillFollow.sleepSession
    if not session then
        NightmaresWillFollow.Log("4$ [Wetness] ⚠️ No sleep session found.")
        return
    end

    NightmaresWillFollow.Log("4$ [Wetness] 🏠 sleptIndoors = " .. tostring(session.sleptIndoors))

    if session.sleptIndoors then
        NightmaresWillFollow.Log("4$ [Nightmares] 🏠 Player slept indoors. No wetness buff applied.")
        return
    end

    local rainDuringSleep = session.maxRainDuringSleep or 0
    NightmaresWillFollow.Log(string.format("4$ [Nightmares] 📋 Max rain during sleep session: %.1f%%",
        rainDuringSleep * 100))

    NightmaresWillFollow.ApplyWetnessDebuff(rainDuringSleep)
end
