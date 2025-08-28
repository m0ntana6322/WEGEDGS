-- Отладочные команды для системы контрактов
-- Используйте в консоли для тестирования функций

print("[STARSERIES_CUSTOM] Loading debug_commands.lua")

-- Команды для отладки (только в режиме разработки)
if IsInToolsMode() then
    
    -- Принудительно создать сундук
    Convars:RegisterCommand("contract_spawn_chest", function()
        if _G.ContractSystemInstance then
            _G.ContractSystemInstance:SpawnChest()
            print("[DEBUG] Chest spawned manually")
        else
            print("[DEBUG] Contract system not initialized")
        end
    end, "Создать сундук с контрактом", 0)
    
    -- Выдать контракт конкретному игроку
    Convars:RegisterCommand("task_give", function(_, playerNick, ...)
        if not playerNick then
            print("[DEBUG] Usage: task_give <PlayerNick> <TaskText>")
            return
        end
        
        local taskText = table.concat({...}, " ")
        if taskText == "" then
            print("[DEBUG] Task text cannot be empty")
            return
        end
        
        if _G.ContractSystemInstance then
            local success = _G.ContractSystemInstance:GivePersonalContract(playerNick, taskText)
            if success then
                print("[DEBUG] Personal contract given to " .. tostring(playerNick) .. ": " .. tostring(taskText))
            else
                print("[DEBUG] Failed to give contract to " .. tostring(playerNick) .. " (player not found)")
            end
        else
            print("[DEBUG] Contract system not initialized")
        end
    end, "Выдать персональный контракт (task_give <PlayerNick> <TaskText>)", 0)
    
    -- Выдать командный контракт (видят все, выполняют обе команды)
    Convars:RegisterCommand("task_give_team", function(_, ...)
        local taskText = table.concat({...}, " ")
        if taskText == "" then
            print("[DEBUG] Usage: task_give_team <TaskText>")
            return
        end
        
        if _G.ContractSystemInstance then
            _G.ContractSystemInstance:GiveTeamContract(taskText)
            print("[DEBUG] Team contract given to all players: " .. taskText)
        else
            print("[DEBUG] Contract system not initialized")
        end
    end, "Выдать командный контракт всем (task_give_team <TaskText>)", 0)
    
    -- Завершить персональный контракт игрока
    Convars:RegisterCommand("task_complete", function(_, playerNick)
        if not playerNick then
            print("[DEBUG] Usage: task_complete <PlayerNick>")
            return
        end
        
        if _G.ContractSystemInstance then
            local success = _G.ContractSystemInstance:CompletePersonalContract(playerNick)
            if success then
                print("[DEBUG] Personal contract completed for " .. tostring(playerNick))
            else
                print("[DEBUG] Failed to complete contract for " .. tostring(playerNick) .. " (player not found or no contract)")
            end
        else
            print("[DEBUG] Contract system not initialized")
        end
    end, "Завершить персональный контракт (task_complete <PlayerNick>)", 0)
    
    -- Завершить командный контракт для конкретной команды
    Convars:RegisterCommand("task_complete_team", function(_, teamName)
        if not teamName then
            print("[DEBUG] Usage: task_complete_team <Dire/Radiant>")
            return
        end
        
        local teamID = nil
        if string.lower(teamName) == "dire" then
            teamID = DOTA_TEAM_BADGUYS
        elseif string.lower(teamName) == "radiant" then
            teamID = DOTA_TEAM_GOODGUYS
        else
            print("[DEBUG] Invalid team name. Use 'Dire' or 'Radiant'")
            return
        end
        
        if _G.ContractSystemInstance then
            local success = _G.ContractSystemInstance:CompleteTeamContract(teamID)
            if success then
                print("[DEBUG] Team contract completed for " .. teamName)
            else
                print("[DEBUG] No team contract to complete")
            end
        else
            print("[DEBUG] Contract system not initialized")
        end
    end, "Завершить командный контракт (task_complete_team <Dire/Radiant>)", 0)
    
    -- Показать информацию о контрактах всех игроков
    Convars:RegisterCommand("contract_info", function()
        if _G.ContractSystemInstance then
            print("[DEBUG] Contract System Info:")
            print("Active chests: " .. #_G.ContractSystemInstance.active_chests)
            print("Spawn points: " .. #_G.ContractSystemInstance.spawn_points)
            
            for playerID, data in pairs(_G.ContractSystemInstance.contracts_by_player) do
                print("Player " .. playerID .. ":")
                if data.current_contract then
                    local c = data.current_contract
                    print("  Contract: " .. c.id .. " (" .. c.progress .. "/" .. c.required .. ")")
                else
                    print("  No active contract")
                end
                print("  Completed contracts: " .. #data.completed_contracts)
                print("  Stats: kills=" .. data.stats.hero_kills .. ", runes=" .. data.stats.runes_picked)
            end
        else
            print("[DEBUG] Contract system not initialized")
        end
    end, "Показать информацию о системе контрактов", 0)
    
    -- Очистить все активные сундуки
    Convars:RegisterCommand("contract_clear_chests", function()
        if _G.ContractSystemInstance then
            for _, chest in ipairs(_G.ContractSystemInstance.active_chests) do
                if chest and not chest:IsNull() then
                    UTIL_Remove(chest)
                end
            end
            _G.ContractSystemInstance.active_chests = {}
            print("[DEBUG] All chests cleared")
        else
            print("[DEBUG] Contract system not initialized")
        end
    end, "Удалить все активные сундуки", 0)
    
    -- Добавить прогресс к текущему контракту
    Convars:RegisterCommand("contract_add_progress", function()
        local playerID = 0 -- Первый игрок
        if _G.ContractSystemInstance and _G.ContractSystemInstance.contracts_by_player[playerID] then
            local contract = _G.ContractSystemInstance.contracts_by_player[playerID].current_contract
            if contract then
                _G.ContractSystemInstance:UpdateContractProgress(playerID, contract.type, 1)
                print("[DEBUG] Added 1 progress to contract " .. contract.id)
            else
                print("[DEBUG] Player " .. playerID .. " has no active contract")
            end
        else
            print("[DEBUG] Contract system not initialized or player not found")
        end
    end, "Добавить 1 прогресс к текущему контракту", 0)
    
    -- Телепортировать к ближайшему сундуку
    Convars:RegisterCommand("contract_tp_chest", function()
        local playerID = 0
        local hero = PlayerResource:GetSelectedHeroEntity(playerID)
        if hero and _G.ContractSystemInstance and #_G.ContractSystemInstance.active_chests > 0 then
            local chest = _G.ContractSystemInstance.active_chests[1]
            if chest and not chest:IsNull() then
                hero:SetAbsOrigin(chest:GetAbsOrigin() + Vector(100, 0, 0))
                print("[DEBUG] Teleported to chest")
            else
                print("[DEBUG] No valid chest found")
            end
        else
            print("[DEBUG] Hero not found or no active chests")
        end
    end, "Телепортироваться к ближайшему сундуку", 0)
    
    -- Отменить контракт игрока
    Convars:RegisterCommand("task_cancel", function(_, playerID)
        playerID = tonumber(playerID) or 0
        
        if _G.ContractSystemInstance then
            _G.ContractSystemInstance:CancelPlayerContract(playerID)
            print("[DEBUG] Contract cancelled for player " .. playerID)
        else
            print("[DEBUG] Contract system not initialized")
        end
    end, "Отменить контракт игрока (task_cancel <playerID>)", 0)
    
    -- Показать список всех доступных контрактов
    Convars:RegisterCommand("task_list", function()
        if _G.ContractSystemInstance then
            print("[DEBUG] Available contracts:")
            for i, contract in ipairs(_G.ContractSystemInstance.contract_pool) do
                print("  " .. i .. ". " .. contract.id .. " - " .. contract.text)
            end
        else
            print("[DEBUG] Contract system not initialized")
        end
    end, "Показать список всех контрактов", 0)
    
    -- Установить прогресс контракта
    Convars:RegisterCommand("task_set_progress", function(_, playerID, progress)
        playerID = tonumber(playerID) or 0
        progress = tonumber(progress) or 0
        
        if _G.ContractSystemInstance then
            _G.ContractSystemInstance:SetContractProgress(playerID, progress)
            print("[DEBUG] Set contract progress to " .. progress .. " for player " .. playerID)
        else
            print("[DEBUG] Contract system not initialized")
        end
    end, "Установить прогресс контракта (task_set_progress <playerID> <progress>)", 0)
    
    -- Перезагрузить систему контрактов
    Convars:RegisterCommand("task_reload", function()
        if _G.ContractSystemInstance then
            _G.ContractSystemInstance:ReloadSystem()
            print("[DEBUG] Contract system reloaded")
        else
            print("[DEBUG] Contract system not initialized")
        end
    end, "Перезагрузить систему контрактов", 0)
    
    -- Тестовая команда для проверки связи Lua -> Panorama
    Convars:RegisterCommand("test_panorama", function(_, playerID)
        playerID = tonumber(playerID) or 0
        
        print("[DEBUG] Testing Panorama connection for player " .. playerID)
        local player = PlayerResource:GetPlayer(playerID)
        if player then
            print("[DEBUG] Sending test event to player " .. playerID)
            CustomGameEventManager:Send_ServerToPlayer(
                player,
                "contract_assigned",
                {
                    playerID = playerID,
                    id = "test_contract",
                    text = "ТЕСТОВЫЙ КОНТРАКТ",
                    description = "Это тестовый контракт для проверки связи",
                    type = "test",
                    required = 1,
                    progress = 0,
                    reward_gold = 100,
                    reward_xp = 50,
                    icon = "test_icon"
                }
            )
            print("[DEBUG] Test event sent successfully")
        else
            print("[DEBUG] ERROR: Player not found for ID " .. playerID)
        end
    end, "Тестировать связь с Panorama (test_panorama <playerID>)", 0)
    
    -- Показать всех игроков для отладки
    Convars:RegisterCommand("list_players", function()
        print("[DEBUG] === PLAYER LIST ===")
        for playerID = 0, DOTA_MAX_TEAM_PLAYERS - 1 do
            if PlayerResource:IsValidPlayerID(playerID) then
                local playerName = PlayerResource:GetPlayerName(playerID)
                local hero = PlayerResource:GetSelectedHeroEntity(playerID)
                local heroName = hero and hero:GetUnitName() or "No Hero"
                local teamID = PlayerResource:GetTeam(playerID)
                local connectionState = PlayerResource:GetConnectionState(playerID)
                
                print("[DEBUG] Player " .. playerID .. ":")
                print("  - PlayerName: '" .. (playerName or "nil") .. "'")
                print("  - Hero: " .. heroName)
                print("  - Team: " .. teamID)
                print("  - Connected: " .. tostring(connectionState))
                print("  - IsValidPlayer: " .. tostring(PlayerResource:IsValidPlayer(playerID)))
                print("  - HasSelectedHero: " .. tostring(PlayerResource:HasSelectedHero(playerID)))
                
                -- Дополнительные методы для получения имени
                if PlayerResource.GetSteamAccountID then
                    local steamAccountID = PlayerResource:GetSteamAccountID(playerID)
                    print("  - SteamAccountID: " .. tostring(steamAccountID))
                end
                
                if PlayerResource.GetSteamID then
                    local steamID = PlayerResource:GetSteamID(playerID)
                    print("  - SteamID: " .. tostring(steamID))
                end
            end
        end
        print("[DEBUG] === END PLAYER LIST ===")
    end, "Показать список всех игроков (list_players)", 0)
    
    print("[STARSERIES_CUSTOM] Debug commands registered")
    print("[STARSERIES_CUSTOM] Available commands:")
    print("  contract_spawn_chest - создать сундук")
    print("  task_give <PlayerNick> <TaskText> - выдать персональный контракт")
    print("  task_complete <PlayerNick> - завершить персональный контракт")
    print("  task_give_team <TaskText> - выдать командный контракт всем")
    print("  task_complete_team <Dire/Radiant> - завершить командный контракт")
    print("  list_players - показать всех игроков")
    print("  task_cancel <playerID> - отменить контракт игрока")
    print("  task_list - показать список контрактов")
    print("  task_set_progress <playerID> <progress> - установить прогресс")
    print("  task_reload - перезагрузить систему")
    print("  test_panorama <playerID> - тестировать связь с Panorama")
    print("  contract_info - показать информацию")
    print("  contract_clear_chests - удалить все сундуки")
    print("  contract_add_progress - добавить прогресс")
    print("  contract_tp_chest - телепорт к сундуку")
    
else
    print("[STARSERIES_CUSTOM] Debug commands disabled (not in tools mode)")
end