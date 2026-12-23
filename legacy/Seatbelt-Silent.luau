-- Seatbelt silent 0.1 | GTA VI 1.0.2.1 VISE | press K once seated
-- Turn off before removing or reloading. Does not change controls or health.
local KEY="K"
local FLAG=6
local n=vise.native
local call=n.call
local function log(s) vise.log("[Seatbelt] "..s) end
local function valid(h)
    return h and n.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST","h->b",h)
end
local function read(p) return call("0x376D4AEC811ACEE7","h,i32->b",p,FLAG) end
local function set(p,value) call("0x40BE3B9CE6EC01B3","h,i32,b->",p,FLAG,value) end
local changed={}
local vehicle,owner
local function restore(p)
    if valid(p) and read(p) then set(p,false) end
    changed[p]=nil
end
local function clear()
    for p in pairs(changed) do
        local ok,e=pcall(restore,p)
        if not ok then log("restore error "..tostring(e)) end
    end
    vehicle=nil owner=nil
end
local nextCheck=0
local function tick(dt)
    local pressed=vise.input.just_pressed(KEY)
    if not vehicle and not pressed then return end
    nextCheck=nextCheck-dt
    if not pressed and nextCheck>0 then return end
    nextCheck=0.15
    local p=call("PLAYER::PLAYER_PED_ID","->h")
    local v=valid(p) and call("0xE5D157829F6B52FE","h,b->h",p,false)
    if vehicle and (v~=vehicle or p~=owner or pressed) then
        clear() log("released") return
    end
    if not valid(v) then clear() return end
    local passengers=math.min(15,math.max(0,call("0xEA19D1F9563AA0E3","h->i32",v)))
    local seats={}
    for i=-1,passengers-1 do
        local occupant=call("0x8F49AC9944BF22DD","h,i32->h",v,i)
        if valid(occupant) then seats[occupant]=true end
    end
    if not seats[p] then
        clear() log("no player in seat") return
    end
    for h in pairs(changed) do if not seats[h] then restore(h) end end
    local total,enabled=0,0
    for h in pairs(seats) do
        total=total+1
        if not read(h) then
            changed[h]=true
            set(h,true)
        end
        if read(h) then enabled=enabled+1 end
    end
    if not vehicle then
        log(string.format("flag 6 confirmed on %d/%d occupants",enabled,total))
        if not read(p) then clear() return end
        vehicle=v owner=p
    end
end
local stopped=false
vise.on_tick(function(dt)
    if stopped or not n.available() then return end
    local ok,e=pcall(tick,dt)
    if not ok then clear() stopped=true log("stopped "..tostring(e)) end
end)
log("loaded silent | "..KEY)
