-- Hemorrhage 0.2 | VISE / 1.0.2.1 | offline free roam experiment
-- Removing this script stops new requests. Reload the game to reset existing NPCs.
local INJURY=true
local EXTRA_POOL=true
local RADIUS,LIMIT,INTERVAL=40.0,16,0.5
local n=vise.native
local call=n.call
local function log(s) vise.log("[Hemorrhage] "..s) end
local function valid(p)
    return p and n.handle_valid(p) and call("ENTITY::DOES_ENTITY_EXIST","h->b",p)
end
local function eligible(p,player)
    return p~=player and valid(p)
        and call("PED::IS_PED_HUMAN","h->b",p)
        and not call("PED::IS_PED_A_PLAYER","h->b",p)
        and not call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",p)
end
local function collect(set,player,x,y,z)
    call("0xF9ACE1E1A64A83B4","v3,f32,i32,i32->i32",x,y,z,RADIUS,set,1)
    local count=call("0x539FE756AA0D1C8A","i32->i32",set)
    local ids,seen={},{}
    for i=0,math.min(count,64)-1 do
        local item=call("0xF05489EDD8A5D1D3","i32,i32->i32",i,set)
        local p=call("0xBF98232BC004EAAC","i32->h",item)
        if not seen[p] and eligible(p,player) then
            seen[p]=true
            ids[#ids+1]=p
            if #ids>=LIMIT then break end
        end
    end
    return ids
end
local tracked={}
local reported={}
local function request(label,hash,sig,...)
    local ok,err=pcall(call,hash,sig,...)
    if not ok then log(label.." disabled: "..tostring(err))
    elseif not reported[label] then
        reported[label]=true
        log(label.." request sent")
    end
    return ok
end
local function scan()
    local player=call("PLAYER::PLAYER_PED_ID","->h")
    if not valid(player) then return end
    local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",player,true)
    local set=call("0xCCDFF9A55E50E9F7","b->i32",true)
    local ok,ids=pcall(collect,set,player,x,y,z)
    call("0xEFAB646D8ED43960","i32->",set)
    if not ok then error(ids) end
    local nextTracked={}
    for _,p in ipairs(ids) do
        local state=tracked[p] or {}
        nextTracked[p]=state
        if not state.done then
            local dead=call("ENTITY::IS_ENTITY_DEAD","h,b->b",p,false)
            if not dead and not state.ready then
                -- SET_PED_DIES_WHEN_INJURED(false) allows the engine to choose a reaction.
                -- Experimental signature. Does not force an animation or set health.
                if INJURY then
                    INJURY=request("injury","0x3AF3ADE13DC2D490","h,b->",p,false)
                end
                state.ready=true
            end
            -- One request per continuous observation, even if writhe transitions to death.
            if EXTRA_POOL and (dead or call("0xD91829BF21492ADE","h->b",p)) then
                -- GRAPHICS::_ADD_BLOOD_POOLS_FOR_PED, inferred single-handle signature
                EXTRA_POOL=request("pool","0x0C1416C020317316","h->",p)
                state.done=true
            end
        end
    end
    tracked=nextTracked
end
local elapsed,stopped=0,false
vise.on_tick(function(dt)
    if stopped or not n.available() then return end
    elapsed=elapsed+dt
    if elapsed<INTERVAL then return end
    elapsed=0
    local ok,err=pcall(scan)
    if not ok then stopped=true log("stopped: "..tostring(err)) end
end)
log("0.2 loaded | 40 m | 16 NPCs")
