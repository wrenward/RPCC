-- RPCC Appearance Probe 0.3 | VISE 0.9.7 / 1.0.3.1 | story free roam
-- One subject per key press. No persistent entities, game edits or police reports.
local native = vise.native
local call, fmt = native.call, string.format
local sequence, held, cooldown = 0, false, 0
-- VISE drops lines after 16 per script tick. Only formatted text survives the tick.
local pending, cursor = {}, 1
local function log(text)
    pending[#pending+1] = fmt("[RPCC Appearance] #%d %s",sequence,text)
end
local function flush()
    for i=cursor,math.min(cursor+7,#pending) do
        vise.log(pending[i])
        cursor=i+1
    end
    if cursor>#pending then
        table.clear(pending)
        cursor=1
    end
end
local function feedback(text)
    local message = fmt("Appearance #%d | %s",sequence,text)
    if vise.subtitle and vise.subtitle.show then
        local ok,id = pcall(vise.subtitle.show,message,2600)
        if ok and id and id~=0 then return end
    end
    if vise.gameui and vise.gameui.notice then
        pcall(vise.gameui.notice,"tip",message)
    end
end
local function skip(reason)
    log("skip: "..reason)
    feedback(reason)
end
-- Same session-local fingerprint as RPCC Census. Never print a binary handle.
local function subjectId(h)
    local k=7
    for i=1,#h do k=(k*131+h:byte(i))%2147483647 end
    return fmt("%08x",k)
end

-- Preserve spelling. SixNG pedtint::colour_word recognizes three case forms.
local function hash(word)
    local h = 0
    for i = 1, #word do
        h = bit32.band(h + string.byte(word,i), 0xffffffff)
        h = bit32.band(h + bit32.lshift(h,10), 0xffffffff)
        h = bit32.bxor(h, bit32.rshift(h,6))
    end
    h = bit32.band(h + bit32.lshift(h,3), 0xffffffff)
    h = bit32.bxor(h, bit32.rshift(h,11))
    return bit32.band(h + bit32.lshift(h,15), 0xffffffff)
end

local function spellings(word)
    return {word, word:sub(1,1):upper() .. word:sub(2), word:upper()}
end
local labels = {}
for word in ("pants shorts shoes shirts tshirts tanktops hats jackets skirts dresses sunglasses " ..
    "gloves necklaces earrings watches boots socks hair head skin bodyshapeoverride swimwear " ..
    "body_armor piercings tattoo belts bags hoodies tops coats vests " ..
    "glasses eyewear spectacles shades goggles masks headwear caps helmets bandanas chains " ..
    "bracelets rings wristbands scarves ties backpacks purses sandals sneakers heels " ..
    "jeans trousers leggings bottoms swimshorts underwear undershirts blouses polos sweatshirts " ..
    "overshirts outerwear overalls eyebrows eyelashes teeth eyes beards makeup tattoos nails"):gmatch("%S+") do
    for _,name in ipairs(spellings(word)) do labels[hash(name)] = name end
end
for _,name in ipairs({"tankTops","tShirts","eyeWear","sunGlasses","highHeels","bodyArmor","facialHair"}) do
    labels[hash(name)] = name
end

local function live(h)
    return h and native.handle_valid(h) and call("ENTITY::DOES_ENTITY_EXIST","h->b",h)
        and not call("ENTITY::IS_ENTITY_DEAD","h,b->b",h,false)
end
local function coords(h)
    return call("ENTITY::GET_ENTITY_COORDS","h,b->v3",h,true)
end
local function selectNearby(set,player)
    local x,y,z = coords(player)
    local fx,fy = call("ENTITY::GET_ENTITY_FORWARD_VECTOR","h->v3",player)
    call("0xF9ACE1E1A64A83B4","v3,f32,i32,i32->i32",x,y,z,6,set,1)
    local count = call("0x539FE756AA0D1C8A","i32->i32",set)
    local best,dist,second = nil,math.huge,math.huge
    local seen = {}
    for i=0,math.min(64,count)-1 do
        local item = call("0xF05489EDD8A5D1D3","i32,i32->i32",i,set)
        local h = call("0xBF98232BC004EAAC","i32->h",item)
        if h ~= player and not seen[h] and live(h)
            and call("PED::IS_PED_HUMAN","h->b",h)
            and call("PED::IS_PED_A_PLAYER","h->b",h)==false
            and call("ENTITY::IS_ENTITY_A_MISSION_ENTITY","h->b",h)==false
            and call("ENTITY::IS_ENTITY_ON_SCREEN","h->b",h) then
            seen[h] = true
            local a,b,c = coords(h)
            local dx,dy,dz = a-x,b-y,c-z
            local flat = math.sqrt(dx*dx+dy*dy)
            local d = math.sqrt(flat*flat+dz*dz)
            if d<=6 and flat>0 and dx*fx+dy*fy >= 0.866*flat then
                if d<dist then
                    best,dist,second = h,d,dist
                elseif d<second then second=d end
            end
        end
    end
    if not best then return nil,"no eligible NPC within 6m ahead" end
    if second-dist<0.75 then return nil,"ambiguous NPCs, move closer to one" end
    return best,dist
end
local function nearby(player)
    local set = call("0xCCDFF9A55E50E9F7","b->i32",true)
    if not set or set<0 then return nil,"itemset unavailable" end
    local ok,h,d = pcall(selectNearby,set,player)
    call("0xEFAB646D8ED43960","i32->",set)
    if not ok then error(h) end
    return h,d
end

-- ragetools/vi-scripting memory.rs script_array + vi-natives ItemKitData.
-- Copy immediately, before another native or yield. Never retain the address.
local function kits(h,rows,items)
    if not vise.memory or not vise.memory.read then return "memory API unavailable" end
    local ptr = call("PED::_GET_EQUIPPED_ITEM_KIT_DATA_FOR_PED","h->u64",h)
    if type(ptr)~="string" or not ptr:match("^0x%x+$") or ptr:match("^0x0+$") then
        return "no array"
    end
    local header = vise.memory.read(ptr,24)
    if not header then return "unreadable header" end
    local u = buffer.readu32
    local count,cap,stride = u(header,8),u(header,12),u(header,16)
    if bit32.band(buffer.readu8(header,20),1)~=0 then stride=8 end
    if count>cap or count>128 or stride~=16 then
        return fmt("rejected count=%u capacity=%u stride=%u",count,cap,stride)
    end
    if count==0 then return "empty array" end
    local data = vise.memory.read(ptr,40+16*count)
    if not data or buffer.len(data)<40+16*count then return "incomplete copy" end
    for j=8,20,4 do
        if u(data,j)~=u(header,j) then return "header changed" end
    end
    local names,seen = {},{}
    for i=0,count-1 do
        local at = 40+i*16
        local kit,state,cat = u(data,at),u(data,at+4),u(data,at+8)
        local name = labels[cat]
        items[#items+1]={name=name,cat=cat,kit=kit,state=state}
        if name and not seen[name] then
            names[#names+1]=name
            seen[name]=true
        end
        rows[#rows+1]=fmt("item=%d kit=%08X state=%08X category=%08X label=%s unknown=%08X",
            i+1,kit,state,cat,labels[cat] or "?",u(data,at+12))
    end
    -- Cross-check a bounded subset against a separate native after copying.
    local matched,answered = 0,0
    local limit = math.min(count,4)
    for i=0,limit-1 do
        local ok,yes = pcall(call,"PED::IS_META_PED_USING_COMPONENT","h,u32->b",h,u(data,40+i*16))
        if ok and type(yes)=="boolean" then
            answered=answered+1
            if yes then matched=matched+1 end
        end
    end
    return fmt("copied=%d categoriesNamed=%d first=%d componentAnswers=%d matches=%d",
        count,#names,limit,answered,matched),count,names
end

-- A tag hit is ped-wide. Never associate a hit with an individual row.
local function colours(h)
    local hits,checked = {},0
    local words = "black blue white brown gold grey khaki red silver navy pink green purple olive yellow orange cream beige"
    for word in words:gmatch("%S+") do
        for _,name in ipairs(spellings(word)) do
            local tag = hash(name)
            local found = call("PED::_IS_PED_WEARING_ITEM_WITH_TAG","h,u32,u32->b",h,0xE60617AE,tag)
            assert(type(found)=="boolean","invalid tag result")
            checked=checked+1
            if found then hits[#hits+1]=fmt("%s/%08X",name,tag) end
        end
    end
    return hits,checked
end
-- Research previews only. Never turn whole-person tags into garment colours.
-- Require one upper and one lower category. Skip layers we cannot interpret.
local function preview(items,eye)
    local top,bottom,hat,shades
    local upper={tshirts="shirt",shirts="shirt",tanktops="tank top"}
    local lower={pants="pants",shorts="shorts"}
    local layers={jackets=true,coats=true,vests=true,hoodies=true,dresses=true,
        skirts=true,overalls=true,outerwear=true,sweatshirts=true,overshirts=true}
    for _,item in ipairs(items) do
        local name=item.name
        if layers[name] then return "withheld (layer or unsupported outfit)" end
        if upper[name] then
            if top then return "withheld (multiple tops)" end
            top=upper[name]
        elseif lower[name] then
            if bottom then return "withheld (multiple bottoms)" end
            bottom=lower[name]
        elseif name=="hats" then hat=true
        elseif name=="shades" then shades=true end
    end
    if not top or not bottom then return "withheld (incomplete)" end
    local words={top,bottom}
    if hat then words[#words+1]="hat" end
    if shades and eye==true then words[#words+1]="sunglasses" end
    return table.concat(words,", ")
end

-- Keep one successful player sample only. Compare multisets so ordering
-- and per-call scratch fields cannot create false wardrobe changes.
local previous
local function differences(left,right)
    local counts,result={},{}
    for _,v in ipairs(right) do counts[v]=(counts[v] or 0)+1 end
    for _,v in ipairs(left) do
        if (counts[v] or 0)>0 then counts[v]-=1
        else result[#result+1]=v end
    end
    table.sort(result)
    return result
end
local function comparePlayer(model,id,items,hits)
    local keys={}
    for _,item in ipairs(items) do
        keys[#keys+1]=fmt("%s/%08X/%08X/%08X",item.name or "?",item.cat,item.kit,item.state)
    end
    local last=previous
    previous={model=model,id=id,keys=keys,hits=hits,num=sequence}
    if not last or last.model~=model or last.id~=id then
        log("player baseline")
        return
    end
    local added,removed=differences(keys,last.keys),differences(last.keys,keys)
    local gained,lost=differences(hits,last.hits),differences(last.hits,hits)
    log(fmt("vs=#%d rowsAdded=%d rowsRemoved=%d tagsAdded=%d tagsRemoved=%d",
        last.num,#added,#removed,#gained,#lost))
    for _,pair in ipairs({{"tag+",gained},{"tag-",lost},{"row+",added},{"row-",removed}}) do
        for i=1,math.min(4,#pair[2]) do log(pair[1].." "..pair[2][i]) end
        if #pair[2]>4 then log(pair[1].." more="..(#pair[2]-4)) end
    end
end

local function capture(self)
    local mission = vise.gameui.mission_flag()
    if mission~=false and mission~=0 then skip("free roam required") return end
    local p = call("PLAYER::PLAYER_PED_ID","->h")
    if not live(p) then skip("player unavailable") return end
    local h,d = p,0
    if not self then h,d=nearby(p) end
    if not h then skip(d) return end
    if not live(h) then skip("subject gone") return end
    local x,y,z = coords(h)
    local model = call("ENTITY::GET_ENTITY_MODEL","h->u64",h)
    log(fmt("subject=%s id=%s model=%s range=%.2fm xyz=%.2f,%.2f,%.2f",
        self and "player" or "ambient",subjectId(h),tostring(model),d,x,y,z))
    local ok,outfit = pcall(call,"PED::_GET_EQUIPPED_OUTFIT_FOR_PED","h->u32",h)
    log("outfit="..(ok and type(outfit)=="number" and fmt("%08X",outfit) or "unavailable"))
    local rows,items = {},{}
    local kitOK,summary,count,names = pcall(kits,h,rows,items)
    local tagOK,hits,checked = pcall(colours,h)
    if tagOK then
        log(fmt("colour scope=ped key=E60617AE tested=%d hits=%s",checked,
            #hits==0 and "none" or table.concat(hits,",",1,math.min(8,#hits))))
    else
        log("colour error: "..tostring(hits))
    end
    log("kits "..(kitOK and "" or "error: ")..tostring(summary))
    local eyeOK,eye = pcall(call,"PED::_IS_PED_WEARING_ITEM_IN_CATEGORY","h,u32->b",h,hash("sunglasses"))
    log("categoryCheck sunglasses="..(eyeOK and type(eye)=="boolean" and tostring(eye) or "unavailable"))
    local function chunks(label,list,start)
        for i=start,#list,8 do
            log(label..table.concat(list,",",i,math.min(i+7,#list)))
        end
    end
    if tagOK then chunks("colour more=",hits,9) end
    if names then chunks("labels=",names,1) end
    if count then
        if self then
            if tagOK then comparePlayer(model,subjectId(h),items,hits)
            else log("comparison skipped (colour query failed)") end
        else
            log("clue preview: "..preview(items,eyeOK and eye))
        end
    end
    for _,row in ipairs(rows) do log(row) end
    log(fmt("end rows=%d",#rows))
    local who = self and "Player" or "NPC"
    local status = count and fmt("Kits %d, categories named %d",count,#names) or "kits unavailable"
    local tags = tagOK and fmt("Colour hits %d",#hits) or "colour test failed"
    feedback(who.." | "..status.." | "..tags)
end
local function poll(dt)
    cooldown = math.max(0,cooldown-dt)
    local down = vise.input.is_key_down
    local pressed = down(0x72)
    local edge = pressed and not held
    held = pressed
    if not edge or not down(0x11) then return end
    if cooldown>0 or #pending>0 then
        feedback("Please wait, then press again")
        return
    end
    sequence=sequence+1
    cooldown=1
    if not native.available() then skip("natives unavailable") return end
    local ok,why = pcall(capture,down(0x10))
    if not ok then
        log("capture failed: "..tostring(why))
        feedback("Capture failed, see vise.log")
    end
end
vise.on_tick(function(dt)
    poll(dt)
    if #pending>0 then flush() end
end)
vise.log("[RPCC Appearance] #0 0.3 ready | Ctrl+F3 ambient | Ctrl+Shift+F3 player | ped-wide colour test")
