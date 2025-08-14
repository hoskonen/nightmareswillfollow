-- Reload dependencies
Script.ReloadScript("Scripts/NightmaresWillFollow/Main.lua")
Script.ReloadScript("Scripts/NightmaresWillFollow/Utils.lua")
Script.ReloadScript("Scripts/NightmaresWillFollow/Wetness.lua")
Script.ReloadScript("Scripts/NightmaresWillFollow/GuiltSystem.lua")
Script.ReloadScript("Scripts/NightmaresWillFollow/SleepTracker.lua")
Script.ReloadScript("Scripts/NightmaresWillFollow/BuffLogic.lua")

-- Main init table (not really needed unless Storm expects it)
nightmareswillfollow_init = {}

-- System init
function NightmaresWillFollow.OnGameplayStarted()
    if NightmaresWillFollow._initialized then return end
    NightmaresWillFollow._initialized = true

    System.LogAlways("4$ [Nightmares] 🌙 Nightmares Will Follow initialized! Sleep will never be the same...")

    -- Register UI listener for sleep tracking
    if UIAction and UIAction.RegisterElementListener then
        UIAction.RegisterElementListener(NightmaresWillFollow, "SkipTime", -1, "", "onSkipTimeEvent")
    else
        System.LogAlways("4$ ⚠️ [Init] UIAction not available for SkipTime registration")
    end

    -- Refresh player
    NightmaresWillFollow.player = NightmaresWillFollow.GetPlayer()

    -- Optional: Add debug items
    -- if NightmaresWillFollow.player and NightmaresWillFollow.player.inventory then
    --     NightmaresWillFollow.GetSleepingItem("Sheepskin")
    -- end

    -- 💬 Start dirtyness tracking! If you want to know how fast you get dirty. Polling realtime.
    -- NightmaresWillFollow.TrackBodyDirtiness()

    -- 👇 ADD THESE FOR TESTING - Here you can force selected Type and Severity for testing.
    -- e.g. NightmaresWillFollow.NightmareType.GUILT

    -- Debug overrides
    NightmaresWillFollow.debugTypeOverride = nil
    NightmaresWillFollow.debugSeverityOverride = nil
end

-- Sleep skip-time detection
function NightmaresWillFollow:onSkipTimeEvent(elementName, instanceId, eventName, argTable)
    if eventName == "OnSetFaderState" and argTable and argTable[1] == "sleep" then
        local now = os.clock()
        if now - (NightmaresWillFollow.lastSleepInitTime or 0) < 1 then
            NightmaresWillFollow.Log("4$ [Nightmares] 💤 Duplicate sleep trigger detected — skipping.")
            return
        end

        NightmaresWillFollow.lastSleepInitTime = now
        NightmaresWillFollow.Log("4$ [Nightmares] 💤 Sleep session starting...")

        NightmaresWillFollow.sleepSession = {
            min = nil,
            startTime = now,
            sleeping = true,
            wakeHandled = false,
            wakeApplied = false
        }

        NightmaresWillFollow.FindNearbyBed()
        NightmaresWillFollow.TrackExhaustDuringSleep()
    elseif eventName == "OnHide" then
        NightmaresWillFollow.Log("4$ [Nightmares] 🌅 SkipTime UI closed (real wake-up)")

        if NightmaresWillFollow.sleepSession then
            NightmaresWillFollow.sleepSession.sleeping = false
        end

        if NightmaresWillFollow.sleepSession and NightmaresWillFollow.sleepSession.wakeHandled then
            NightmaresWillFollow.Log("4$ Nightmares: 🛑 Wake-up already handled, skipping.")
            return
        end

        NightmaresWillFollow.sleepSession.wakeHandled = true
    end
end

-- Register event for new games and loaded saves
UIAction.RegisterEventSystemListener(NightmaresWillFollow, "System", "OnGameplayStarted", "OnGameplayStarted")
