-- Mint Overflow | CC:Tweaked, Create 6 and Create Factory Controller
local file = "/.mint-overflow"
local cfg = {address="Lava", batch=64, seconds=3, rules={}, pending={}, log={}}
local function save()
  local f = assert(fs.open(file..".new","w"))
  f.write(textutils.serialize(cfg))
  f.close()
  if fs.exists(file) then fs.delete(file) end
  fs.move(file..".new",file)
end
if fs.exists(file) or fs.exists(file..".new") then
  local f = assert(fs.open(fs.exists(file..".new") and file..".new" or file,"r"))
  cfg = assert(textutils.unserialize(f.readAll()),"Unreadable overflow settings")
  f.close()
end

local rows, selected, page, cursor = {}, 1, "stock", 1
local status, hint, last, previous = "", "", "", {}
local controller, requester, active
local function device(kind, name)
  local list = {}
  for _,n in ipairs(peripheral.getNames()) do
    if peripheral.hasType(n,kind) then list[#list+1]=n end
  end
  table.sort(list)
  if name then
    for _,n in ipairs(list) do if n==name then return n end end
    return nil
  end
  if #list==1 then return list[1] end
end
local function log(msg)
  table.insert(cfg.log,1,textutils.formatTime(os.time(),true).." "..msg)
  cfg.log[31]=nil
end
local function describe(g, duplicate, powered)
  local id = g.network and (g.gaugeId or g.pos)
  local key = table.concat({g.network or "?",tostring(id),g.item},"/")
  local rule = cfg.rules[key] or {stack=64}
  local keep = rule.keep or (g.count or 0)*(g.unit=="STACKS" and rule.stack or 1)
  local r = {key=key,g=g,rule=rule,keep=keep,stock=g.stock or 0,
    name=g.item:gsub("^.-:",""):gsub("_"," "),address=rule.address or cfg.address}
  r.extra = math.max(0,r.stock-keep)
  if not id then r.state="NO LINK"
  elseif duplicate then r.state="DUPLICATE"
  elseif g.unit~="ITEMS" and g.unit~="STACKS" then r.state="UNSUPPORTED"
  elseif not g.stock or g.stock<0 or g.stock>=1000000000 then r.state="INVALID"
  elseif powered or g.redstonePowered or g.waitingForNetwork then r.state="BLOCKED"
  elseif keep<=0 or not g.count then r.state="NO LIMIT"
  elseif cfg.pending[g.item] then r.state="WAIT DROP"
  elseif not rule.on then r.state="OFF"
  elseif g.network~=cfg.network then r.state="OTHER NET"
  elseif r.extra==0 then r.state=r.stock==keep and "AT LIMIT" or "BELOW"
  else r.state="+"..r.extra; r.ready=true end
  return r
end

local function send(r)
  local n=math.min(r.extra,r.rule.batch or cfg.batch)
  local function call(method,...)
    return peripheral.call(requester,method,...)
  end
  call("setConfiguration","strict")
  call("setAddress",r.address)
  call("setRequest",{name=r.g.item,count=n})
  if call("getAddress")~=r.address then error("Address mismatch") end
  -- Reserve before triggering. A lost connection may hide a successful request.
  cfg.pending[r.g.item]={goal=r.stock-n,key=r.key}
  log("Try "..n.." "..r.name.." > "..r.address)
  save()
  call("request")
  r.state="WAIT DROP"
  last=r.key
end

local function scan(dispatch)
  local old=rows[selected] and rows[selected].key
  rows={}
  controller=device("factory_controller",cfg.controller)
  requester=device("Create_RedstoneRequester",cfg.requester)
  if not controller then status="Select / connect controller"; previous={}; return end
  local info=peripheral.call(controller,"getInfo")
  local gauges=peripheral.call(controller,"getGauges")
  local seen, fresh = {}, {}
  for _,g in pairs(gauges) do
    if g.item and g.item~="" and g.item~="minecraft:air" then
      seen[g.item]=(seen[g.item] or 0)+1
    end
  end
  for _,g in pairs(gauges) do
    if seen[g.item] then
      local r=describe(g,seen[g.item]>1,info.redstonePowered)
      local p=cfg.pending[g.item]
      if r.state=="WAIT DROP" and p.key==r.key and r.stock<=p.goal then
        cfg.pending[g.item]=nil
        log("Stock fell: "..r.name.." "..r.stock)
        save()
        r=describe(g,false,info.redstonePowered)
      end
      rows[#rows+1]=r
    end
  end
  table.sort(rows,function(a,b) if a.name~=b.name then return a.name<b.name end; return a.key<b.key end)
  local start=1
  for i,r in ipairs(rows) do
    if old==r.key then selected=i end
    if last==r.key then start=i+1 end
    if r.ready then fresh[r.key]=r.keep end
  end
  selected=math.max(1,math.min(selected,#rows))
  if page=="rule" and (not rows[selected] or rows[selected].key~=old) then page="stock"; cursor=1 end
  status=not requester and "Select / connect requester" or
    (#rows==0 and "No item gauges" or #rows..(#rows==1 and " gauge" or " gauges").."  |  Default: "..cfg.address)
  if dispatch and cfg.live and requester then
    for offset=0,#rows-1 do
      local r=rows[(start+offset-1)%#rows+1]
      if r.ready and previous[r.key]==r.keep then send(r); break end
    end
  end
  previous=fresh
end
local function refresh(dispatch)
  local ok,err=pcall(scan,dispatch)
  if not ok then
    status=tostring(err); previous={}; rows={}; page="stock"
    if cfg.live then cfg.live=false; log(status); save() end
  end
end

local C=colors
local w,h,buttons
local function line(y,s,fg,bg)
  if y<1 or y>h then return end
  if term.isColor() then
    term.setBackgroundColor(bg or C.black); term.setTextColor(fg or C.white)
  else
    term.setBackgroundColor(C.black); term.setTextColor(C.white)
  end
  term.setCursorPos(1,y)
  term.clearLine()
  term.write(tostring(s):sub(1,w))
end
local function field(label,value,kind,max)
  return {label=label,value=tostring(value),kind=kind,max=max}
end
local function fields()
  if page=="setup" then
    return {field("Destination",cfg.address,"address"),field("Batch cap",cfg.batch,"batch",256),
      field("Scan seconds",cfg.seconds,"seconds",300),
      field("Controller",cfg.controller or controller or "Auto","controller"),
      field("Requester",cfg.requester or requester or "Auto","requester"),
      field("Network",cfg.network or "Set on first enable","network")}
  end
  local r=rows[selected]
  local t=r.rule
  local f={field("Overflow",t.on and "ON" or "OFF","on"),
    field("Keep items",t.keep or ("Gauge ("..r.keep..")"),"keep",999999999),
    field("Destination",t.address or ("Default ("..cfg.address..")"),"address"),
    field("Batch cap",t.batch or ("Default ("..cfg.batch..")"),"batch",256)}
  if r.g.unit=="STACKS" then f[#f+1]=field("Stack size",t.stack,"stack",99) end
  local p=cfg.pending[r.g.item]
  if p then f[#f+1]=field("Clear wait","Awaiting <= "..p.goal,"clear") end
  return f
end
local function draw()
  w,h=term.getSize()
  buttons={}
  for i=1,h do line(i,"") end
  line(1," MINT  /  OVERFLOW    "..(cfg.live and "LIVE" or "PAUSED"),C.black,cfg.live and C.lime or C.orange)
  line(2," "..status,C.lightGray)
  local function menu(y,s,i,sel,fg)
    buttons[y]=i
    line(y,(sel and "> " or "  ")..s,sel and C.black or fg,sel and C.cyan or nil)
  end
  if page=="stock" then
    local width=math.max(5,w-32)
    local fmt="%-"..width.."s%9s%9s %11s"
    line(4,"  "..fmt:format("ITEM","STOCK","KEEP","OVERFLOW"),C.cyan,C.gray)
    local top=math.max(1,selected-h+9)
    for i=top,math.min(#rows,top+h-9) do
      local r=rows[i]
      menu(i-top+5,fmt:format(r.name:sub(1,width),r.stock,r.keep,r.state),i,i==selected,
        r.ready and C.lime or r.state=="OFF" and C.gray or C.white)
    end
    local r=rows[selected]
    line(h-3,r and (" "..r.g.item.." > "..r.address) or " S  Configure devices",C.lightBlue)
    line(h-1," Up/Down  Enter Edit   S Setup   L Log",C.white,C.gray)
    line(h," P "..(cfg.live and "Pause" or "Start").."   Q Quit",C.cyan)
  elseif page=="log" then
    line(4," REQUEST HISTORY  /  stock observations",C.cyan,C.gray)
    for y=5,h-3 do line(y," "..(cfg.log[cursor+y-5] or "")) end
    line(h," Up/Down Scroll   B Back",C.cyan)
  else
    local r=rows[selected]
    line(4,page=="setup" and " SYSTEM SETTINGS" or " "..r.g.item,C.cyan,C.gray)
    local f=fields()
    cursor=math.min(cursor,#f)
    for i,a in ipairs(f) do menu(4+i,("%-14s%s"):format(a.label,a.value),i,i==cursor) end
    if page=="rule" then
      line(h-5," Gauge "..tostring(r.g.count).." "..tostring(r.g.unit).."  |  "..r.state,C.orange)
      line(h-4," Network "..(r.g.network or "?"),C.lightGray)
      line(h-3," "..tostring(r.g.pos).."  Stock "..r.stock,C.lightGray)
    end
    line(h," Enter Change   B Back   P Start/Pause",C.cyan)
  end
  line(h-2," "..(hint~="" and hint or cfg.log[1] or "Enable a gauge, then press P"),C.yellow)
end
local function ask(prompt)
  line(h-1,prompt,C.yellow)
  line(h,"")
  term.setCursorPos(1,h)
  return read():match("^%s*(.-)%s*$")
end
local function pause()
  cfg.live=false; previous={}; save()
end
local function edit()
  local a=fields()[cursor]
  local k=a.kind
  local r=rows[selected]
  local obj=page=="rule" and r.rule or cfg
  if k=="on" then
    if obj.on then obj.on=false
    elseif not r.g.network or (cfg.network and cfg.network~=r.g.network) then
      hint="Wrong network. Check Setup."; return
    else
      cfg.network=r.g.network; obj.on=true
    end
  elseif k=="clear" then
    if ask("Check route first. Type CLEAR to release")~="CLEAR" then return end
    cfg.pending[r.g.item]=nil; log("Released "..r.name)
  elseif k=="network" then
    if ask("Type RESET to disable all and unpin network")~="RESET" then return end
    for _,v in pairs(cfg.rules) do v.on=false end
    cfg.network=nil
  elseif k=="controller" or k=="requester" then
    local typ=k=="controller" and "factory_controller" or "Create_RedstoneRequester"
    local names={}
    for _,n in ipairs(peripheral.getNames()) do
      if peripheral.hasType(n,typ) then names[#names+1]=n end
    end
    table.sort(names)
    if #names==0 then hint="No matching peripheral"; return end
    local nextIndex=1
    for i,n in ipairs(names) do if cfg[k]==n then nextIndex=i%#names+1 end end
    cfg[k]=names[nextIndex]; hint=cfg[k]
  else
    local v=ask(a.label..(a.max and (" 1-"..a.max) or "")..(page=="rule" and " (blank resets)" or ""))
    if v=="" and page=="rule" then obj[k]=k=="stack" and 64 or nil
    elseif a.max then
      local n=tonumber(v)
      if not n or n%1~=0 or n<1 or n>a.max then hint="Invalid amount"; return end
      obj[k]=n
    elseif v=="" or #v>32 or v:find("[*?]") then hint="Use a plain address, 1-32 chars"; return
    else obj[k]=v end
  end
  if page=="rule" then cfg.rules[r.key]=obj end
  pause()
  if hint=="" then hint="Saved. Press P to start when ready." end
  refresh(false)
end
local function toggle()
  if cfg.live then pause(); hint="Paused"; return end
  refresh(false)
  if not controller or not requester or #rows==0 then hint="Check connections and gauges"; return end
  local n=0
  for _,r in ipairs(rows) do if r.rule.on and r.g.network==cfg.network then n=n+1 end end
  if n==0 then hint="Enable a gauge first"; return end
  if ask("Type RUN to dispose overflow ("..n.." enabled)")=="RUN" then
    cfg.controller=controller; cfg.requester=requester
    cfg.live=true; previous={}; save()
  end
end
refresh(false)
local timer=os.startTimer(cfg.seconds)
while true do
  draw()
  local e,b,x,y=os.pullEvent()
  if e=="timer" and b==timer then
    refresh(true); timer=os.startTimer(cfg.seconds)
  elseif e=="peripheral" or e=="peripheral_detach" then
    previous={}; refresh(false)
  elseif (e=="char" and b:lower()=="p") or (e=="key" and b~=keys.p) or e=="mouse_scroll" or (e=="mouse_click" and buttons[y]) then
    hint=""
    if e=="mouse_click" then
      if page=="stock" then selected=buttons[y] else cursor=buttons[y] end
      b=keys.enter
    elseif e=="mouse_scroll" then b=b>0 and keys.down or keys.up end
    local delta=b==keys.up and -1 or b==keys.down and 1 or 0
    if e=="char" then
      toggle()
    elseif b==keys.b or b==keys.backspace then page="stock"; cursor=1
    elseif page=="stock" then
      selected=math.max(1,math.min(#rows,selected+delta))
      if b==keys.q then pause(); break
      elseif b==keys.s then page="setup"; cursor=1
      elseif b==keys.l then page="log"; cursor=1
      elseif b==keys.enter and rows[selected] then page="rule"; cursor=1 end
    elseif page=="log" then cursor=math.max(1,math.min(#cfg.log,cursor+delta))
    elseif b==keys.enter then edit()
    else cursor=math.max(1,math.min(#fields(),cursor+delta)) end
    if e=="char" or b==keys.enter then
      os.cancelTimer(timer); timer=os.startTimer(cfg.seconds)
    end
  end
end
term.setBackgroundColor(C.black); term.setTextColor(C.white)
term.clear(); term.setCursorPos(1,1)
print("Overflow paused.")
