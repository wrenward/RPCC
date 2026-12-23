-- RPCC visual-only test. Native names, hashes and test pack from
-- https://github.com/ragetools/vi-natives (PED / _IS_BLOODY), build 1.0.2.1.
local n=vise.native
local call=n.call
local function log(msg) vise.log("[RPCC Wound] "..msg) end
local states={}
local t,nextScan=0,0
local function read(...)
    local ok,v=pcall(call,...)
    if ok then return v end
    return nil
end
local function eligible(h,p)
    return h and h~=p and n.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST","h->b",h)
        and call("PED::IS_PED_HUMAN","h->b",h)==true
        and call("PED::IS_PED_A_PLAYER","h->b",h)==false
        and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==false
end
local function bone(h)
    if not buffer then return "?" end
    local b=buffer.create(32)
    if read("PED::GET_PED_LAST_DAMAGE_BONE","h,buf->b",h,b) then
        local raw=buffer.readi32(b,0)
        local index=read("0x41A551CEC0BD72F7","h,i32->i32",h,raw)
        return tostring(raw).." skeletonIndex="..tostring(index)
    end
    return "?"
end
local function bloody(h) return tostring(read("0xE63EAC6E775AA9B4","h->b",h)) end
local function inspect(h)
    local m=call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
    local dead=call("ENTITY::IS_ENTITY_DEAD","h,b->b",h,false)
    local r=states[h]
    if not r or r.model~=m or t-r.seen>2 then
        local key=7
        for i=1,#h do key=(key*131+h:byte(i))%2147483647 end
        r={model=m,done=dead,key=string.format("%08x",key)}
        states[h]=r
    end
    r.seen=t
    if r.check and t>=r.check then
        log("readback #"..r.key.." bloody="..bloody(h))
        r.check=nil
    end
    if r.done then return end
    if not dead then
        local hp=read("ENTITY::GET_ENTITY_HEALTH","h->i32",h)
        if hp and r.hp and r.hp-hp>=10 then
            log("injury #"..r.key.." hp="..r.hp..">"..hp.." lastBone="..bone(h).." bloody="..bloody(h))
        end
        r.hp=hp
        return
    end
    r.done=true
    local cause=read("PED::GET_PED_CAUSE_OF_DEATH","h->u32",h)
    local gun=nil
    if cause and cause~=0 then gun=read("0x114246A28FA41D68","u32->b",cause) end
    local before=bloody(h)
    log("death #"..r.key.." cause="..tostring(cause).." firearm="..tostring(gun).." lastBone="..bone(h).." bloody="..before)
    if gun==true and before=="false" then
        call("0x7734F6C0B9206E78","h,u32,f32,f32->",h,0xFA2CAD42,0.0,1.0)
        log("pack requested #"..r.key.." now="..bloody(h))
        r.check=t+0.8
    end
end
local function scan(set,p,x,y,z)
    call("0xF9ACE1E1A64A83B4","v3,f32,i32,i32->i32",x,y,z,35.0,set,1)
    local count=call("0x539FE756AA0D1C8A","i32->i32",set)
    local checked=0
    for i=0,math.min(64,count)-1 do
        local item=call("0xF05489EDD8A5D1D3","i32,i32->i32",i,set)
        local h=call("0xBF98232BC004EAAC","i32->h",item)
        if eligible(h,p) then
            inspect(h)
            checked=checked+1
            if checked>=24 then break end
        end
    end
end
local function step()
    if not n.available() or not vise.gameui or not vise.gameui.mission_flag then states={} return end
    local flag=vise.gameui.mission_flag()
    if flag~=false and flag~=0 then states={} return end
    local p=call("PLAYER::PLAYER_PED_ID","->h")
    if not p or not n.handle_valid(p) then states={} return end
    for h,r in pairs(states) do if t-r.seen>2 then states[h]=nil end end
    local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",p,true)
    local set=call("0xCCDFF9A55E50E9F7","b->i32",true)
    if not set or set<0 then return end
    local ok,err=pcall(scan,set,p,x,y,z)
    call("0xEFAB646D8ED43960","i32->",set)
    if not ok then error(err) end
end
vise.on_tick(function(dt)
    t=t+dt
    if t<nextScan then return end
    nextScan=t+0.25
    local ok,err=pcall(step)
    if not ok then nextScan=math.huge log("disabled "..tostring(err)) end
end)
log("0.2 | ambient free roam | 35m | visual only")
