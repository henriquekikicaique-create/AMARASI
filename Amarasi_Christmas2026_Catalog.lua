-- Amarasi | Christmas Dungeon 2026 Mob Catalog
-- Identificadores confirmados pelo usuário via Dex++.
-- Para localizar Models vivos, use os atributos Animal e AttackType.
-- Model.Name pode ser um UID aleatório da instância e NÃO deve ser usado
-- como identificador fixo do tipo de mob.

local Catalog = {}

Catalog.Dungeon = {
    Id = "XmasDungeon",
    DisplayName = "Masmorra de Natal 2026",
}

Catalog.Mobs = {
    {
        Id = "bauble_frog",
        DisplayName = "Sapo de enfeite",
        DexIdentifier = "BaubleFrogFX_Flop",
        Animal = "Bauble Frog",
        AttackType = "BaubleFrog",
        Tier = "Small",
        Room = 2,
        IsBoss = false,
    },
    {
        Id = "wreath_cobra",
        DisplayName = "Grinalda de Cobra",
        DexIdentifier = "WreathCobraFX_Snap",
        Animal = "Wreath Cobra",
        AttackType = "WreathCobra",
        Tier = "Med",
        Room = 2,
        IsBoss = false,
    },
    {
        Id = "chimney_golem",
        DisplayName = "Golem da Chaminé",
        DexIdentifier = "CGolemFX_Hammer",
        Animal = "Chimney Golem",
        AttackType = "ChimneyGolem",
        Tier = "Boss",
        Room = 3,
        IsBoss = true,
        BossAttribute = "_XdBoss",
    },
    {
        Id = "gingerbread_turtle",
        DisplayName = "Tartaruga de pão de gengibre",
        DexIdentifier = "_GTurtleFX_Sfx",
        Animal = "Gingerbread Turtle",
        AttackType = "GingerbreadTurtle",
        Tier = "Large",
        Room = 4,
        IsBoss = false,
    },
    {
        Id = "yule_mammoth",
        DisplayName = "Mamute de Yule",
        DexIdentifier = "YuleMammothFX_Arrive",
        Animal = "Yule Mammoth",
        AttackType = "YuleMammoth",
        Tier = "Boss",
        Room = 5,
        IsBoss = true,
        BossAttribute = "_XdBoss",
    },
    {
        Id = "peppermint_croc",
        DisplayName = "Crocodilo de hortelã-pimenta",
        DexIdentifier = "_PCrocFX_Sfx",
        Animal = "Peppermint Croc",
        AttackType = "PeppermintCroc",
        Tier = "Large",
        Room = 6,
        IsBoss = false,
    },
    {
        Id = "nutcracker_king",
        DisplayName = "Rei Quebra-nozes",
        DexIdentifier = "NutcrackerKingFX_Land",
        Animal = "Nutcracker King",
        AttackType = "NutcrackerKing",
        Tier = "Boss",
        Room = 7,
        IsBoss = true,
        BossAttribute = "_XdBoss",
    },
}

Catalog.ByAnimal = {}
Catalog.ByAttackType = {}
Catalog.ByDexIdentifier = {}

for _, mob in ipairs(Catalog.Mobs) do
    Catalog.ByAnimal[mob.Animal] = mob
    Catalog.ByAttackType[mob.AttackType] = mob
    Catalog.ByDexIdentifier[mob.DexIdentifier] = mob
end

-- Retorna o registro do catálogo correspondente a um Model vivo.
-- A correspondência principal usa Animal; AttackType é a alternativa.
function Catalog.GetFromModel(model)
    if not model or type(model.GetAttribute) ~= "function" then
        return nil
    end

    local animal = model:GetAttribute("Animal")
    if type(animal) == "string" then
        local found = Catalog.ByAnimal[animal]
        if found then
            return found
        end
    end

    local attackType = model:GetAttribute("AttackType")
    if type(attackType) == "string" then
        return Catalog.ByAttackType[attackType]
    end

    return nil
end

function Catalog.IsChristmasDungeonModel(model)
    local mob = Catalog.GetFromModel(model)
    if not mob then
        return false
    end

    local xpScaler = model:GetAttribute("_XPScaler")
    local dungeonRun = model:GetAttribute("_DungeonRun")
    return xpScaler == "XmasDungeon" or dungeonRun ~= nil
end

return Catalog
