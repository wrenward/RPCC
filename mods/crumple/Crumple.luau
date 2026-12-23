-- RPCC. Wheel and engine native research by LoronsoDev (gta6-vise-mods).
-- Restore checks informed by korpsicle (real-garages-vi). See CREDITS.md.
-- Crumple 0.9.5 | VISE 1.0.2.1 | offline test | includes StickyCars
-- Replace earlier Crumple. Do not run a second copy or standalone StickyCars.
-- Assumes deformation scale survives between refreshes. No game data overrides.
-- Story key Crumple06 retains one vehicle's health, dirt and flats, not mesh dents.
-- 1.0 is the assumed stock setting. Smaller values increased crush in 0.7.
-- Same 35+ km/h ceiling as 0.8. Shift only the lighter side earlier.
local SCALE=0.05
local reportAt,pairAt=0,0
local function response(kmh,mass,other)
    local ratio=mass and other and mass/other or 1
    local bias=math.max(0,math.min(1,(1/ratio-1.25)/2.75))
    local low,full=16-10*bias,35-7*bias
    local t=math.max(0,math.min(1,(kmh-low)/(full-low)))
    t=t*t*(3-2*t)
    -- Small mid-curve lift, taper to stock 0.8.2 response at 30 km/h.
    local blend=math.max(0,math.min(1,(30-kmh)/8))
    t=t+0.24*t*(1-t)*blend
    return SCALE^(t/math.max(1,math.min(4,ratio)))
end
local function wheelFactor(mass,other)
    if not mass or not other then return 1 end
    return math.max(0.60,math.min(1.65,(mass/other)^0.34))
end
local function weigh(v)
    local ok,m=pcall(vise.native.call,"ENTITY::_GET_ENTITY_MASS","h->f32",v)
    if ok and type(m)=="number" and m>0 and m<1e9 then return m end
end
local REFRESH=0.50
local BURNOUT=true
local MIN_CLOSE,HOLD=65/3.6,5.0
local time,due,readyAt=0,0,0
local current,link
local pool,armed,scaled={},{},{}
local wheelStates,late={},{}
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
local seen={}
local function log(msg) vise.log("[Crumple 0.9.5] "..msg) end
local function once(tag,msg)
    if not seen[tag] then seen[tag]=true log(tag.." "..tostring(msg)) end
end
local function valid(v)
    return v and n.handle_valid(v) and call("ENTITY::DOES_ENTITY_EXIST","h->b",v)
end
local function apply(v,x)
    call("VEHICLE::_SET_VEHICLE_DEFORMATION_SCALE","h,f32->",v,x)
end
-- Mission-entity alone is too broad (includes the player's regular truck).
local function protected(v)
    local m=call("ENTITY::GET_ENTITY_MODEL","h->u64",v)
    return (m=="0xE2DB600C92AC9F01" or m=="0x53A3F4AE497E0C3B") -- vise-validate: model-hash
        and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",v)
end
local function supercar(v)
    local ok,c=pcall(call,"VEHICLE::GET_VEHICLE_CLASS","h->u32",v)
    return ok and c==7
end
local function collect(set,x,y,z,car,watch)
    call("0xF9ACE1E1A64A83B4","v3,f32,i32,i32->i32",x,y,z,85.0,set,2)
    local size=call("0x539FE756AA0D1C8A","i32->i32",set)
    local cars,near,ordered={},{},{}
    for i=0,math.min(size,160)-1 do
        local item=call("0xF05489EDD8A5D1D3","i32,i32->i32",i,set)
        local v=call("0xE8C8E64C1A873751","i32->h",item)
        if valid(v) and not cars[v] then
            local a,b,c=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",v,true)
            local d=(a-x)^2+(b-y)^2+(c-z)^2
            local row={id=v,d=d,x=a,y=b,z=c}
            cars[v]=row
            if v~=car then ordered[#ordered+1]=row end
        end
    end
    -- Bound the pair check even in packed parking lots.
    table.sort(ordered,function(a,b) return a.d<b.d end)
    for i,row in ipairs(ordered) do
        if i>64 then cars[row.id]=nil
        elseif watch and i<=16 and row.d<=23*23 then near[#near+1]=row end
    end
    return cars,near
end
-- Project the next fraction of a second in the horizontal plane.
-- A nearby parallel lane should not override a potential wall impact.
-- Approximate edge overlap from closest approach for aligned passenger cars.
-- A fast sideways slide is still a hard hit. Never infer a wall normal here.
local function edge(miss2,cross,u,w,a,b)
    if cross>=0.34 or miss2<=1.35^2 then return 0 end
    local lateral=math.max(math.abs(u*a.fy-w*a.fx),math.abs(u*b.fy-w*b.fx))
    local width=math.min(1,(math.sqrt(miss2)-1.35)/0.55)
    local angle=math.min(1,(0.34-cross)/0.20)
    local slide=math.max(0,math.min(1,(10-lateral)/6))
    return width*width*(3-2*width)*angle*slide
end
local function predict(a,b)
    local x,y=b.x-a.x,b.y-a.y
    local d2=x*x+y*y
    if d2<0.25 or d2>24*24 or math.abs(a.z-b.z)>1.8 then return end
    local u,w=a.u-b.u,a.w-b.w
    local dot=x*u+y*w
    if dot<=0 then return end
    local speed2=u*u+w*w
    local d=math.sqrt(d2)
    local close=dot/d
    -- Longer vehicle centers can still be several metres apart at contact.
    local long=math.max(a.state.mass or 0,b.state.mass or 0)>=5500
    local extra=long and 1.65 or 0
    if d>5.8+extra+close*0.25 then return end
    local miss2=d2-dot*dot/speed2
    -- Allow extra width at crossing angles, less for parallel traffic.
    local cross=math.abs(a.fx*b.fy-a.fy*b.fx)
    if miss2>(2.05+1.15*cross)^2 then return end
    local eta=math.max(0,d-4.5-extra)/close
    if eta>0.38 and d>5.5+extra then return end
    local rank=eta+0.012*d+0.006*miss2
    local graze=0
    if not long and a.state.road and b.state.road then
        graze=edge(miss2,cross,u,w,a,b)
    end
    if not a.rank or rank<a.rank then a.rank,a.target,a.close,a.graze=rank,b,close,graze end
    if not b.rank or rank<b.rank then b.rank,b.target,b.close,b.graze=rank,a,close,graze end
end
local function shortID(h)
    local k=7
    for i=1,#h do k=(k*131+h:byte(i))%2147483647 end
    return string.format("%08x",k)
end
-- Extra diagnostics are isolated from the main deformation calculation.
local function readDamage(h)
    local b=call("VEHICLE::GET_VEHICLE_BODY_HEALTH","h->f32",h)
    local ok,d=pcall(call,"VEHICLE::_GET_VEHICLE_PERMANENT_DEFORMATION","h->f32",h)
    return string.format("%.4f/%s",b,ok and type(d)=="number" and string.format("%.4f",d) or "?")
end
local function roll(a)
    local s=a.state
    local velocity=3.6*math.sqrt(a.u*a.u+a.w*a.w+a.h*a.h)
    if velocity>=30 then s.fast=time+1.15 end
    if time<(s.fast or 0) or time<(s.rolling or 0) then
        local _,_,rz=call("ENTITY::_GET_ENTITY_RIGHT_VECTOR","h->v3",a.id)
        local roof=call("ENTITY::IS_ENTITY_UPSIDEDOWN","h->b",a.id)
        s.inverted=roof
        if (roof or math.abs(rz)>0.69) and velocity>=9 then
            if not s.rolling then
                log(string.format("roll t=%.2f id=%s kmh=%.1f body/deform=%s",time,shortID(a.id),velocity,readDamage(a.id)))
            end
            s.rolling=time+0.45
            if roof and not s.roof then
                log("inverted id="..shortID(a.id))
                s.roof=true
            end
        end
    end
    if s.rolling and time>=s.rolling then
        log("roll end id="..shortID(a.id).." body/deform="..readDamage(a.id))
        s.rolling,s.roof=nil,nil
    end
end
-- Preserve a strong edge reading through brief gaps in the projected pair.
-- Only actual same-pair touch can renew it. A different target cancels at once.
local function scrape(a,cars)
    local s=a.state
    local k=a.target and a.target.id
    local raw=a.graze or 0
    local b=cars[s.scrapeID]
    if b then
        local dx,dy=a.x-b.x,a.y-b.y
        local u,w=a.u-b.u,a.w-b.w
        local side=math.max(math.abs(u*a.fy-w*a.fx),math.abs(u*b.fy-w*b.fx))
        if (k and k~=b.id) or dx*dx+dy*dy>49 or math.abs(a.z-b.z)>1.8
            or side>=10 or math.abs(a.fx*b.fy-a.fy*b.fx)>0.5
            or time>s.scrapeUntil or (k and raw<0.2 and a.close>=10) then
            b=nil
        end
    end
    if not b then s.scrapeID,s.peak=nil,nil end
    if k and raw>=0.55 then
        s.scrapeID,s.peak,s.scrapeUntil=k,math.max(raw,s.peak or 0),time+0.32
    elseif b then
        local ok,touch=pcall(call,"ENTITY::IS_ENTITY_TOUCHING_ENTITY","h,h->b",a.id,b.id)
        if ok and touch then s.scrapeUntil=math.max(s.scrapeUntil,time+0.16) end
    end
    if s.scrapeID then
        s.edge,s.edgeID,s.edgeUntil=s.peak,s.scrapeID,0
    elseif k then
        s.edge,s.edgeID,s.edgeUntil=raw,k,time+0.14
    elseif time>=(s.edgeUntil or 0) then
        s.edge,s.edgeID=0,nil
    end
    s.bridged=s.edge>raw
end
local function prepareParts(v,s)
    if not s.wheeled or time<(s.partsDue or 0) then return end
    s.partsDue=time+4
    local function request(fn,sig,arg)
        local ok,e=pcall(call,"VEHICLE::"..fn,sig,v,arg)
        if not ok then once(fn,e) end
    end
    request("_ENABLE_VEHICLE_PART_BREAKING","h,i32->",1)
    request("SET_VEHICLE_CAN_DEFORM_WHEELS","h,b->",true)
    request("SET_VEHICLE_WHEELS_CAN_BREAK","h,b->",true)
    local ok,b=pcall(call,"VEHICLE::_GET_VEHICLE_WHEELS_CAN_BREAK","h->b",v)
    s.breakable=ok and tostring(b) or "unknown"
    once("wheel permission "..s.breakable,"part and wheel flags requested")
end
local function tune(cars,car)
    local list,nextScale={},{}
    for v,a in pairs(cars) do
        local state=scaled[v] or {deadline=0,mass=weigh(v),super=supercar(v)}
        if state.road==nil then
            local ok,count=pcall(call,"VEHICLE::_GET_VEHICLE_WHEEL_COUNT","h->i32",v)
            state.wheeled=ok and type(count)=="number" and count>=4
            state.road=ok and count==4 and state.mass~=nil and state.mass>=650 and state.mass<=3000
        end
        a.u,a.w,a.h=call("0x95BE623A0D24F67E","h,b->v3",v,false)
        a.fx,a.fy=call("0xA44F6468DBED263F","h->v3",v)
        a.state=state
        list[#list+1]=a
        nextScale[v]=state
        if v==car and (not scaled[v] or not state.player) then
            log("player super="..tostring(state.super).." mass="..tostring(state.mass).." wheels="..tostring(call("VEHICLE::_GET_VEHICLE_WHEEL_COUNT","h->i32",v)))
        end
        state.player=v==car
        if not state.mass then once("mass unavailable","neutral weight bias") end
    end
    for i=1,#list-1 do
        for j=i+1,#list do predict(list[i],list[j]) end
    end
    for _,a in ipairs(list) do
        local s=a.state
        local other=a.target and a.target.state.mass
        local speed=3.6*(a.close or math.sqrt(a.u*a.u+a.w*a.w))
        local scale=response(speed,s.mass,other)
        local pair=a.target and speed>=12
        if pair then
            if a.id~=car and a.target.id~=car and a.target.target==a then
                s.npcAt,s.npcOther,s.npcSpeed=time,a.target.id,speed
            end
            if not s.hold or time>=s.hold or s.heldOther~=a.target.id then
                s.heldScale=scale
            else s.heldScale=math.min(s.heldScale,scale) end
            s.hold,s.heldOther=time+0.28,a.target.id
        end
        if time<(s.hold or 0) and (not a.target or a.target.id==s.heldOther) then
            scale=s.heldScale
        end
        -- Hold the final moving request through a wall hit or an unpredicted
        -- reversal. Only actual contact may extend it, never ordinary braking.
        local prev=s.prev
        if not pair and prev and prev.scale and prev.scale<1 and time-prev.t<=0.18
            and (prev.x-a.u)^2+(prev.y-a.w)^2+(prev.z-a.h)^2>=64 then
            local ok,hit=pcall(call,"ENTITY::HAS_ENTITY_COLLIDED_WITH_ANYTHING","h->b",a.id)
            if ok and hit then s.wallUntil,s.wallScale=time+0.18,prev.scale end
        end
        if not pair and time<(s.wallUntil or 0) then scale=math.min(scale,s.wallScale) end
        scrape(a,cars)
        if s.edge>0 then
            scale=math.max(scale,0.85*s.edge)
        end
        local okRoll,why=pcall(roll,a)
        if not okRoll then once("roll read",why) end
        if s.rolling and time<s.rolling then scale=math.min(scale,s.inverted and 0.032 or 0.038) end
        -- Limit extreme crush for class 7, including rollovers and NPC refreshes.
        if s.super then scale=math.max(scale,0.12) end
        s.request=scale
        -- Remember likely counterparts briefly through the velocity reversal.
        if a.target and speed>=6 and (a.id==car or a.target.id==car) then
            s.partner,s.approach,s.at=a.target.id,speed,time
        end
        if scale<1 then prepareParts(a.id,s) end
        if pair or s.rolling or not s.value or math.abs(s.value-scale)>0.005 or (scale<1 and time>=s.deadline)
            or (scale==1 and s.value~=1) then
            if scale<1 and time>=(s.enableAt or 0) then
                s.enableAt=time+1
                for _,fn in ipairs({"VEHICLE::_SET_VEHICLE_DAMAGE_ENABLED","VEHICLE::SET_VEHICLE_CAN_BE_VISIBLY_DAMAGED"}) do
                    local good,e=pcall(call,fn,"h,b->",a.id,true)
                    if not good then once(fn,e) end
                end
            end
            local ok,err=pcall(apply,a.id,scale)
            if ok then s.value,s.deadline=scale,time+REFRESH
            else once("scale failed",err) end
        end
        if a.id==car and ((a.target and time>=pairAt) or (not a.target and speed>5 and time>=reportAt)) then
            if a.target then pairAt=time+0.35 else reportAt=time+2 end
            log(string.format("%s %.1f km/h mass=%s other=%s scale=%.3f",
                a.target and "closing" or "solo",speed,tostring(s.mass),tostring(other),scale))
            if a.target then
                local b=a.target
                local bs=3.6*(b.close or math.sqrt(b.u*b.u+b.w*b.w))
                log(string.format("t=%.2f candidate=%s reciprocal=%s otherBase=%.3f edge=%.2f",
                    time,shortID(b.id),tostring(b.target==a),response(bs,other,b.target and b.target.state.mass),s.edge))
            end
        end
    end
    for v,s in pairs(scaled) do
        if not cars[v] and s.value and s.value~=1 and valid(v) then pcall(apply,v,1.0) end
    end
    scaled=nextScale
end
local function survey(p,car,watch)
    local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",car or p,true)
    local set=call("0xCCDFF9A55E50E9F7","b->i32",true)
    if not set or set<0 then error("invalid vehicle itemset") end
    local ok,cars,near=pcall(collect,set,x,y,z,car,watch)
    call("0xEFAB646D8ED43960","i32->",set)
    if not ok then error(cars) end
    if car then cars[car]={id=car,x=x,y=y,z=z} end
    -- Let short collision windows finish when traffic crosses the scan boundary.
    local retained=0
    for h,s in pairs(scaled) do
        if retained<12 and not cars[h] and s.event and time-s.event.start<1 and valid(h) then
            local a,b,c=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
            cars[h]={id=h,x=a,y=b,z=c}
            retained=retained+1
        end
    end
    tune(cars,car)
    pool={}
    if watch then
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
-- Add only measured missing damage. Do not use the direct engine health setter.
local emptySource=string.rep("\0",16)
local engineDisabled=false
local function damageEngine(v,before,amount)
    if engineDisabled or not unit(before) or amount<=0 or amount>=before then return false end
    local ok,e=pcall(call,"VEHICLE::_SET_VEHICLE_PART_GROUP_DAMAGE","h,u32,f32,b,b,h,i32->",
        v,0xC647B0E0,amount,true,true,emptySource,0)
    if not ok then engineDisabled=true once("engine writes disabled",e) end
    return ok
end
local function wear(v,s)
    if engineDisabled or not s.wheeled or time<(s.wearAt or 0) then return end
    local dt=math.min(0.75,time-(s.lastWear or time))
    s.lastWear,s.wearAt=time,time+0.5
    local e=engine(v)
    if not unit(e) then return end
    if s.sent then
        local pending=s.sent
        s.sent=nil
        if e>=pending.before-0.0001 then
            s.wearStopped=true
            once("wear stopped","no confirmed change or repair")
        end
        if e<pending.before-pending.amount-0.03 then
            s.wearStopped=true
            once("wear stopped","larger loss than requested or second impact")
        end
    end
    if e>=0.70 then s.owed,s.wearStopped=0,false return end
    if e<=0.03 or s.wearStopped then return end
    if not call("VEHICLE::GET_IS_VEHICLE_ENGINE_RUNNING","h->b",v) then return end
    local speed=call("ENTITY::GET_ENTITY_SPEED","h->f32",v)
    s.owed=(s.owed or 0)+dt*(0.0003+0.0015*math.min(2,speed/27.78))
    if s.owed>=0.005 then
        local amount=math.min(s.owed,e-0.03)
        s.owed=0
        if damageEngine(v,e,amount) then
            s.sent={before=e,amount=amount}
            if not s.wearLogged then
                s.wearLogged=true
                log(string.format("wear id=%s engine=%.4f delta=%.4f",shortID(v),e,amount))
            end
        end
    end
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
    local e=engine(v)
    if unit(e) and e>s.e+0.001 then
        local sent=damageEngine(v,e,e-s.e)
        log(string.format("engine restore before=%.4f goal=%.4f sent=%s",e,s.e,tostring(sent)))
    end
    if dirt(v)<s.d-0.0001 then call("VEHICLE::SET_VEHICLE_DIRT_LEVEL","h,f32->",v,s.d) end
    for i=1,4 do
        if s.mask:sub(i,i)=="1" and not flat(v,i) then burst(v,i) end
    end
end

local ui=vise.gameui
local verifyRestore
local gen,record,payload,candidate,pending
local ready,checkAt,writeAt,settle=false,0,0,0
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
        wheelStates,scaled,late={},{},{}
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
    if protected(v) then candidate=nil return end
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
        if record and math.abs(engine(v)-record.e)>0.025 then
            log("restore engine differs from record, no second write")
        end
        log("restore readback "..tostring(snapshot(v,m)))
        verifyRestore=nil
    end
    capture(v,m)
end

local function impact(v,st,isPlayer)
    local verify=st.verify
    if verify and time>=verify.at then
        log("check "..st.id.." "..labels[verify.i].." burst="..tostring(flat(v,verify.i)))
        st.verify=nil
    end
    if time<st.lock then return end
    local samples=st.samples
    local x,y=call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",v,-1)
    local fx,fy=call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",v)
    local b=body(v)
    while samples[1] and time-samples[1].t>0.15 do table.remove(samples,1) end
    local a=samples[1]
    samples[#samples+1]={t=time,x=x,y=y,fx=fx,fy=fy,b=b}
    if not a then return end
    if isPlayer and a.b-b>=0.002 and time>=(st.diagAt or 0) then
        local d=scaled[v]
        local dv=math.sqrt((a.x-x)^2+(a.y-y)^2)
        log(string.format("impact t=%.2f speed=%.1f dv=%.2f dt=%.3f loss=%.4f edge=%.2f scale=%.3f candidate=%s bridge=%s",
            time,3.6*math.sqrt(a.x*a.x+a.y*a.y),dv,time-a.t,a.b-b,
            d and d.edge or 0,d and d.value or -1,d and d.edgeID and shortID(d.edgeID) or "-",tostring(d and d.bridged or false)))
        st.diagAt=time+0.18
    end
    if a.b-b<minLoss*0.60 then return end
    local factor=1
    local paired=st.untilTime and time<=st.untilTime
    if paired then factor=wheelFactor(st.mass,st.other) end
    if st.super then factor=factor*1.25 end
    if a.b-b<minLoss*factor then return end
    -- Incoming impulse in pre-collision frame. Right vector = (fy,-fx).
    local dx,dy=a.x-x,a.y-y
    local front=dx*a.fx+dy*a.fy
    local right=dx*a.fy-dy*a.fx
    local dv=math.sqrt(front*front+right*right)
    if dv<minImpulse*factor then return end
    if not call("ENTITY::HAS_ENTITY_COLLIDED_WITH_ANYTHING","h->b",v) then return end
    local yaw=a.fx*fy-a.fy*fx
    -- Braking contributes to longitudinal delta-v. Require a stronger
    -- hit when yaw alone would choose the corner. Keep the mass gate too.
    -- Hold off overlapping samples of this same hit, not a later hard hit.
    if dv<9.0 then
        if time<(st.axialUntil or -1) then return end
        if math.abs(right)<dv*0.12 then
            st.axialUntil=time+0.18
            if isPlayer then
                log(string.format("tire spared t=%.2f axial dv=%.2f right=%.2f",time,dv,right))
            end
            return
        end
    end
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
    st.samples,st.lock={},time+0.7
    -- Do not guess middle or rear axle mappings on trucks.
    if st.count>4 and i>2 then
        once("multi-axle rear skipped","unverified tyre slots")
        return
    end
    log(string.format("wheel t=%.2f id=%s player=%s mass=%s other=%s threshold=%.2f",
        time,st.id,tostring(isPlayer),tostring(st.mass),tostring(paired and st.other or nil),factor))
    log(string.format("hit %s slot=%d dv=%.2f forward=%.2f right=%.2f yaw=%.3f loss=%.4f",
        labels[i],wheels[i],dv,front,right,yaw,a.b-b))
    -- Keep the stock wheel state visible for this test. Persistence can still restore a saved flat.
    log("native wheel candidate "..st.id.." "..labels[i].." flat="..tostring(flat(v,i)))
    st.verify={at=time+0.22,i=i}
end
local function sampleLate()
    for i=#late,1,-1 do
        local item=late[i]
        if time>=item.at then
            table.remove(late,i)
            local h,k=item.h,item.k
            if time-item.at<0.3 and valid(h) and valid(k) then
                log(string.format("traffic late t=%.2f %s %s body/deform=%s %s",
                    time,shortID(h),shortID(k),readDamage(h),readDamage(k)))
            end
        end
    end
end
local function refreshPair(h,k,s,b)
    if s.heldOther~=k or b.heldOther~=h or time>=s.hold or time>=b.hold then return end
    if s.request~=(s.super and math.max(0.12,s.heldScale) or s.heldScale) or b.request~=(b.super and math.max(0.12,b.heldScale) or b.heldScale) then return end
    apply(h,s.request)
    apply(k,b.request)
end
local nextWatch=0
local function watchWheels(car)
    local mine=scaled[car]
    local function add(h,s)
        local r=wheelStates[h]
        if not r then
            r={id=shortID(h),count=call("VEHICLE::_GET_VEHICLE_WHEEL_COUNT","h->i32",h),
                lock=0,samples={}}
            wheelStates[h]=r
        end
        r.mass=s and s.mass
        r.super=s and s.super
        return r
    end
    local me=car and add(car,mine)
    if mine and mine.at and time-mine.at<=0.18 then
        local h=mine.partner
        local other=scaled[h]
        if other and other.partner==car and other.at==mine.at and valid(h) then
            local them=add(h,other)
            me.needsTouch,them.needsTouch=false,false
            me.other,them.other=other.mass,mine.mass
            me.untilTime,them.untilTime=mine.at+0.22,mine.at+0.22
        end
    end
    if time>=nextWatch then
        nextWatch=time+0.08
        for h,s in pairs(scaled) do
            if h~=car and (s.event or (s.value and s.value<1)) and valid(h) then
                add(h,s).active=time+0.25
            end
        end
    end
    -- Sample all mutually predicted traffic pairs.
    local selected={}
    for h,s in pairs(scaled) do
        local k=s.npcOther
        local b=k and scaled[k]
        if h~=car and k~=car and b and h<k and b.npcOther==h and s.npcAt==b.npcAt
            and time-s.npcAt<=0.22 and time-(s.at or -5)>0.22 and time-(b.at or -5)>0.22 then
            selected[#selected+1]={h=h,k=k,s=s,b=b}
        end
    end
    table.sort(selected,function(a,b)return a.s.npcSpeed>b.s.npcSpeed end)
    for i=1,#selected do
        local q=selected[i]
        local h,k,s,b=q.h,q.k,q.s,q.b
        if valid(h) and valid(k) then
            -- Reassert only the last accepted settings between survey ticks.
            local ok,why=pcall(refreshPair,h,k,s,b)
            if not ok then once("traffic refresh",why) end
            local u,w=add(h,s),add(k,b)
            u.other,w.other=b.mass,s.mass
            u.untilTime,w.untilTime=s.npcAt+0.22,s.npcAt+0.22
            if not u.test or u.test.k~=k or time-u.test.last>0.24 then
                u.test={k=k,pre=readDamage(h).." "..readDamage(k),peak=s.npcSpeed}
            end
            local test=u.test
            test.last=time
            test.peak=math.max(test.peak,s.npcSpeed)
            if not test.hit and call("ENTITY::IS_ENTITY_TOUCHING_ENTITY","h,h->b",h,k) then
                test.hit=time
                if #late<16 then late[#late+1]={h=h,k=k,at=time+0.8} end
                u.after={k=k,at=time+0.25}
                log(string.format("traffic contact t=%.2f %s %s close=%.1f scales=%.3f,%.3f pre body/deform=%s",time,u.id,w.id,test.peak,s.request,b.request,test.pre))
            end
            if test.hit then u.touch,w.touch=test.hit+0.22,test.hit+0.22 end
            u.needsTouch,w.needsTouch=true,true
        end
    end
    for h,r in pairs(wheelStates) do
        if r.after and time>=r.after.at then
            local k=r.after.k
            if valid(h) and valid(k) then
                log("traffic after "..r.id.." "..shortID(k).." body/deform="..readDamage(h).." "..readDamage(k))
            end
            r.after=nil
        end
        if h~=car and (time>math.max((r.untilTime or 0)+0.32,r.active or 0) or not valid(h)) then
            wheelStates[h]=nil
        elseif r.count==4 or r.count==6 or r.count==8 or r.count==10 then
            if h==car or r.untilTime and time<=r.untilTime or time>=(r.sampleAt or 0) then
                r.sampleAt=time+0.045
                impact(h,r,h==car)
            end
        end
    end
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
        local s=scaled[v]
        if s and s.edgeID==id and s.edge>=0.55 then
            armed[id]=nil
            b=nil
        end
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
    local down=vise.input.is_down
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
-- Deformation is a whole-vehicle reading. Never infer cabin crush from HP alone.
local empty=string.rep("\0",16)
local function hp(p) return call("ENTITY::GET_ENTITY_HEALTH","h->i32",p) end
local function occupants(v,player,car)
    local seats={}
    local function add(p)
        if valid(p) and not seats[p] then
            seats[p]={model=model(p),player=p==player}
        end
    end
    if car==v then add(player) end
    local count=math.min(63,math.max(0,call("0xEA19D1F9563AA0E3","h->i32",v)))
    for i=-1,count-1 do add(call("0x8F49AC9944BF22DD","h,i32->h",v,i)) end
    return seats
end
local function crush(p,who,v)
    if not valid(p) or model(p)~=who.model or call("ENTITY::IS_ENTITY_DEAD","h,b->b",p,false) then return end
    local player=p==call("PLAYER::PLAYER_PED_ID","->h")
    if player~=who.player or call("0xE5D157829F6B52FE","h,b->h",p,false)~=v then return end
    local before=hp(p)
    local target=0
    if player then
        local maximum=call("PED::GET_PED_MAX_HEALTH","h->i32",p)
        if maximum<=0 then return end
        target=math.max(1,math.floor(maximum*0.01+0.5))
    end
    if before<=target then return end
    call("0x742054EA53D89812","h,i32,h,b,b->",p,target,empty,false,false)
    log(string.format("crush player=%s hp=%d requested=%d actual=%d",tostring(player),before,target,hp(p)))
end
local function massive(r)
    -- Same short window for both measurements. Old dents never qualify.
    return r.impactDV>=28 and r.impactGain>=0.25
end
local function resolve(v,r)
    local severe=massive(r)
    log("contact "..shortID(v).." preRequest="..tostring(r.scale).." wheelsCanBreak="..tostring(r.permission))
    local before=body(v)
    -- Delta-v already reflects mass. Fill only the missing portion of a hard hit.
    local floorLoss=math.min(0.55,math.max(0,r.dv-8)*0.023)*(1-0.85*r.edge)
    local target=math.max(0,r.base-floorLoss)
    if before>target+0.001 and before<=r.base+0.001 and floorLoss>0 then
        local ok,e=pcall(call,"VEHICLE::SET_VEHICLE_BODY_HEALTH","h,f32->",v,target)
        if not ok then once("body correction",e) end
    end
    log(string.format("collision t=%.2f id=%s player=%s dv=%.2f deform=%.4f gain=%.4f body=%.4f>%.4f>%.4f severe=%s",
        time,shortID(v),tostring(r.player),r.dv,r.peak,r.gain,r.base,before,body(v),tostring(severe)))
    if r.player then
        log(string.format("crush gate dv=%.2f fresh=%.4f eligible=%s",r.impactDV,r.impactGain,tostring(severe)))
    end
    if severe then
        for p,who in pairs(r.seats) do attempt("occupant",crush,p,who,v) end
    end
end
local function observe(v,s,p,car)
    if not valid(v) then return end
    local x,y,z=call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",v,-1)
    local b=body(v)
    local d=call("VEHICLE::_GET_VEHICLE_PERMANENT_DEFORMATION","h->f32",v)
    local hit=call("ENTITY::HAS_ENTITY_COLLIDED_WITH_ANYTHING","h->b",v)
    local last=s.prev
    s.prev={t=time,x=x,y=y,z=z,b=b,d=d,hit=hit,edge=s.edge or 0,scale=s.value}
    if not last or time-last.t>0.25 or b>last.b+0.035 or d<last.d-0.04 then s.event=nil return end
    local r=s.event
    if not r and (hit or last.hit) then
        local dv=math.sqrt((x-last.x)^2+(y-last.y)^2+(z-last.z)^2)
        if dv>=8 or d-last.d>=0.008 or b<last.b-0.01 then
            r={start=time,base=last.b,scale=last.scale,permission=s.breakable,initial=last.d,peak=d,dv=dv,edge=last.edge,player=v==car,
                origin=last,impactDV=dv,impactGain=math.max(0,d-last.d),seats=occupants(v,p,car)}
            s.event=r
        end
    end
    if not r then return end
    r.peak=math.max(r.peak,d)
    r.gain=r.peak-r.initial
    if hit or last.hit then
        r.dv=math.max(r.dv,math.sqrt((x-last.x)^2+(y-last.y)^2+(z-last.z)^2))
    end
    local a=r.origin
    if time-a.t<=0.31 then
        r.impactGain=math.max(r.impactGain,d-a.d)
        if hit or last.hit then
            r.impactDV=math.max(r.impactDV,math.sqrt((x-a.x)^2+(y-a.y)^2+(z-a.z)^2))
        end
    end
    -- Allow stock fatalities and Hemorrhage Player to settle first.
    if time-r.start>=0.65 then
        s.event=nil
        resolve(v,r)
        s.prev.b=body(v)
    end
end

local function tick(dt)
    time=time+dt
    local check=time>=checkAt
    local p=call("PLAYER::PLAYER_PED_ID","->h")
    if not valid(p) or dt>0.3 then
        reset(nil)
        wheelStates={}
        for _,s in pairs(scaled) do s.prev,s.event=nil,nil end
        leave()
        return
    end
    local car=call("0xE5D157829F6B52FE","h,b->h",p,false)
    if not valid(car) then car=nil end
    local saveOK=false
    if check then
        checkAt=time+0.1
        if ui and ui.mission_flag then
            local ok,m=pcall(ui.mission_flag)
            saveOK=ok and (m==false or m==0)
        else saveOK=true end
        if saveOK then attempt("poll",poll) else candidate,verifyRestore=nil,nil end
    end
    local v=car
    if v and call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",v)~=p then v=nil end
    if current~=v then wheelStates={} reset(v) leave() end
    local watch=v and not link
    if time>=due then
        due=time+(car and 0.085 or 0.11)
        attempt("survey",survey,p,car,watch)
        for h,s in pairs(scaled) do
            attempt("observe",observe,h,s,p,car)
            attempt("wear",wear,h,s)
        end
    end
    if #late>0 then attempt("traffic late",sampleLate) end
    attempt("wheel",watchWheels,v)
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
    if saveOK then attempt("persistence",persist,p) end
end
if ui and ui.save_get then pcall(ui.save_get,key) end
vise.on_tick(function(dt)
    if not n.available() then return end
    local ok,e=pcall(tick,dt)
    if not ok then reset(nil) pcall(leave) once("tick error",e) end
end)
log("loaded | native wheels | mission damage ON | occupant crush ON | full scale "..SCALE.." refresh "..REFRESH.."s")
