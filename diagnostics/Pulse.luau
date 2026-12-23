-- Pulse 0.1 | VISE offline diagnostic. No writes, NPC scans or input hooks.
-- Log health changes per game tick. One change can include multiple hits.
local n=vise.native
local call=n.call
local elapsed,last,previous,stopped=0,nil,nil,false
local function log(msg) vise.log("[Pulse] "..msg) end
local function observe()
    local p=call("PLAYER::PLAYER_PED_ID","->h")
    if not p or not n.handle_valid(p) or not call("ENTITY::DOES_ENTITY_EXIST","h->b",p) then
        last,previous=nil,nil
        return
    end
    local hp=call("ENTITY::GET_ENTITY_HEALTH","h->i32",p)
    if type(hp)~="number" then error("missing HP") end
    if p~=last then
        log(string.format("%.3fs start HP %d",elapsed,hp))
    elseif hp~=previous then
        log(string.format("%.3fs HP %d -> %d (%+d)",elapsed,previous,hp,hp-previous))
    end
    last,previous=p,hp
end
vise.on_tick(function(dt)
    if stopped or not n.available() then return end
    elapsed=elapsed+dt
    local ok,err=pcall(observe)
    if not ok then stopped=true log("stopped "..tostring(err)) end
end)
log("0.1 loaded | health only")
