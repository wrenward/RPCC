-- Persistent Sling 0.1 | VISE Luau | GTA VI 1.0.2.1 story mode
-- Cosmetic experiment. No inventory edits, spawned copies, UI or keybinds.
local n=vise.native
local call=n.call
local ped,active,tracked=nil,false,nil
local age,delay,clock=0,0,0
local messages={}
local function log(s) vise.log("[Sling 0.1] "..s) end
local function once(k,s)
    if not messages[k] then messages[k]=true log(s) end
end
local function valid(h)
    return h and n.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST","h->b",h)
end
local function object(i)
    local h=call("0x650F4A03C4C6F56C","h,i32->h",ped,i)
    if h~=ped and valid(h) then return h end
    return nil
end
local function model(h) return call("0x6DEF2C9A2589560C","h->u64",h) end
local function visible(h) return call("0x805BFB3500369134","h->b",h) end
local sizes={}
local function length(m)
    if sizes[m] then return sizes[m] end
    local low,high=buffer.create(32),buffer.create(32)
    call("0x2FAB58182347222A","u64,buf,buf->",m,low,high)
    local size=0
    for i=0,8,4 do
        size=math.max(size,buffer.readf32(high,i)-buffer.readf32(low,i))
    end
    if size>0 then sizes[m]=size end
    return size
end
local function learn()
    local best=nil
    -- Experimental slot range. Omit slot zero (possible active hand).
    for i=1,10 do
        local h=object(i)
        if h then
            local m=model(h)
            local size=length(m)
            local shown=visible(h)
            local key=tostring(i).."/"..tostring(m).."/"..tostring(shown)
            once(key,string.format("slot %d model %s extent %.3f visible %s",i,tostring(m),size,tostring(shown)))
            if shown and size>=0.48 and size<=2.0 and (not best or best.size<size) then
                best={slot=i,model=m,size=size,entity=h}
            end
        end
    end
    if best then
        if not tracked or tracked.slot~=best.slot or tracked.model~=best.model then
            log("tracking slot "..best.slot.." model "..tostring(best.model))
        end
        tracked=best
        age=0
    elseif age>1.0 then tracked=nil end
end
local lastState=nil
local function maintain()
    if not tracked then return end
    local i=tracked.slot
    local h=object(i)
    if h and model(h)~=tracked.model then
        log("slot now holds a different model, stopped")
        tracked=nil
        return
    end
    local state=h and (visible(h) and "visible" or "hidden") or "missing"
    if state~=lastState then
        once("state"..i..state,"vehicle slot "..i.." before request: "..state)
        lastState=state
    end
    if state=="visible" then return end
    if state=="missing" and clock<delay then return end
    delay=clock+0.15
    call("0xA3F368F3981DE533","h,i32,b->",ped,i,true)
    local after=object(i)
    if after and model(after)==tracked.model then
        if not visible(after) then
            call("0x37B27ED0E86B4B03","h,b->",after,true)
        end
        local result=tostring(visible(after))
        once("after"..result,"after request visible="..result)
    else
        once("gone","no matching entity after visibility request")
    end
end
local nextLearn=0
local function tick(dt)
    clock=clock+dt
    age=age+dt
    local p=call("PLAYER::PLAYER_PED_ID","->h")
    if not valid(p) then ped=nil tracked=nil active=false return end
    if p~=ped then
        ped=p tracked=nil active=false nextLearn=0 messages={} lastState=nil
    end
    local v=call("0xE5D157829F6B52FE","h,b->h",ped,false)
    local inside=valid(v)
    if not inside then
        local ok,entering=pcall(call,"0xA8DDB87144F9D4D4","h->b",ped)
        if ok then inside=entering else once("entry","entry check unavailable: "..tostring(entering)) end
    end
    if inside then
        if not active then
            active=true lastState=nil delay=0
            log(tracked and ("entry with slot "..tracked.slot) or "entry without a visible long model")
        end
        maintain()
    else
        if active then
            active=false tracked=nil nextLearn=clock+0.15
            log("exit, vanilla visibility resumed")
        end
        if clock>=nextLearn then nextLearn=clock+0.2 learn() end
    end
end
local stopped=false
vise.on_tick(function(dt)
    if stopped or not n.available() then return end
    local ok,err=pcall(tick,dt)
    if not ok then stopped=true log("stopped: "..tostring(err)) end
end)
log("loaded | vehicle visibility only")
