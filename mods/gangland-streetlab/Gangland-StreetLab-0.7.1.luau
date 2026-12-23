-- Street trial. Optional phone integration via letilav0/VISE scripts/lib/phone_comms.luau. Replace StreetLab 0.6. Mark a flat, busy sidewalk on foot. Only one active site at a time.
-- Passenger setup and departure research: CrumbleCode/vice-wars (MIT), src/turfwar.cpp
-- Inventory call: letilav0/VISE core/include/vise/item_give.hpp
-- Gangland 0.7.1 | Replace the old Port Gellhorn script. F4 opens or closes. Up / Down and Enter while open.
-- Place the site on foot facing the road, step 6 m away. Mark a lane facing travel, move 8 m off it.
-- References: https://github.com/CrumbleCode/vice-wars and https://github.com/Sonur11/Viral
-- Runtime and catalog credits: https://github.com/letilav0/VISE and https://github.com/ragetools/vi-natives
-- RPCC. Firing verification inspired by CrumbleCode/vice-wars.
-- Incident observation inspired by Sonur11/Viral. Both projects MIT.
-- RPCC / Port Gellhorn 0.7.1 | VISE 1.0.2.1 | temporary free-roam encounter
-- F4 debug menu. No save or global faction writes.
local n=vise.native
local call=n.call
local fmt=string.format
local now,due,scene=0,0,nil
local KOLT,M7=-864193704,1636608608
local function log(s) vise.log(fmt("[Gangland PG] %.2f %s",now,s)) end
local function say(s)
    log(s)
    if vise.subtitle and vise.subtitle.show then
        local ok,h=pcall(vise.subtitle.show,s,3300)
        if ok and h and h~=0 then return end
    end
    if vise.gameui and vise.gameui.notice then pcall(vise.gameui.notice,"tip",s) end
end
local function opt(...)
    local ok,x=pcall(call,...)
    if ok then return x end
    return nil
end
local function valid(h) return h and n.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST","h->b",h) end
local function dead(h) return call("ENTITY::IS_ENTITY_DEAD","h,b->b",h,false) end
local function model(h) return call("ENTITY::GET_ENTITY_MODEL","h->u64",h) end
local function player() return call("PLAYER::PLAYER_PED_ID","->h") end
local function vehicle(p) return call("0xE5D157829F6B52FE","h,b->h",p,false) end
local function pos(h)
    local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
    return {x=x,y=y,z=z}
end
local function dist(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2) end
local function mark(p)
    local a=pos(p)
    local x,y=call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",p)
    local len=math.sqrt(x*x+y*y)
    assert(len>0.7,"stand upright")
    a.fx,a.fy=x/len,y/len
    a.h=call("ENTITY::GET_ENTITY_HEADING","h->f32",p)
    return a
end
local function offset(a,f,r)
    return {x=a.x+f*a.fx+r*a.fy,y=a.y+f*a.fy-r*a.fx,z=a.z,h=a.h}
end
local function id(h)
    local k=7
    for i=1,#h do k=(k*131+h:byte(i))%2147483647 end
    return fmt("%08x",k)
end
local function scan(set,a,c,radius)
    call("0xF9ACE1E1A64A83B4","v3,f32,i32,i32->i32",a.x,a.y,a.z,radius,set,c)
    local cnt=call("0x539FE756AA0D1C8A","i32->i32",set)
    assert(cnt>=0 and cnt<=128,"crowded or invalid scan")
    local out={}
    for i=0,cnt-1 do
        local item=call("0xF05489EDD8A5D1D3","i32,i32->i32",i,set)
        local h=call(c==1 and "0xBF98232BC004EAAC" or "0xE8C8E64C1A873751","i32->h",item)
        if valid(h) then out[h]=dist(a,pos(h)) end
    end
    return out
end
local function around(a,c,r)
    local set=call("0xCCDFF9A55E50E9F7","b->i32",true)
    assert(set and set>=0,"itemset unavailable")
    local ok,out=pcall(scan,set,a,c,r)
    call("0xEFAB646D8ED43960","i32->",set)
    if not ok then error(out) end
    return out
end
local function owned(r)
    return r and valid(r.h) and model(r.h)==r.m
end
local function live(r) return owned(r) and not dead(r.h) end
local function handlebuf(h)
    local b=buffer.create(16)
    buffer.writestring(b,0,h,16)
    return b
end
local function dispose(r)
    if not owned(r) or r.h==player() then return end
    local car=r.role=="car"
    if not car and call("PED::IS_PED_A_PLAYER","h->b",r.h) then return end
    local release=false
    if car then
        local p=player()
        release=not valid(p) or vehicle(p)==r.h
        local seats=call("0xEA19D1F9563AA0E3","h->i32",r.h)
        for i=-1,math.min(15,seats-1) do
            local h=call("0x8F49AC9944BF22DD","h,i32->h",r.h,i)
            if valid(h) then release=true end
        end
    end
    local ok=false
    if not release then
        ok=pcall(call,car and "VEHICLE::DELETE_VEHICLE" or "PED::DELETE_PED","buf->",handlebuf(r.h))
    end
    if not ok then call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED","buf->",handlebuf(r.h)) end
end
local function unstream(j)
    if j and j.requested then
        pcall(call,"STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED","u64->",j.m)
        j.requested=false
    end
end
local pending
local function reap()
    local j=pending
    if not j then return end
    if now>j.limit then pending=nil log("cancelled request expired") return end
    local found=nil
    for h,d in pairs(around(j.at,j.kind,5)) do
        if not j.old[h] and d<2 and model(h)==j.m and h~=player() then
            if found then pending=nil log("ambiguous arrival left alone") return end
            found=h
        end
    end
    if found then pending=nil dispose({h=found,role=j.role,m=j.m}) end
end
local corners,recent,endVisit={},{},nil
local function stop(why)
    local s=scene
    if not s then return end
    scene=nil
    if s.visit then pcall(endVisit,s) end
    if s.contact then pcall(function() s.contact:remove() end) end
    if s.job and s.job.accepted then pending=s.job end
    unstream(s.job)
    for i=#s.actors,1,-1 do
        local ok,e=pcall(dispose,s.actors[i])
        if not ok then log("cleanup "..tostring(e)) end
    end
    say("PG cleared | "..why)
end
local function enqueue(s,role,m,point,action)
    s.queue[#s.queue+1]={role=role,m=m,at=point,anim=action,kind=role=="car" and 2 or 1}
end
local pistol=0x5875B5DC
local function weaponState(h)
    local armed=opt("WEAPON::IS_PED_ARMED","h,i32->b",h,4)
    local current=nil
    if buffer then
        local b=buffer.create(16)
        if opt("WEAPON::GET_CURRENT_PED_WEAPON","h,buf,i32,b->b",h,b,0,false) then current=buffer.readu32(b,0) end
    end
    return armed==true or current==pistol,fmt("armed=%s current=%s",tostring(armed),current and fmt("%08X",current) or "?")
end
local function equip(h)
    local ok,e=pcall(call,"WEAPON::SET_CURRENT_PED_WEAPON","h,u32,b,i32,b,b,i32->",h,pistol,true,0,false,false,0)
    if not ok then log("equip error "..tostring(e)) end
end
local function setup(s,j,h)
    local r={h=h,m=j.m,role=j.role,key=id(h)}
    s.actors[#s.actors+1]=r
    s[j.role]=r
    log(fmt("created role=%s id=%s model=%s",j.role,r.key,r.m))
    call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY","h,b,b->",h,true,true)
    if j.kind==2 then return end
    opt("ENTITY::SET_ENTITY_VISIBLE","h,b->",h,true)
    opt("ENTITY::SET_ENTITY_ALPHA","h,i32,b->",h,255,false)
    local team=j.anim and KOLT or M7
    if s.team then
        team=s.team
    end
    local initial=opt("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->i32",h)
    if initial~=team then call("PED::SET_PED_RELATIONSHIP_GROUP_HASH","h,u32->",h,team%4294967296) end
    log(fmt("role=%s default=%s group=%s",r.role,tostring(initial),tostring(opt("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->i32",h))))
    if j.anim then
        opt("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS","h,b->",h,false)
        local ok=pcall(call,"TASK::TASK_START_SCENARIO_IN_PLACE_HASH","h,u32,i32,b,u32,f32,b->",h,j.anim,-1,true,0,0.0,false)
        if not ok then call("TASK::TASK_STAND_STILL","h,i32->",h,120000) end
    else
        assert(live(s.car),"lost car")
        local slot=j.role=="driver" and -1 or 0
        assert(not valid(call("0x8F49AC9944BF22DD","h,i32->h",s.car.h,slot)),"seat occupied")
        if slot==0 then
            local result=opt("VISE::_GIVE_ITEM_TO_PED","h,u32,i32,i32->i32",h,pistol,1,2)
            log("M7 inventory request="..tostring(result))
            if result~=1 then
                opt("WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED","h,u32,u32->",h,0xADBC0C67,0x066532DD)
            end
            equip(h)
            for _,f in ipairs({61,115,75}) do
                opt("PED::SET_PED_COMBAT_ATTRIBUTES","h,i32,b->",h,f,f~=75)
            end
            opt("PED::SET_PED_FIRING_PATTERN","h,u32->",h,0xD31265F2)
        end
        call("PED::SET_PED_INTO_VEHICLE","h,h,i32->",h,s.car.h,slot)
    end
end
-- The wrappers acknowledge a request asynchronously. Bind only a single
-- new matching handle at the mark, never an already present actor.
local function spawn(s)
    local j=s.job
    if not j then
        j=table.remove(s.queue,1)
        if not j then return true end
        s.job=j
        j.limit=now+7
        call("STREAMING::REQUEST_MODEL","u64->",j.m)
        j.requested=true
        return
    end
    assert(now<j.limit,"spawn timeout "..j.role)
    local a=j.at
    if not j.old then
        if not call("STREAMING::HAS_MODEL_LOADED","u64->b",j.m) then return end
        j.old=around(a,j.kind,45)
        for _,d in pairs(j.old) do assert(d>(j.kind==2 and 4 or 0.8),"occupied mark "..j.role) end
        if j.kind==2 then
            for _,d in pairs(around(a,1,4)) do assert(d>3,"pedestrian in lane") end
        end
        local result=call(j.kind==2 and "VISE::_CREATE_VEHICLE" or "VISE::_CREATE_PED","u64,v3,f32->i32",j.m,a.x,a.y,a.z,a.h)
        assert(result==1,"request refused "..j.role)
        j.accepted=true
        log("accepted "..j.role)
        j.limit=now+4
        return
    end
    local found=nil
    for h,d in pairs(around(a,j.kind,5)) do
        if not j.old[h] and d<2.0 and model(h)==j.m and h~=s.p then
            assert(not found,"ambiguous spawn")
            found=h
        end
    end
    if found then
        if j.kind==1 then assert(not call("PED::IS_PED_A_PLAYER","h->b",found),"player excluded") end
        j.accepted=false
        setup(s,j,found)
        unstream(j)
        s.job=nil
    end
end
local function start(p)
    if valid(vehicle(p)) then say("PG | Stand on foot facing the street") return end
    local a=mark(p)
    scene={p=p,site=a,queue={},actors={},phase="site",limit=now+300,watch=0}
    enqueue(scene,"host","0xBC9FF63ECE77DB3C",a,0x209CE39D)
    enqueue(scene,"phone","0x31409CE62C250BDE",offset(a,-1.3,1.9),0x68299154)
    enqueue(scene,"guard","0x575AB5E9B00466E4",offset(a,0.7,-2.6),0x9C6DD335)
    log(fmt("site xyz=%.2f,%.2f,%.2f heading=%.3f",a.x,a.y,a.z,a.h))
    say("PG | Site marked. Walk 6 m away to populate.")
end
local function laneCheck(s,a)
    local x,y=s.site.x-a.x,s.site.y-a.y
    local along,side=x*a.fx+y*a.fy,math.abs(x*a.fy-y*a.fx)
    local dz=math.abs(a.z-s.site.z)
    return along>=14 and along<=48 and side>=3 and side<=23 and dz<=5,along,side,dz
end
local function lane(s)
    if s.phase~="idle" or valid(vehicle(s.p)) then say("PG | Wait for the hangout, then mark the lane on foot") return end
    local a=mark(s.p)
    local good,along,side=laneCheck(s,a)
    if not good then
        say("PG | Face along the lane, 14-48 m before the site, 3-23 m to one side")
        return
    end
    s.lane=a
    s.goal=offset(a,along+12,0)
    s.phase="lane"
    enqueue(s,"car","0xD9B8ECE077B55D68",a)
    enqueue(s,"driver","0x738D7DEA1347CCC9",offset(a,-1,-2.2))
    enqueue(s,"passenger","0x704825B738D59AD6",offset(a,-1,2.2))
    log(fmt("lane xyz=%.2f,%.2f,%.2f heading=%.3f along=%.1f side=%.1f",a.x,a.y,a.z,a.h,along,side))
    say("PG | Lane marked. Move 8 m away to start the M7 pass.")
end
local function seated(s)
    if not live(s.car) or not live(s.driver) or not live(s.passenger) then return false end
    return call("0x8F49AC9944BF22DD","h,i32->h",s.car.h,-1)==s.driver.h
        and call("0x8F49AC9944BF22DD","h,i32->h",s.car.h,0)==s.passenger.h
end
local function drive(s,direct)
    local g=s.goal
    local flags=direct and 16777216 or 786603
    call("TASK::TASK_VEHICLE_DRIVE_TO_COORD","h,h,v3,f32,i32,u64,i32,f32,f32->",
        s.driver.h,s.car.h,g.x,g.y,g.z,8.0,0,s.car.m,flags,2.0,-1.0)
    log(fmt("approach xyz=%.1f,%.1f,%.1f flags=%d",g.x,g.y,g.z,flags))
end
local function depart(s,why)
    if s.attack and live(s.passenger) then opt("TASK::CLEAR_PED_TASKS","h,b,b->",s.passenger.h,false,false) end
    if live(s.passenger) then opt("PED::SET_PED_COMBAT_ATTRIBUTES","h,i32,b->",s.passenger.h,75,true) end
    if live(s.driver) and live(s.car) and call("0x8F49AC9944BF22DD","h,i32->h",s.car.h,-1)==s.driver.h then
        local ok,e=pcall(call,"TASK::TASK_VEHICLE_DRIVE_WANDER","h,h,f32,u32,b->",s.driver.h,s.car.h,14.0,786603,false)
        log("exit traffic task="..tostring(ok).." "..tostring(e or ""))
    end
    s.phase="observe"
    s.limit=math.min(s.limit,now+35)
    s.outcome=why
    log(fmt("pass end %s closest=%.1f requested=%s fired=%s",why,s.closest or -1,tostring(s.attack~=nil),tostring(s.fired==true)))
end
local function approach(s,a,speed)
    local x,y=s.site.x-a.x,s.site.y-a.y
    local along=x*s.lane.fx+y*s.lane.fy
    local side=math.abs((a.x-s.lane.x)*s.lane.fy-(a.y-s.lane.y)*s.lane.fx)
    local d=dist(a,s.site)
    s.closest=math.min(d,s.closest or d)
    if now>=(s.routeAt or 0) then
        local _,state=weaponState(s.passenger.h)
        log(fmt("route xyz=%.1f,%.1f,%.1f ahead=%.1f drift=%.1f speed=%.1f %s",a.x,a.y,a.z,along,side,speed,state))
        s.routeAt=now+1
    end
    if along<=-4 then return along end
    if not s.best or along<s.best-1 then s.best=along s.moved=now end
    if side>19 or d>s.closest+14 then depart(s,"off route") return end
    if not s.corrected and not s.attack and (side>5 or now-s.moved>2.6) then
        s.corrected=now
        drive(s,true)
    elseif s.corrected and now-s.corrected>3 and (side>10 or now-s.moved>3) then
        depart(s,"approach failed") return
    end
    return along
end
local function actorsSeePlayer(s)
    local seen=0
    for _,r in ipairs(s.actors) do
        if r.role~="car" and live(r) and
            opt("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",r.h,s.p,false,false)==true and
            opt("PED::_CAN_PED_SEE_TARGET_ENTITY","h,h->b",r.h,s.p)==true then
            seen=seen+1
            log("player shot visible to "..r.role.." id="..r.key)
        end
    end
    log("player firing sample | confirmed observers="..seen.." | no reputation write")
end
local function onPass(s,along,d,speed)
    if not live(s.host) or d>30 or speed<=1.0 then return end
    local h=s.passenger.h
    if not s.attack and along>=-3 then
        s.attack=now
        s.fired=false
        local ok,e=pcall(call,"TASK::TASK_DRIVE_BY","h,h,h,v3,f32,i32,b,u32->",h,
            s.host.h,string.rep("\0",16),0,0,0,40.0,50,true,0xD31265F2)
        log("drive-by request="..tostring(ok).." "..tostring(e or ""))
    elseif s.attack and not s.fired and not s.retry and now-s.attack>=2.4 and along>=-8 then
        s.retry=true
        local _,state=weaponState(h)
        log("alternate task | "..state.." driveby="..tostring(opt("PED::IS_PED_DOING_DRIVEBY","h->b",h)))
        local ok,e=pcall(call,"TASK::TASK_VEHICLE_SHOOT_AT_PED","h,h,f32->",h,s.host.h,40.0)
        log("alternate request="..tostring(ok).." "..tostring(e or ""))
    end
end
local function observe(s)
    if now<s.watch then return end
    s.watch=now+(s.phase=="pass" and 0.12 or 0.5)
    for _,r in ipairs(s.actors) do
        if r.role~="car" and owned(r) then
            local h=r.h
            local shot=opt("PED::IS_PED_SHOOTING","h->b",h)
            if shot and r==s.passenger and s.attack then s.fired=true end
            local rival=(r==s.driver or r==s.passenger) and s.host or s.passenger
            if s.team then rival=r==s.rival and s.host or s.rival end
            local combat,relation=nil,nil
            if live(rival) and rival~=r then
                combat=opt("PED::IS_PED_IN_COMBAT","h,h->b",h,rival.h)
                relation=opt("PED::GET_RELATIONSHIP_BETWEEN_PEDS","h,h->i32",h,rival.h)
            end
            local state=fmt("hp=%s scenario=%s flee=%s vsPlayer=%s vsRival=%s rel=%s shot=%s",tostring(opt("ENTITY::GET_ENTITY_HEALTH","h->i32",h)),
                tostring(opt("PED::IS_PED_USING_ANY_SCENARIO","h,b->b",h,false)),tostring(opt("PED::IS_PED_FLEEING","h->b",h)),
                tostring(opt("PED::IS_PED_IN_COMBAT","h,h->b",h,s.p)),tostring(combat),tostring(relation),tostring(shot))
            if r.state~=state or now>=(r.refresh or 0) then
                log(fmt("%s id=%s siteD=%.1f %s",r.role,r.key,dist(pos(h),s.site),state))
                r.state=state r.refresh=now+8
            end
        end
    end
end
local function busy(r,p)
    return not live(r) or opt("PED::IS_PED_FLEEING","h->b",r.h)==true
        or opt("PED::IS_PED_SHOOTING","h->b",r.h)==true
        or opt("PED::IS_PED_IN_COMBAT","h,h->b",r.h,p)==true
end
local function sees(a,b)
    return opt("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",a,b,false,false)==true
       and opt("PED::_CAN_PED_SEE_TARGET_ENTITY","h,h->b",a,b)==true
end
-- Session-only sites. No simulated sales while unloaded.
local null=string.rep("\0",16)
local nullRoadReport
local function offroad(a)
    local road=opt("0x03AC94F6EDA40B54","v3,h->b",a.x,a.y,a.z,null)
    if road==nil and now>=(nullRoadReport or 0) then log("road check unavailable") nullRoadReport=now+30 end
    return road==false
end
local function loadSite(p,c)
    local s={p=p,site=c.a,team=c.team,kind=c.kind,corner=c,queue={},actors={},phase="site",limit=now+1800,watch=0}
    scene=s
    enqueue(s,"host",c.model,c.a,c.anim)
    log(fmt("corner %s xyz=%.2f,%.2f,%.2f visits=%d",c.kind,c.a.x,c.a.y,c.a.z,c.sales))
end
local function street(p,team)
    if valid(vehicle(p)) then return end
    local a=mark(p)
    if not offroad(a) then say("Road or unknown surface. Try a sidewalk.") return end
    for _,c in ipairs(corners) do
        if dist(a,c.a)<25 then say("Corner nearby. Clear sites to replace.") return end
    end
    if #corners>=8 then say("Eight corners saved. Clear to reset.") return end
    local hosts=team==KOLT and {"0xBC9FF63ECE77DB3C","0x575AB5E9B00466E4"} or {"0x738D7DEA1347CCC9","0x704825B738D59AD6"}
    local c={a=a,team=team,kind=team==KOLT and "Kolt" or "M7",model=hosts[math.random(2)],
        anim=math.random(2)==1 and 0x209CE39D or 0x9C6DD335,sales=0,closed=0,nextSale=0}
    corners[#corners+1]=c
    loadSite(p,c)
    say(c.kind.." | Walk 6 m away. Watch passing pedestrians.")
end
local function wake(p)
    local a=pos(p)
    local best,d=nil,76
    for _,c in ipairs(corners) do
        local r=dist(a,c.a)
        if r>135 then c.away=true end
        if c.away and r>=18 and r<d and now>=c.closed then best,d=c,r end
    end
    if best and offroad(best.a) then best.away=false loadSite(p,best) end
end
local function beginRoutine(s)
    s.phase="street" s.nextSight=now s.cycles=s.corner.sales
    s.note="Watching foot traffic"
    say(s.kind.." | Corner active")
end
local function ambient(h,s)
    return h~=s.p and h~=s.host.h and valid(h) and not dead(h)
        and opt("PED::IS_PED_A_PLAYER","h->b",h)==false
        and opt("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==false
        and opt("PED::IS_PED_HUMAN","h->b",h)==true
        and opt("PED::IS_PED_ON_FOOT","h->b",h)==true
end
local function calm(h,s)
    return ambient(h,s) and opt("PED::_IS_PED_A_COP","h->b",h)==false
        and opt("PED::IS_PED_FLEEING","h->b",h)==false
        and opt("PED::IS_PED_SHOOTING","h->b",h)==false
        and opt("PED::IS_PED_IN_COMBAT","h,h->b",h,null)==false
        and opt("PED::IS_PED_IN_MELEE_COMBAT","h->b",h)==false
        and opt("PED::IS_PED_USING_ANY_SCENARIO","h,b->b",h,false)==false
        and opt("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->i32",h)==42167725
end
local function close(s,h)
    local a,b=pos(s.host.h),pos(h)
    return dist(a,b)<=2.8 and math.abs(a.z-b.z)<1 and offroad(a) and offroad(b)
        and offroad({x=(a.x+b.x)/2,y=(a.y+b.y)/2,z=(a.z+b.z)/2})
        and opt("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY","h,h,b,b->b",h,s.host.h,false,false)==true
end
endVisit=function(s)
    local r=s.visit
    s.visit=nil
    if not r then return end
    local ok=false
    if live(r) and calm(r.h,s) and offroad(pos(r.h)) then
        ok=pcall(call,"TASK::TASK_WANDER_STANDARD","h,f32,i32->",r.h,10.0,0)
    end
    log("visitor released "..id(r.h).." wander requested="..tostring(ok))
end
local function disrupt(s,why)
    s.phase="after" s.note=why s.corner.closed=now+180
    endVisit(s)
    log(why.." | closed for 180s")
end
local function streetTick(s)
    if now<s.nextSight then return end
    s.nextSight=now+0.5
    if busy(s.host,s.p) or dist(pos(s.host.h),s.site)>6 then disrupt(s,"Dealer unavailable") return end
    local a=pos(s.host.h)
    local ok,list=pcall(around,a,1,20)
    if not ok then
        if s.visit then endVisit(s) end
        s.note="Scan unavailable" 
        if not s.failed then log("scan failed "..tostring(list)) s.failed=true end
        return
    end
    local enemy=s.team==M7 and KOLT or M7
    local count,eligible,candidate,nearest=0,0,nil,2.8
    local police=false
    for h,d in pairs(list) do
        if ambient(h,s) then
            count=count+1
            local group=opt("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->i32",h)
            if group==enemy and sees(s.host.h,h) then
                s.rival={h=h,m=model(h)}
                disrupt(s,"Visible rival")
                local sent=pcall(call,"TASK::TASK_COMBAT_PED","h,h,u32,i32,i32,i32->",s.host.h,h,0,0,0,0)
                log("ambient rival "..id(h).." response requested="..tostring(sent))
                return
            end
            if d<=15 and opt("PED::_IS_PED_A_COP","h->b",h)==true and sees(s.host.h,h) then police=true end
            if d<2.8 and group==42167725 and not recent[h] and now>=(s.probe or 0) then
                s.probe=now+4
                log(fmt("near passer %s d=%.1f walking=%s calm=%s clear=%s",id(h),d,tostring(opt("TASK::IS_PED_WALKING","h->b",h)),tostring(calm(h,s)),tostring(close(s,h))))
            end
            if d<nearest and not s.visit and not recent[h] and group==42167725
                and opt("TASK::IS_PED_WALKING","h->b",h)==true and calm(h,s) and close(s,h) then
                candidate,nearest=h,d
                eligible=eligible+1
            end
        end
    end
    if now>=(s.report or 0) then
        s.report=now+10
        for h,t in pairs(recent) do if now>=t then recent[h]=nil end end
        log(fmt("foot traffic=%d nearby candidate=%s police=%s visits=%d",count,tostring(eligible>0),tostring(police),s.cycles))
    end
    if police then endVisit(s) s.note="Police nearby" s.corner.nextSale=now+12 return end
    local r=s.visit
    if r then
        if not live(r) or not calm(r.h,s) or not close(s,r.h) then
            endVisit(s) s.note="Visit interrupted"
        elseif now>=r.finish then
            s.cycles=s.cycles+1 s.corner.sales=s.cycles s.corner.nextSale=now+15
            log("visit complete "..id(r.h).." count="..s.cycles)
            endVisit(s) s.note="Visit complete"
        end
        return
    end
    s.note="Passing on foot (20m) "..count
    if candidate and now>=s.corner.nextSale then
        recent[candidate]=now+300
        if math.random(100)>45 then log("passed by "..id(candidate)) return end
        local m=model(candidate)
        if pcall(call,"TASK::TASK_STAND_STILL","h,i32->",candidate,3500) then
            s.visit={h=candidate,m=m,finish=now+2.5}
            s.note="Brief exchange"
            log("ambient visit "..id(candidate))
        end
    end
end
-- Optional burner thread for the marked location. No story money or phone save writes.
local linked,comms=pcall(require,"phone_comms")
linked=linked and type(comms)=="table" and type(comms.contact)=="function"
local rank,ledger,serial=0,0,0
local function send(s,text,replies)
    log("Relay "..text)
    if s.contact then
        local ok,accepted=pcall(function() return s.contact:send_text(text,{replies=replies}) end)
        if ok and accepted~=false then return end
    end
    say("Relay | "..text)
end
local function stars(p)
    local w=opt("PLAYER::GET_PLAYER_WANTED_LEVEL","h->i32",p)
    return type(w)=="number" and w>=0 and w or nil
end
local function offer(s)
    if s.jobState or not live(s.host) or stars(s.p)~=0 then return end
    serial=serial+1
    local tier=math.floor(rank/2)+1
    local clients={{"Domestic dispute","Street debt"},{"Crew dispute","Missing shipment"},{"Private retainer","Exclusive client"}}
    local amount=tier*tier*450+50*math.random(1,5)
    s.payout=amount s.jobState="offer"
    s.brief=fmt("%s / %s dealer / $%d",clients[tier][math.random(2)],s.kind,amount)
    if linked and type(comms)=="table" then
        local ok,c=pcall(comms.contact,{id="rpcc_relay_"..serial,name=fmt("555-01%02d",math.random(0,99)),subtitle="Relay",
            on_reply=function(choice)
                if scene==s and s.jobState=="offer" then s.answer=choice end
            end})
        if ok and c then s.contact=c end
    end
    send(s,s.brief..". Target is the dealer at the mark. No stars for double.",{{id="take",label="Accept"},{id="pass",label="Pass"}})
    say(s.contact and "Relay | Check Contacts or F4 to reply." or "Relay | F4 to view and reply.")
end
local function contract(s,command)
    if not s.team then return end
    if command=="offer" then offer(s) return end
    if s.jobState=="offer" then
        local answer=s.answer or command
        if not live(s.host) then s.jobState="closed" send(s,"Withdrawn. Target gone.") return end
        if answer=="pass" then s.jobState="closed" send(s,"Understood.") return end
        if answer~="take" then return end
        s.answer=nil
        if stars(s.p)~=0 then say("Relay | Lose the stars first.") return end
        s.jobState="active" s.dirty=false
        send(s,"Confirmed. Only the marked dealer. Leave the scene afterward.")
    end
    if s.jobState~="active" and s.jobState~="exit" then return end
    if stars(s.p)~=0 then s.dirty=true end
    if s.jobState=="active" then
        if not owned(s.host) then s.jobState="closed" send(s,"Target lost. No payment.") return end
        if dead(s.host.h) then
            if opt("PED::GET_PED_SOURCE_OF_DEATH","h->h",s.host.h)~=s.p then
                s.jobState="closed" send(s,"No confirmed credit. Contract void.") return
            end
            s.jobState="exit" s.exitAt=now+15
            send(s,"Confirmed. Get 40 m clear. Review in 15 seconds.")
        end
    end
    if s.jobState=="exit" and now>=s.exitAt and dist(pos(s.p),s.site)>=40 then
        s.jobState="closed"
        rank=math.max(0,math.min(5,rank+(s.dirty and -2 or 1)))
        local paid=s.payout*(s.dirty and 1 or 2)
        ledger=ledger+paid
        send(s,fmt("%s +$%d. Test balance $%d. Tier %d.",s.dirty and "Heat." or "Quiet.",paid,ledger,1+math.floor(rank/2)))
    end
end

local function step(command)
    local s=scene
    if not s and not command and #corners==0 then return end
    local flag=vise.gameui and vise.gameui.mission_flag and vise.gameui.mission_flag()
    if flag~=false and flag~=0 then
        if s then stop("mission or flag unavailable") elseif command then say("PG | Free roam only") end
        return
    end
    local p=player()
    if not valid(p) or dead(p) then stop("player unavailable") return end
    if not s then
        if not command then wake(p) elseif command=="site" then start(p) else street(p,command=="kolt" and KOLT or M7) end
        return
    end
    if s.corner and dist(pos(p),s.site)>135 then s.corner.away=true end
    if s.p~=p or dist(pos(p),s.site)>135 or now>s.limit then stop("left scene or time limit") return end
    if s.team and (s.phase=="street" or s.phase=="after") then
        contract(s,command)
        if s.phase=="street" then streetTick(s) end
        observe(s)
        return
    end
    if command=="site" then return end
    if command=="lane" then lane(s) return end
    if s.phase=="site" or s.phase=="lane" then
        if dist(pos(p),s.lane or s.site)<(s.lane and 8 or 6) then return end
        s.phase="build"
    end
    if s.phase=="build" then
        if not spawn(s) then return end
        if s.team then beginRoutine(s) return end
        if not s.lane then s.phase="idle" say("PG | Kolt hangout ready. F4 for the M7 pass.")
        else s.phase="seat" s.wait=now+3 end
    end
    observe(s)
    if s.phase=="seat" then
        if not seated(s) then assert(now<s.wait,"seating failed") return end
        assert(live(s.host),"host unavailable")
        local h=s.passenger.h
        if not s.equipped then
            s.equipped=now
            equip(h)
            return
        end
        if now-s.equipped<0.45 then return end
        local ready,state=weaponState(h)
        if not ready and not s.recheck then
            s.recheck=now
            log("equipment retry "..state)
            equip(h)
            return
        end
        if s.recheck and now-s.recheck<0.65 then return end
        log("dispatch "..state)
        drive(s,false)
        s.phase="pass" s.untilTime=now+15
        say(ready and "PG | M7 dispatched" or "PG | Weapon unconfirmed. Testing route.")
    elseif s.phase=="pass" then
        if not seated(s) then depart(s,"seat lost") return end
        if now>s.untilTime then depart(s,"timeout") return end
        local a=pos(s.car.h)
        local speed=call("ENTITY::GET_ENTITY_SPEED","h->f32",s.car.h)
        local along=approach(s,a,speed)
        if not along then return end
        if live(s.host) then onPass(s,along,dist(a,pos(s.host.h)),speed) end
        if along<=-7 or (s.attack and now-s.attack>=6) then depart(s,"exit") end
    end
end
-- Debug interface only. The encounter accepts site, lane and clear commands.
local panel={open=false,index=1,rows={},nextRead=0,frames=0}
local actions={
    {id="site",label="Mark Kolt hangout"},
    {id="lane",label="Stage M7 drive-by"},
    {id="clear",label="Clear encounter + all corners"},
    {id="kolt",label="Kolt street corner / Hamlet"},
    {id="m7",label="M7 street corner / SW Gellhorn"},
    {id="offer",label="Relay / Request offer"},
    {id="take",label="Relay / Accept"},
    {id="pass",label="Relay / Decline"}
}
local status={site="Site marked",lane="Lane marked",build="Spawning",idle="Kolt hangout active",
    seat="Boarding",pass="M7 approaching",observe="Observing"}
local function inspect()
    local s=scene
    local p=player()
    local free=vise.gameui and vise.gameui.mission_flag and vise.gameui.mission_flag()
    local ready=(free==false or free==0) and valid(p) and not dead(p)
    local foot=ready and not valid(vehicle(p))
    local canMark=foot and not pending and not s
    local canLane=false
    local title="No encounter"
    local tip="Stand on foot facing the road."
    local detail="Choose a flat spot 8-12 m from the street."
    if pending then
        title,tip,detail="Cleaning up","Waiting for a pending spawn.",""
    elseif not ready then
        title,tip,detail="Unavailable","Return to free roam to place a site.",""
    elseif s then
        title=status[s.phase] or "Active"
        detail=fmt("Site %.1f m away   /   %ds remaining",dist(pos(p),s.site),math.max(0,math.ceil(s.limit-now)))
        if s.phase=="site" then tip="Walk 6 m away from the site."
        elseif s.phase=="lane" then tip=fmt("Move 8 m from the lane. Now %.1f m.",dist(pos(p),s.lane))
        elseif s.phase=="idle" then
            tip="Stand on foot in the lane facing travel."
            if foot and p==s.p then
                local good,along,side,dz=laneCheck(s,mark(p))
                canLane=good
                detail=fmt("Ahead %.1f m   /   Side %.1f m   /   Z %.1f m",along,side,dz)
                if good then tip="Lane fits. Check for traffic before staging."
                elseif dz>5 then tip="Find a road on the same level."
                else tip="Site 14-48 m ahead, 3-23 m to one side." end
            end
        elseif s.phase=="pass" or s.phase=="observe" then
            tip=s.outcome and s.outcome~="exit" and ("Pass ended / "..s.outcome) or s.fired and "Passenger fire observed." or (s.attack and "Shot requested. No fire seen yet." or "No shot requested yet.")
        else tip="Waiting for actors. Clear to cancel." end
    end
    local streetOpen=s and s.team and s.phase=="street" and ready
    if s and s.team and s.note then
        title=s.kind.." / "..s.note
        tip="Visits "..s.cycles.."  /  Tier "..(1+math.floor(rank/2)).."  /  Test $"..ledger
        if s.jobState=="offer" then tip=s.brief
        elseif s.jobState=="active" then tip="Target at mark / "..(s.dirty and "Heat" or "Quiet")
        elseif s.jobState=="exit" then tip="Move 40 m clear and wait 15 seconds" end
    end
    local replying=s and s.jobState=="offer" and ready
    local allowed={site=canMark,lane=canLane,clear=s~=nil or #corners>0,kolt=canMark,m7=canMark,
        offer=streetOpen and not s.jobState and live(s.host) and stars(p)==0,take=replying,pass=replying}
    local rows={}
    for i,a in ipairs(actions) do rows[i]={name=a.label,enabled=allowed[a.id]} end
    panel.title,panel.tip,panel.detail,panel.rows=title,tip,detail,rows
end
local function notice(msg)
    local sub=vise.subtitle
    if sub and sub.show then
        local ok,h=pcall(sub.show,msg,2000)
        if ok and h and h~=0 then return true end
    end
    local game=vise.gameui
    if game and game.notice then
        local ok,id=pcall(game.notice,"tip",msg)
        return ok and id and id~=0
    end
    return false
end
local previous={}
local function pressed(name,code)
    local input=vise.input
    local down=false
    if input.is_key_down then
        local ok,v=pcall(input.is_key_down,code)
        down=ok and v==true
    elseif input.is_down then
        local ok,v=pcall(input.is_down,code)
        down=ok and v==true
    end
    local ok,edge=pcall(input.just_pressed,name)
    local new=down and not previous[name]
    previous[name]=down
    if name=="F4" and (new or (ok and edge)) then
        log("F4 named="..tostring(ok and edge).." vk="..tostring(down))
    end
    return new or (ok and edge==true)
end
local function refreshPanel(available)
    local ok,e=false,"game API unavailable"
    if available then ok,e=pcall(inspect) end
    if not ok then
        local why=tostring(e)
        if panel.reason~=why then log("status read failed "..why) end
        panel.reason=why
        panel.title="Waiting for game"
        panel.tip="Status unavailable. See vise.log."
        panel.detail="F4 closes this panel."
        panel.rows={}
        for i,a in ipairs(actions) do
            panel.rows[i]={name=a.label,enabled=available and a.id=="clear" and scene~=nil}
        end
    else panel.reason=nil end
    panel.nextRead=now+0.12
end
-- Native list presentation via VISE 0.9.7 scripts/lib/list_menu_helpers.luau.
-- Keyboard is authoritative. Never run a command from a game pad event alone.
local loaded,list=pcall(require,"list_menu_helpers")
if not loaded or type(list)~="table" then
    log("native list unavailable "..tostring(list))
    list=nil
end
local function hideList()
    if panel.owns then
        panel.owns=false
        local ok,e=pcall(list.close)
        if not ok then log("list close error "..tostring(e)) end
    end
end
local function closePanel()
    panel.open=false
    hideList()
end
local function showList()
    if not list or list.is_open() then return false,"helper missing or busy" end
    local rows={}
    for i,r in ipairs(panel.rows) do
        rows[i]={text=r.name,enabled=r.enabled==true}
    end
    local ok,why=list.open(rows,{highlight=panel.index,stay_open=true})
    if ok then panel.owns=true end
    return ok,why
end
local function syncList()
    local event=list.update()
    if event=="back" or not list.is_open() then closePanel() return end
    for i,r in ipairs(panel.rows) do
        local enabled=r.enabled==true
        if list.is_enabled(i)~=enabled then
            local ok,e=list.set_enabled(i,enabled)
            assert(ok,tostring(e))
        end
    end
    -- Override automatic game-pad scrolling so Enter always matches our cursor.
    call("HUD::_SET_ENTITY_LIST_MENU_HIGHLIGHT","i32->",panel.index-1)
end
local function menuInput(available)
    local toggle=pressed("F4",0x73)
    if toggle and panel.open then
        closePanel()
        log("menu open=false")
        return
    end
    if not panel.open and not toggle then return end
    if not available or not vise.gameui or not vise.gameui.mission_flag then closePanel() return end
    local flag=vise.gameui.mission_flag()
    local p=player()
    if (flag~=false and flag~=0) or not valid(p) or dead(p) or (panel.open and p~=panel.owner) then
        closePanel()
        if toggle then notice("RPCC | Free roam only") end
        return
    end
    local up,down,run=pressed("UP",38),pressed("DOWN",40),pressed("ENTER",13)
    if toggle then
        panel.owner=p
        panel.index=scene and (scene.team and (scene.jobState=="offer" and 7 or (scene.jobState and 3 or 6)) or 2) or 1
        panel.open=true
        panel.fallback=now
        refreshPanel(true)
        local ok,opened,why=pcall(showList)
        log("F4 menu open=true | native list="..tostring(panel.owns==true).." "..tostring((not ok and opened) or why or ""))
        up,down,run=false,false,false
    end
    if up or down then
        panel.index=(panel.index-1+(up and -1 or 1))%#actions+1
        panel.fallback=now
        run=false
    end
    if run or now>=panel.nextRead then refreshPanel(true) end
    if panel.owns then
        local ok,e=pcall(syncList)
        if not ok then
            log("native list failed "..tostring(e))
            hideList()
            panel.fallback=now
            run=false
        end
    end
    if not panel.open then return end
    local row=panel.rows[panel.index]
    if run and row.enabled then
        closePanel()
        local id=actions[panel.index].id
        log("execute "..id)
        return id
    end
    if run then
        notice("Locked | "..panel.tip)
        panel.fallback=now+2
    elseif now>=panel.fallback then
        local msg=fmt("RPCC %d/%d | %s | %s",panel.index,#actions,row.name,row.enabled and "Enter" or "Locked")
        notice(msg)
        if toggle or up or down then log(msg) end
        panel.fallback=panel.owns and math.huge or now+1.8
    end
end
local tickLogged=false
vise.on_tick(function(dt)
    now=now+dt
    local available=n.available()
    if not tickLogged then
        tickLogged=true
        log("tick running | native="..tostring(available))
    end
    local checked,command=pcall(menuInput,available)
    if not checked then
        log("menu error "..tostring(command))
        closePanel()
        command=nil
    end
    if not available then return end
    if command=="clear" then corners={} recent={} stop("reset") say("Encounters and corners cleared") return end
    if scene and scene.phase=="pass" and scene.attack and not scene.fired and live(scene.passenger)
        and opt("PED::IS_PED_SHOOTING","h->b",scene.passenger.h)==true then
        scene.fired=true
        log("passenger shot observed | alternate="..tostring(scene.retry==true))
    end
    if scene and now>=(scene.nextPlayerShot or 0) and valid(scene.p)
        and opt("PED::IS_PED_SHOOTING","h->b",scene.p)==true then
        scene.nextPlayerShot=now+0.6
        pcall(actorsSeePlayer,scene)
    end
    if pending then
        if now>=due then
            due=now+0.10
            local ok,e=pcall(reap)
            if not ok then pending=nil log("cancel cleanup failed "..tostring(e)) end
        end
        return
    end
    if scene and (scene.jobState=="active" or scene.jobState=="exit") and not scene.dirty then
        if stars(scene.p)~=0 then scene.dirty=true end
    end
    if not command and ((not scene and #corners==0) or now<due) then return end
    due=now+(scene and 0.08 or 1)
    local ok,e=pcall(step,command)
    if not ok then
        log("fault "..tostring(e))
        if scene then stop("setup failed - check vise.log") else say("PG | Check vise.log") end
    end
end)
if vise.on_unload then vise.on_unload(function() closePanel() if n.available() then stop("unload") end end) end
log("0.7.1 ready | F4 native list | debug menu | phone_comms="..tostring(linked))
