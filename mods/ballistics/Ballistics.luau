-- RPCC. Incoming type 4 research by weedude12/vise-lethal. See CREDITS.md.
-- One per-ped writer only. Leave outgoing damage and other damage types alone.
local n=vise.native
local call=n.call
local MULT=3.0
local actor,model,last,refresh,retry
local t=0
local function log(msg) vise.log(string.format("[Ballistics 0.7] %.2f %s",t,msg)) end
local function valid(p)
    return p and n.handle_valid(p) and call("ENTITY::DOES_ENTITY_EXIST","h->b",p)
end
local function set(p,f)
    call("PED::_SET_PED_DAMAGE_TYPE_MODIFIER","h,i32,f32->",p,4,f)
end
local function release()
    local p,m=actor,model
    actor,model,last,refresh=nil,nil,nil,nil
    if valid(p) and call("ENTITY::GET_ENTITY_MODEL","h->u64",p)==m then set(p,1.0) end
end
local function update()
    local p=call("PLAYER::PLAYER_PED_ID","->h")
    if not valid(p) or call("ENTITY::IS_ENTITY_DEAD","h,b->b",p,false) then
        if actor then release() end
        return
    end
    local m=call("ENTITY::GET_ENTITY_MODEL","h->u64",p)
    if p~=actor or m~=model then
        if actor then release() end
        set(p,MULT)
        actor,model,refresh=p,m,t+2
        log("incoming bullets requested x"..MULT.." model="..tostring(m))
    elseif t>=refresh then
        set(p,MULT)
        refresh=t+2
    end
    local h=call("ENTITY::GET_ENTITY_HEALTH","h->i32",p)
    if last and h<last then log("HP "..last..">"..h.." cause unverified") end
    last=h
end
vise.on_tick(function(dt)
    t=t+dt
    if not n.available() or t<(retry or 0) then return end
    local ok,e=pcall(update)
    if not ok then
        retry=t+5
        log("retry in 5s "..tostring(e))
    end
end)
if vise.on_unload then vise.on_unload(function() pcall(release) end) end
log("loaded | type 4 incoming only | missions enabled")
