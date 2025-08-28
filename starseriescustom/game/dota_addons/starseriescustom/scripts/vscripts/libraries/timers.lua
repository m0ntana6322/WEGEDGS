-- Библиотека таймеров для Dota 2 модов
-- Основана на Barebones framework

if Timers == nil then
    Timers = {}
    Timers.__index = Timers
end

function Timers:new( o )
    o = o or {}
    setmetatable( o, Timers )
    return o
end

function Timers:start()
    Timers = self
    self.timers = {}
    
    local spawnTime = GameRules:GetGameTime()
    Timers:CreateTimer(function()
        if GameRules:State_Get() >= DOTA_GAMERULES_STATE_POST_GAME then
            return
        end
        
        -- Track game time, since the dt passed in to think is actually wall-clock time not simulation time.
        local now = GameRules:GetGameTime()
        --print("now: " .. now)
        local dt = now - spawnTime
        spawnTime = now

        -- Process timers
        for k,v in pairs(Timers.timers) do
            local bUseGameTime = false
            if v.useGameTime and v.useGameTime == true then
                bUseGameTime = true;
            end
            -- Check if the timer has finished
            if (bUseGameTime and GameRules:GetGameTime() > v.endTime) or (not bUseGameTime and Time() > v.endTime) then
                -- Remove from timers list
                Timers.timers[k] = nil
                
                -- Run the callback
                local status, nextCall = pcall(v.callback, v)

                -- Make sure it worked
                if status then
                    -- Check if it needs to loop
                    if nextCall then
                        -- Change its end time
                        if bUseGameTime then
                            v.endTime = GameRules:GetGameTime() + nextCall
                        else
                            v.endTime = Time() + nextCall
                        end
                        Timers.timers[k] = v
                    end
                    
                else
                    -- Nope, handle the error
                    Timers:HandleEventError('Timer', k, nextCall)
                end
            end
        end
        
        return 0.01
    end)
end

function Timers:HandleEventError(name, event, err)
    print(err)

    -- Ensure we have data
    name = tostring(name or 'unknown')
    event = tostring(event or 'unknown')
    err = tostring(err or 'unknown')

    -- Tell everyone there was an error
    --Say(nil, name .. ' threw an error on event '..event, false)
    --Say(nil, err, false)

    -- Prevent loop arounds
    if not self.errorHandled then
        -- Store that we handled an error
        self.errorHandled = true
    end
end

function Timers:CreateTimer(...)
    local args = {...}
    if type(args[1]) == "function" then
        args = {callback = args[1]}
    elseif type(args[1]) == "number" then
        args = {endTime = args[1], callback = args[2]}
    elseif type(args[1]) == "string" then
        args = {name = args[1], endTime = args[2], callback = args[3]}
    end
    
    if not args.callback then
        print("ERROR: CreateTimer requires a callback function")
        return
    end
    
    local now = Time()
    if args.useGameTime then
        now = GameRules:GetGameTime()
    end
    
    if args.endTime == nil then
        args.endTime = now
    elseif args.endTime ~= nil and args.endTime > 0 then
        args.endTime = now + args.endTime
    else
        args.endTime = now + args.endTime
    end

    Timers.timers[DoUniqueString("timer")] = args
end

-- Инициализируем таймеры
if not Timers.timers then
    Timers:start()
end