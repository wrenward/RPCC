-- RPCC. Patrol visibility research by keiranross/SorryOfficer. See CREDITS.md.
-- Police-witnessed enforcement for local player drivers. Road speeds in km/h.

local n=vise.native
local call=n.call
local now,due,retry,previous=0,0,0,0
local warned=false
local function valid(v)
    return v and n.handle_valid(v) and call("ENTITY::DOES_ENTITY_EXIST","h->b",v)
end
local function penalty(speed,limit)
    if speed>160 then return 2 end
    if speed>limit then return 1 end
    return 0
end
local RANGE=100
local reportAt=0
-- One extra world trace for a credible observer. An incomplete trace never grants stars.
local function geometry(h,a,b,c,x,y,z)
    if not buffer then return nil end
    local ray=call("SHAPETEST::START_EXPENSIVE_SYNCHRONOUS_SHAPE_TEST_LOS_PROBE",
        "v3,v3,i32,h,i32->i32",a,b,c+1.25,x,y,z+0.65,1,h,7)
    if not ray or ray<=0 then return nil end
    local flag=buffer.create(16)
    local status=call("SHAPETEST::GET_SHAPE_TEST_RESULT","i32,buf,buf,buf,buf,b->i32",
        ray,flag,buffer.create(16),buffer.create(16),buffer.create(16),false)
    if status~=2 then return nil end
    return buffer.readu32(flag,0)==0
end
local function visible(h,target)
    local clear=call("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",h,target,false,false)==true
    local sees=call("PED::_CAN_PED_SEE_TARGET_ENTITY","h,h->b",h,target)==true
    return clear and sees, tostring(clear).."/"..tostring(sees)
end
local diagnosisAt=0
local function confirm(h,v,p,a,b,c,x,y,z)
    local face=call("PED::IS_PED_FACING_PED","h,h,f32->b",h,p,90.0)==true
    local car,cs=visible(h,v)
    local driver,ds=visible(h,p)
    local height=math.abs(c-z)
    local world
    if face and height<=5 and (car or driver or now>=diagnosisAt) then
        local ok,res=pcall(geometry,h,a,b,c,x,y,z)
        if ok then world=res end
    end
    if now>=diagnosisAt then
        diagnosisAt=now+2
        vise.log(string.format("[Speeding] face=%s dz=%.1f LOS/perception car=%s driver=%s worldClear=%s",
            tostring(face),height,cs,ds,tostring(world)))
    end
    if face and height<=5 and world==true then
        if car then return "vehicle" end
        if driver then return "driver" end
    end
end
local function scan(set,p,v,x,y,z)
    call("0xF9ACE1E1A64A83B4","v3,f32,i32,i32->i32",x,y,z,RANGE,set,1)
    local count=call("0x539FE756AA0D1C8A","i32->i32",set)
    local cops=0
    for i=0,count-1 do
        local item=call("0xF05489EDD8A5D1D3","i32,i32->i32",i,set)
        local h=call("0xBF98232BC004EAAC","i32->h",item)
        if h~=p and valid(h) and call("PED::_IS_PED_A_COP","h->b",h)==true
            and call("ENTITY::IS_ENTITY_DEAD","h,b->b",h,false)==false
            and call("0xE5D157829F6B52FE","h,b->h",h,false)~=v then
            local a,b,c=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
            local dist=math.sqrt((x-a)^2+(y-b)^2+(z-c)^2)
            if dist<=RANGE then
                cops=cops+1
                local target=confirm(h,v,p,a,b,c,x,y,z)
                if target then return dist,target end
            end
        end
    end
    if cops>0 and now>=reportAt then
        reportAt=now+5
        vise.log("[Speeding] nearby officers="..cops.." no confirmed sight")
    end
end
local function witness(p,v)
    local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",v,true)
    local set=call("0xCCDFF9A55E50E9F7","b->i32",true)
    if not set or set<0 then error("no witness itemset") end
    local ok,d,target=pcall(scan,set,p,v,x,y,z)
    call("0xEFAB646D8ED43960","i32->",set)
    if not ok then error(d) end
    return d,target
end
local function step()
    local p=call("PLAYER::PLAYER_PED_ID","->h")
    if not valid(p) or call("ENTITY::IS_ENTITY_DEAD","h,b->b",p,false) then return end
    local v=call("0xE5D157829F6B52FE","h,b->h",p,false)
    if not valid(v) or call("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",v)~=p then return end
    if call("VEHICLE::_GET_VEHICLE_WHEEL_COUNT","h->i32",v)<2 then return end
    local x,y=call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",v,-1)
    local speed=3.6*math.sqrt(x*x+y*y)
    local ok,mps=pcall(call,"0x0E2EAF351DD42328","h,b->f32",v,false)
    local road=ok and type(mps)=="number" and mps>=2 and mps<=60
    local limit=road and mps*3.6 or math.huge
    local level=penalty(speed,limit)
    if level==0 or (level<=previous and now<retry) then return end
    local before=call("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",p)
    if before<0 or before>=level then return end
    local distance,target=witness(p,v)
    if not distance then return end
    previous,retry=level,now+2
    call("PLAYER::SET_PLAYER_WANTED_LEVEL","h,i32->",p,level)
    vise.log(string.format("[Speeding] officer=%.1fm saw=%s kmh=%.2f limit=%.2f road=%s wanted=%d request=%d readback=%d",
        distance,target,speed,limit,tostring(road),before,level,call("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",p)))
end
vise.on_tick(function(dt)
    now=now+dt
    if now<due or not n.available() then return end
    due=now+0.2
    local ok,e=pcall(step)
    if not ok and not warned then warned=true vise.log("[Speeding] error "..tostring(e)) end
end)
vise.log("[Speeding] 0.3 loaded | police sight and geometry required")
