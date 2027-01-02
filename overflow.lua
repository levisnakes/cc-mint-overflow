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

cfg.armed=cfg.armed or cfg.live or false
cfg.live=cfg.armed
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

local alarms={}
local function arm(p)
  local now=os.epoch("utc")
  p.untilMs=p.untilMs or now+10000
  local delay=math.max(0,math.min(10,(p.untilMs-now)/1000))
  alarms[os.startTimer(delay)]=p
end
for _,p in pairs(cfg.pending) do arm(p) end
local function expire(alarm)
  local now=os.epoch("utc")
  local dirty=false
  for item,p in pairs(cfg.pending) do
    if p==alarm or now>=p.untilMs then
      cfg.pending[item]=nil
      log("Assumed done: "..item)
      dirty=true
    end
  end
  if dirty then save() end
  return dirty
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
  cfg.pending[r.g.item]={goal=r.stock-n,key=r.key,before=r.stock,peak=r.stock}
  arm(cfg.pending[r.g.item])
  log("Try "..n.." "..r.name.." > "..r.address)
  save()
  call("request")
  r.state="WAIT 10s"
  last=r.key
end

local function settled(r,p)
  if r.stock<=p.goal then return "Stock fell" end
  if p.before then
    if r.stock>p.peak then p.peak=r.stock; save() end
    if p.peak-r.stock>=p.before-p.goal then return "Stock fell" end
  end
  r.state="WAIT "..math.max(0,math.ceil((p.untilMs-os.epoch("utc"))/1000)).."s"
end

local function scan(dispatch)
  expire()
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
      local reason=r.state=="WAIT DROP" and p.key==r.key and settled(r,p)
      if reason then
        cfg.pending[g.item]=nil
        log(reason..": "..r.name.." "..r.stock)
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
    if cfg.live and cfg.log[1]~=nil and cfg.log[1]:sub(-#status)==status then return end
    if cfg.live then log(status); save() end
  end
end

-- Each frame owns its click targets. Only changed lines reach the terminal.
local C=colors
local w,h,frame,hits,modal
local cache,actions={},{}
local index,offset,filter=1,1,1
local filters={"All","Enabled","Excess","Waiting"}
local function fit(s,n)
  s=tostring(s)
  if #s>n then return s:sub(1,n-1).."~" end
  return s..(" "):rep(n-#s)
end
local function paint(x,y,n,s,fg,bg)
  if not frame[y] or x<1 or x>w then return end
  n=math.min(w-x+1,n)
  local row=frame[y]
  local function splice(a,b) return a:sub(1,x-1)..b..a:sub(x+n) end
  if not term.isColor() then
    if bg and bg~=C.black then fg,bg=C.black,C.white else fg,bg=C.white,C.black end
  end
  row[1]=splice(row[1],fit(s,n))
  row[2]=splice(row[2],colors.toBlit(fg or C.white):rep(n))
  row[3]=splice(row[3],colors.toBlit(bg or C.black):rep(n))
end
local function button(x,y,n,label,fn,bg,fg)
  local pad=math.max(0,math.floor((n-#label)/2))
  paint(x,y,n,(" "):rep(pad)..label,fg or C.white,bg or C.gray)
  if fn then hits[#hits+1]={x=x,y=y,n=n,fn=fn} end
end
local function go(p)
  page=p; cursor=1; hint=""; modal=nil
end
local function confirm(title,body,ok,fn)
  modal={title=title,body=body,ok=ok,apply=fn}
end
local function toggle()
  if cfg.live then
    cfg.live=false; previous={}; hint="Paused until Start or reboot"; save(); return
  end
  if not controller or not requester then hint="Connect both devices in Settings"; return end
  local n=0
  for _,r in ipairs(rows) do if r.rule.on and r.g.network==cfg.network then n=n+1 end end
  if n==0 then hint="Open a gauge and enable overflow first"; return end
  local c,q=controller,requester
  confirm("Start automatic disposal?",n.." enabled  /  Default: "..cfg.address,"Start",function()
    if not c or c~=controller or q~=requester then hint="Check devices"; return end
    cfg.controller=c; cfg.requester=q; cfg.live=true; cfg.armed=true
    previous={}; save(); hint="Starts automatically on boot"
  end)
end
local function changed()
  previous={}; save(); refresh(false)
  hint="Saved"
end
local function input(label,value,max,reset,apply)
  modal={title=label,value=tostring(value),replace=true,max=max,reset=reset,
    ok="Save",apply=apply,body=max and ("Whole number from 1 to "..max) or "Plain address, up to 32 characters"}
end
local function accept(reset)
  local m=modal
  local v=m.value
  if reset then v=nil
  elseif v then
    v=v:match("^%s*(.-)%s*$")
    if m.max then
      v=tonumber(v)
      if not v or v%1~=0 or v<1 or v>m.max then m.err="Enter 1 to "..m.max; return end
    elseif #v<1 or #v>32 or v:find("[*?]") then m.err="Use 1-32 characters without * or ?"; return end
  end
  modal=nil
  m.apply(v)
end
local function setting(k,label,value,max,r)
  local obj=r and r.rule or cfg
  input(label,value,max,r~=nil,function(v)
    if r then
      if not rows[selected] or rows[selected].key~=r.key then hint="Gauge changed. Open it again."; return end
      cfg.rules[r.key]=obj
    end
    obj[k]=v or (k=="stack" and 64 or nil)
    changed()
  end)
end
local function cycle(k,typ)
  local names={}
  for _,n in ipairs(peripheral.getNames()) do
    if peripheral.hasType(n,typ) then names[#names+1]=n end
  end
  table.sort(names)
  if #names==0 then hint="No matching device connected"; return end
  local j=1
  for i,n in ipairs(names) do if cfg[k]==n then j=i%#names+1 end end
  if names[j]==cfg[k] then hint="Only one connected"; return end
  confirm("Use this "..k.."?",names[j],"Select",function()
    cfg[k]=names[j]; cfg.live=false; cfg.armed=false; changed()
    hint="Check the network, then press Start"
  end)
end
local function action(y,label,val,fn,accent)
  local i=#actions+1
  actions[i]=fn
  button(2,y,w-2,"",fn,C.gray)
  paint(2,y,19,(cursor==i and "> " or "  ")..label,C.white,C.gray)
  paint(21,y,w-23,val,accent or C.cyan,C.gray)
  paint(w-2,y,2," >",C.lightGray,C.gray)
end
local function setup()
  paint(2,5,w-2,"DISPOSAL",C.cyan)
  action(6,"Destination",cfg.address,function() setting("address","Default address",cfg.address) end)
  action(8,"Batch limit",cfg.batch.." items",function() setting("batch","Items per order",cfg.batch,256) end)
  action(10,"Scan interval",cfg.seconds.." seconds",function() setting("seconds","Seconds between scans",cfg.seconds,300) end)
  paint(2,12,w-2,"CONNECTIONS",C.cyan)
  action(13,"Controller",controller or "Select device",function() cycle("controller","factory_controller") end)
  action(15,"Requester",requester or "Select device",function() cycle("requester","Create_RedstoneRequester") end)
  action(17,"Network",cfg.network or "Set by first gauge",function()
    confirm("Reset network?","This disables every gauge.","Reset",function()
      for _,v in pairs(cfg.rules) do v.on=false end
      cfg.network=nil; cfg.live=false; cfg.armed=false; changed()
    end)
  end)
end
local function detail(r)
  local t,g=r.rule,r.g
  button(2,5,8,"< Back",function() go("stock") end)
  paint(12,5,w-12,g.item,C.cyan)
  paint(3,7,w-4,("Stock %s   Keep %s   %s"):format(r.stock,r.keep,r.state),C.lightGray)
  action(9,"Overflow",t.on and "Enabled" or "Disabled",function()
    if not t.on and (not g.network or (cfg.network and cfg.network~=g.network)) then
      hint="Check gauge network in Settings"; return
    end
    t.on=not t.on; cfg.network=cfg.network or g.network
    cfg.rules[r.key]=t; changed()
  end,t.on and C.lime or C.lightGray)
  action(11,"Keep items",t.keep or ("Gauge / "..r.keep),function() setting("keep","Items to keep",r.keep,999999999,r) end)
  action(13,"Destination",t.address or ("Default / "..cfg.address),function() setting("address","Send excess to",r.address,nil,r) end)
  action(15,"Batch limit",t.batch or ("Default / "..cfg.batch),function() setting("batch","Items per order",t.batch or cfg.batch,256,r) end)
  if g.unit=="STACKS" then
    action(17,"Stack size",t.stack,function() setting("stack","Items per stack",t.stack,99,r) end)
  end
  local p=cfg.pending[g.item]
  if p then
    button(w-13,7,12,"Clear wait",function()
      confirm("Release pending order?","Check the route for outstanding orders.","Release",function()
        if cfg.pending[g.item]==p then cfg.pending[g.item]=nil; log("Released "..r.name); changed() end
      end)
    end,C.orange,C.black)
  end
end
local visible,per
local function move(delta)
  if page=="stock" then index=math.max(1,math.min(#visible,index+delta))
  elseif page=="log" then offset=math.max(1,math.min(#cfg.log,offset+delta))
  else cursor=math.max(1,math.min(#actions,cursor+delta)) end
end
local function pager(pos,total)
  local num=math.max(1,math.ceil(total/per))
  local now=math.ceil(pos/per)
  if num==1 then return end
  button(2,h-2,10,"< Prev",function() move(1-pos+(now-2)*per) end)
  button(w-10,h-2,10,"Next >",function() if now<num then move(1-pos+now*per) end end)
  button(13,h-2,w-24,now.." / "..num,nil,C.black,C.lightGray)
end
local function open(i)
  index=i; selected=visible[i]; go("rule")
end
local function stock()
  visible={}
  for i,r in ipairs(rows) do
    if filter==1 or filter==2 and r.rule.on or filter==3 and r.extra>0 or filter==4 and cfg.pending[r.g.item] then
      visible[#visible+1]=i
    end
  end
  index=math.max(1,math.min(index,#visible))
  paint(2,5,w-18,status,C.lightGray)
  button(w-15,5,15,filters[filter].."  v",function() filter=filter%4+1; index=1 end,C.gray,C.cyan)
  local a=w-32
  local function columns(y,name,count,keep,state,bg,fg)
    paint(2,y,a,name,C.white,bg)
    paint(a+2,y,9,("%9s"):format(count),C.white,bg)
    paint(a+11,y,9,("%9s"):format(keep),C.lightGray,bg)
    paint(a+20,y,11,("%11s"):format(state),fg,bg)
  end
  columns(7," ITEM","STOCK","KEEP","STATUS",C.gray,C.white)
  per=h-11
  local base=math.floor((index-1)/per)*per
  for j=1,per do
    local i=base+j
    local r=rows[visible[i]]
    if r then
      local bg=i==index and C.blue or C.black
      button(2,7+j,w-2,"",function() open(i) end,bg)
      columns(7+j,(i==index and ">" or " ")..r.name,r.stock,r.keep,r.state,bg,
        cfg.pending[r.g.item] and C.orange or r.ready and C.lime or C.lightGray)
    end
  end
  if #visible==0 then
    button(2,10,w-2,#rows==0 and "No gauges connected" or "No matching gauges",nil,C.black,C.lightGray)
    if #rows==0 then button(13,12,w-24,"Open Settings",function() go("setup") end) end
  end
  pager(index,#visible)
end
local function history()
  paint(2,5,w-2,"RECENT ACTIVITY  /  newest first",C.cyan)
  per=h-10
  local base=math.floor((offset-1)/per)*per
  for j=1,per do
    local entry=cfg.log[base+j]
    if entry then
      paint(2,6+j,w-2,entry,entry:find("Try ") and C.white or C.lightGray)
    end
  end
  if #cfg.log==0 then paint(3,9,w-4,"Requests and stock changes will appear here.",C.lightGray) end
  pager(offset,#cfg.log)
end
local function draw()
  w,h=term.getSize()
  frame,hits,actions={},{},{}
  for y=1,h do frame[y]={(" "):rep(w),("0"):rep(w),("f"):rep(w)} end
  if page=="rule" and not rows[selected] then go("stock") end
  paint(1,1,w,"  MINT  /  Overflow",C.black,C.cyan)
  paint(w-20,1,10,cfg.live and "  LIVE" or "  PAUSED",C.black,cfg.live and C.lime or C.orange)
  button(w-10,1,11,cfg.live and "Pause" or "Start",toggle)
  for i,v in ipairs({{"stock","Gauges"},{"setup","Settings"},{"log","History"}}) do
    local p=v[1]
    local on=page==p or p=="stock" and page=="rule"
    local n=math.floor(w/3)
    button(1+(i-1)*n,3,i==3 and w-2*n or n,v[2],function() go(p) end,on and C.blue or C.gray,on and C.white or C.lightGray)
  end
  if page=="stock" then stock()
  elseif page=="rule" then detail(rows[selected])
  elseif page=="setup" then setup()
  else history() end
  local tip=page=="stock" and "Select an item to edit" or page=="rule" and "Select a value to change it" or
    page=="setup" and "Select a setting to edit" or "Times use the game clock"
  paint(2,h,w-10,hint~="" and hint or tip,hint~="" and C.yellow or C.lightGray)
  button(w-7,h,7,"Exit",function() confirm("Exit until next boot?","Orders stop until you restart.","Exit",function() active=false end) end)
  if modal then
    hits={}
    for y=5,17 do paint(3,y,w-4,"",C.white,C.gray) end
    local m=modal
    paint(5,6,w-8,m.title,C.cyan,C.gray)
    paint(5,8,w-8,m.err or m.body,m.err and C.orange or C.white,C.gray)
    if m.value then
      paint(5,10,w-8," "..m.value..(m.replace and "" or "_"),C.white,m.replace and C.blue or C.black)
      if m.max then
        for i,d in ipairs({-64,-1,1,64}) do
          local step=d
          button(5+(i-1)*8,12,7,("%+d"):format(d),function()
            m.value=tostring(math.min(m.max,math.max(1,(tonumber(m.value) or 0)+step)))
            m.replace=true; m.err=nil
          end,C.black,C.cyan)
        end
      end
    end
    button(5,15,11,"Cancel",function() modal=nil end,C.black)
    if m.reset then button(18,15,12,"Default",function() accept(true) end,C.black,C.cyan) end
    button(w-15,15,12,m.ok,function() accept(false) end,C.cyan,C.black)
  end
  for y,row in ipairs(frame) do
    local s=table.concat(row)
    if s~=cache[y] then term.setCursorPos(1,y); term.blit(table.unpack(row)); cache[y]=s end
  end
end
local function event(e,b,x,y)
  if e=="mouse_click" then
    for _,hit in ipairs(hits) do
      if y==hit.y and x>=hit.x and x<hit.x+hit.n then hint=""; hit.fn(); return end
    end
  elseif modal then
    local m=modal
    if e=="key" and b==keys.enter then accept(false)
    elseif e=="key" and b==keys.tab then modal=nil
    elseif m.value then
      if e=="key" and b==keys.backspace then m.value=m.replace and "" or m.value:sub(1,-2); m.replace=false
      elseif e=="char" or e=="paste" then
        if m.max and b:find("%D") then return end
        m.value=((m.replace and "" or m.value)..b:gsub("%c","")):sub(1,32)
        m.replace=false; m.err=nil
      end
    end
  elseif e=="mouse_scroll" then move(b)
  elseif e=="key" then
    hint=""
    if b==keys.up or b==keys.down then move(b==keys.up and -1 or 1)
    elseif b==keys.p then toggle()
    elseif b==keys.q then active=false
    elseif b==keys.s then go("setup")
    elseif b==keys.l then go("log")
    elseif b==keys.b or b==keys.backspace then go("stock")
    elseif b==keys.f then filter=filter%4+1; index=1
    elseif b==keys.enter then
      if page=="stock" and visible[index] then open(index)
      elseif actions[cursor] then actions[cursor]() end
    end
  end
end
active=true
refresh(false)
local timer=os.startTimer(cfg.seconds)
while active do
  draw()
  local e,b,x,y=os.pullEvent()
  if e=="timer" and b==timer then
    refresh(true); timer=os.startTimer(cfg.seconds)
  elseif e=="timer" and alarms[b] then
    local p=alarms[b]
    alarms[b]=nil
    if expire(p) then refresh(false) end
  elseif e=="peripheral" or e=="peripheral_detach" then
    previous={}; refresh(false)
  elseif e=="term_resize" then cache={}
  else
    local seconds=cfg.seconds
    event(e,b,x,y)
    if seconds~=cfg.seconds then os.cancelTimer(timer); timer=os.startTimer(cfg.seconds) end
  end
end
term.setBackgroundColor(C.black); term.setTextColor(C.white)
term.clear(); term.setCursorPos(1,1)
print("Overflow stopped until restart.")
