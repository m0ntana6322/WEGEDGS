-- Система контрактов для Dota 2
-- Создает сундуки, назначает контракты и отслеживает прогресс
-- Основана на изученных примерах и улучшена

print("[STARSERIES_CUSTOM] Loading contract_system.lua")

-- Подключаем библиотеку таймеров
require("libraries.timers")

-- Создаем класс системы контрактов
if ContractSystem == nil then
    ContractSystem = class({})
end

-- Инициализация системы контрактов
function ContractSystem:Init()
    print("[STARSERIES_CUSTOM] ContractSystem:Init()")
    
    -- Ищем все точки спавна сундуков (имя contract_spawn)
    self.spawn_points = Entities:FindAllByName("contract_spawn") or {}
    
    -- Если точек спавна нет, создаем дефолтные
    if #self.spawn_points == 0 then
        print("[STARSERIES_CUSTOM] No contract_spawn points found, using default positions")
        self.spawn_points = {
            {pos = Vector(0, 0, 256), name = "default_spawn_1"},
            {pos = Vector(500, 500, 256), name = "default_spawn_2"},
            {pos = Vector(-500, -500, 256), name = "default_spawn_3"},
            {pos = Vector(500, -500, 256), name = "default_spawn_4"},
            {pos = Vector(-500, 500, 256), name = "default_spawn_5"}
        }
    else
        -- Преобразуем найденные точки в удобный формат
        local points = {}
        for i, point in ipairs(self.spawn_points) do
            table.insert(points, {pos = point:GetAbsOrigin(), name = "spawn_point_" .. i})
        end
        self.spawn_points = points
    end
    
    self.active_chests = {}
    self.contracts_by_player = {}
    self.chest_spawn_interval = 30.0 -- Интервал спавна сундуков в секундах
    self.chest_pickup_timeout = 15.0 -- Время до автоматической выдачи контракта
    
    -- Новые структуры для персональных и командных контрактов
    self.personal_contracts = {} -- [playerID] = {text, assignedTo, heroName}
    self.team_contracts = {} -- [teamID] = {text, assignedTeam}
    self.current_team_contract = nil -- Текущий командный контракт для всех
    
    -- Пул контрактов
    self.contract_pool = {
        {
            id = "kill_heroes_3",
            text = "Убей 3 вражеских героя",
            description = "Убей любых 3 вражеских героя для выполнения контракта",
            type = "hero_kills",
            required = 3,
            reward_gold = 300,
            reward_xp = 200,
            icon = "hero_pudge"
        },
        {
            id = "pick_runes_2",
            text = "Подбери 2 руны",
            description = "Подбери любые 2 руны на карте",
            type = "runes",
            required = 2,
            reward_gold = 150,
            reward_xp = 100,
            icon = "rune_doubledamage"
        },
        {
            id = "destroy_towers_1",
            text = "Уничтожь 1 башню",
            description = "Уничтожь любую вражескую башню",
            type = "towers",
            required = 1,
            reward_gold = 400,
            reward_xp = 250,
            icon = "tower"
        },
        {
            id = "kill_creeps_20",
            text = "Убей 20 крипов",
            description = "Убей 20 любых крипов (лесных или на линии)",
            type = "creep_kills",
            required = 20,
            reward_gold = 200,
            reward_xp = 150,
            icon = "creep"
        },
        {
            id = "earn_gold_1000",
            text = "Заработай 1000 золота",
            description = "Заработай 1000 золота любым способом",
            type = "gold_earned",
            required = 1000,
            reward_gold = 500,
            reward_xp = 300,
            icon = "gold"
        }
    }
    
    print("[STARSERIES_CUSTOM] Found " .. #self.spawn_points .. " spawn points")
    print("[STARSERIES_CUSTOM] Contract pool contains " .. #self.contract_pool .. " contracts")
end

-- Инициализация контрактов для игрока
function ContractSystem:InitializePlayerContracts(playerID)
    print("[STARSERIES_CUSTOM] Initializing contracts for player " .. playerID)
    
    if not self.contracts_by_player[playerID] then
        self.contracts_by_player[playerID] = {
            current_contract = nil,
            completed_contracts = {},
            stats = {
                hero_kills = 0,
                runes_picked = 0,
                towers_destroyed = 0,
                creeps_killed = 0,
                gold_earned = 0
            }
        }
    end
    
    -- Отправляем начальное состояние на клиент с задержкой
    print("[STARSERIES_CUSTOM] Scheduling contract_system_initialized event for player " .. playerID)
    Timers:CreateTimer(2.0, function()
        print("[STARSERIES_CUSTOM] Sending contract_system_initialized event to player " .. playerID)
        local player = PlayerResource:GetPlayer(playerID)
        if player then
            print("[STARSERIES_CUSTOM] Player object found, sending event...")
            CustomGameEventManager:Send_ServerToPlayer(
                player,
                "contract_system_initialized",
                { playerID = playerID }
            )
            print("[STARSERIES_CUSTOM] contract_system_initialized event sent successfully")
        else
            print("[STARSERIES_CUSTOM] ERROR: Player object not found for playerID " .. playerID)
        end
    end)
end

-- Начать спавн сундуков
function ContractSystem:StartSpawning()
    print("[STARSERIES_CUSTOM] Starting chest spawning system")
    
    -- Спавним первый сундук через 5 секунд
    Timers:CreateTimer(5.0, function()
        self:SpawnChest()
        return self.chest_spawn_interval -- Повторяем каждые 30 секунд
    end)
end

-- Создание сундука в случайной точке спавна
function ContractSystem:SpawnChest()
    if #self.spawn_points == 0 then
        print("[STARSERIES_CUSTOM] No spawn points available!")
        return
    end
    
    -- Выбираем случайную точку спавна
    local spawnPoint = self.spawn_points[RandomInt(1, #self.spawn_points)]
    local pos = spawnPoint.pos
    
    print("[STARSERIES_CUSTOM] Spawning chest at " .. spawnPoint.name .. " (" .. pos.x .. ", " .. pos.y .. ", " .. pos.z .. ")")
    
    -- Создаем сундук
    local chest = CreateUnitByName("npc_dota_contract_chest", pos, true, nil, nil, DOTA_TEAM_NEUTRALS)
    if not chest or chest:IsNull() then
        print("[STARSERIES_CUSTOM] Failed to create chest unit!")
        return
    end
    
    -- Настраиваем сундук
    chest._contract_assigned = false
    chest._spawn_time = GameRules:GetGameTime()
    chest:AddNewModifier(chest, nil, "modifier_invulnerable", {})
    chest:AddNewModifier(chest, nil, "modifier_no_healthbar", {})
    chest:AddNewModifier(chest, nil, "modifier_phased", {})
    chest:AddNewModifier(chest, nil, "modifier_contract_chest", {})
    
    -- Эффекты появления сундука
    self:PlayChestSpawnEffects(pos, chest)
    
    -- Таймер автоматического исчезновения сундука
    Timers:CreateTimer(self.chest_pickup_timeout, function()
        if chest and not chest:IsNull() then
            print("[STARSERIES_CUSTOM] Chest timeout reached, removing chest")
            self:RemoveChest(chest)
        end
        return nil
    end)
    
    -- Добавляем в список активных сундуков
    table.insert(self.active_chests, chest)
    
    -- Уведомляем всех игроков о появлении сундука
    CustomGameEventManager:Send_ServerToAllClients("chest_spawned", {
        x = pos.x,
        y = pos.y,
        z = pos.z,
        spawn_point = spawnPoint.name
    })
end

-- Эффекты появления сундука
function ContractSystem:PlayChestSpawnEffects(pos, chest)
    -- Эффект молнии Зевса
    local lightning_fx = ParticleManager:CreateParticle("particles/units/heroes/hero_zuus/zuus_thundergods_wrath.vpcf", PATTACH_WORLDORIGIN, chest)
    ParticleManager:SetParticleControl(lightning_fx, 0, pos)
    ParticleManager:SetParticleControl(lightning_fx, 1, pos)
    ParticleManager:ReleaseParticleIndex(lightning_fx)
    
    -- Дополнительный эффект молнии
    local bolt_fx = ParticleManager:CreateParticle("particles/units/heroes/hero_zuus/zuus_lightning_bolt.vpcf", PATTACH_WORLDORIGIN, chest)
    ParticleManager:SetParticleControl(bolt_fx, 0, pos + Vector(0, 0, 500))
    ParticleManager:SetParticleControl(bolt_fx, 1, pos)
    ParticleManager:ReleaseParticleIndex(bolt_fx)
    
    -- Звук молнии Зевса
    EmitSoundOnLocationWithCaster(pos, "Hero_Zuus.GodsWrath", chest)
    
    -- Дополнительный звук
    Timers:CreateTimer(0.5, function()
        EmitSoundOnLocationWithCaster(pos, "Hero_Zuus.LightningBolt", chest)
        return nil
    end)
end

-- Удалить сундук
function ContractSystem:RemoveChest(chest)
    if not chest or chest:IsNull() then
        return
    end
    
    local pos = chest:GetAbsOrigin()
    print("[STARSERIES_CUSTOM] Removing chest at position (" .. pos.x .. ", " .. pos.y .. ", " .. pos.z .. ")")
    
    -- Эффекты исчезновения
    self:PlayChestRemoveEffects(pos, chest)
    
    -- Удаляем из списка активных сундуков
    for i, activeChest in ipairs(self.active_chests) do
        if activeChest == chest then
            table.remove(self.active_chests, i)
            break
        end
    end
    
    -- Удаляем сундук через небольшую задержку для проигрывания эффектов
    Timers:CreateTimer(1.0, function()
        if chest and not chest:IsNull() then
            chest:RemoveSelf()
        end
        return nil
    end)
end

-- Эффекты исчезновения сундука
function ContractSystem:PlayChestRemoveEffects(pos, chest)
    -- Эффект исчезновения (обратная молния)
    local disappear_fx = ParticleManager:CreateParticle("particles/units/heroes/hero_zuus/zuus_lightning_bolt.vpcf", PATTACH_WORLDORIGIN, chest)
    ParticleManager:SetParticleControl(disappear_fx, 0, pos)
    ParticleManager:SetParticleControl(disappear_fx, 1, pos + Vector(0, 0, 500))
    ParticleManager:ReleaseParticleIndex(disappear_fx)
    
    -- Звук исчезновения
    EmitSoundOnLocationWithCaster(pos, "Hero_Zuus.LightningBolt", chest)
end

-- Назначить контракт игроку
function ContractSystem:AssignContractToPlayer(playerID, hero)
    if not self.contracts_by_player[playerID] then
        self:InitializePlayerContracts(playerID)
    end
    
    local playerData = self.contracts_by_player[playerID]
    
    -- Если у игрока уже есть активный контракт, не назначаем новый
    if playerData.current_contract then
        print("[STARSERIES_CUSTOM] Player " .. playerID .. " already has an active contract")
        return false
    end
    
    -- Выбираем случайный контракт из пула
    local contractTemplate = self.contract_pool[RandomInt(1, #self.contract_pool)]
    
    -- Создаем копию контракта для игрока
    local contract = {
        id = contractTemplate.id,
        text = contractTemplate.text,
        description = contractTemplate.description,
        type = contractTemplate.type,
        required = contractTemplate.required,
        progress = 0,
        reward_gold = contractTemplate.reward_gold,
        reward_xp = contractTemplate.reward_xp,
        icon = contractTemplate.icon,
        assigned_time = GameRules:GetGameTime()
    }
    
    playerData.current_contract = contract
    
    -- Отправляем контракт на клиент
    print("[STARSERIES_CUSTOM] Sending contract_assigned event to player " .. playerID)
    print("[STARSERIES_CUSTOM] Contract data: " .. contract.id .. " - " .. contract.text)
    local player = PlayerResource:GetPlayer(playerID)
    if player then
        print("[STARSERIES_CUSTOM] Player object found, sending contract_assigned event...")
        CustomGameEventManager:Send_ServerToPlayer(
            player,
            "contract_assigned",
            {
                playerID = playerID,
                id = contract.id,
                text = contract.text,
                description = contract.description,
                type = contract.type,
                required = contract.required,
                progress = contract.progress,
                reward_gold = contract.reward_gold,
                reward_xp = contract.reward_xp,
                icon = contract.icon
            }
        )
        print("[STARSERIES_CUSTOM] contract_assigned event sent successfully to player " .. playerID)
    else
        print("[STARSERIES_CUSTOM] ERROR: Player object not found for playerID " .. playerID)
    end
    
    print("[STARSERIES_CUSTOM] Assigned contract '" .. contract.id .. "' to player " .. playerID)
    return true
end

-- Обработка подбора сундука
function ContractSystem:OnChestPickedUp(chestPosition, playerID)
    print("[STARSERIES_CUSTOM] Processing chest pickup by player " .. playerID)
    
    -- Находим ближайший сундук
    local closestChest = nil
    local minDistance = 200 -- Максимальное расстояние для подбора
    
    for i, chest in ipairs(self.active_chests) do
        if chest and not chest:IsNull() and not chest._contract_assigned then
            local distance = (chest:GetAbsOrigin() - chestPosition):Length()
            if distance < minDistance then
                closestChest = chest
                minDistance = distance
            end
        end
    end
    
    if closestChest then
        local hero = PlayerResource:GetSelectedHeroEntity(playerID)
        if hero and not hero:IsNull() then
            if self:AssignContractToPlayer(playerID, hero) then
                closestChest._contract_assigned = true
                self:RemoveChestWithEffects(closestChest)
                
                -- Удаляем из списка активных сундуков
                for i, chest in ipairs(self.active_chests) do
                    if chest == closestChest then
                        table.remove(self.active_chests, i)
                        break
                    end
                end
            end
        end
    end
end

-- Удаление сундука с эффектами
function ContractSystem:RemoveChestWithEffects(chest)
    if not chest or chest:IsNull() then return end
    
    local pos = chest:GetAbsOrigin()
    
    -- Эффект исчезновения
    local disappear_fx = ParticleManager:CreateParticle("particles/generic_gameplay/generic_treasure_chest.vpcf", PATTACH_WORLDORIGIN, nil)
    ParticleManager:SetParticleControl(disappear_fx, 0, pos)
    ParticleManager:ReleaseParticleIndex(disappear_fx)
    
    -- Звук исчезновения
    EmitSoundOnLocationWithCaster(pos, "ui.treasure_chest_open", nil)
    
    -- Удаляем сундук
    UTIL_Remove(chest)
end

-- Обработка убийства сущности
function ContractSystem:OnEntityKilled(keys)
    if not keys or not keys.entindex_killed then
        return
    end
    
    local killedUnit = EntIndexToHScript(keys.entindex_killed)
    if not killedUnit then
        return
    end
    
    local attacker = nil
    if keys.entindex_attacker and keys.entindex_attacker ~= -1 then
        attacker = EntIndexToHScript(keys.entindex_attacker)
    end
    
    if not attacker then return end
    
    -- Обработка убийства героя
    if killedUnit:IsRealHero() and attacker:IsRealHero() and attacker:GetTeamNumber() ~= killedUnit:GetTeamNumber() then
        local playerID = attacker:GetPlayerOwnerID()
        self:UpdateContractProgress(playerID, "hero_kills", 1)
        self:UpdatePlayerStats(playerID, "hero_kills", 1)
    end
    
    -- Обработка уничтожения башни
    if killedUnit:IsBuilding() and attacker:IsRealHero() and attacker:GetTeamNumber() ~= killedUnit:GetTeamNumber() then
        local playerID = attacker:GetPlayerOwnerID()
        self:UpdateContractProgress(playerID, "towers", 1)
        self:UpdatePlayerStats(playerID, "towers_destroyed", 1)
    end
    
    -- Обработка убийства крипов
    if killedUnit:IsCreep() and attacker:IsRealHero() then
        local playerID = attacker:GetPlayerOwnerID()
        self:UpdateContractProgress(playerID, "creep_kills", 1)
        self:UpdatePlayerStats(playerID, "creeps_killed", 1)
    end
end

-- Обработка подбора руны
function ContractSystem:OnRunePickup(keys)
    local playerID = keys.PlayerID
    if playerID then
        self:UpdateContractProgress(playerID, "runes", 1)
        self:UpdatePlayerStats(playerID, "runes_picked", 1)
    end
end

-- Обновление прогресса контракта
function ContractSystem:UpdateContractProgress(playerID, contractType, amount)
    if not self.contracts_by_player[playerID] then return end
    
    local playerData = self.contracts_by_player[playerID]
    local contract = playerData.current_contract
    
    if not contract or contract.type ~= contractType then return end
    
    contract.progress = contract.progress + amount
    
    print("[STARSERIES_CUSTOM] Player " .. playerID .. " progress: " .. contract.progress .. "/" .. contract.required .. " (" .. contract.type .. ")")
    
    if contract.progress >= contract.required then
        self:CompleteContract(playerID)
    else
        -- Отправляем обновление прогресса на клиент
        CustomGameEventManager:Send_ServerToPlayer(
            PlayerResource:GetPlayer(playerID),
            "contract_progress_update",
            {
                id = contract.id,
                progress = contract.progress,
                required = contract.required
            }
        )
    end
end

-- Обновление статистики игрока
function ContractSystem:UpdatePlayerStats(playerID, statType, amount)
    if not self.contracts_by_player[playerID] then return end
    
    local playerData = self.contracts_by_player[playerID]
    if playerData.stats[statType] then
        playerData.stats[statType] = playerData.stats[statType] + amount
    end
end

-- Завершение контракта
function ContractSystem:CompleteContract(playerID)
    if not self.contracts_by_player[playerID] then return end
    
    local playerData = self.contracts_by_player[playerID]
    local contract = playerData.current_contract
    
    if not contract then return end
    
    print("[STARSERIES_CUSTOM] Completing contract '" .. contract.id .. "' for player " .. playerID)
    
    -- Выдаем награды
    local hero = PlayerResource:GetSelectedHeroEntity(playerID)
    if hero and not hero:IsNull() then
        if contract.reward_gold and contract.reward_gold > 0 then
            PlayerResource:ModifyGold(playerID, contract.reward_gold, true, DOTA_ModifyGold_Unspecified)
            print("[STARSERIES_CUSTOM] Awarded " .. contract.reward_gold .. " gold to player " .. playerID)
        end
        
        if contract.reward_xp and contract.reward_xp > 0 then
            hero:AddExperience(contract.reward_xp, DOTA_ModifyXP_Unspecified, false, true)
            print("[STARSERIES_CUSTOM] Awarded " .. contract.reward_xp .. " XP to player " .. playerID)
        end
    end
    
    -- Добавляем в список завершенных контрактов
    table.insert(playerData.completed_contracts, {
        id = contract.id,
        text = contract.text,
        completed_time = GameRules:GetGameTime(),
        reward_gold = contract.reward_gold,
        reward_xp = contract.reward_xp
    })
    
    -- Отправляем событие завершения на клиент
    CustomGameEventManager:Send_ServerToPlayer(
        PlayerResource:GetPlayer(playerID),
        "contract_completed",
        {
            id = contract.id,
            text = contract.text,
            reward_gold = contract.reward_gold,
            reward_xp = contract.reward_xp
        }
    )
    
    -- Очищаем текущий контракт
    playerData.current_contract = nil
end

-- Регистрация событий
function ContractSystem:RegisterEvents()
    print("[STARSERIES_CUSTOM] Registering contract system events")
    
    -- Убийство сущностей
    ListenToGameEvent("entity_killed", function(event)
        self:OnEntityKilled(event)
    end, self)
    
    -- Подбор рун
    ListenToGameEvent("dota_rune_activated_server", function(event)
        self:OnRunePickup(event)
    end, self)
    
    print("[STARSERIES_CUSTOM] Contract system events registered")
end

-- Новые функции для команд управления контрактами

-- Выдать контракт конкретному игроку
function ContractSystem:GiveContractToPlayer(playerID, contractID)
    if not PlayerResource:IsValidPlayerID(playerID) then
        print("[STARSERIES_CUSTOM] Invalid player ID: " .. playerID)
        return false
    end
    
    local hero = PlayerResource:GetSelectedHeroEntity(playerID)
    if not hero or hero:IsNull() then
        print("[STARSERIES_CUSTOM] Hero not found for player " .. playerID)
        return false
    end
    
    -- Если указан конкретный контракт
    if contractID then
        local contractTemplate = nil
        for _, contract in ipairs(self.contract_pool) do
            if contract.id == contractID then
                contractTemplate = contract
                break
            end
        end
        
        if not contractTemplate then
            print("[STARSERIES_CUSTOM] Contract not found: " .. contractID)
            return false
        end
        
        return self:AssignSpecificContract(playerID, contractTemplate)
    else
        -- Выдаем случайный контракт
        return self:AssignContractToPlayer(playerID, hero)
    end
end

-- Выдать контракт всей команде
function ContractSystem:GiveContractToTeam(teamID, contractID)
    local playersAssigned = 0
    
    for playerID = 0, DOTA_MAX_TEAM_PLAYERS - 1 do
        if PlayerResource:IsValidPlayerID(playerID) then
            local hero = PlayerResource:GetSelectedHeroEntity(playerID)
            if hero and not hero:IsNull() and hero:GetTeamNumber() == teamID then
                if self:GiveContractToPlayer(playerID, contractID) then
                    playersAssigned = playersAssigned + 1
                end
            end
        end
    end
    
    print("[STARSERIES_CUSTOM] Assigned contracts to " .. playersAssigned .. " players in team " .. teamID)
    return playersAssigned > 0
end

-- Завершить контракт конкретного игрока
function ContractSystem:CompletePlayerContract(playerID)
    if not self.contracts_by_player[playerID] then
        print("[STARSERIES_CUSTOM] Player " .. playerID .. " has no contract data")
        return false
    end
    
    local playerData = self.contracts_by_player[playerID]
    if not playerData.current_contract then
        print("[STARSERIES_CUSTOM] Player " .. playerID .. " has no active contract")
        return false
    end
    
    -- Принудительно завершаем контракт
    playerData.current_contract.progress = playerData.current_contract.required
    self:CompleteContract(playerID)
    return true
end

-- Завершить контракты всей команды
function ContractSystem:CompleteTeamContracts(teamID)
    local playersCompleted = 0
    
    for playerID = 0, DOTA_MAX_TEAM_PLAYERS - 1 do
        if PlayerResource:IsValidPlayerID(playerID) then
            local hero = PlayerResource:GetSelectedHeroEntity(playerID)
            if hero and not hero:IsNull() and hero:GetTeamNumber() == teamID then
                if self:CompletePlayerContract(playerID) then
                    playersCompleted = playersCompleted + 1
                end
            end
        end
    end
    
    print("[STARSERIES_CUSTOM] Completed contracts for " .. playersCompleted .. " players in team " .. teamID)
    return playersCompleted > 0
end

-- Отменить контракт игрока
function ContractSystem:CancelPlayerContract(playerID)
    if not self.contracts_by_player[playerID] then
        print("[STARSERIES_CUSTOM] Player " .. playerID .. " has no contract data")
        return false
    end
    
    local playerData = self.contracts_by_player[playerID]
    if not playerData.current_contract then
        print("[STARSERIES_CUSTOM] Player " .. playerID .. " has no active contract")
        return false
    end
    
    print("[STARSERIES_CUSTOM] Cancelling contract for player " .. playerID)
    
    -- Отправляем событие отмены контракта
    CustomGameEventManager:Send_ServerToPlayer(
        PlayerResource:GetPlayer(playerID),
        "contract_cancelled",
        { playerID = playerID }
    )
    
    -- Очищаем контракт
    playerData.current_contract = nil
    return true
end

-- Установить прогресс контракта
function ContractSystem:SetContractProgress(playerID, progress)
    if not self.contracts_by_player[playerID] then
        print("[STARSERIES_CUSTOM] Player " .. playerID .. " has no contract data")
        return false
    end
    
    local playerData = self.contracts_by_player[playerID]
    if not playerData.current_contract then
        print("[STARSERIES_CUSTOM] Player " .. playerID .. " has no active contract")
        return false
    end
    
    local contract = playerData.current_contract
    contract.progress = math.max(0, math.min(progress, contract.required))
    
    print("[STARSERIES_CUSTOM] Set contract progress to " .. contract.progress .. "/" .. contract.required .. " for player " .. playerID)
    
    -- Отправляем обновление прогресса
    CustomGameEventManager:Send_ServerToPlayer(
        PlayerResource:GetPlayer(playerID),
        "contract_progress_update",
        {
            playerID = playerID,
            progress = contract.progress,
            required = contract.required
        }
    )
    
    -- Проверяем завершение
    if contract.progress >= contract.required then
        self:CompleteContract(playerID)
    end
    
    return true
end

-- Назначить конкретный контракт
function ContractSystem:AssignSpecificContract(playerID, contractTemplate)
    if not self.contracts_by_player[playerID] then
        self:InitializePlayerContracts(playerID)
    end
    
    local playerData = self.contracts_by_player[playerID]
    
    -- Если у игрока уже есть активный контракт, отменяем его
    if playerData.current_contract then
        print("[STARSERIES_CUSTOM] Player " .. playerID .. " already has an active contract, replacing it")
    end
    
    -- Создаем копию контракта для игрока
    local contract = {
        id = contractTemplate.id,
        text = contractTemplate.text,
        description = contractTemplate.description,
        type = contractTemplate.type,
        required = contractTemplate.required,
        progress = 0,
        reward_gold = contractTemplate.reward_gold,
        reward_xp = contractTemplate.reward_xp,
        icon = contractTemplate.icon,
        assigned_time = GameRules:GetGameTime()
    }
    
    playerData.current_contract = contract
    
    print("[STARSERIES_CUSTOM] Assigned specific contract '" .. contract.id .. "' to player " .. playerID)
    
    -- Отправляем контракт на клиент
    CustomGameEventManager:Send_ServerToPlayer(
        PlayerResource:GetPlayer(playerID),
        "contract_assigned",
        {
            playerID = playerID,
            id = contract.id,
            text = contract.text,
            description = contract.description,
            progress = contract.progress,
            required = contract.required,
            reward_gold = contract.reward_gold,
            reward_xp = contract.reward_xp,
            icon = contract.icon
        }
    )
    
    return true
end

-- Перезагрузить систему контрактов
function ContractSystem:ReloadSystem()
    print("[STARSERIES_CUSTOM] Reloading contract system...")
    
    -- Очищаем активные сундуки
    for _, chest in ipairs(self.active_chests) do
        if chest and not chest:IsNull() then
            chest:RemoveSelf()
        end
    end
    self.active_chests = {}
    
    -- Перезагружаем пул контрактов
    self:LoadContracts()
    
    -- Перезагружаем точки спавна
    self:LoadSpawnPoints()
    
    print("[STARSERIES_CUSTOM] Contract system reloaded successfully")
end

-- ========== НОВЫЕ ФУНКЦИИ ДЛЯ ПЕРСОНАЛЬНЫХ И КОМАНДНЫХ КОНТРАКТОВ ==========

-- Найти игрока по нику
function ContractSystem:FindPlayerByNick(playerNick)
    playerNick = tostring(playerNick or "")
    print("[STARSERIES_CUSTOM] Searching for player: '" .. playerNick .. "'")
    
    -- Сначала выводим всех доступных игроков для отладки (с безопасными проверками API)
    print("[STARSERIES_CUSTOM] Available players:")
    for playerID = 0, DOTA_MAX_TEAM_PLAYERS - 1 do
        if PlayerResource:IsValidPlayerID(playerID) then
            local playerName = PlayerResource:GetPlayerName(playerID)
            local hero = PlayerResource:GetSelectedHeroEntity(playerID)
            local heroName = hero and hero:GetUnitName() or "No Hero"
            local steamAccountID = PlayerResource.GetSteamAccountID and PlayerResource:GetSteamAccountID(playerID) or nil
            local steamIDStr = PlayerResource.GetSteamID and tostring(PlayerResource:GetSteamID(playerID)) or nil
            local displayName = self.GetPlayerDisplayName and self:GetPlayerDisplayName(playerID) or (playerName or ("Player_" .. tostring(playerID)))
            
            print("[STARSERIES_CUSTOM] Player " .. playerID .. ":")
            print("  - PlayerName: '" .. (playerName or "nil") .. "'")
            print("  - DisplayName: '" .. tostring(displayName) .. "'")
            print("  - Hero: " .. heroName)
            if steamAccountID then print("  - SteamAccountID: " .. tostring(steamAccountID)) end
            if steamIDStr then print("  - SteamID: " .. tostring(steamIDStr)) end
        end
    end
    
    -- Приоритет 1: точный PlayerID (0, 1, 2...)
    local numeric = tonumber(playerNick)
    if numeric and numeric >= 0 and numeric < DOTA_MAX_TEAM_PLAYERS then
        local pid = math.floor(numeric)
        if PlayerResource:IsValidPlayerID(pid) then
            print("[STARSERIES_CUSTOM] Found player by PlayerID: " .. pid)
            return pid
        end
    end
    
    -- Приоритет 2: точный SteamAccountID
    if numeric then
        for playerID = 0, DOTA_MAX_TEAM_PLAYERS - 1 do
            if PlayerResource:IsValidPlayerID(playerID) then
                local steamAccountID = PlayerResource.GetSteamAccountID and PlayerResource:GetSteamAccountID(playerID) or nil
                if steamAccountID and tonumber(steamAccountID) == numeric then
                    print("[STARSERIES_CUSTOM] Found player by SteamAccountID: " .. playerID)
                    return playerID
                end
            end
        end
    end
    
    -- Приоритет 3: точное совпадение PlayerName (если не пустое)
    for playerID = 0, DOTA_MAX_TEAM_PLAYERS - 1 do
        if PlayerResource:IsValidPlayerID(playerID) then
            local playerName = PlayerResource:GetPlayerName(playerID)
            if playerName and playerName ~= "" and playerName == playerNick then
                print("[STARSERIES_CUSTOM] Found player by exact PlayerName: " .. playerID)
                return playerID
            end
        end
    end
    
    -- Приоритет 4: частичное совпадение (прямая подстрока + попытка без учета регистра)
    for playerID = 0, DOTA_MAX_TEAM_PLAYERS - 1 do
        if PlayerResource:IsValidPlayerID(playerID) then
            local name = PlayerResource:GetPlayerName(playerID) or ""
            local displayName = self:GetPlayerDisplayName(playerID)
            if name ~= "" and string.find(name, playerNick, 1, true) then
                print("[STARSERIES_CUSTOM] Found player by partial PlayerName: " .. playerID)
                return playerID
            end
            if name ~= "" and string.find(string.lower(name), string.lower(playerNick), 1, true) then
                print("[STARSERIES_CUSTOM] Found player by case-insensitive PlayerName: " .. playerID)
                return playerID
            end
            if displayName and displayName ~= name and string.find(displayName, playerNick, 1, true) then
                print("[STARSERIES_CUSTOM] Found player by partial DisplayName: " .. playerID)
                return playerID
            end
        end
    end
    
    print("[STARSERIES_CUSTOM] Player not found: '" .. playerNick .. "'")
    print("[STARSERIES_CUSTOM] Try using player ID (0, 1, 2, etc.) or SteamAccountID")
    return nil
end


-- Получить отображаемое имя игрока с безопасными проверками API
function ContractSystem:GetPlayerDisplayName(playerID)
    local playerName = PlayerResource:GetPlayerName(playerID)
    if playerName and playerName ~= "" then
        return playerName
    end
    local steamAccountID = PlayerResource.GetSteamAccountID and PlayerResource:GetSteamAccountID(playerID) or nil
    if steamAccountID then
        return "Player_" .. tostring(steamAccountID)
    end
    return "Player_" .. tostring(playerID)
end

-- Получить имя героя игрока
function ContractSystem:GetPlayerHeroName(playerID)
    local hero = PlayerResource:GetSelectedHeroEntity(playerID)
    if hero and not hero:IsNull() then
        return hero:GetUnitName()
    end
    return "Unknown Hero"
end

-- Выдать персональный контракт игроку
function ContractSystem:GivePersonalContract(playerNick, taskText)
    print("[STARSERIES_CUSTOM] GivePersonalContract: " .. tostring(playerNick) .. " -> " .. tostring(taskText))
    
    local playerID = self:FindPlayerByNick(playerNick)
    if not playerID then
        print("[STARSERIES_CUSTOM] Player not found: " .. tostring(playerNick))
        return false
    end
    
    local heroName = self:GetPlayerHeroName(playerID)
    local displayName = self:GetPlayerDisplayName(playerID)
    print("[STARSERIES_CUSTOM] Found player " .. displayName .. " (ID: " .. playerID .. ", Hero: " .. heroName .. ")")
    
    -- Сохраняем персональный контракт
    self.personal_contracts[playerID] = {
        text = taskText,
        assignedTo = displayName,
        heroName = heroName,
        type = "personal"
    }
    
    -- Отправляем всем игрокам (персональные контракты видят все)
    for checkPlayerID = 0, DOTA_MAX_TEAM_PLAYERS - 1 do
        if PlayerResource:IsValidPlayerID(checkPlayerID) then
            local player = PlayerResource:GetPlayer(checkPlayerID)
            if player then
                print("[STARSERIES_CUSTOM] Sending personal contract to player " .. checkPlayerID)
                local steamAccountID = PlayerResource.GetSteamAccountID and PlayerResource:GetSteamAccountID(playerID) or nil
                CustomGameEventManager:Send_ServerToPlayer(
                    player,
                    "contract_assigned",
                    {
                        playerID = checkPlayerID,
                        id = "personal_" .. playerID,
                        text = taskText,
                        description = "Персональный контракт для " .. displayName .. " (" .. heroName .. ")",
                        type = "personal",
                        required = 1,
                        progress = 0,
                        assignedTo = displayName,
                        assignedHero = heroName,
                        steamAccountID = steamAccountID and tostring(steamAccountID) or nil,
                        isOwner = (checkPlayerID == playerID)
                    }
                )
            end
        end
    end
    
    print("[STARSERIES_CUSTOM] Personal contract assigned successfully")
    return true
end

-- Завершить персональный контракт
function ContractSystem:CompletePersonalContract(playerNick)
    print("[STARSERIES_CUSTOM] CompletePersonalContract: " .. tostring(playerNick))
    
    local playerID = self:FindPlayerByNick(playerNick)
    if not playerID then
        print("[STARSERIES_CUSTOM] Player not found: " .. tostring(playerNick))
        return false
    end
    
    if not self.personal_contracts[playerID] then
        print("[STARSERIES_CUSTOM] No personal contract for player: " .. tostring(playerNick))
        return false
    end
    
    -- Удаляем персональный контракт
    local displayName = self:GetPlayerDisplayName(playerID)

    self.personal_contracts[playerID] = nil
    
    -- Отправляем событие завершения всем игрокам
    for checkPlayerID = 0, DOTA_MAX_TEAM_PLAYERS - 1 do
        if PlayerResource:IsValidPlayerID(checkPlayerID) then
            local player = PlayerResource:GetPlayer(checkPlayerID)
            if player then
                print("[STARSERIES_CUSTOM] Sending contract completion to player " .. checkPlayerID)
                local completedSteamAccountID = PlayerResource.GetSteamAccountID and PlayerResource:GetSteamAccountID(playerID) or nil
                CustomGameEventManager:Send_ServerToPlayer(
                    player,
                    "contract_completed",
                    {
                        playerID = checkPlayerID,
                        id = "personal_" .. playerID,
                        completedBy = displayName,
                        completedPlayerID = playerID,
                        completedSteamAccountID = completedSteamAccountID and tostring(completedSteamAccountID) or nil,
                        isOwner = (checkPlayerID == playerID)
                    }
                )
            end
        end
    end
    
    print("[STARSERIES_CUSTOM] Personal contract completed successfully")
    return true
end

-- Выдать командный контракт всем игрокам
function ContractSystem:GiveTeamContract(taskText)
    print("[STARSERIES_CUSTOM] GiveTeamContract: " .. taskText)
    
    -- Сохраняем командный контракт
    self.current_team_contract = {
        text = taskText,
        type = "team"
    }
    
    -- Отправляем всем игрокам
    for playerID = 0, DOTA_MAX_TEAM_PLAYERS - 1 do
        if PlayerResource:IsValidPlayerID(playerID) then
            local player = PlayerResource:GetPlayer(playerID)
            if player then
                print("[STARSERIES_CUSTOM] Sending team contract to player " .. playerID)
                CustomGameEventManager:Send_ServerToPlayer(
                    player,
                    "contract_assigned",
                    {
                        playerID = playerID,
                        id = "team_contract",
                        text = taskText,
                        description = "Командный контракт для всех игроков",
                        type = "team",
                        required = 1,
                        progress = 0,
                        assignedTo = "Все игроки",
                        assignedHero = "Командный",
                        isOwner = true
                    }
                )
            end
        end
    end
    
    print("[STARSERIES_CUSTOM] Team contract assigned successfully")
    return true
end

-- Завершить командный контракт для конкретной команды
function ContractSystem:CompleteTeamContract(teamID)
    print("[STARSERIES_CUSTOM] CompleteTeamContract for team: " .. teamID)
    
    if not self.current_team_contract then
        print("[STARSERIES_CUSTOM] No active team contract")
        return false
    end
    
    local teamName = (teamID == DOTA_TEAM_GOODGUYS) and "Radiant" or "Dire"
    
    -- Отправляем событие завершения всем игрокам
    for playerID = 0, DOTA_MAX_TEAM_PLAYERS - 1 do
        if PlayerResource:IsValidPlayerID(playerID) then
            local player = PlayerResource:GetPlayer(playerID)
            if player then
                print("[STARSERIES_CUSTOM] Sending team contract completion to player " .. playerID)
                CustomGameEventManager:Send_ServerToPlayer(
                    player,
                    "contract_completed",
                    {
                        playerID = playerID,
                        id = "team_contract",
                        completedBy = teamName,
                        completedTeam = teamID,
                        isOwner = true
                    }
                )
            end
        end
    end
    
    -- Удаляем командный контракт только если его завершили
    self.current_team_contract = nil
    
    print("[STARSERIES_CUSTOM] Team contract completed by " .. teamName)
    return true
end

print("[STARSERIES_CUSTOM] contract_system.lua loaded successfully")