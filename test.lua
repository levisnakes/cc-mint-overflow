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
colors={}
term={getSize=function() return 51,19 end,isColor=function() return false end,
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
os.startTimer=function() return 1 end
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
local function tick(n) for i=1,n do emit("timer",1) end end
local g={network="mint",gaugeId="a",item="minecraft:iron_ingot",count=100,unit="ITEMS",stock=137}
gauges[1]=g
boot(); tick(3); assert(#orders==0)
key("enter"); key("enter"); key("b"); emit("char","p")
tick(2)
assert(#orders==1 and orders[1][2]==37 and orders[1][3]=="Lava")
boot(); tick(10); assert(#orders==1)
g.stock=100; tick(3); g.stock=90; tick(3); assert(#orders==1)
g.stock=250; g.waitingForNetwork=true; tick(3); assert(#orders==1)
g.waitingForNetwork=false; gauges[2]=copy(g); tick(3); assert(#orders==1)
gauges[2]=nil; tick(2); assert(#orders==2 and orders[2][2]==64)
g.stock=186; tick(2); assert(#orders==3)
g.stock=122; tick(2); assert(#orders==4 and orders[4][2]==22)
g.stock=100; tick(2); g.count=0; tick(3); assert(#orders==4)
g.count=2; g.unit="STACKS"; g.stock=130
key("enter"); key("down"); key("down"); answer="Test"; key("enter"); key("b")
answer="RUN"; emit("char","p"); tick(2)
assert(#orders==5 and orders[5][2]==2 and orders[5][3]=="Test")
print(table.concat(screen,"\n"))
g.stock=128; tick(2); g.stock=160; broken=true; tick(3)
assert(screen[1]:find("PAUSED") and #orders==5)
print("OK")
