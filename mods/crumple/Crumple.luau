-- Crumple 0.7 | VISE 1.0.2.1 | offline test | includes StickyCars
-- Replace both old scripts, then restart. Runtime per-vehicle settings only.
-- Assumes deformation scale survives between refreshes. No game data overrides.
-- Story key Crumple06 retains one vehicle's health, dirt and flats, not mesh dents.
local SCALE=0.05
local REFRESH=2.0
local BURNOUT=true
local MIN_CLOSE,HOLD=65/3.6,5.0
local time,due,readyAt=0,0,0
local current,link
local pool,armed,scaled={},{},{}
local lastCar,verify
local function reset(v)
    current,link=v,nil
    pool,armed={},{}
    due,readyAt=0,0
end
local wheels={0,1,4,5} -- tentative FL FR RL RR tyre slots
local labels={"FL","FR","RL","RR"}
local minLoss,minImpulse=0.018,7.0 -- normalized body, m/s over ~150 ms
local key="Crumple06"
local n=vise.native
local call=n.call
local samples={}
local seen={}
local function log(msg) vise.log("[Crumple 0.7] "..msg) end
local function once(tag,msg)
    if not seen[tag] then seen[tag]=true log(tag.." "..tostring(msg)) end
end
local function valid(v)
    return v and n.handle_valid(v) and call("ENTITY::DOES_ENTITY_EXIST","h->b",v)
end
local function apply(v,x)
    call("VEHICLE::_SET_VEHICLE_DEFORMATION_SCALE","h,f32->",v,x)
end
local function collect(set,x,y,z,car,watch)
    call("0xF9ACE1E1A64A83B4","v3,f32,i32,i32->i32",x,y,z,32.0,set,2)
    local size=call("0x539FE756AA0D1C8A","i32->i32",set)
    local cars,near={},{}
    for i=0,math.min(size,160)-1 do
        local item=call("0xF05489EDD8A5D1D3","i32,i32->i32",i,set)
        local v=call("0xE8C8E64C1A873751","i32->h",item)
        if valid(v) and not cars[v] then
            cars[v]=true
            if watch and v~=car then
                local a,b,c=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",v,true)
                local d=(a-x)^2+(b-y)^2+(c-z)^2
                if d<=23*23 then near[#near+1]={id=v,d=d} end
            end
        end
    end
    return cars,near
end
local function survey(p,car,watch)
    local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",car or p,true)
    local set=call("0xCCDFF9A55E50E9F7","b->i32",true)
    if not set or set<0 then error("invalid vehicle itemset") end
    local ok,cars,near=pcall(collect,set,x,y,z,car,watch)
    call("0xEFAB646D8ED43960","i32->",set)
    if not ok then error(cars) end
    if car then cars[car]=true end
    local nextScale={}
    for v in pairs(cars) do
        local deadline=scaled[v] or 0
        if time>=deadline then
            local sent,err=pcall(apply,v,SCALE)
            if sent then
                deadline=time+REFRESH
                once(v==car and "player scale sent" or "traffic scale sent",SCALE)
            else once("scale failed",err) end
        end
        nextScale[v]=deadline
    end
    -- Avoid resetting cars that leave the radius. Drop all stale handles.
    scaled=nextScale
    pool={}
    if watch then
        if #near>16 then table.sort(near,function(a,b) return a.d<b.d end) end
        for i=1,math.min(#near,16) do pool[near[i].id]=true end
    end
    for id in pairs(armed) do if not pool[id] then armed[id]=nil end end
end
local function burst(v,i)
    call("VEHICLE::SET_VEHICLE_TYRE_BURST","h,i32,b,f32->",v,wheels[i],true,1.0)
end
local function flat(v,i)
    return call("VEHICLE::IS_VEHICLE_TYRE_BURST","h,i32,b->b",v,wheels[i],false)
end
local function body(v)
    return call("VEHICLE::GET_VEHICLE_BODY_HEALTH","h->f32",v)
end
local function engine(v)
    return call("VEHICLE::GET_VEHICLE_ENGINE_HEALTH","h->f32",v)
end
local function dirt(v)
    return call("VEHICLE::GET_VEHICLE_DIRT_LEVEL","h->f32",v)
end
local function unit(x)
    return type(x)=="number" and x>=0 and x<=1
end
local function snapshot(v,model)
    local b,e,d=body(v),engine(v),dirt(v)
    if not (unit(b) and unit(e) and unit(d)) or b<=0 or e<=0 then
        once("skipped destroyed/out-of-range",tostring(b).." "..tostring(e).." "..tostring(d))
        return
    end
    local mask=""
    for i=1,4 do mask=mask..(flat(v,i) and "1" or "0") end
    return string.format("%s|%.6f|%.6f|%.6f|%s",model,b,e,d,mask)
end
local function decode(data)
    local m,b,e,d,t=string.match(data,"^(0[xX]%x+)|([%d.]+)|([%d.]+)|([%d.]+)|([01][01][01][01])$")
    b,e,d=tonumber(b),tonumber(e),tonumber(d)
    if m and unit(b) and unit(e) and unit(d) and b>0 and e>0 then
        return {model=m,b=b,e=e,d=d,mask=t}
    end
end
local function restore(v,s)
    -- Apply once, never heal a car that is already worse.
    if body(v)>s.b+0.0001 then call("VEHICLE::SET_VEHICLE_BODY_HEALTH","h,f32->",v,s.b) end
    if engine(v)>s.e+0.0001 then call("VEHICLE::SET_VEHICLE_ENGINE_HEALTH","h,f32->",v,s.e) end
    if dirt(v)<s.d-0.0001 then call("VEHICLE::SET_VEHICLE_DIRT_LEVEL","h,f32->",v,s.d) end
    for i=1,4 do
        if s.mask:sub(i,i)=="1" and not flat(v,i) then burst(v,i) end
    end
end

local ui=vise.gameui
local verifyRestore
local gen,record,payload,candidate,pending
local ready,checkAt,writeAt,settle,lock=false,0,0,0,0
local function poll()
    if not (ui and ui.save_get and ui.save_set) then
        once("story save API unavailable","persistence off")
        return
    end
    local g,data,err=ui.save_get(key)
    if type(g)~="number" or err then
        ready=false
        once("save unavailable; restart with script installed before loading story",err or data)
        return
    end
    if g~=gen or (not ready and (not data or decode(data))) then
        gen,payload,candidate,pending=g,data,nil,true
        verifyRestore,writeAt=nil,0
        samples,scaled,lastCar,verify={},{},nil,nil
        reset(nil)
        record=data and decode(data) or nil
        ready=data==nil or record~=nil
        log("story generation "..g.." | "..tostring(data or "empty"))
        if not ready then once("invalid save record","writes disabled") end
    end
end
local function capture(v,m)
    local data=snapshot(v,m)
    if not data or data==payload then return end
    local parsed=decode(data)
    if not parsed then once("unsupported model format",m) return end
    local ok,why=ui.save_set(key,gen,data)
    if ok then
        if not record or record.model~=m then log("bound "..m) end
        if not record or record.mask~=parsed.mask or math.abs(record.b-parsed.b)>0.01
            or math.abs(record.e-parsed.e)>0.01 then log("staged "..data) end
        record,payload=parsed,data
    else
        once("save write rejected",why)
        checkAt=0
    end
end
local function model(v)
    return call("ENTITY::GET_ENTITY_MODEL","h->u64",v)
end
-- Resolve independently of the current seat. Never substitute a borrowed car.
local function persist(p)
    if not ready then return end
    local pc=call("PERSCHAR::_GET_PERSCHAR_INDEX_FROM_PED_INDEX","h->h",p)
    local v=n.handle_valid(pc) and call("PERSCHAR::_GET_PERSCHAR_VEHICLE","h->h",pc)
    if not valid(v) then
        candidate=nil
        once("main vehicle unavailable","waiting for character vehicle")
        return
    end
    if candidate~=v then
        candidate,settle=v,time+0.4
        return
    end
    if time<settle or time<writeAt then return end
    writeAt=time+0.25
    if call("VEHICLE::_GET_VEHICLE_WHEEL_COUNT","h->i32",v)~=4 then return end
    local m=model(v)
    if not m or not tostring(m):match("^0[xX]%x+$") or not tostring(m):match("[1-9a-fA-F]") then return end
    once("main vehicle",m)
    if pending then
        pending=false
        if record and record.model==m then
            log("restoring "..payload)
            verifyRestore,writeAt=v,time+0.65
            restore(v,record)
            return
        end
    end
    if verifyRestore==v then
        log("restore readback "..tostring(snapshot(v,m)))
        verifyRestore=nil
    end
    capture(v,m)
end

local function impact(v)
    if v~=lastCar then samples,lastCar,lock,verify={},v,0,nil end
    if not v then return end
    if verify and time>=verify.at then
        log("check "..labels[verify.i].." burst="..tostring(flat(v,verify.i)))
        verify=nil
    end
    if time<lock then return end
    local x,y=call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",v,-1)
    local fx,fy=call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",v)
    local b=body(v)
    while samples[1] and time-samples[1].t>0.15 do table.remove(samples,1) end
    local a=samples[1]
    samples[#samples+1]={t=time,x=x,y=y,fx=fx,fy=fy,b=b}
    if not a or a.b-b<minLoss then return end
    -- Incoming impulse in pre-collision frame. Right vector = (fy,-fx).
    local dx,dy=a.x-x,a.y-y
    local front=dx*a.fx+dy*a.fy
    local right=dx*a.fy-dy*a.fx
    local dv=math.sqrt(front*front+right*right)
    if dv<minImpulse then return end
    local yaw=a.fx*fy-a.fy*fx
    local axle=front>0 and 0 or 2
    local side=right
    if math.abs(front)<dv*0.22 then
        -- Almost broadside. Skip when rotation gives no axle evidence.
        if math.abs(yaw)<0.025 then return end
        axle=yaw*right>0 and 0 or 2
    elseif math.abs(right)<dv*0.12 then
        if math.abs(yaw)<0.025 then
            once("ambiguous axial hit","no wheel selected")
            return
        end
        side=-yaw*front
    end
    local i=axle+(side>0 and 2 or 1)
    samples,lock={},time+0.7
    log(string.format("hit %s slot=%d dv=%.2f forward=%.2f right=%.2f yaw=%.3f loss=%.4f",
        labels[i],wheels[i],dv,front,right,yaw,a.b-b))
    if not flat(v,i) then burst(v,i) end
    verify={at=time+0.22,i=i}
end
local function attempt(tag,fn,...)
    local ok,err=pcall(fn,...)
    if not ok then once(tag,err) end
end
local function sample(v,origin)
    if origin and not valid(v) then return end
    local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",v,true)
    -- Skip heading and velocity calls for distant candidates.
    if origin and ((x-origin.x)^2+(y-origin.y)^2>=196 or math.abs(z-origin.z)>1.6) then return end
    local fx,fy=call("0xA44F6468DBED263F","h->v3",v)
    local u,w,h=call("0x95BE623A0D24F67E","h,b->v3",v,false)
    if math.abs(h)>5 or fx*fx+fy*fy<0.8 then return end
    return {id=v,x=x,y=y,z=z,fx=fx,fy=fy,u=u,w=w,h=h}
end
local function pair(a,b)
    local x,y=b.x-a.x,b.y-a.y
    local d=math.sqrt(x*x+y*y)
    if d<1 or math.abs(a.z-b.z)>1.6 then return end
    x,y=x/d,y/d
    return d,x,y,(a.u-b.u)*x+(a.w-b.w)*y
end
local function write(a,u,w)
    call("0x91692E90E3664484","h,v3->",a.id,u,w,a.h)
end
local function hold(link,a,b)
    if not a or not b or time>=link.untilTime then return false end
    local d,x,y,closing=pair(a,b)
    if not d or d>link.span+0.95 or a.fx*b.fx+a.fy*b.fy> -0.3 then return false end
    if d<link.span then link.span=d end
    local slip=(a.w-b.w)*x-(a.u-b.u)*y
    if math.abs(slip)>11 or (time-link.start>0.35 and math.abs(closing)>9) then return false end
    -- Never push the two fronts into each other while they are still compressing.
    if closing>0.2 then return true end
    local delta=math.min(0,closing)*0.49
    local side=slip*0.30
    local dx,dy=delta*x-side*y,delta*y+side*x
    if dx*dx+dy*dy>0.0001 then
        write(a,a.u-dx,a.w-dy)
        write(b,b.u+dx,b.w+dy)
    end
    return true
end
local function interlock(v)
    if not v or time<readyAt then return end
    local a=sample(v)
    if link then
        if not a or not hold(link,a,sample(link.b,a)) then
            reset(v)
            readyAt=time+2

        end
        return
    end
    if not a then return end
    for id in pairs(pool) do
        local b=sample(id,a)
        local r=armed[id]
        if r and r.expiry<time then r=nil armed[id]=nil end
        if b then
            local d,x,y,c=pair(a,b)
            if d and d<14 then
                if c>=MIN_CLOSE and a.fx*b.fx+a.fy*b.fy< -0.8
                   and a.fx*x+a.fy*y>0.85 and b.fx*x+b.fy*y< -0.85
                   and math.abs((a.w-b.w)*x-(a.u-b.u)*y)<c*0.45 then
                    r=r or {peak=c}
                    r.expiry=time+0.2
                    r.peak=math.max(c,r.peak)
                    armed[id]=r
                end
                if r and d<8 then
                    if call("0xB3C37BDC65DCFB59","h,h->b",v,id) then r.contact=time end
                    if r.contact and time-r.contact<=0.1 and r.peak-c>=8 and c<r.peak*0.6 then
                        local l={b=id,start=time,untilTime=time+HOLD,span=d}
                        armed[id]=nil
                        if hold(l,a,b) then
                            link=l
                            pool,armed={},{}
                            log(string.format("interlock %.1f km/h closing speed",r.peak*3.6))
                            return
                        end
                    end
                end
            end
        end
    end
end
-- Only request short bursts when the player is trying to move a held car.
-- Disable before hot-reloading by releasing W/S and waiting one game tick.
local spinning,burnCandidate,pressedAt,ends,burnReady=nil,nil,0,0,0
local disabled=not BURNOUT
local function leave()
    if spinning then
        if valid(spinning) then call("0x7DC679BC88D6D0F1","h,b->",spinning,false) end
        spinning=nil
        burnReady=time+0.42
        log("burnout off")
    end
    burnCandidate=nil
end
local function eligible()
    if not link or time-link.start<0.25 then return end
    local down=vise.input.is_down or vise.input.down or vise.input.key_down
    if not down then error("no held-key API") end
    if down("SPACE") or down("W")==down("S") then return end
    local v=current
    local a=sample(v)
    if a and a.u*a.u+a.w*a.w<6.25 and math.abs(a.h)<1.5 then return v end
end
local function rubber()
    local v=eligible()
    if spinning then
        if spinning~=v or time>=ends then leave() end
        return
    end
    if not v then burnCandidate=nil return end
    if v~=burnCandidate then burnCandidate=v pressedAt=time return end
    if time-pressedAt<0.18 or time<burnReady then return end
    if call("0x03F9F3B7C0AFD657","h->b",v) then return end
    call("0x7DC679BC88D6D0F1","h,b->",v,true)
    spinning=v
    ends=time+0.72
    log("burnout on, game reports "..tostring(call("0x03F9F3B7C0AFD657","h->b",v)))
end
local function tick(dt)
    time=time+dt
    local check=time>=checkAt
    if check then checkAt=time+0.1 poll() end
    local p=call("PLAYER::PLAYER_PED_ID","->h")
    if not valid(p) or dt>0.3 then
        reset(nil)
        impact(nil)
        leave()
        return
    end
    local car=call("0xE5D157829F6B52FE","h,b->h",p,false)
    if not valid(car) then car=nil end
    local v=car
    if v and call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",v)~=p then v=nil end
    if current~=v then reset(v) leave() end
    local watch=v and not link
    if time>=due then
        due=time+(watch and 0.16 or 0.75)
        attempt("survey",survey,p,car,watch)
    end
    if v and call("VEHICLE::_GET_VEHICLE_WHEEL_COUNT","h->i32",v)==4 then
        attempt("wheel",impact,v)
    else impact(nil) end
    local ok,err=pcall(interlock,v)
    if not ok then
        once("interlock error",err)
        reset(v)
        readyAt=time+2

        leave()
    end
    if not disabled then
        local good,e=pcall(rubber)
        if not good then disabled=true pcall(leave) once("burnout disabled",e) end
    elseif spinning then pcall(leave) end
    if check then attempt("persistence",persist,p) end
end
if ui and ui.save_get then pcall(ui.save_get,key) end
vise.on_tick(function(dt)
    if not n.available() then return end
    local ok,e=pcall(tick,dt)
    if not ok then reset(nil) pcall(leave) once("tick error",e) end
end)
log("loaded | interlock + wheels | scale "..SCALE.." refresh "..REFRESH.."s")
