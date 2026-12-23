-- RPCC Forensics 0.1 | offline VISE 1.0.2.1 | add alongside RPCC People, Traffic, Impact and Pulse.
-- Observational. Only temporary itemsets and local buffers. No changes to gameplay or saves.
-- Reported source and cause are independent. Nearby and touching vehicles are context only.
-- M7 group is provisional. Sight tests are proxies, not access to the game's perception memory.
local n=vise.native
local call=n.call
local fmt=string.format
local GROUP=1636608608
local t,scanAt,pollAt,beatAt,phase,serial=0,0.35,0,0,0,0
local player,px,py,pz
local roster,recent,disabled={}, {},{}
local q,first,last,lost={},1,0,0
local stats={hits=0,deaths=0,found=0,errors=0}
local function emit(s)
    if last-first>=160 then lost=lost+1 return end
    last=last+1
    q[last]=fmt("[RPCC Forensics] %.3f %s",t,s)
end
local function flush()
    for i=1,7 do
        if first>last then break end
        vise.log(q[first])
        q[first]=nil
        first=first+1
    end
    if first>last then first,last=1,0 end
end
local function opt(k,s,...)
    if disabled[k] then return nil end
    local ok,a=pcall(call,k,s,...)
    if ok then return a end
    disabled[k]=true
    emit("disabled "..k.." "..tostring(a))
end
local function bit(v)
    if v==nil then return "?" end
    return v and "1" or "0"
end
local function valid(h)
    return h and n.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST","h->b",h)
end
local function id(h)
    if not h or not n.handle_valid(h) then return "-" end
    local k=7
    for i=1,#h do k=(k*131+h:byte(i))%2147483647 end
    return fmt("%08x",k)
end
local function pos(h) return call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true) end
local function dist(x,y,z,a,b,c) return math.sqrt((x-a)^2+(y-b)^2+(z-c)^2) end
local function model(h) return opt("ENTITY::GET_ENTITY_MODEL","h->u64",h) or "?" end
local function car(h) return opt("0xE5D157829F6B52FE","h,b->h",h,false) end
local function group(h) return opt("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->i32",h) end
local function cop(h) return opt("PED::_IS_PED_A_COP","h->b",h) end
local names={
    [0xA2719263]="unarmed",[0xDB21AC8C]="knife",[0x8B7333FB]="bleeding",
    [0xFF58C4FB]="drowning",[0x736F5990]="drowning_in_vehicle",[0x364A29EC]="exhaustion",
    [0xCDC174B0]="fall",[0xDF8E89EB]="fire",[0x07FC7D7A]="rammed",
    [0xA36D413E]="run_over",[0x060EC506]="extinguisher",[0x34A67B97]="petrol_can"
}
local function label(k)
    if not k or k==0 then return "?" end
    k=k%4294967296
    return fmt("%s:0x%08X",names[k] or "raw",k)
end
local function bone(h)
    if not buffer then return "?" end
    local b=buffer.create(32)
    if opt("PED::GET_PED_LAST_DAMAGE_BONE","h,buf->b",h,b) then return tostring(buffer.readi32(b,0)) end
    return "?"
end
local function gun(h)
    if not buffer then return "?" end
    local b=buffer.create(16)
    if opt("WEAPON::GET_CURRENT_PED_WEAPON","h,buf,i32,b->b",h,b,0,false) then
        return label(buffer.readu32(b,0))
    end
    return "?"
end
local function vehicle(h)
    local u=opt("ENTITY::GET_ENTITY_SPEED","h->f32",h)
    local m=opt("ENTITY::_GET_ENTITY_MASS","h->f32",h)
    local d=opt("VEHICLE::GET_DRIVER_OF_VEHICLE","h->h",h)
    return fmt("%s/model:%s/kmh:%.1f/mass:%.0f/driver:%s",id(h),tostring(model(h)),u and u*3.6 or -1,m or -1,d==player and "player" or id(d))
end
local function source(h)
    if not valid(h) then return id(h)=="-" and "unknown" or "expired:"..id(h) end
    if opt("ENTITY::IS_ENTITY_A_VEHICLE","h->b",h) then return "vehicle:"..vehicle(h) end
    if h==player or opt("ENTITY::IS_ENTITY_A_PED","h->b",h) then
        local v=car(h)
        return fmt("%s:%s/group:%s/cop:%s/weaponNow:%s/car:%s",h==player and "player" or "ped",id(h),
            tostring(group(h)),bit(cop(h)),gun(h),valid(v) and vehicle(v) or "-")
    end
    return "entity:"..id(h)
end
local function scan(kind,x,y,z,radius,limit)
    local set=call("0xCCDFF9A55E50E9F7","b->i32",true)
    if not set or set<0 then error("itemset unavailable") end
    local function read()
        call("0xF9ACE1E1A64A83B4","v3,f32,i32,i32->i32",x,y,z,radius,set,kind)
        local size=call("0x539FE756AA0D1C8A","i32->i32",set)
        local rows,seen={},{}
        for i=0,math.min(limit,size)-1 do
            local item=call("0xF05489EDD8A5D1D3","i32,i32->i32",i,set)
            local h
            if kind==1 then h=call("0xBF98232BC004EAAC","i32->h",item)
            else h=call("0xE8C8E64C1A873751","i32->h",item) end
            if h~=player and not seen[h] and valid(h) and (kind==2 or call("PED::IS_PED_HUMAN","h->b",h)) then
                seen[h]=true
                local a,b,c=pos(h)
                local d=dist(a,b,c,x,y,z)
                rows[#rows+1]={h=h,d=d,rank=d}
            end
        end
        return rows
    end
    local ok,rows=pcall(read)
    call("0xEFAB646D8ED43960","i32->",set)
    if not ok then error(rows) end
    return rows
end
local function byRank(a,b) return a.rank<b.rank end
local function context(h,x,y,z)
    local rows=scan(2,x,y,z,12.0,16)
    for _,a in ipairs(rows) do
        a.touch=opt("ENTITY::IS_ENTITY_TOUCHING_ENTITY","h,h->b",h,a.h)
        if a.touch then a.rank=a.d-20 end
    end
    table.sort(rows,byRank)
    local out={}
    for i=1,math.min(3,#rows) do
        local a=rows[i]
        out[i]=fmt("%s/d:%.1f/touch:%s",vehicle(a.h),a.d,bit(a.touch))
    end
    return #out>0 and table.concat(out," ") or "-"
end
local function evidence(r,h,event,hp,x,y,z,isDead)
    if event~="recheck" then serial=serial+1 r.event=serial end
    local key=fmt("e=%d victim=%s",r.event,r.id)
    local lastHit=opt("ENTITY::GET_LAST_ENTITY_TO_DAMAGE_ENTITY","h->h",h)
    local killer,cause,stamp
    if isDead then
        cause=opt("PED::GET_PED_CAUSE_OF_DEATH","h->u32",h)
        killer=opt("PED::GET_PED_SOURCE_OF_DEATH","h->h",h)
        stamp=opt("PED::GET_PED_TIME_OF_DEATH","h->u32",h)
    end
    emit(fmt("%s %s model=%s group=%s cop=%s male=%s hp=%s>%s gap=%.3f xyz=%.1f,%.1f,%.1f d=%.1f car=%s priorCar=%s exitedAgo=%.2f rag=%s bone=%s",
        event,key,tostring(r.model),tostring(r.group),bit(r.cop),bit(opt("PED::IS_PED_MALE","h->b",h)),
        tostring(r.hp or "?"),tostring(hp),r.ts and t-r.ts or -1,x,y,z,dist(x,y,z,px,py,pz),id(r.car),id(r.prior),
        r.exit and t-r.exit or -1,bit(opt("PED::IS_PED_RAGDOLL","h->b",h)),bone(h)))
    local detail=fmt("source %s last=%s",key,source(lastHit))
    if isDead then detail=detail.." deathSource="..source(killer).." cause="..label(cause).." deathClock="..tostring(stamp) end
    emit(detail)
    if event~="found_dead" and event~="recheck" and (isDead or t>=(r.contextAt or 0)) then
        r.contextAt=t+0.45
        local ok,out=pcall(context,h,x,y,z)
        emit("nearby "..key.." "..(ok and out or "unavailable"))
    end
    if isDead and event~="recheck" and event~="found_dead" and (not cause or cause==0 or not valid(killer)) then
        r.retry=t+0.32
    end
end
local function sight(r,h,x,y,z)
    local d=dist(x,y,z,px,py,pz)
    local fight=opt("PED::IS_PED_IN_COMBAT","h,h->b",h,player)
    if not fight and r.group~=GROUP and not r.cop and not r.sight then return end
    local face=opt("PED::IS_PED_FACING_PED","h,h,f32->b",h,player,90.0)
    local los=opt("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",h,player,false,false)
    local sees=opt("PED::_CAN_PED_SEE_TARGET_ENTITY","h,h->b",h,player)
    local firing=opt("PED::IS_PED_SHOOTING","h->b",h)
    if sees==true and los==true then r.saw=t end
    local state=bit(fight)..bit(face)..bit(los)..bit(sees)..bit(firing)
    if (state~=r.sight and t>=(r.nextSight or 0)) or t>=(r.beat or 0) or (firing and not r.shot) then
        emit(fmt("watch id=%s model=%s group=%s cop=%s male=%s d=%.1f xyz=%.1f,%.1f,%.1f combat=%s facing=%s los=%s sees=%s shot=%s lastClearAgo=%.2f weaponNow=%s",
            r.id,tostring(r.model),tostring(r.group),bit(r.cop),bit(opt("PED::IS_PED_MALE","h->b",h)),d,x,y,z,
            bit(fight),bit(face),bit(los),bit(sees),bit(firing),r.saw and t-r.saw or -1,gun(h)))
        r.sight,r.nextSight,r.beat=state,t+0.42,t+(fight and 2 or 6)
    end
    r.shot=firing
end
local function fresh(h)
    return {id=id(h),model=model(h),group=group(h),cop=cop(h),lastSeen=t}
end
local function observe(h,r)
    if not valid(h) then roster[h]=nil return end
    if r.dead and not r.retry and t<(r.nextDead or 0) then return end
    local hp=call("ENTITY::GET_ENTITY_HEALTH","h->i32",h)
    local dead=call("ENTITY::IS_ENTITY_DEAD","h,b->b",h,false)
    local v=car(h)
    if r.car and n.handle_valid(r.car) and r.car~=v then r.prior,r.exit=r.car,t end
    r.car=v
    local event
    if dead then
        if not r.dead then
            if r.hp~=nil then
                event="death"
                stats.deaths=stats.deaths+1
            elseif not recent[h] or recent[h]<t then
                event="found_dead"
                stats.found=stats.found+1
            end
            recent[h]=t+90
        elseif r.retry and t>=r.retry then event="recheck" r.retry=nil end
        r.nextDead=t+1
    else
        recent[h]=nil
        r.retry=nil
        if r.hp and not r.dead and hp<r.hp then
            event="injury"
            stats.hits=stats.hits+1
            r.focus=t+5
        end
    end
    if event then
        local x,y,z=pos(h)
        evidence(r,h,event,hp,x,y,z,dead)
    end
    if not dead and h~=player and t>=(r.sightDue or 0) then
        r.sightDue=t+0.24
        sight(r,h,pos(h))
    end
    r.hp,r.dead,r.ts=hp,dead,t
end
local function refresh()
    local rows=scan(1,px,py,pz,85.0,64)
    local nextRoster={[player]=roster[player] or fresh(player)}
    local known={}
    for _,a in ipairs(rows) do
        local h=a.h
        local r=roster[h]
        if not r or r.model~=model(h) then r=fresh(h) end
        known[h]=true
        r.lastSeen=t
        a.r=r
        if r.retry then a.rank=-100
        elseif r.dead then a.rank=a.d+90
        elseif r.focus and t<r.focus then a.rank=a.d-65
        elseif r.group==GROUP then a.rank=a.d-26
        elseif r.cop then a.rank=a.d-12 end
        if a.d<12 and not r.dead then a.rank=a.rank-36 end
    end
    -- Retain a small tail of recent combatants beyond the area query.
    local tail={}
    for h,r in pairs(roster) do
        if h~=player and not known[h] and t-r.lastSeen<45 and (r.retry or (not r.dead and (r.group==GROUP or r.cop or r.focus or r.sight))) and valid(h) and model(h)==r.model then
            local x,y,z=pos(h)
            local d=dist(x,y,z,px,py,pz)
            if d<=220 then tail[#tail+1]={h=h,r=r,rank=d-(r.group==GROUP and 80 or 0)} end
        end
    end
    table.sort(rows,byRank)
    table.sort(tail,byRank)
    local function take(list,cap,offset)
        for i=1,math.min(cap,#list) do
            local a=list[i]
            a.r.slot=a.r.slot or (i+offset)%3
            nextRoster[a.h]=a.r
        end
    end
    take(rows,24,0)
    take(tail,6,1)
    roster=nextRoster
    for h,expiry in pairs(recent) do if t>expiry then recent[h]=nil end end
end
local function step()
    local p=call("PLAYER::PLAYER_PED_ID","->h")
    if not valid(p) then p=nil end
    if player~=p then
        roster,recent,player,scanAt={},{},p,t
        emit("reset player="..id(p))
    end
    if not p then return end
    px,py,pz=pos(p)
    if t>=scanAt then scanAt=t+0.72 refresh() end
    phase=(phase+1)%3
    local total=0
    for h,r in pairs(roster) do
        total=total+1
        if h==p or r.slot==phase then observe(h,r) end
    end
    if t>=beatAt then
        beatAt=t+15
        emit(fmt("summary tracked=%d injuries=%d deaths=%d found_dead=%d queued=%d dropped=%d faults=%d",total,stats.hits,stats.deaths,stats.found,last-first+1,lost,stats.errors))
    end
end
vise.on_tick(function(dt)
    t=t+dt
    if dt>1 then roster={} scanAt=t end
    if t>=pollAt and stats.errors<4 and n.available() then
        pollAt=t+0.04
        local ok,why=pcall(step)
        if not ok then
            stats.errors=stats.errors+1
            emit("fault "..stats.errors.."/4 "..tostring(why))
            pollAt=t+2
        end
    end
    flush()
end)
vise.log("[RPCC Forensics] 0.1 loaded | damage, deaths and sight | game 1.0.2.1")
