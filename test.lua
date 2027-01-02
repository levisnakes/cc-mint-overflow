-- Run on desktop Lua 5.2 from this directory, never on a real computer.
local disk, screen, orders, gauges = {}, {}, {}, {}
local function copy(v)
  if type(v)~="table" then return v end
  local result={}
  for k,x in pairs(v) do result[k]=copy(x) end
  return result
end
fs={exists=function(k) return disk[k]~=nil end,
  open=function(k) return {write=function(v) disk[k]=v end,readAll=function() return disk[k] end,close=function() end} end,
  delete=function(k) disk[k]=nil end,move=function(a,b) disk[b]=disk[a]; disk[a]=nil end}
textutils={serialize=copy,unserialize=copy,formatTime=function() return "12:00" end}
local function nop() end
local y
colors={toBlit=function() return "0" end}
term={getSize=function() return 51,19 end,isColor=function() return true end,blit=function(s,f,b) assert(#s==51 and #f==51 and #b==51); screen[y]=s end,
  setTextColor=nop,setBackgroundColor=nop,setCursorPos=function(_,row) y=row end,
  clearLine=function() screen[y]="" end,write=function(s) screen[y]=s end,clear=nop}
local addr,req,broken
peripheral={getNames=function() return {"factory_controller","Create_RedstoneRequester"} end,
  hasType=function(a,b) return a==b end,
  call=function(_,m,v)
    if m=="getGauges" then return gauges
    elseif m=="getInfo" then return {}
    elseif m=="setAddress" then addr=v
    elseif m=="getAddress" then return addr
    elseif m=="setRequest" then req=v
    elseif m=="setConfiguration" then assert(v=="strict")
    elseif m=="request" then
      if broken then error("detached") end
      orders[#orders+1]={req.name,req.count,addr}
    else error(m) end
  end}
keys=setmetatable({},{__index=function(_,k) return k end})
local nextId=1
os.startTimer=function(seconds)
  if seconds==3 then return 1 end
  nextId=nextId+1
  return nextId
end
os.cancelTimer=nop
os.pullEvent=coroutine.yield
local answer="RUN"
read=function() return answer end
local co
local function emit(...)
  local ok,msg=coroutine.resume(co,...)
  assert(ok,msg)
end
local function boot()
  co=coroutine.create(assert(loadfile("overflow.lua")))
  emit()
end
local function key(k) emit("key",k) end
local now=0
os.epoch=function() return now*1000 end
local function tick(n) for i=1,n do now=now+3; emit("timer",1) end end
local g={network="mint",gaugeId="a",item="minecraft:iron_ingot",count=100,unit="ITEMS",stock=137}
gauges[1]=g
local function click(x,y) emit("mouse_click",1,x,y) end
boot(); tick(3); assert(#orders==0)
click(10,8); assert(screen[5]:find("iron_ingot"))
click(6,9); click(5,5); click(46,1); click(40,15)
tick(2)
assert(#orders==1 and orders[1][2]==37 and orders[1][3]=="Lava")
click(43,1); assert(screen[1]:find("PAUSED"))
boot(); tick(3); assert(#orders==1 and screen[1]:find("LIVE"))
g.stock=100; tick(3); g.stock=90; tick(3); assert(#orders==1)
g.stock=250; g.waitingForNetwork=true; tick(3); assert(#orders==1)
g.waitingForNetwork=false; gauges[2]=copy(g); tick(3); assert(#orders==1)
gauges[2]=nil; tick(2); assert(#orders==2 and orders[2][2]==64)
g.stock=186; tick(2); assert(#orders==3)
g.stock=122; tick(2); assert(#orders==4 and orders[4][2]==22)
g.stock=100; tick(2); g.count=0; tick(3); assert(#orders==4)
g.count=2; g.unit="STACKS"; g.stock=130
click(6,8); click(10,13); emit("paste","Test"); click(40,15); click(6,5)
tick(2)
assert(#orders==5 and orders[5][2]==2 and orders[5][3]=="Test")
print(table.concat(screen,"\n"))
g.stock=128; tick(2); g.stock=160; broken=true; tick(3)
assert(screen[1]:find("LIVE") and #orders==5)
broken=false; tick(2); assert(#orders==5)
g.stock=128; tick(2); g.stock=130; tick(2); assert(#orders==6)
-- Wheat seeds: reserve 64 at 320, then 9 new seeds mask the removal.
g.stock=128; tick(2)
g.item="minecraft:wheat_seeds"; g.count=256; g.unit="ITEMS"; g.stock=320
tick(2); click(8,8); click(5,9); click(5,5); tick(2)
assert(#orders==7 and orders[7][2]==64)
g.stock=265; tick(2); assert(#orders==7 and screen[8]:find("WAIT"))
tick(2); assert(#orders==8 and orders[8][2]==9)
-- No change. Release at exactly ten seconds even between scans.
local timeout=nextId
local p=disk["/.mint-overflow"].pending[g.item]
now=p.untilMs/1000-1; emit("timer",1)
assert(#orders==8 and screen[8]:find("WAIT 1s"))
now=now+1; emit("timer",timeout)
assert(not disk["/.mint-overflow"].pending[g.item] and not screen[8]:find("WAIT"))
tick(1); assert(#orders==9 and orders[9][2]==9)

g.stock=256; tick(2)
g.stock=320; tick(2); assert(#orders==10)
g.stock=329; tick(1); boot(); g.stock=265; tick(2)
assert(#orders==11 and orders[11][2]==9) -- visible input before withdrawal
g.stock=275; tick(5); assert(#orders==12 and orders[12][2]==19)
g.stock=256; tick(2); assert(#orders==12)
local state=disk["/.mint-overflow"]
state.pending[g.item]={goal=256,key="mint/a/minecraft:wheat_seeds"}
g.stock=265; boot(); tick(3); assert(#orders==12)
tick(2); assert(#orders==13 and orders[13][2]==9)
g.stock=256; tick(2)
print("Wheat seed tests OK")
g.item="minecraft:iron_ingot"; g.unit="STACKS"; g.count=2; g.stock=128
for i=2,20 do
  local t=copy(g); t.gaugeId=tostring(i); t.item="test:item_"..i; gauges[i]=t
end
tick(2); click(46,17); assert(screen[17]:find("2 / 3"))
click(9,8); assert(screen[5]:find("test:item_"))
click(6,11); click(33,12); click(40,15); assert(screen[11]:find("192"))
click(24,3); assert(screen[5]:find("DISPOSAL"))
click(7,8); emit("char","0"); click(40,15); assert(screen[8]:find("Enter"))
click(6,15); click(46,3); assert(screen[5]:find("RECENT"))
click(4,3); click(45,5); assert(screen[5]:find("Enabled"))
click(46,19); click(40,15); assert(coroutine.status(co)=="dead")
boot(); assert(screen[1]:find("LIVE"))
print("OK")

-- Verify the installer runs the downloaded build and protects unrelated startups.
local program=assert(io.open("overflow.lua")):read("*a")
fs.isDir=function() return false end
fs.open=function(k)
  return {readLine=function() return disk[k]:match("[^\n]+") end,
    write=function(s) disk[k]=s end,close=nop}
end
os.epoch=function() return 123 end
http={get=function() return {readAll=function() return program end,close=nop} end}
local launches=0
shell={run=function(path) assert(path=="/startup.lua" and disk[path]==program); launches=launches+1 end}
printError=nop
disk["/startup.lua"]="other"
dofile("install.lua")
assert(launches==0 and disk["/startup.lua"]=="other")
disk["/startup.lua"]=nil
dofile("install.lua")
dofile("install.lua")
assert(launches==2 and disk["/.mint-startup-123.bak"]==program)
print("Installer OK")
