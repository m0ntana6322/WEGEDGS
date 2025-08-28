-- Главный файл игрового режима для системы сундуков с контрактами
-- Основан на Barebones framework и изученных примерах

print("[STARSERIES_CUSTOM] Loading addon_game_mode.lua")

-- Подключаем необходимые библиотеки и модули
require("libraries.timers")
require("contract_system")
require("debug_commands")

-- Подключаем модификаторы явно
require("modifiers.modifier_contract_chest")

-- Регистрируем модификаторы
LinkLuaModifier("modifier_contract_chest", "modifiers/modifier_contract_chest", LUA_MODIFIER_MOTION_NONE)

-- Создаем класс игрового режима
if GameMode == nil then
    GameMode = class({})
end

-- Предварительная загрузка ресурсов
function Precache(context)
    print("[STARSERIES_CUSTOM] Precaching resources...")
    
    -- Эффекты
    PrecacheResource("particle", "particles/units/heroes/hero_zuus/zuus_thundergods_wrath.vpcf", context)
    PrecacheResource("particle", "particles/generic_gameplay/generic_treasure_chest.vpcf", context)
    PrecacheResource("particle", "particles/units/heroes/hero_zuus/zuus_lightning_bolt.vpcf", context)
    
    -- Звуки
    PrecacheResource("soundfile", "soundevents/game_sounds_heroes/game_sounds_zuus.vsndevts", context)
    PrecacheResource("soundfile", "soundevents/game_sounds_ui.vsndevts", context)
    
    -- Модели
    PrecacheResource("model", "models/props_gameplay/treasure_chest001.vmdl", context)
    PrecacheResource("model", "models/props_gameplay/treasure_chest002.vmdl", context)
    
    print("[STARSERIES_CUSTOM] Precaching completed")
end

-- Активация игрового режима
function Activate()
    print("[STARSERIES_CUSTOM] Activating game mode...")
    GameRules.GameMode = GameMode()
    GameRules.GameMode:InitGameMode()
    print("[STARSERIES_CUSTOM] Game mode activated")
end

-- Инициализация игрового режима
function GameMode:InitGameMode()
    print("[STARSERIES_CUSTOM] Initializing GameMode...")
    
    -- Настройки игры
    GameRules:SetShowcaseTime(0)
    GameRules:SetStrategyTime(0)
    GameRules:SetPreGameTime(30.0)
    GameRules:SetPostGameTime(60.0)
    GameRules:SetTreeRegrowTime(60.0)
    GameRules:SetUseUniversalShopMode(false)
    GameRules:SetSameHeroSelectionEnabled(true)
    GameRules:SetHeroRespawnEnabled(true)
    GameRules:SetHeroSelectionTime(30.0)
    
    -- Настройки команд
    GameRules:SetCustomGameTeamMaxPlayers(DOTA_TEAM_GOODGUYS, 5)
    GameRules:SetCustomGameTeamMaxPlayers(DOTA_TEAM_BADGUYS, 5)
    
    -- Настройки игрового режима
    local gameMode = GameRules:GetGameModeEntity()
    gameMode:SetRecommendedItemsDisabled(false)
    gameMode:SetCameraDistanceOverride(1134.0)
    gameMode:SetCustomBuybackCostEnabled(true)
    gameMode:SetCustomBuybackCooldownEnabled(true)
    gameMode:SetBuybackEnabled(true)
    gameMode:SetTopBarTeamValuesOverride(true)
    gameMode:SetTopBarTeamValuesVisible(true)
    gameMode:SetUseDefaultDOTARuneSpawnLogic(true)
    gameMode:SetFreeCourierModeEnabled(true)
    gameMode:SetPauseEnabled(false)
    
    -- Инициализируем систему контрактов
    if not _G.ContractSystemInstance then
        _G.ContractSystemInstance = ContractSystem()
        _G.ContractSystemInstance:Init()
        _G.ContractSystemInstance:RegisterEvents()
        print("[STARSERIES_CUSTOM] Contract system initialized")
    end
    
    -- Регистрируем слушатели событий
    ListenToGameEvent('dota_player_connected_full', Dynamic_Wrap(GameMode, 'OnPlayerConnectedFull'), self)
    ListenToGameEvent('game_rules_state_change', Dynamic_Wrap(GameMode, 'OnGameRulesStateChange'), self)
    ListenToGameEvent('npc_spawned', Dynamic_Wrap(GameMode, 'OnNPCSpawned'), self)
    ListenToGameEvent('entity_killed', Dynamic_Wrap(GameMode, 'OnEntityKilled'), self)
    ListenToGameEvent('dota_rune_activated_server', Dynamic_Wrap(GameMode, 'OnRunePickup'), self)
    
    -- Кастомные события от клиента
    CustomGameEventManager:RegisterListener("contract_chest_picked_up", Dynamic_Wrap(GameMode, 'OnChestPickedUp'))
    CustomGameEventManager:RegisterListener("ui_panel_closed", Dynamic_Wrap(GameMode, 'OnUIPanelClosed'))
    CustomGameEventManager:RegisterListener("toggle_contract_panel", Dynamic_Wrap(GameMode, 'OnToggleContractPanel'))
    
    print("[STARSERIES_CUSTOM] GameMode initialized successfully")
end

-- Игрок подключился
function GameMode:OnPlayerConnectedFull(keys)
    local player = EntIndexToHScript(keys.player_entindex)
    local playerID = player and player:GetPlayerID() or keys.PlayerID or keys.userid
    print("[STARSERIES_CUSTOM] Player connected: " .. tostring(playerID))
    
    if playerID ~= nil and PlayerResource:IsValidPlayerID(playerID) then
        local playerObj = PlayerResource:GetPlayer(playerID)
        if playerObj and _G.ContractSystemInstance then
            _G.ContractSystemInstance:InitializePlayerContracts(playerID)
        end
    else
        print("[STARSERIES_CUSTOM] WARNING: Could not resolve valid PlayerID on connection event")
    end
end

-- Изменение состояния игры
function GameMode:OnGameRulesStateChange(keys)
    local newState = GameRules:State_Get()
    print("[STARSERIES_CUSTOM] Game state changed to: " .. newState)
    
    if newState == DOTA_GAMERULES_STATE_GAME_IN_PROGRESS then
        print("[STARSERIES_CUSTOM] Game started, beginning chest spawning...")
        if _G.ContractSystemInstance then
            _G.ContractSystemInstance:StartSpawning()
        end
    end
end

-- Спавн NPC
function GameMode:OnNPCSpawned(keys)
    local npc = EntIndexToHScript(keys.entindex)
    if npc:IsRealHero() and npc.bFirstSpawned == nil then
        npc.bFirstSpawned = true
        print("[STARSERIES_CUSTOM] Hero spawned: " .. npc:GetUnitName() .. " (Player " .. npc:GetPlayerOwnerID() .. ")")
        
        -- Отправляем событие на клиент для инициализации UI
        CustomGameEventManager:Send_ServerToPlayer(
            PlayerResource:GetPlayer(npc:GetPlayerOwnerID()),
            "hero_spawned",
            { playerID = npc:GetPlayerOwnerID() }
        )
    end
end

-- Убийство сущности
function GameMode:OnEntityKilled(keys)
    if _G.ContractSystemInstance then
        _G.ContractSystemInstance:OnEntityKilled(keys)
    end
end

-- Подбор руны
function GameMode:OnRunePickup(keys)
    if _G.ContractSystemInstance then
        _G.ContractSystemInstance:OnRunePickup(keys)
    end
end

-- Подбор сундука (событие от клиента)
function GameMode:OnChestPickedUp(keys)
    print("[STARSERIES_CUSTOM] Chest picked up event received from client")
    local playerID = keys.PlayerID
    local chestPosition = Vector(keys.x or 0, keys.y or 0, keys.z or 0)
    
    if _G.ContractSystemInstance then
        _G.ContractSystemInstance:OnChestPickedUp(chestPosition, playerID)
    end
end

-- Закрытие UI панели
function GameMode:OnUIPanelClosed(keys)
    print("[STARSERIES_CUSTOM] UI Panel closed by player: " .. keys.PlayerID)
end

-- Переключение панели контрактов
function GameMode:OnToggleContractPanel(keys)
    print("[STARSERIES_CUSTOM] Contract panel toggled by player: " .. keys.PlayerID)
end