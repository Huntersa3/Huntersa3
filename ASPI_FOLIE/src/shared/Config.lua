-- Change these values in Roblox Studio, then republish your own place.
-- Studio is intentionally session-only unless STUDIO_PERSISTENCE is enabled.
return {
    VERSION = "4.0.0",
    MAX_PLAYERS = 8,
    STUDIO_PERSISTENCE = false,
    DATASTORE_NAME = "AspiFolie_v03",
    STUDIO_DATASTORE_NAME = "AspiFolie_Development_v03",
    AUTOSAVE_SECONDS = 30,
    LEASE_SECONDS = 120,
    SAVE_RETRIES = 3,
    MAX_LEVEL = 30,
    BASE_SPEED = 16,
    MAX_LOOT = 170,
    SPAWN_INTERVAL = 0.22,
    CAPTURE_TICK = 0.1,
    CAPTURE_GRACE = 0.75,
    CLAIM_SECONDS = 10,
    SUCTION_CONE_DEGREES = 80,
    BLOW_COOLDOWN = 4,
    BLOW_RANGE = 5,
    BLOW_CONE_DEGREES = 70,
    COINS_FIRST_SALE = 30,
    CONTRACT_SECONDS = 45,
    CONTRACT_ACTIVE_SECONDS = 20,
    CONTRACT_CAPTURES_REQUIRED = 8,
    CONTRACT_COOLDOWN = 8,
    VOUCHERS_PER_PACK = 3,
    EVENT_INTERVAL = 150,
    EVENT_SECONDS = 45,
    MERCHANT_DISTANCE = 13,
    -- Rivalry: 1v1 duels and bag-stealing blows. See docs/RIVALITE.md.
    DUEL_SECONDS = 45,
    DUEL_COOLDOWN = 10,
    STEAL_ENABLED = true,
    STEAL_COUNT = 3,
    STEAL_RANGE_BONUS = 2.5,
    STEAL_SHIELD_SECONDS = 12,
    STEAL_LOOT_SECONDS = 40,
    DUEL_RANKINGS_DATASTORE_NAME = "AspiFolie_Trophies_v1",
    STUDIO_DUEL_RANKINGS_DATASTORE_NAME = "AspiFolie_Trophies_Development_v1",
    -- Capture: no cooldown. A vacuum at least CAPTURE_INSTANT_RATIO times
    -- stronger than an object aspirates it instantly; strong vacuums pull
    -- several objects at once (one extra slot per CAPTURE_SLOT_POWER).
    CAPTURE_INSTANT_RATIO = 2.2,
    CAPTURE_MIN_SECONDS = 0.05,
    CAPTURE_SLOT_POWER = 45,
    CAPTURE_MAX_SLOTS = 4,
    -- Vault: rigged odds room, level or pass.
    VAULT_MIN_LEVEL = 28,
    -- Quick chat bubbles (kid-safe presets, index sent by the client).
    QUICK_CHAT = {"Salut ! 👋", "Duel ? ⚔️", "GG ! 🏆", "Bien joué !", "Attention à ton sac !", "Viens voir ici !", "Merci !", "😂", "Je vends au Marché !", "À plus !"},
    -- Visuals: loot scale multiplier and camera limits (studs).
    LOOT_SCALE = 1.7,
    CAMERA_MIN_ZOOM = 6,
    CAMERA_MAX_ZOOM = 22,
    CAMERA_START_ZOOM = 13,
    -- Enable only after ProductConfig contains your own reviewed product IDs.
    MONETIZATION_ENABLED = false,
    RANKINGS_ENABLED = true,
    RANKINGS_DATASTORE_NAME = "AspiFolie_ContractBest_v1",
    STUDIO_RANKINGS_DATASTORE_NAME = "AspiFolie_ContractBest_Development_v1",
    AUDIO = {
        Enabled = true, Volume = 0.35,
        Capture = "", Sell = "", Upgrade = "", Pack = "", Obtain = "",
        Blow = "", Suction = "", Ambient = "",
    },
    STUDIO_DIAGNOSTICS = true,
}
