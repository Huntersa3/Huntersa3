-- Fill productId with Developer Product IDs belonging to THIS experience.
-- 0 is a placeholder: such entries are never displayed or prompted.
-- Once a product has sold, never change its kind/content/amount or reuse its ID.
-- To retire it, set enabled=false and KEEP its historical entry for late receipts.
local config = {
    Enabled = false,
    PromptCooldown = 4,
    PromptTimeout = 120,
    ReceiptWaitSeconds = 20,
    -- Stop new in-experience prompts before the permanent 20,000-receipt ledger
    -- reaches capacity. Migrate the ledger operationally BEFORE this threshold.
    PromptReceiptLimit = 18000,
    ItemProducts = {
        OBJ_C01 = {productId = 0, enabled = false},
        OBJ_C02 = {productId = 0, enabled = false},
        OBJ_C03 = {productId = 0, enabled = false},
        OBJ_C04 = {productId = 0, enabled = false},
        OBJ_C05 = {productId = 0, enabled = false},
        OBJ_C06 = {productId = 0, enabled = false},
        OBJ_C07 = {productId = 0, enabled = false},
        OBJ_C08 = {productId = 0, enabled = false},
        OBJ_C09 = {productId = 0, enabled = false},
        OBJ_C10 = {productId = 0, enabled = false},
        OBJ_U01 = {productId = 0, enabled = false},
        OBJ_U02 = {productId = 0, enabled = false},
        OBJ_U03 = {productId = 0, enabled = false},
        OBJ_U04 = {productId = 0, enabled = false},
        OBJ_U05 = {productId = 0, enabled = false},
        OBJ_U06 = {productId = 0, enabled = false},
        OBJ_U07 = {productId = 0, enabled = false},
        OBJ_U08 = {productId = 0, enabled = false},
        OBJ_U09 = {productId = 0, enabled = false},
        OBJ_U10 = {productId = 0, enabled = false},
        OBJ_R01 = {productId = 0, enabled = false},
        OBJ_R02 = {productId = 0, enabled = false},
        OBJ_R03 = {productId = 0, enabled = false},
        OBJ_R04 = {productId = 0, enabled = false},
        OBJ_R05 = {productId = 0, enabled = false},
        OBJ_R06 = {productId = 0, enabled = false},
        OBJ_R07 = {productId = 0, enabled = false},
        OBJ_R08 = {productId = 0, enabled = false},
        OBJ_R09 = {productId = 0, enabled = false},
        OBJ_R10 = {productId = 0, enabled = false},
        OBJ_E01 = {productId = 0, enabled = false},
        OBJ_E02 = {productId = 0, enabled = false},
        OBJ_E03 = {productId = 0, enabled = false},
        OBJ_E04 = {productId = 0, enabled = false},
        OBJ_E05 = {productId = 0, enabled = false},
        OBJ_E06 = {productId = 0, enabled = false},
        OBJ_E07 = {productId = 0, enabled = false},
        OBJ_E08 = {productId = 0, enabled = false},
        OBJ_E09 = {productId = 0, enabled = false},
        OBJ_E10 = {productId = 0, enabled = false},
        OBJ_L01 = {productId = 0, enabled = false},
        OBJ_L02 = {productId = 0, enabled = false},
        OBJ_L03 = {productId = 0, enabled = false},
        OBJ_L04 = {productId = 0, enabled = false},
        OBJ_L05 = {productId = 0, enabled = false},
        OBJ_L06 = {productId = 0, enabled = false},
        OBJ_L07 = {productId = 0, enabled = false},
        OBJ_L08 = {productId = 0, enabled = false},
        OBJ_L09 = {productId = 0, enabled = false},
        OBJ_L10 = {productId = 0, enabled = false},
        OBJ_M01 = {productId = 0, enabled = false},
        OBJ_M02 = {productId = 0, enabled = false},
        OBJ_M03 = {productId = 0, enabled = false},
        OBJ_M04 = {productId = 0, enabled = false},
        OBJ_M05 = {productId = 0, enabled = false},
        OBJ_M06 = {productId = 0, enabled = false},
        OBJ_M07 = {productId = 0, enabled = false},
        OBJ_M08 = {productId = 0, enabled = false},
        OBJ_M09 = {productId = 0, enabled = false},
        OBJ_M10 = {productId = 0, enabled = false},
        OBJ_M11 = {productId = 0, enabled = false},
        OBJ_M12 = {productId = 0, enabled = false},
    },
    Products = {
        {id = "level_one", productId = 0, enabled = false, kind = "level", amount = 1,
            maxLevelCoins = 5000, name = "+1 niveau d'aspirateur",
            description = "+1 niveau immédiatement, ou 5 000 pièces si le niveau 30 est atteint avant livraison."},
        {id = "coins_small", productId = 0, enabled = false, kind = "coins", amount = 500,
            name = "500 pièces", description = "500 pièces connues à l'avance. Améliorations chez Mado."},
        {id = "coins_medium", productId = 0, enabled = false, kind = "coins", amount = 2500,
            name = "2 500 pièces", description = "2 500 pièces connues à l'avance. Améliorations chez Mado."},
        {id = "coins_large", productId = 0, enabled = false, kind = "coins", amount = 10000,
            name = "10 000 pièces", description = "10 000 pièces connues à l'avance. Améliorations chez Mado."},
        {id = "vault_pass", productId = 0, enabled = false, kind = "vault", maxLevelCoins = 2000,
            name = "Pass Chambre forte", description = "Ouvre la Chambre forte pour toujours : uniquement des objets rares, épiques, légendaires ou mythiques. Déjà possédé au paiement : 2 000 pièces."},
    },
}

-- Sixty optional fixed-item presets. Assign each its OWN permanent product ID.
-- The SKU identifies the object TYPE, never an expiring world instance.
for _, tier in ipairs({"C", "U", "R", "E", "L", "M"}) do
    for index = 1, (tier == "M" and 12 or 10) do
        local itemId = "OBJ_" .. tier .. string.format("%02d", index)
        local settings = config.ItemProducts[itemId]
        table.insert(config.Products, {id = "item_" .. itemId, productId = settings.productId,
            enabled = settings.enabled, kind = "item", itemId = itemId, amount = 1,
            description = "1 exemplaire exact en livraison permanente. Aucun niveau requis au retrait ; place disponible dans la cuve nécessaire."})
    end
end

-- Optional fixed cosmetics: copy this entry, use a real Catalog cosmetic ID,
-- set a unique productId and keep the duplicate compensation in its description.
-- table.insert(config.Products, {id="style_example", productId=0, enabled=false,
--     kind="cosmetic", cosmeticId="COS_01_01", duplicateThreads=100,
--     name="Style précis", description="Style précis ; déjà possédé : 100 fils."})

return config
