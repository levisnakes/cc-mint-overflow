-- Mint Overflow installer for CC:Tweaked
local path="/startup.lua"
local url="https://raw.githubusercontent.com/levisnakes/cc-mint-overflow/1efda9c56e53ff1826f869ff178a088f04c95f2f/overflow.lua"
local marker="-- Mint Overflow | CC:Tweaked, Create 6 and Create Factory Controller"
if fs.exists("/startup") or fs.isDir(path) then
  printError("Existing startup found. Left unchanged.")
  return
end
if fs.exists(path) then
  local old=assert(fs.open(path,"r"))
  local first=old.readLine()
  old.close()
  if first~=marker then
    printError("Another startup.lua exists. Left unchanged.")
    return
  end
end
local response,err=http.get(url)
if not response then printError(err); return end
local code=response.readAll()
response.close()
if not code or code:sub(1,#marker)~=marker or not load(code,"@startup.lua","t") then
  printError("Bad download. Startup unchanged.")
  return
end
local tmp="/.mint-overflow-install"
if fs.exists(tmp) then printError("Check "..tmp.." first."); return end
local out=assert(fs.open(tmp,"w"))
out.write(code)
out.close()
if fs.exists(path) then
  local backup="/.mint-startup-"..os.epoch("utc")..".bak"
  fs.move(path,backup)
  print("Old version saved to "..backup)
end
fs.move(tmp,path)
print("Installed /startup.lua. Starting Mint Overflow.")
shell.run(path)
