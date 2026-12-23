-- Player-only extension. Hemorrhage 0.2 can stay installed for its existing NPC behaviour.
-- Uses the total HP drop over one impact, never multiplies general HP changes.
local n=vise.native
local call=n.call
local now,due,quiet=0,0,0
local actor,car,pm,vm,episode,stopped
local history={}
local empty=string.rep("\0",16)
local function log(s) vise.log(string.format("[Hemorrhage Player 0.4] %.3f %s",now,s)) end
local function valid(v)
    return v and n.handle_valid(v) and call("ENTITY::DOES_ENTITY_EXIST","h->b",v)
end
local function model(v) return call("ENTITY::GET_ENTITY_MODEL","h->u64",v) end
local function health(p) return call("ENTITY::GET_ENTITY_HEALTH","h->i32",p) end
local function reset()
    actor,car,pm,vm,episode=nil,nil,nil,nil,nil
    history={} quiet=0
end
local function trauma(dv,loss)
    -- Total target HP loss, calibrated in game units. No seatbelt inference.
    if dv<11 or loss<0.025 then return 0 end
    return math.floor(math.min(80,(dv-10)^2*0.14+math.min(0.25,loss)*16)+0.5)
end
local function settle(p,h)
    local r=episode
    episode=nil history={} quiet=now+0.85
    local native=math.max(0,r.base-h)
    -- Ordinary trauma cannot finish a wounded player. Crumple owns the
    -- exceptional 1% crush. Never undo stock damage or lift low HP.
    local extra=math.min(math.floor(h*0.60),math.max(0,r.target-native))
    if extra>0 then
        if call("PLAYER::PLAYER_PED_ID","->h")~=p or health(p)~=h
            or call("0xE5D157829F6B52FE","h,b->h",p,false)~=car then return end
        -- SET_ENTITY_HEALTH (entity, health, source, flags). No NPC setter.
        call("0x742054EA53D89812","h,i32,h,b,b->",p,h-extra,empty,false,false)
    end
    local actual=health(p)
    log(string.format("crash dv=%.2f bodyLoss=%.4f target=%d native=%d extra=%d hp=%d>%d",
        r.dv,r.loss,r.target,native,extra,h,actual))
    if extra>0 and actual~=h-extra then error("health readback mismatch; no retry") end
end
local function step()
    local p=call("PLAYER::PLAYER_PED_ID","->h")
    if not valid(p) or call("ENTITY::IS_ENTITY_DEAD","h,b->b",p,false) then reset() return end
    local v=call("0xE5D157829F6B52FE","h,b->h",p,false)
    if not valid(v) then reset() due=now+0.12 return end
    local a,b=model(p),model(v)
    if p~=actor or v~=car or a~=pm or b~=vm then
        reset()
        if call("VEHICLE::_GET_VEHICLE_WHEEL_COUNT","h->i32",v)<4 then due=now+0.2 return end
        actor,car,pm,vm=p,v,a,b
    end
    if now<quiet then return end
    local h=health(p)
    if h<=0 then reset() return end
    local x,y,z=call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",v,-1)
    local body=call("VEHICLE::GET_VEHICLE_BODY_HEALTH","h->f32",v)
    local hit=call("ENTITY::HAS_ENTITY_COLLIDED_WITH_ANYTHING","h->b",v)
    local px,py,pz=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",v,true)
    local last=history[#history]
    if last and (h>last.hp or now-last.t>0.18 or
        (px-last.px)^2+(py-last.py)^2+(pz-last.pz)^2>(5+100*(now-last.t))^2) then
        history={} episode=nil
    end
    while history[1] and now-history[1].t>0.31 do table.remove(history,1) end
    for _,s in ipairs(history) do
        if hit or s.hit then
            local dv=math.sqrt((x-s.x)^2+(y-s.y)^2+(z-s.z)^2)
            local loss=s.body-body
            local target=trauma(dv,loss)
            if target>0 then
                if not episode then episode={base=s.hp,due=now+0.26,target=0} end
                if target>episode.target then
                    episode.target,episode.dv,episode.loss=target,dv,loss
                end
            end
        end
    end
    history[#history+1]={t=now,x=x,y=y,z=z,px=px,py=py,pz=pz,body=body,hit=hit,hp=h}
    if episode and now>=episode.due then settle(p,h) end
end
vise.on_tick(function(dt)
    if stopped then return end
    if not n.available() or dt>0.18 then reset() return end
    now=now+dt
    if now<due then return end
    due=now+0.025
    local ok,e=pcall(step)
    if not ok then stopped=true reset() log("stopped "..tostring(e)) end
end)
log("loaded | test 02 missions enabled | player crash trauma only | 4+ wheels")
