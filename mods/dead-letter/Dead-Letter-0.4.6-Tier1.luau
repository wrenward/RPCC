-- Dead Letter 0.4.6 | Tier 1. Story Mode 1.0.2.1 / VISE 0.9.7. Test on a separate save.
-- See RPCC-docs/2026-12-22-tier1.md for data sources and migration.
local NPC=require("npc_director")
local native=vise.native
local call=native.call
local ui=vise.gameui
local phone=ui.phone
local key="RPCCDLIntake1"
local gen,number,contact,who,ped,state
local elapsed,nextTick,free,last,readyAt=0,0,0,nil,0
local expected,deadline,retry,held=nil,nil,0,false

local line={J={"I'll take it.","No thanks.","Job's done.","It's done."},
    L={"I'm in.","I'll pass.","It's handled.","Done."}}
local thanks="good job. i'll be in touch."
local function log(s) vise.log("[DL tier1] "..s) end
local function bytes(s)
    local b=buffer.create(#s+1)
    buffer.writestring(b,0,s)
    return b
end
local function opt(...)
    local ok,x=pcall(call,...)
    if ok then return x end
    return nil
end
local smsNative={SEND="VISE::_SMS_SEND",SET_REPLIES="VISE::_SMS_SET_REPLIES",POLL_REPLY="VISE::_SMS_POLL_REPLY"}
local function sms(name,sig,...)
    local ok,r=pcall(call,smsNative[name],sig,contact,...)
    if not ok or type(r)~="number" then error(name.." failed "..tostring(r)) end
    return r
end
local function send(text,direction)
    -- Zero stock hash keeps this temporary. Do not call _ADD_TEXT_MESSAGE.
    local id=sms("SEND","u32,buf,i32,u32->u32",bytes(text),direction,0)
    assert(id>0,"SEND returned "..tostring(id))
    log("SEND id="..id.." direction="..direction)
end
local function choices(blob,count)
    local accepted=sms("SET_REPLIES","u32,buf->i32",bytes(blob))
    assert(accepted==count,"SET_REPLIES returned "..accepted.." expected "..count)
    log("reply count="..accepted)
end
local icon
local function portrait()
    if icon then return icon end
    local upload=vise.gameui.picture_rgba
    if type(upload)~="function" then return nil end
    local rows={}
    for y=0,95 do
        local row={}
        for x=0,95 do
            local dx=x-47.5
            local edge=47.5-math.sqrt(dx*dx+(y-47.5)^2)
            local head=16-math.sqrt(dx*dx+(y-34)^2)
            local shoulders=34-math.sqrt(dx*dx+(y-90)^2)
            local f=math.min(1,math.max(0,math.max(head,shoulders)+0.5))
            row[x+1]=string.char(math.floor(158+83*f),math.floor(163+80*f),
                math.floor(171+75*f),math.floor(255*math.min(1,math.max(0,edge+0.5))))
        end
        rows[y+1]=table.concat(row)
    end
    local ok,key=pcall(upload,"RPCCUnknown01",96,96,table.concat(rows))
    if ok and key and key~=0 then icon=key end
    log("generic portrait="..tostring(icon or "unavailable"))
    return icon
end
local function clear()
    if contact then
        pcall(call,"VISE::_SMS_CLEAR_THREAD","u32->b",contact)
        pcall(phone.contact_remove,contact)
    end
    contact,who,ped=nil,nil,nil
end
-- Optional bridge cue, as in lib/phone_comms.luau on VISE 0.9.7.
local phoneSound="VISE::" .. "_PHONE_PLAY_SOUND"
local function alert(body)
    opt("VISE::_PHONE_NOTIFY","u32,buf,buf,buf,u32,u64,u32->u32",
        contact,bytes(number),bytes(number),bytes(body),0,icon or 0,6000)
    opt(phoneSound,"u32->b",0x175D347A)
end

local function current()
    local flag=ui.mission_flag()
    if flag~=false and flag~=0 then return end
    local hash=call("0x6BB683FC651CCE47","i32->u32",0)
    local c=hash==0x072B3FF4 and "J" or hash==0xD058819F and "L" or nil
    local h=call("PLAYER::PLAYER_PED_ID","->h")
    if c and h and native.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST","h->b",h)
        and not call("ENTITY::IS_ENTITY_DEAD","h,b->b",h,false) then return c,h end
end

-- Append only. Indices are stable save IDs. Site ranges determine the town.
local sites={
    {"bargain world, south port gellhorn. by the suitcases out front",-6354.45,2783.22,11.92,"pickup"},
    {"kingpin bowling, port gellhorn. outside",-6414.76,3215.65,5.5,"ride"},
    {"buck's pawn shop, port gellhorn. outside",-6421.3,3061.4,5.8,"pickup"},
    {"hamlet car wash. out front",-3002.6,-3243.7,10.1,"ride"},
    {"hamlet pawn shop. outside",-2549.67,-3622.09,9.3,"pickup"},
    {"hamlet pharmacy. outside",-2566.71,-3395.36,9.7,"ride"}
}
local names={"eddie","vince","sonny","marco","ray","otis","lou","frank"}
local roles={
    {"bouncer","0xF63449A8E51DB6A3"}, -- vise-validate: model-hash
    {"security guy","0xB6652B39F971B7F6"}, -- vise-validate: model-hash
    {"construction worker","0xF4EFA315032D7C0A"}, -- vise-validate: model-hash
    {"guy in sportswear","0x4554DD7544D4916D"}, -- vise-validate: model-hash
    {"delivery guy","0xDD98619BFD9F52B5"}, -- vise-validate: model-hash
    {"mechanic","0x203B84A16BA6BC77"}, -- vise-validate: model-hash
    {"mailman","0x73E2051847D2869A"} -- vise-validate: model-hash
}
local casting={{5,7,3,4},{1,2,4,3},{2,5,6,3},{6,3,4},{5,6,7,2},{7,4,3,5}}
local scenes={
    {"stand_cellphone","on his phone waiting for a pickup","waiting for his ride, always on his phone"},
    {"stand_smoke","smokes while he waits for the drop","smokes while he waits for his ride"},
    {"stand_armscrossed","waiting for a pickup, arms folded","waiting for his ride, arms folded"}
}
local function plan(round,owner,prev)
    local site=1
    if round>1 then
        local first=math.random(2)==1 and 1 or 4
        site=first+math.random(0,2)
        if site==prev then site=first+(site-first+1)%3 end
    end
    local pool=casting[site]
    return {round=round,owner=owner,phase="offer",site=site,name=math.random(#names),
        role=pool[math.random(#pool)],scene=math.random(#scenes),day=0}
end
local function offer()
    local lead=state.round==1 and "need work? " or "got another one. "
    return lead..(state.site<=3 and "port gellhorn" or "hamlet")..". 500 now, 1000 when it's done. u in?"
end
local function brief()
    local s=sites[state.site]
    return names[state.name]..", "..roles[state.role][1]..". "..s[1]..". "
        ..scenes[state.scene][s[5]=="pickup" and 2 or 3].."."
end
local function doneLine() return line[who][3+state.round%2] end
local function day()
    local t=call("CLOCK::_GET_SECONDS_SINCE_BASE_YEAR","->i32")
    return math.floor((t%4294967296)/86400)
end
local function encode()
    return table.concat({"T1",number,state.round,state.owner,state.phase,state.site,state.name,
        state.role,state.scene,state.day},"|")
end
local function commit(phase)
    state.phase=phase
    assert(ui.save_set(key,gen,encode())==true,"save staging failed")
    log(who and who.." "..encode() or encode())
end
local function finish(phase)
    state.day=day()+1
    commit(phase)
end
local function loadSave(g,data)
    state=nil
    gen,free,last,readyAt=g,0,nil,elapsed
    expected,deadline,retry,held=nil,nil,0,false
    if data==nil then return end
    if data:sub(1,3)=="T1|" then
        local num,r,o,p,s,n,m,a,d=data:match("^T1|(%d%d%d%-555%-01%d%d)|(%d+)|([JLZ])|(%a+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)$")
        local phases={offer=true,pass=true,due=true,check=true,active=true,confirmed=true,
            finaldue=true,finalcheck=true,done=true,void=true}
        assert(num and phases[p] and (o~="Z" or p=="offer" or p=="pass"),"bad tier record")
        number=num
        state={round=tonumber(r),owner=o,phase=p,site=tonumber(s),name=tonumber(n),
            role=tonumber(m),scene=tonumber(a),day=tonumber(d)}
        assert(sites[state.site] and names[state.name] and roles[state.role] and scenes[state.scene]
            and state.round>0 and encode()==data,"bad plan")
    else
        local num,j,l,o,p=data:match("^(%d%d%d%-555%-01%d%d)|(%a+)|(%a+)|([JLZ])|(%a+)$")
        assert(num and ((o=="Z" and p=="none") or (o~="Z" and (o=="J" and j or l)=="accepted"
            and (p=="due" or p=="check" or p=="paid"))),"unknown intake")
        number=num
        state=plan(1,o)
        if p=="paid" then
            local id,record,e=ui.save_get("RPCCDLPG01")
            assert(id==gen and not e,"prior job unavailable")
            local prefix=num.."|"..o.."|"
            if not record or record==prefix.."site" or record==prefix.."asked" then commit("active")
            else finish("void") end
        elseif p=="none" then commit("offer")
        else commit(p) end
    end
    held=state.phase=="check" or state.phase=="finalcheck"
    if held then log("unverified prior transfer | check BuckMe | no automatic reissue") end
end
-- One visit, one actor. Never serialize a game handle.
local cast=NPC.Director.new({auto_cleanup_on_unload=false})
local target,hash,attemptAt,tries,stamp=nil,nil,0,0,0
local X,Y,Z
local function valid(h)
    return h and native.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST","h->b",h)
end
local function distance(h)
    local x,y,z=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
    return math.sqrt((x-X)^2+(y-Y)^2+(z-Z)^2),math.abs(z-Z)
end
local function model(h) return call("ENTITY::GET_ENTITY_MODEL","h->u64",h) end
local function alive(h) return valid(h) and call("ENTITY::IS_ENTITY_DEAD","h,b->b",h,false)==false end

local function readStreet(set)
    call("0xF9ACE1E1A64A83B4","v3,f32,i32,i32->i32",X,Y,Z,26,set,1)
    local count=call("0x539FE756AA0D1C8A","i32->i32",set)
    assert(count>=0 and count<=64,"invalid or crowded itemset")
    local people,seen={},{}
    for i=0,count-1 do
        local item=call("0xF05489EDD8A5D1D3","i32,i32->i32",i,set)
        local h=call("0xBF98232BC004EAAC","i32->h",item)
        if valid(h) and not seen[h] then
            seen[h]=true
            if h~=ped then people[#people+1]=h end
        end
    end
    return people
end
local function street()
    local set=call("0xCCDFF9A55E50E9F7","b->i32",true)
    if not set or set<0 then return nil end
    local ok,list=pcall(readStreet,set)
    call("0xEFAB646D8ED43960","i32->",set)
    if not ok then log("scan unavailable "..tostring(list)) return nil end
    return list
end


local function ours(h)
    return valid(h) and h~=ped and call("PED::IS_PED_A_PLAYER","h->b",h)==false
        and tostring(model(h)):upper()==hash
end
local function closeScene(erase)
    if target then
        if not ours(target) then cast:untrack(target)
        elseif erase and alive(target) then cast:delete(target)
        else cast:release(target) end
    end
    cast:cleanup("release")
    target,hash,tries,attemptAt=nil,nil,0,0
end
local function landing()
    local buf=buffer.create(16)
    local dx=({0,3,-3})[tries]
    if not opt("PATH::GET_SAFE_COORD_FOR_PED","v3,b,buf,i32->b",X+dx,Y,Z,true,buf,0) then return end
    local x,y,z=buffer.readf32(buf,0),buffer.readf32(buf,4),buffer.readf32(buf,8)
    if (x-X)^2+(y-Y)^2<=(state.site==1 and 6 or 15)^2 and math.abs(z-Z)<2.5 then
        return x,y,z
    end
end
local function stage()
    tries+=1
    attemptAt=elapsed+10
    local x,y,z=landing()
    if not x then log("no walkable point") return end
    local m=roles[state.role][2]
    hash=assert(NPC.resolve_model_hash(m),"model unavailable"):upper()
    local before={}
    local function nearby(h)
        local a,b,c=call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
        return (a-x)^2+(b-y)^2+(c-z)^2<=2.5^2 and math.abs(c-z)<=1.5
    end
    local snapshot=street()
    if not snapshot then return end
    for _,h in ipairs(snapshot) do
        before[h]=true
        if nearby(h) then log("occupied landing") return end
    end
    local queued,unsafe=false,false
    local function candidates()
        local found={}
        local list=street()
        if not list or unsafe then unsafe=true return {} end
        for _,h in ipairs(list) do
            if not queued then before[h]=true
            elseif not before[h] and nearby(h) and ours(h) and alive(h)
                and call("INTERIOR::GET_INTERIOR_FROM_ENTITY","h->i32",h)==0 then
                table.insert(found,h)
            end
        end
        queued=true
        if #found>1 then unsafe=true end
        return #found==1 and found or {}
    end
    stamp=elapsed
    cast:spawn_async({model=m,x=x,y=y,z=z,heading=math.random()*6.28,behavior="none",
        snap_ground=false,search_radius=2.5,async_candidates=candidates,timeout_ms=4000},
        function(h,why)
            if not h then log("spawn deferred "..tostring(why)) return end
            target=h
            local pose=scenes[state.scene][1]
            local ok=NPC.set_scenario(h,pose,{duration_ms=-1})
            if not ok then opt("TASK::TASK_STAND_STILL","h,i32->",h,120000) end
            log(string.format("cast %s at %.2f %.2f %.2f %s requested=%s",hash,x,y,z,pose,tostring(ok)))
        end)
end
local function scene()
    local s=sites[state.site]
    X,Y,Z=s[2],s[3],s[4]
    local d=distance(ped)
    if target then
        if not ours(target) then
            closeScene(false)
            finish("void")
            log("identity lost")
        elseif call("ENTITY::IS_ENTITY_DEAD","h,b->b",target,false)==true then
            local src=opt("PED::GET_PED_SOURCE_OF_DEATH","h->h",target)
            local direct=src==ped
            local car=opt("0xE5D157829F6B52FE","h,b->h",ped,false)
            if car and src==car and valid(car) and opt("VEHICLE::GET_PED_IN_VEHICLE_SEAT","h,i32->h",car,-1)==ped then direct=true end
            if direct then commit("confirmed") else finish("void") end
            closeScene(false)
        elseif d>190 and distance(target)<95 then closeScene(true) end
    elseif d>145 then
        if tries>0 then closeScene(true) end
    elseif cast:pending_count()>0 then
        local dt=elapsed-stamp
        stamp=elapsed
        cast:tick(dt)
    elseif d<100 and elapsed>=attemptAt and tries<3 then
        stage()
        if tries==3 then log("last try this visit | leave 145 m to retry if no cast") end
    end
end
local function incoming(body)
    send(body,0)
    if type(phone.is_open)=="function" and not phone.is_open() then alert(body) end
end
local function replies()
    local t=line[who]
    if state.phase=="offer" then choices(t[1].."\n"..t[2],2)
    elseif state.phase=="active" or state.phase=="confirmed" then choices(doneLine(),1)
    else choices("",0) end
end
local function settle()
    if state.owner~=who or held or elapsed<retry then return end
    local final=state.phase=="finaldue" or state.phase=="finalcheck"
    local due,check,total=if final then "finaldue" else "due",if final then "finalcheck" else "check",if final then 1000 else 500
    if state.phase==due then
        retry=elapsed+5
        local room=opt("VISE::_BANK_ROOM","->i64")
        local before=opt("VISE::_GET_BANK_BALANCE","u32->i64",0)
        if type(room)~="number" or room<total or type(before)~="number" or before<0 then
            log("pending | room="..tostring(room).." balance="..tostring(before))
            return
        end
        local c,h=current()
        local g,v=ui.save_get(key)
        if c~=who or h~=ped or g~=gen or v~=encode() then return end
        commit(check)
        local amount=opt("VISE::_BANK_CREDIT","i64->i64",total)
        log("before="..before.." accepted="..tostring(amount))
        if amount==0 then commit(due) return end
        if amount~=total then
            held=true
            log("ambiguous or partial transfer | no automatic reissue")
            return
        end
        expected,deadline,retry=before+total,elapsed+15,elapsed
    end
    if state.phase==check and expected then
        local after=opt("VISE::_GET_BANK_BALANCE","u32->i64",1)
        if after==expected then
            expected,deadline=nil,nil
            if final then finish("done") else commit("active") end
            log("verified +"..total.." | "..who.." balance="..after)
            incoming(final and thanks or brief())
            replies()
        elseif elapsed>deadline then
            held=true
            log("unverified expected="..expected.." observed="..tostring(after).." | no automatic reissue")
        end
    end
end

local function bind(c,h,fresh)
    local id=phone.contact_add(number,nil,portrait(),nil,true,nil)
    if type(id)~="number" or id<=0 then readyAt=elapsed+2 return end
    contact,who,ped=id,c,h
    local phase=state.phase
    send(offer(),0)
    if fresh then alert(offer()) end
    if phase=="pass" then send(line[c][2],1)
    elseif phase~="offer" then
        send(line[c][1],1)
        if phase~="due" and phase~="check" then send(brief(),0) end
        if phase=="done" or phase=="finalcheck" or phase=="finaldue" then send(doneLine(),1) end
        if phase=="done" then send(thanks,0) end
    end
    replies()
end
local stopped=false
local function shutdown()
    closeScene(true)
    clear()
end
local function tick()
    if not native.available() then last=nil return end
    local g,data,why=ui.save_get(key)
    if type(g)~="number" or g<=0 or why then last=nil return end
    if g~=gen then
        -- On slot change the old handles are no longer trustworthy.
        if target then cast:untrack(target) target=nil end
        shutdown()
        loadSave(g,data)
    elseif state and data~=encode() then error("save changed outside Dead Letter") end
    local c,h=current()
    if contact and (c~=who or h~=ped) then shutdown() readyAt=elapsed+1 end
    if not c or elapsed<readyAt then last=nil return end
    local fresh=false
    if not state then
        if last then free+=math.min(elapsed-last,1) end
        last=elapsed
        if free<180 then return end
        local codes={"305","786","954","561","754","239"}
        number=string.format("%s-555-01%02d",codes[math.random(#codes)],math.random(0,99))
        state=plan(1,"Z")
        commit("offer")
        fresh=true
    end
    if state.owner~="Z" and state.owner~=c then return end
    if state.day>0 and day()>=state.day then
        shutdown()
        state=plan(state.round+1,state.owner,state.site)
        commit("offer")
        fresh=true
    end
    if not contact then bind(c,h,fresh) return end
    if state.phase=="active" then
        scene()
        if state.phase=="void" then replies() end
    end
    local phase=state.phase
    if phase=="due" or phase=="check" or phase=="finaldue" or phase=="finalcheck" then settle() return end
    if phase~="offer" and phase~="active" and phase~="confirmed" then return end
    local pick=sms("POLL_REPLY","u32,u32->i32,u32",4294967293)
    if phase=="offer" and (pick==0 or pick==1) then
        choices("",0)
        send(line[c][1+pick],1)
        if pick==1 then finish("pass") return end
        state.owner=c
        commit("due")
        settle()
    elseif phase~="offer" and pick==0 then
        choices("",0)
        send(doneLine(),1)
        if phase=="confirmed" then
            commit("finaldue")
            retry=elapsed+math.random(2,5)
        else
            log("unverified report | no transfer")
            replies()
        end
    end
end
vise.on_tick(function(dt)
    elapsed=elapsed+dt
    if stopped or elapsed<nextTick then return end
    nextTick=elapsed+0.15
    local ok,e=pcall(tick)
    if not ok then stopped=true log("stopped "..tostring(e)) pcall(shutdown) end
end)
vise.on_unload(shutdown)
log("0.4.6 Tier 1 | BuckMe 500 + 1000 | 180s free roam")
