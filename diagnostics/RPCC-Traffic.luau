-- RPCC field diagnostics 0.1 | VISE 1.0.2.1 | offline free roam
-- Temporary query sets only. Never hold mission ownership or change game state.
local PEOPLE=false
local tag=PEOPLE and "[RPCC People]" or "[RPCC Traffic]"
local n=vise.native
local call=n.call
local fmt=string.format
local t,nextScan,nextBeat,nextStep=0,PEOPLE and 0.1 or 0.9,0,0
local tracks,warnings={},{}
local player,px,py,pz,stars,lastCount,eligible
local slot,epoch,errors=0,0,0
local function log(s) vise.log(fmt("%s %.2f %s",tag,t,s)) end
local function valid(h)
    return h and n.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST","h->b",h)
end
local function xyz(h) return call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true) end
local function model(h) return call("ENTITY::GET_ENTITY_MODEL","h->u64",h) end
local function dist(x,y,z) return math.sqrt((x-px)^2+(y-py)^2+(z-pz)^2) end
-- Same temporary ID across the two scripts. Not a permanent character identifier.
local function id(h)
    if not h or not n.handle_valid(h) then return "-" end
    local k=7
    for i=1,#h do k=(k*131+h:byte(i))%2147483647 end
    return fmt("%08x",k)
end
local function opt(name,sig,...)
    if warnings[name] then return nil end
    local ok,r=pcall(call,name,sig,...)
    if ok then return r end
    warnings[name]=true
    log("disabled "..name.." "..tostring(r))
end
local function bit(v)
    if v==nil then return "?" end
    return v and "1" or "0"
end
local function num(v) return type(v)=="number" and fmt("%.4f",v) or "?" end
local function collect(set)
    call("0xF9ACE1E1A64A83B4","v3,f32,i32,i32->i32",px,py,pz,85.0,set,PEOPLE and 1 or 2)
    local size=call("0x539FE756AA0D1C8A","i32->i32",set)
    local list,seen={},{}
    for i=0,math.min(size,64)-1 do
        local item=call("0xF05489EDD8A5D1D3","i32,i32->i32",i,set)
        local h
        if PEOPLE then h=call("0xBF98232BC004EAAC","i32->h",item)
        else h=call("0xE8C8E64C1A873751","i32->h",item) end
        if h~=player and not seen[h] and valid(h) and (not PEOPLE or call("PED::IS_PED_HUMAN","h->b",h)) then
            seen[h]=true
            local x,y,z=xyz(h)
            local d=dist(x,y,z)
            local bias=0
            if PEOPLE then
                if opt("PED::_IS_PED_A_COP","h->b",h) or opt("ENTITY::IS_ENTITY_DEAD","h,b->b",h,false) then bias=45 end
            elseif opt("VEHICLE::IS_VEHICLE_SIREN_ON","h->b",h) then bias=65 end
            list[#list+1]={h=h,d=d,rank=d-bias-(tracks[h] and 5 or 0)}
        end
    end
    table.sort(list,function(a,b)return a.rank<b.rank end)
    return list,size
end
local function finish(h,r,why)
    if r.last then
        log(fmt("end id=%s why=%s age=%.1f lastD=%.1f maxD=%.1f off=%.1f offMove=%.1f",r.id,why,t-r.start,r.d,r.max,r.off,r.travel))
    end
    tracks[h]=nil
end
local function scan()
    local set=call("0xCCDFF9A55E50E9F7","b->i32",true)
    if not set or set<0 then error("itemset unavailable") end
    local ok,list,size=pcall(collect,set)
    call("0xEFAB646D8ED43960","i32->",set)
    if not ok then error(list) end
    lastCount,eligible=size,#list
    epoch=epoch+1
    for i=1,math.min(16,#list) do
        local h=list[i].h
        local r=tracks[h]
        if not r then
            slot=(slot+1)%4
            r={id=id(h),start=t,off=0,travel=0,max=0,slot=slot}
            tracks[h]=r
        end
        r.epoch,r.selected=epoch,t
    end
    local tail={}
    for h,r in pairs(tracks) do
        if r.epoch~=epoch then
            if t-r.selected>60 then finish(h,r,"timeout")
            else tail[#tail+1]=r end
        end
    end
    table.sort(tail,function(a,b)return a.start<b.start end)
    for h,r in pairs(tracks) do
        if r.epoch~=epoch and #tail>8 then
            local keep=false
            for i=1,8 do if r==tail[i] then keep=true end end
            if not keep then finish(h,r,"budget") end
        end
    end
end
local function read(h,r)
    if not valid(h) then finish(h,r,"invalid") return end
    local m=model(h)
    if r.model and r.model~=m then finish(h,r,"model_change") return end
    local x,y,z=xyz(h)
    local d=dist(x,y,z)
    if d>400 then finish(h,r,"range") return end
    local on=opt("ENTITY::IS_ENTITY_ON_SCREEN","h->b",h)
    local elapsed=r.last and t-r.last or 0
    if on==false and r.on==false and elapsed<1.6 then
        r.off=r.off+elapsed
        r.travel=r.travel+math.sqrt((x-r.x)^2+(y-r.y)^2+(z-r.z)^2)
    end
    local flags,detail
    if PEOPLE then
        local group=opt("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->i32",h)
        local veh=opt("0xE5D157829F6B52FE","h,b->h",h,false)
        flags=fmt("hp=%s group=%s car=%s flags=%s%s%s%s%s%s%s",
            tostring(opt("ENTITY::GET_ENTITY_HEALTH","h->i32",h)),tostring(group),id(veh),
            bit(opt("PED::_IS_PED_A_COP","h->b",h)),bit(opt("ENTITY::IS_ENTITY_DEAD","h,b->b",h,false)),
            bit(opt("PED::IS_PED_FLEEING","h->b",h)),bit(opt("PED::IS_PED_SHOOTING","h->b",h)),
            bit(opt("PED::IS_PED_RAGDOLL","h->b",h)),bit(opt("PED::IS_PED_USING_ANY_SCENARIO","h,b->b",h,false)),
            bit(opt("PED::IS_PED_IN_COMBAT","h,h->b",h,player)))
        detail=""
    else
        local b=opt("VEHICLE::GET_VEHICLE_BODY_HEALTH","h->f32",h)
        local e=opt("VEHICLE::GET_VEHICLE_ENGINE_HEALTH","h->f32",h)
        flags="driver="..id(opt("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",h)).." siren="..bit(opt("VEHICLE::IS_VEHICLE_SIREN_ON","h->b",h))
        detail=" body="..num(b).." engine="..num(e)
        if b and r.body and math.abs(b-r.body)>=0.008 then r.force=true end
        if not r.body or r.force then r.body=b end
        if not r.model then
            detail=detail.." mass="..num(opt("ENTITY::_GET_ENTITY_MASS","h->f32",h)).." class="..tostring(opt("VEHICLE::GET_VEHICLE_CLASS","h->u32",h))
        end
    end
    if not r.last or r.tail~=(r.epoch~=epoch) or flags~=r.flags or r.force or t-r.sent>=6 or (on~=r.sentOn and t-r.sent>=1.25) then
        local intro=""
        if not r.last then intro=" model="..tostring(m).." mission="..bit(opt("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)) end
        log(fmt("%s id=%s%s xyz=%.1f,%.1f,%.1f d=%.1f on=%s tail=%s off=%.1f offMove=%.1f %s%s",
            r.last and "obs" or "new",r.id,intro,x,y,z,d,bit(on),bit(r.epoch~=epoch),r.off,r.travel,flags,detail))
        r.sent,r.sentOn,r.flags,r.force,r.tail=t,on,flags,false,r.epoch~=epoch
    end
    r.last,r.model,r.x,r.y,r.z,r.d,r.on=t,m,x,y,z,d,on
    r.max=math.max(r.max,d)
end
local phase=0
local function step()
    local p=call("PLAYER::PLAYER_PED_ID","->h")
    if not valid(p) then p=nil end
    if p~=player then
        tracks,player,stars={},p,nil
        log("reset player_change")
    end
    if not p then return end
    px,py,pz=xyz(p)
    if t>=nextScan then nextScan=t+2 scan() end
    phase=(phase+1)%4
    local active=0
    for h,r in pairs(tracks) do
        active=active+1
        if r.slot==phase then read(h,r) end
    end
    if PEOPLE then
        local w=opt("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",p)
        if w~=stars then log("wanted="..tostring(w)) stars=w end
    end
    if lastCount and t>=nextBeat then
        nextBeat=t+5
        log(fmt("area xyz=%.1f,%.1f,%.1f clock=%s:%s found=%s eligible=%s tracked=%d",px,py,pz,
            tostring(opt("CLOCK::GET_CLOCK_HOURS","->i32")),tostring(opt("CLOCK::GET_CLOCK_MINUTES","->i32")),
            tostring(lastCount),tostring(eligible),active))
    end
end
vise.on_tick(function(dt)
    if errors>=3 or not n.available() then return end
    t=t+dt
    if dt>1 then tracks={} log("reset tick_gap") end
    if t<nextStep then return end
    nextStep=t+0.16
    local ok,e=pcall(step)
    if not ok then errors=errors+1 nextStep=t+3 log("fault "..errors.."/3 "..tostring(e)) end
end)
log("0.1 ready | radius=85 cap=24")
