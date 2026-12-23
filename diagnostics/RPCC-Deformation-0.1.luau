-- RPCC Deformation 0.1 | VISE story mode | observer only, including missions.
-- Times are elapsed script seconds. Durations are sampled, not engine timestamps.
local n=vise.native
local call,fmt=n.call,string.format
local now,nextScan,nextRead,nextReport=0,0,0,0
local tracked,queue={},{}
local dropped,errors,events=0,0,0
local function bit(x) if x==nil then return "?" end return x and "1" or "0" end
local function optional(...)
    local ok,x=pcall(call,...)
    if ok then return x end
    return nil
end
local function num(x) return type(x)=="number" and fmt("%.4f",x) or "?" end
local function valid(h)
    return h and n.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST","h->b",h)
end
local function id(h)
    local k=7
    for i=1,#h do k=(k*131+h:byte(i))%2147483647 end
    return fmt("%08x",k)
end
local function emit(msg)
    if #queue>=96 then dropped=dropped+1 return end
    queue[#queue+1]=fmt("[RPCC Deformation] %.3f %s",now,msg)
end
local function collect(set,x,y,z,car)
    local list,seen={},{}
    local function add(v)
        if not valid(v) or seen[v] then return end
        seen[v]=true
        local a,b,c=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",v,true)
        local d=(x-a)^2+(y-b)^2+(z-c)^2
        local old=tracked[v]
        local score=d
        if v==car then score=-2
        elseif old and (old.start or old.up or old.after) and d<10000 then score=-1 end
        list[#list+1]={v=v,score=score}
    end
    add(car)
    call("0xF9ACE1E1A64A83B4","v3,f32,i32,i32->i32",x,y,z,90.0,set,2)
    local count=call("0x539FE756AA0D1C8A","i32->i32",set)
    for i=0,math.min(count,96)-1 do
        local item=call("0xF05489EDD8A5D1D3","i32,i32->i32",i,set)
        add(call("0xE8C8E64C1A873751","i32->h",item))
    end
    table.sort(list,function(a,b)return a.score<b.score end)
    return list
end
local function finish(r,why)
    if r.start or r.up or r.after then
        emit(fmt("cut id=%s why=%s hitFor=%.2f invertedFor=%.2f %s",r.id,why,
            r.start and now-r.start or 0,r.up and now-r.up or 0,r.last and r.last.text or ""))
    end
end
local function scan()
    local p=call("PLAYER::PLAYER_PED_ID","->h")
    if not valid(p) then
        for _,r in pairs(tracked) do finish(r,"no_player") end
        tracked={} return
    end
    local car=call("0xE5D157829F6B52FE","h,b->h",p,false)
    local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",p,true)
    local set=call("0xCCDFF9A55E50E9F7","b->i32",true)
    if not set or set<0 then return end
    local ok,list=pcall(collect,set,x,y,z,car)
    call("0xEFAB646D8ED43960","i32->",set)
    if not ok then error(list) end
    local keep={}
    for i=1,math.min(16,#list) do
        local v=list[i].v
        local m=call("ENTITY::GET_ENTITY_MODEL","h->u64",v)
        local r=tracked[v]
        if not r or r.model~=m then
            r={id=id(v),model=m,mass=optional("ENTITY::_GET_ENTITY_MASS","h->f32",v)}
        end
        r.player=v==car
        r.script=optional("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",v)
        keep[v]=r
    end
    for v,r in pairs(tracked) do if keep[v]~=r then finish(r,"scan") end end
    tracked=keep
end
local function sample(v,r,mission)
    if not valid(v) or call("ENTITY::GET_ENTITY_MODEL","h->u64",v)~=r.model then
        finish(r,"invalid") tracked[v]=nil return
    end
    local b=call("VEHICLE::GET_VEHICLE_BODY_HEALTH","h->f32",v)
    local e=call("VEHICLE::GET_VEHICLE_ENGINE_HEALTH","h->f32",v)
    local d=optional("VEHICLE::_GET_VEHICLE_PERMANENT_DEFORMATION","h->f32",v)
    local hit=call("ENTITY::HAS_ENTITY_COLLIDED_WITH_ANYTHING","h->b",v)
    local roof=call("ENTITY::IS_ENTITY_UPSIDEDOWN","h->b",v)
    local x,y,z=call("ENTITY::GET_ENTITY_VELOCITY","h,i32->v3",v,-1)
    local speed=3.6*math.sqrt(x*x+y*y+z*z)
    local prev=r.last
    local tags={}
    local function tag(s) tags[#tags+1]=s end
    local changed=prev and (math.abs(prev.b-b)>=0.002 or math.abs(prev.e-e)>=0.005
        or (d and prev.d and math.abs(d-prev.d)>=0.002))
    if not prev and (r.player or r.script or roof or hit or b<0.999 or e<0.999 or (d and d>0.001)) then tag("first") end
    if roof and not r.up then r.up=now tag(prev and "inverted" or "found_inverted")
    elseif not roof and r.up then tag(fmt("upright_%.2fs",now-r.up)) r.up=nil r.after=now+0.8 end
    if hit and not r.start then
        r.start=now tag(prev and "hit" or "found_hit")
    elseif not hit and r.start then
        tag(fmt("clear_%.2fs",now-r.start)) r.start=nil r.after=now+0.8
    end
    if prev and prev.e>0.001 and e<=0.001 then tag("engine_out") end
    if changed then
        r.after=now+0.8
        if now>=(r.nextChange or 0) then tag("change") r.nextChange=now+0.3 end
    end
    if r.after and now>=r.after then tag("late") r.after=nil end
    local cur={b=b,e=e,d=d,t=now,speed=speed}
    local function describe(q)
        return fmt("%.3f/%.1f/%s/%s/%s",q.t,q.speed,num(q.b),num(q.e),num(q.d))
    end
    if #tags>0 then
        events=events+1
        local a,f,c=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",v,true)
        cur.text="now="..describe(cur)
        emit(fmt("%s id=%s model=%s kg=%s player=%s script=%s mission=%s xyz=%.1f,%.1f,%.1f hit=%s roof=%s before=%s %s",
            table.concat(tags,"+"),r.id,tostring(r.model),num(r.mass),bit(r.player),bit(r.script),bit(mission),
            a,f,c,bit(hit),bit(roof),prev and describe(prev) or "-",cur.text))
    end
    r.last=cur
end
local function fault(err)
    errors=errors+1
    if errors<=3 then emit("fault "..tostring(err)) end
end
local function tick()
    if now>=nextScan then nextScan=now+0.32 scan() end
    if now<nextRead then return end
    nextRead=now+0.095
    local mission=nil
    if vise.gameui and vise.gameui.mission_flag then
        local ok,m=pcall(vise.gameui.mission_flag)
        if ok then mission=m==true or m==1 end
    end
    local count=0
    for v,r in pairs(tracked) do
        count=count+1
        local ok,err=pcall(sample,v,r,mission)
        if not ok then tracked[v]=nil fault(err) end
    end
    if now>=nextReport then
        nextReport=now+30
        emit(fmt("summary mission=%s tracked=%d events=%d dropped=%d faults=%d",bit(mission),count,events,dropped,errors))
    end
end
vise.on_tick(function(dt)
    now=now+dt
    if n.available() then
        if dt>0.5 then
            for _,r in pairs(tracked) do finish(r,"gap") end
            tracked={} nextScan=0
        end
        local ok,err=pcall(tick)
        if not ok then fault(err) nextScan=now+1 end
    end
    for i=1,math.min(6,#queue) do vise.log(table.remove(queue,1)) end
end)
emit("loaded 0.1 | read only | before/now=t/kmh/body/engine/deform")
