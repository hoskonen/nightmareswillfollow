System.LogAlways("4$ Nightmares: Main.lua loaded")

NightmaresWillFollow = {
    lastSleepInitTime = 0,
    debug = false,
    player = nil,
    sleepSession = nil,
    minRecoveryForNightmare = 0.25,  -- Minimum recovery before a nightmare can occur
    activeNightmareBuff = nil,       -- Tracks current active nightmare buff instance
    nightmareBuffActive = false,     -- Tracks if nightmare is active
    activeNightmareSeverity = nil,   -- "light" / "normal" / "severe"
    activeNightmareInstanceId = nil, -- Buff instance ID to remove later
    NightmareBuffs = {
        default = {
            light = "478f33b9-c1e3-42d3-908a-e73e6d75e8c8",
            moderate = "fa8c3f14-0c2a-453c-ae7a-5d2b30fdcb92",
            severe = "f46a1e1a-e92a-4e52-a35a-52a3622cbb5e",
        },
        storm = {
            light = "8caa8c11-9f2e-4d5c-aaa7-f1cb2dc4e7a1",
            moderate = "84dd2d44-2f1b-4908-a589-d2133dd0dca7",
            severe = "f6e7ff63-9dbb-4d41-90c8-16eea49182e5",
        },
        guilt = {
            light = "f1b3aa40-8397-4e13-b53d-b2f1c51b44a7",
            moderate = "8a2e3b9c-4f7b-4ad4-a908-2d1e0fc635cf",
            severe = "5e1d9c36-b04e-438b-bb17-31fb53687455"
        },
    },
    commonDebuffs = {
        wetness = {
            light = "12b8b9f1-8c92-4b29-b98b-56a1cd3f4f2e",
            moderate = "3c5f7c42-2f1b-4700-8b58-d9c0b4ed329e",
            severe = "77e4e92d-1580-4b21-a8f1-473f313e8f13"
        },
        fear = "bbf239a1-4628-4b7f-9c0e-01f11baf9e73",
        goodnightssleep = "7e6c8f4a-2d4f-4e38-8e96-b1098451a2fb",
        pavlenasBlessing = "d42fc2aa-49d0-4cc2-841f-caf9d67e0a43"
    },
    sleepProtectionItems = {
        RadzigSwordReforged = { uid = "25366cab-ddf2-4657-94a5-0fcf06a8dabb", bonus = -999, maxBedQuality = "exceptional" },
        RadzigSword = { uid = "5e97249e-2b25-410d-a96a-8ec652de1794", bonus = -0.10, maxBedQuality = "exceptional" },
        Satin = { uid = "703a5c80-733e-4733-acc9-0e01d07ffe82", bonus = -0.05, maxBedQuality = "mediumPlus" },
        AmbroseCross = { uid = "112b1baa-8fbc-4465-a68d-a64437edab52", bonus = -0.10, maxBedQuality = "exceptional", isNecklace = true },
        Brocade = { uid = "0ae9eb7d-d57f-4f4b-8949-8f37c39f553e", bonus = -0.05, maxBedQuality = "medium" },
        Linen = { uid = "5c9aa2cf-0117-46cc-a7c7-1eb8bcc59dc6", bonus = -0.05, maxBedQuality = "medium" },
        TurquoiseRosary = { uid = "7a8ae393-45e3-4a7f-b1dc-7b8f5b6bd589", bonus = -0.10, maxBedQuality = "exceptional", isNecklace = true },
        Sheepskin = { uid = "bc12d87c-542b-4de0-a3cf-b6fbff67a966", bonus = -0.05, maxBedQuality = "medium" },
        JasperBeads = { uid = "3ad25b4d-bedd-45d3-8371-ccf5314f9af5", bonus = -0.03, maxBedQuality = "exceptional", isNecklace = true },
        OldRosary = { uid = "276e407e-960a-421e-b8d9-8ee8318655df", bonus = -0.03, maxBedQuality = "exceptional", isNecklace = true },
        TinCross = { uid = "7729cc59-e459-40e9-b0d1-a00b5b00c9d6", bonus = -0.03, maxBedQuality = "exceptional", isNecklace = true },
        SilverCross = { uid = "2eb7d615-249a-4282-ac7a-e10a7b829ac4", bonus = -0.05, maxBedQuality = "exceptional", isNecklace = true },
        ScapularSaint = { uid = "3ed5c65b-39fd-4552-9af5-8252aefee1b9", bonus = -0.05, maxBedQuality = "exceptional", isNecklace = true },
        PavlenaNecklace = { uid = "bb34c92e-505b-4a48-bd95-652ce458d876", bonus = -0.10, maxBedQuality = "exceptional", isNecklace = true },
    },
    items = {
        RadzigSwordReforged = "radzigswordreforged",
        RadzigSword = "radzigsword",
        Satin = "satin",
        AmbroseCross = "ambrosecross",
        Brocade = "brocade",
        Linen = "linen",
        TurquoiseRosary = "turqoiserosary",
        Sheepskin = "sheepskin",
        JasperBeads = "jasperbeads",
        Schnapps = "schnapps",
        OldRosary = "oldrosary",
        TinCross = "tincross",
        SilverCross = "silvercross",
        ScapularSaint = "scapularsaint",
        PavlenaNecklace = "pavlenanecklace"
    },
    NightmareSeverity = {
        Light = 'light',
        Moderate = 'moderate',
        Severe = 'severe'
    },
    BedQualityChances = {
        exceptional = 0.3,
        high = 0.5,
        mediumplus = 0.6,
        medium = 0.7,
        low = 0.8,
        ground = 0.9,
        unknown = 0.5
    },
    NightmareType = {
        DEFAULT = "default",
        STORM = "storm",
        GUILT = "guilt"
    },
    BaseNightmareWeights = {
        default = 50,
        guilt = 30,
        storm = 5,
    },
    ExhaustionPenaltyBySeverity = {
        light = 0.05,    -- 5% of current exhaust
        moderate = 0.10, -- 10%
        severe = 0.20    -- 20%
    },
    SleepRecoveryBonus = {
        threshold = 6,        -- bonus kicks in if slept 6+ hours
        reductionFactor = 0.5 -- 50% reduction of penalty
    },
    IndulgenceThresholds = {
        guilt_min = 500,
        moderate = 8000,
        severe = 20000,
        guilt_weight_max = 30,
        guilt_weight_step = 1000
    },
    MinGuiltSleepDuration = 2.0, -- hours
    sinfulSleepHours = 0.0,
    sinfulHoursMax = 3
}
