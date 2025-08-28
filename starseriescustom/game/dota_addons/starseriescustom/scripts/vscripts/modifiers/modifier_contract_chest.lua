-- Модификатор для сундука с контрактом
-- Проверяет подбор сундука игроками и обрабатывает взаимодействие

print("[STARSERIES_CUSTOM] Loading modifier_contract_chest.lua")

modifier_contract_chest = class({})

function modifier_contract_chest:IsHidden()
    return true
end

function modifier_contract_chest:IsPurgable()
    return false
end

function modifier_contract_chest:IsDebuff()
    return false
end

function modifier_contract_chest:RemoveOnDeath()
    return false
end

function modifier_contract_chest:OnCreated(kv)
    if not IsServer() then return end
    
    print("[STARSERIES_CUSTOM] Contract chest modifier created")
    
    -- Радиус подбора сундука
    self.pickup_radius = 150
    
    -- Интервал проверки подбора
    self.check_interval = 0.1
    
    -- Начинаем проверку подбора
    self:StartIntervalThink(self.check_interval)
    
    -- Визуальные эффекты сундука
    self:CreateVisualEffects()
end

function modifier_contract_chest:OnIntervalThink()
    if not IsServer() then return end
    
    local parent = self:GetParent()
    if not parent or parent:IsNull() or parent._contract_assigned then
        return
    end
    
    local pos = parent:GetAbsOrigin()
    
    -- Ищем героев в радиусе подбора
    local heroes = FindUnitsInRadius(
        parent:GetTeamNumber(),
        pos,
        nil,
        self.pickup_radius,
        DOTA_UNIT_TARGET_TEAM_BOTH,
        DOTA_UNIT_TARGET_HERO,
        DOTA_UNIT_TARGET_FLAG_MAGIC_IMMUNE_ENEMIES + DOTA_UNIT_TARGET_FLAG_INVULNERABLE,
        FIND_CLOSEST,
        false
    )
    
    for _, hero in pairs(heroes) do
        if hero and hero:IsRealHero() and hero:IsAlive() then
            local playerID = hero:GetPlayerOwnerID()
            
            print("[STARSERIES_CUSTOM] Hero " .. hero:GetUnitName() .. " (Player " .. playerID .. ") picked up chest")
            
            -- Проверяем, может ли игрок получить контракт
            if self:CanPlayerReceiveContract(playerID) then
                -- Уведомляем систему контрактов о подборе
                if _G.ContractSystemInstance then
                    _G.ContractSystemInstance:OnChestPickedUp(pos, playerID)
                end
                
                -- Отправляем событие на клиент
                CustomGameEventManager:Send_ServerToPlayer(
                    PlayerResource:GetPlayer(playerID),
                    "chest_picked_up",
                    {
                        x = pos.x,
                        y = pos.y,
                        z = pos.z,
                        playerID = playerID
                    }
                )
                
                -- Помечаем сундук как использованный
                parent._contract_assigned = true
                
                -- Играем эффекты подбора
                self:PlayPickupEffects(pos, hero)
                
                -- Останавливаем проверку
                self:StartIntervalThink(-1)
                return
            else
                print("[STARSERIES_CUSTOM] Player " .. playerID .. " cannot receive contract (already has one)")
            end
        end
    end
end

function modifier_contract_chest:CanPlayerReceiveContract(playerID)
    if not _G.ContractSystemInstance then return false end
    if not _G.ContractSystemInstance.contracts_by_player[playerID] then return true end
    
    local playerData = _G.ContractSystemInstance.contracts_by_player[playerID]
    return playerData.current_contract == nil
end

function modifier_contract_chest:CreateVisualEffects()
    if not IsServer() then return end
    
    local parent = self:GetParent()
    if not parent or parent:IsNull() then return end
    
    local pos = parent:GetAbsOrigin()
    
    -- Создаем постоянный эффект свечения вокруг сундука
    self.ambient_fx = ParticleManager:CreateParticle("particles/generic_gameplay/generic_treasure_chest.vpcf", PATTACH_ABSORIGIN_FOLLOW, parent)
    ParticleManager:SetParticleControl(self.ambient_fx, 0, pos)
    
    -- Создаем таймер для пульсирующего эффекта
    Timers:CreateTimer(function()
        if parent and not parent:IsNull() and not parent._contract_assigned then
            -- Пульсирующий эффект каждые 3 секунды
            local pulse_fx = ParticleManager:CreateParticle("particles/units/heroes/hero_zuus/zuus_lightning_bolt.vpcf", PATTACH_WORLDORIGIN, parent)
            ParticleManager:SetParticleControl(pulse_fx, 0, pos + Vector(0, 0, 200))
            ParticleManager:SetParticleControl(pulse_fx, 1, pos)
            ParticleManager:ReleaseParticleIndex(pulse_fx)
            
            -- Звук пульсации
            EmitSoundOnLocationWithCaster(pos, "Hero_Zuus.ArcLightning.Cast", parent)
            
            return 3.0 -- Повторяем каждые 3 секунды
        end
        return nil
    end)
end

function modifier_contract_chest:PlayPickupEffects(pos, hero)
    if not IsServer() then return end
    
    -- Эффект подбора
    local pickup_fx = ParticleManager:CreateParticle("particles/generic_gameplay/generic_treasure_chest.vpcf", PATTACH_WORLDORIGIN, hero)
    ParticleManager:SetParticleControl(pickup_fx, 0, pos)
    ParticleManager:SetParticleControl(pickup_fx, 1, hero:GetAbsOrigin())
    ParticleManager:ReleaseParticleIndex(pickup_fx)
    
    -- Звук подбора
    EmitSoundOnLocationWithCaster(pos, "ui.treasure_chest_open", hero)
    EmitSoundOnLocationWithCaster(pos, "General.Coins", hero)
    
    -- Дополнительный эффект на герое
    local hero_fx = ParticleManager:CreateParticle("particles/units/heroes/hero_zuus/zuus_arc_lightning.vpcf", PATTACH_ABSORIGIN_FOLLOW, hero)
    ParticleManager:SetParticleControl(hero_fx, 0, hero:GetAbsOrigin())
    ParticleManager:SetParticleControl(hero_fx, 1, pos)
    
    Timers:CreateTimer(2.0, function()
        ParticleManager:ReleaseParticleIndex(hero_fx)
        return nil
    end)
end

function modifier_contract_chest:OnDestroy()
    if not IsServer() then return end
    
    -- Очищаем эффекты
    if self.ambient_fx then
        ParticleManager:ReleaseParticleIndex(self.ambient_fx)
    end
    
    print("[STARSERIES_CUSTOM] Contract chest modifier destroyed")
end

print("[STARSERIES_CUSTOM] modifier_contract_chest.lua loaded successfully")