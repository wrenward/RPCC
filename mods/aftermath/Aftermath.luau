-- Aftermath 0.2 | VISE GTA VI 1.0.2.1 | free-roam test, session only
-- Keep a single copy installed. No menus, buttons, spawned replicas or save writes.
local CITY_HOURS,REMOTE_HOURS=24,72
local AWAY=300
local CAP=16
local n=vise.native
local call=n.call
local now,minutes,previous,scanAt,summaryAt=0,0,nil,0,0
local held,pending,warned={},{},{}
local function log(msg) vise.log("[Aftermath] "..msg) end
local function warn(key,e)
    if not warned[key] then warned[key]=true log(key.." error "..tostring(e)) end
end
local function valid(v)
    return v and n.handle_valid(v) and call("ENTITY::DOES_ENTITY_EXIST","h->b",v)
end
local function model(v) return call("0x6DEF2C9A2589560C","h->u64",v) end
local function pos(v) return call("ENTITY::GET_ENTITY_COORDS","h,b->v3",v,true) end
local function speed(v) return call("0x5ACC207E04945AEF","h->f32",v) end
local function clock()
    local day=call("0x804CFF89B22FD2B3","->i32")
    local hour=call("0x3D4E6E6637D30DF7","->i32")
    local minute=call("0x47DC2440B1E9DDCE","->i32")
    local stamp=(day%7)*1440+hour*60+minute
    if previous then
        local delta=(stamp-previous)%10080
        if delta<=5040 then minutes=minutes+delta else log("backward clock shift ignored") end
    end
    previous=stamp
end
local function collect(set,x,y,z)
    call("0xF9ACE1E1A64A83B4","v3,f32,i32,i32->i32",x,y,z,65,set,2)
    local cars={}
    for i=0,math.min(128,call("0x539FE756AA0D1C8A","i32->i32",set))-1 do
        local item=call("0xF05489EDD8A5D1D3","i32,i32->i32",i,set)
        local v=call("0xE8C8E64C1A873751","i32->h",item)
        if valid(v) then cars[v]=true end
    end
    return cars
end
local function scan(x,y,z)
    local set=call("0xCCDFF9A55E50E9F7","b->i32",true)
    if not set or set<0 then error("itemset unavailable") end
    local ok,cars=pcall(collect,set,x,y,z)
    call("0xEFAB646D8ED43960","i32->",set)
    if not ok then error(cars) end
    return cars
end
local function road(v,x,y,z)
    return call("0x03AC94F6EDA40B54","v3,h->b",x,y,z,v)
end
local function zone(v,x,y,z)
    if road(v,x,y,z) then return "road",CITY_HOURS end
    for i=0,7 do
        local a=i*math.pi/4
        if road(v,x+4*math.cos(a),y+4*math.sin(a),z) then return "roadside",CITY_HOURS end
    end
    return "offroad",REMOTE_HOURS
end
local function wreck(v)
    local body=call("0x81CC3E91BDEEC47A","h->f32",v)
    local engine=call("0xBC4DDF7E6F240053","h->f32",v)
    return body<=0.75 or engine<=0.15 or
        ((body<0.98 or engine<0.98) and not call("0xF09D8C864792D64E","h,b,b->b",v,false,false))
end
local function empty(v)
    return not valid(call("0x8F49AC9944BF22DD","h,i32->h",v,-1))
        and call("0x8832864DA60C0E9A","h->i32",v)==0
end
local function attached(v) return call("0x40A63F48119529C5","h->b",v) end
local function ours(v) return call("0x341ECCCD9DD4E67F","h->b",v) end
local function population(v) return call("0x492847A4521D779D","h->i32",v) end
local function byref(id,v)
    assert(type(v)=="string" and #v==16,"unexpected vehicle handle")
    local ref=buffer.create(16)
    buffer.writestring(ref,0,v)
    call(id,"buf->",ref)
end
local stats={}
local function skip(k) stats[k]=(stats[k] or 0)+1 return false end
local function shortID(h)
    local k=7
    for i=1,#h do k=(k*131+h:byte(i))%2147483647 end
    return string.format("%08x",k)
end
local function personal(p)
    local pc=call("PERSCHAR::_GET_PERSCHAR_INDEX_FROM_PED_INDEX","h->h",p)
    if n.handle_valid(pc) then return call("PERSCHAR::_GET_PERSCHAR_VEHICLE","h->h",pc) end
end
local function claim(v,current,home)
    if v==current or v==home or held[v] or speed(v)>0.6 or not wreck(v) then pending[v]=nil return false end
    if not pending[v] then pending[v]=now return false end
    if now-pending[v]<0.7 then return false end
    local pop=population(v)
    if pop<1 or pop>6 then
        if not warned[pop] then warned[pop]=true log("skipping unverified population "..pop) end
        return skip("pop"..pop)
    end
    if call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",v) or ours(v) then return skip("protected") end
    if attached(v) then return skip("attached") end
    if not empty(v) then pending[v]=now return skip("occupied") end
    local x,y,z=pos(v)
    local area,hours=zone(v,x,y,z)
    local r={m=model(v),x=x,y=y,z=z,area=area,started=minutes,due=minutes+hours*60}
    call("0xF7D1A79123E63D77","h,b,b->",v,true,true)
    if not ours(v) then pending[v]=nil return skip("claim_unconfirmed") end
    held[v]=r pending[v]=nil
    r.pop=population(v)
    log("registered id="..shortID(v).." pop="..pop.." "..area.." "..hours.."h model="..tostring(r.m).." owned="..tostring(ours(v)))
    return true
end
local function maintain(v,r,current,px,py,pz,home)
    if not valid(v) or model(v)~=r.m then
        log("lost before cleanup id="..shortID(v).." "..r.area.." age="..(minutes-r.started).."min")
        held[v]=nil return
    end
    if not ours(v) or population(v)~=r.pop then
        held[v]=nil log("ownership changed; leaving intact") return
    end
    if v==current or v==home or attached(v) or not empty(v) or not wreck(v) then
        byref("0xBE729DC69D64058B",v)
        held[v]=nil log("released without deletion") return
    end
    if speed(v)>0.6 then return end
    local x,y,z=pos(v)
    if (x-r.x)^2+(y-r.y)^2+(z-r.z)^2>16 then
        local area,hours=zone(v,x,y,z)
        r.area,r.due,r.x,r.y,r.z=area,r.started+hours*60,x,y,z
    end
    if minutes<r.due or (x-px)^2+(y-py)^2+(z-pz)^2<AWAY^2 then return end
    if call("0x272487E09EC3EA2A","h->b",v) then return end
    -- Release to the engine instead of force-deleting a world vehicle.
    byref("0xBE729DC69D64058B",v)
    held[v]=nil
    log("expired id="..shortID(v).." released "..r.area.." age="..(minutes-r.started))
end
local function tick(dt)
    now=now+dt
    if now<scanAt then return end
    scanAt=now+0.75
    local p=call("PLAYER::PLAYER_PED_ID","->h")
    if not valid(p) then return end
    clock()
    local x,y,z=pos(p)
    local current=call("0xE5D157829F6B52FE","h,b->h",p,false)
    local home=personal(p)
    local total,seen=0,0
    for v,r in pairs(held) do
        local ok,e=pcall(maintain,v,r,current,x,y,z,home)
        if not ok then warn("maintenance",e) end
        if held[v] then total=total+1 end
    end
    if vise.gameui and vise.gameui.mission_flag and vise.gameui.mission_flag()==true then pending={} return end
    local cars=scan(x,y,z)
    for v in pairs(pending) do if not cars[v] then pending[v]=nil end end
    for v in pairs(cars) do
        seen=seen+1
        if total<CAP and not held[v] then
            local ok,result=pcall(claim,v,current,home)
            if not ok then warn("claim",result) end
            if held[v] then total=total+1 end
        end
    end
    if now>=summaryAt then
        log(string.format("elapsed=%dmin nearby=%d tracked=%d/%d",minutes,seen,total,CAP))
        local reasons={}
        for k,c in pairs(stats) do reasons[#reasons+1]=k.."="..c end
        if #reasons>0 then log("skipped scans "..table.concat(reasons," ")) end
        stats={}
        summaryAt=now+15
    end
end
vise.on_tick(function(dt)
    if not n.available() then return end
    local ok,e=pcall(tick,dt)
    if not ok then warn("tick",e) end
end)
log("0.2 loaded | 24h roads / 72h remote | 300m + offscreen")
