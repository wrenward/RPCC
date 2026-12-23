-- RPCC Impact 0.1 | VISE story mode 1.0.2.1
-- Velocity and damage observations only. An event isn't proof of a collision.
local n=vise.native
local call=n.call
local fmt=string.format
local t,due,faults,serial=0,0,0,0
local current,history,event,quiet=nil,{},nil,0
local function log(s) vise.log(fmt("[RPCC Impact] %.3f %s",t,s)) end
local function valid(h)
    return h and n.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST","h->b",h)
end
local function id(h)
    local k=7
    for i=1,#h do k=(k*131+h:byte(i))%2147483647 end
    return fmt("%08x",k)
end
local function state(v)
    local x,y,z=call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",v,-1)
    return {t=t,x=x,y=y,z=z,k=3.6*math.sqrt(x*x+y*y+z*z),
        b=call("VEHICLE::GET_VEHICLE_BODY_HEALTH","h->f32",v),
        e=call("VEHICLE::GET_VEHICLE_ENGINE_HEALTH","h->f32",v),
        hit=call("ENTITY::HAS_ENTITY_COLLIDED_WITH_ANYTHING","h->b",v)}
end
local function describe(a)
    return fmt("%.3f/%.1f/%.2f,%.2f,%.2f/%.5f/%.5f/%d",a.t,a.k,a.x,a.y,a.z,a.b,a.e,a.hit and 1 or 0)
end
local function reset()
    if event then log("cut event="..event.id) end
    current,history,event,quiet=nil,{},nil,0
end
local function step()
    local p=call("PLAYER::PLAYER_PED_ID","->h")
    if not valid(p) then reset() return end
    local v=call("0xE5D157829F6B52FE","h,b->h",p,false)
    if not valid(v) then
        if current then log("exit id="..id(current)) reset() end
        due=t+0.22
        return
    end
    if current~=v then
        reset()
        current=v
        local ok,m=pcall(call,"ENTITY::_GET_ENTITY_MASS","h->f32",v)
        log(fmt("enter id=%s model=%s mass=%s driver=%s",id(v),tostring(call("ENTITY::GET_ENTITY_MODEL","h->u64",v)),tostring(ok and m or "?"),tostring(call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",v)==p)))
    end
    local s=state(v)
    while history[1] and t-history[1].t>0.21 do table.remove(history,1) end
    local a,last=history[1],history[#history]
    if event and t>=event.untilTime then
        log("after event="..event.id.." id="..id(v).." state="..describe(s))
        event=nil
    end
    if a and not event and t>=quiet then
        local dv=math.sqrt((a.x-s.x)^2+(a.y-s.y)^2+(a.z-s.z)^2)
        if dv>=3.0 or a.b-s.b>=0.002 or a.e-s.e>=0.004 or (s.hit and not last.hit) then
            serial=serial+1
            local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",v,true)
            log(fmt("event=%d id=%s xyz=%.1f,%.1f,%.1f dv=%.2f before=%s now=%s",serial,id(v),x,y,z,dv,describe(a),describe(s)))
            event={id=serial,untilTime=t+0.45}
            quiet=t+0.65
        end
    end
    history[#history+1]=s
end
vise.on_tick(function(dt)
    if faults>=3 or not n.available() then return end
    t=t+dt
    if dt>0.3 then reset() end
    if t<due then return end
    due=t+0.05
    local ok,e=pcall(step)
    if not ok then faults=faults+1 reset() due=t+3 log("fault "..faults.."/3 "..tostring(e)) end
end)
log("0.1 ready | state=t/kmh/velocity/body/engine/contact")
