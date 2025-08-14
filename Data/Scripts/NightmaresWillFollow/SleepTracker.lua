System.LogAlways("4$ Nightmares: SleepTracker.lua loaded")

function NightmaresWillFollow.TrackExhaustDuringSleep()
    Script.SetTimer(5000, function()
        if not NightmaresWillFollow.sleepSession or not NightmaresWillFollow.sleepSession.sleeping then
            NightmaresWillFollow.Log("4$ [Nightmares] 💤 Stopping exhaustion tracking (no longer sleeping)")

            if NightmaresWillFollow.sleepSession and not NightmaresWillFollow.sleepSession.wakeApplied then
                NightmaresWillFollow.Log("4$ [Nightmares] 🎯 Calling OnWakeFromSleep...")

                local player = NightmaresWillFollow.GetPlayer()

                if player and player.soul then
                    local minExhaust = NightmaresWillFollow.sleepSession.min or 0
                    local finalExhaust = player.soul:GetState("exhaust") or 0
                    local duration = os.clock() - (NightmaresWillFollow.sleepSession.startTime or os.clock())

                    NightmaresWillFollow.OnWakeFromSleep(minExhaust, finalExhaust, duration)

                    -- ✅ prevent re-entry
                    NightmaresWillFollow.sleepSession.wakeApplied = true
                else
                    NightmaresWillFollow.Log(
                        "4$ [Nightmares] ❗ Player or soul missing when trying to end sleep session.")
                end
            else
                NightmaresWillFollow.Log("4$ [Nightmares] 🚫 SleepSession invalid or nightmare already applied.")
            end

            return -- Stop tracking
        end

        -- 🌧 Track rain WHILE sleeping
        local rain = EnvironmentModule and EnvironmentModule.GetRainIntensity and EnvironmentModule.GetRainIntensity() or
            0
        NightmaresWillFollow.sleepSession.maxRainDuringSleep = math.max(
            NightmaresWillFollow.sleepSession.maxRainDuringSleep or 0, rain)

        -- Here you can poll rain intensity
        -- NightmaresWillFollow.Log(string.format("4$ [Nightmares] 🌧 Polled rain intensity during sleep: %.1f%%", rain * 100))

        local p = NightmaresWillFollow.player
        if not p or not p.soul then return end

        local ok, exhaust = pcall(function() return p.soul:GetState("exhaust") end)
        if not ok then return end

        if NightmaresWillFollow.sleepSession.min == nil or exhaust < NightmaresWillFollow.sleepSession.min then
            NightmaresWillFollow.sleepSession.min = exhaust
            NightmaresWillFollow.Log("4$ [Nightmares] 🔵 New min exhaust recorded: " .. tostring(exhaust))
        end

        -- Continue checking
        NightmaresWillFollow.TrackExhaustDuringSleep()
    end)
end
