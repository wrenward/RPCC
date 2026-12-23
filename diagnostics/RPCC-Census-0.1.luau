-- RPCC Census | independent read-only samples, up to 16 nearby humans
local n=vise.native
local call=n.call
local now,due,faults=0,0,0
local tracked,queue={},{}
local function read(k,s,...)
    local ok,x=pcall(call,k,s,...)
    if ok and x~=nil then return tostring(x) end
    return "?"
end
local function valid(p) return p and n.handle_valid(p) and call("ENTITY::DOES_ENTITY_EXIST","h->b",p) end
local function id(h)
    local k=7
    for i=1,#h do k=(k*131+h:byte(i))%2147483647 end
    return string.format("%08x",k)
end
local function collect(set,p)
    local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",p,true)
    call("0xF9ACE1E1A64A83B4","v3,f32,i32,i32->i32",x,y,z,45.0,set,1)
    local count=call("0x539FE756AA0D1C8A","i32->i32",set)
    local list,seen={},{}
    for i=0,math.min(64,count)-1 do
        local item=call("0xF05489EDD8A5D1D3","i32,i32->i32",i,set)
        local h=call("0xBF98232BC004EAAC","i32->h",item)
        if h~=p and valid(h) and not seen[h] and call("PED::IS_PED_HUMAN","h->b",h) then
            seen[h]=true
            local a,b,c=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
            list[#list+1]={h=h,x=a,y=b,z=c,d=(a-x)^2+(b-y)^2+(c-z)^2}
        end
    end
    table.sort(list,function(a,b)return a.d<b.d end)
    return list
end
local function gap(a,b)return (a.x-b.x)^2+(a.y-b.y)^2+(a.z-b.z)^2 end
local function sample()
    local p=call("PLAYER::PLAYER_PED_ID","->h")
    if not valid(p) then tracked={} return end
    local set=call("0xCCDFF9A55E50E9F7","b->i32",true)
    if not set or set<0 then return end
    local ok,list=pcall(collect,set,p)
    call("0xEFAB646D8ED43960","i32->",set)
    if not ok then error(list) end
    local keep={}
    local clock=read("CLOCK::GET_CLOCK_HOURS","->i32").."."..read("CLOCK::GET_CLOCK_MINUTES","->i32")
    for i=1,math.min(#list,16) do
        local a=list[i]
        local h=a.h
        local near,range=nil,64
        for _,b in ipairs(list) do
            if b~=a and gap(a,b)<range then near,range=b.h,gap(a,b) end
        end
        local v=call("0xE5D157829F6B52FE","h,b->h",h,false)
        local state=table.concat({
            "model="..read("ENTITY::GET_ENTITY_MODEL","h->u64",h),
            "group="..read("PED::GET_PED_RELATIONSHIP_GROUP_HASH","h->i32",h),
            "scenario="..read("0xAA78625DD2FA8E44","h->i32",h),
            "toPlayer="..read("PED::GET_RELATIONSHIP_BETWEEN_PEDS","h,h->i32",h,p),
            "flee="..read("PED::IS_PED_FLEEING","h->b",h),
            "combat="..read("PED::IS_PED_IN_COMBAT","h,h->b",h,p),
            "car="..(valid(v) and id(v) or "-")}," ")
        local prev=tracked[h]
        if not prev or state~=prev.state or now-prev.t>=10 then
            local info=table.concat({
                "personality="..read("0xD7A983AE08CAD2D6","h->i32",h),
                "interaction="..read("0x4507736D2852C381","h->i32",h),
                "default="..read("PED::GET_PED_RELATIONSHIP_GROUP_DEFAULT_HASH","h->i32",h),
                "movement="..read("PED::GET_PED_COMBAT_MOVEMENT","h->i32",h),
                "range="..read("PED::GET_PED_COMBAT_RANGE","h->i32",h),
                "accuracy="..read("PED::GET_PED_ACCURACY","h->i32",h),
                "missionEntity="..read("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h),
                "peer="..(near and id(near) or "-"),
                "toPeer="..(near and read("PED::GET_RELATIONSHIP_BETWEEN_PEDS","h,h->i32",h,near) or "-")}," ")
            queue[#queue+1]=string.format("[RPCC Census] %.2f id=%s clock=%s xyz=%.1f,%.1f,%.1f %s %s",now,id(h),clock,a.x,a.y,a.z,state,info)
            prev={state=state,t=now}
        end
        keep[h]=prev
    end
    tracked=keep
end
vise.on_tick(function(dt)
    now=now+dt
    if now>=due and n.available() and faults<4 and #queue==0 then
        due=now+1.25
        local ok,e=pcall(sample)
        if not ok then faults=faults+1 vise.log("[RPCC Census] fault "..tostring(e)) end
    end
    for i=1,math.min(4,#queue) do vise.log(table.remove(queue,1)) end
end)
vise.log("[RPCC Census] 0.1 ready")
