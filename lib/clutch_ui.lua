-- Clutch display, controls and session storage.
local T = {}
local tab = require "tabutil"
local names = {"C","C#","D","Eb","E","F","F#","G","Ab","A","Bb","B"}
local floor, min, max = math.floor, math.min, math.max
function T.clamp(x,lo,hi) return min(hi,max(lo,x)) end
function T.round(x) return floor(x+0.5) end
function T.hz(n) return 440*2^((n-69)/12) end
function T.note(n)
  n=T.round(n)
  return names[n%12+1]..(floor(n/12)-1)
end
function T.array(n,fn)
  local a={}
  for i=1,n do a[i]=fn(i) end
  return a
end
function T.txt(x,y,s,l,right)
  screen.level(l or 15)
  screen.move(x,y)
  if right then screen.text_right(tostring(s)) else screen.text(tostring(s)) end
end
function T.box(x,y,w,h,l)
  screen.level(l or 15)
  screen.rect(x,y,w,h)
  screen.fill()
end
function T.line(x,y,a,b,l)
  screen.level(l or 15)
  screen.move(x,y)
  screen.line(a,b)
  screen.stroke()
end
function T.pixel(x,y,l)
  screen.level(l or 15)
  screen.pixel(T.round(x),T.round(y))
  screen.fill()
end
function T.led(ring,i,pos,brightness)
  ring:led(i,T.round(pos)%64+1,T.clamp(T.round(brightness),0,15))
end

function T.bind(app)
  app.focus=1
  app.shift=false
  app.rows=4
  app.ids={}
  local timer, last, nextdraw, file
  local alive=false
  -- Parameter, name, arc ticks per increment, increment.
  local controls={
    {"clock_tempo","bpm",6,1},
    {"cl_speed","speed mode",22,1},
    {"cl_pulse","link pulse",22,1},
    {"cl_space","space",5,1}
  }
  local pending,selected={0,0,0,0},nil

  function app:notice(s,seconds)
    self.message=s
    self.deadline=util.time()+(seconds or 1.1)
  end
  function app:number(id,name,lo,hi,def)
    self.ids[#self.ids+1]=id
    params:add_number(id,name,lo,hi,def)
  end
  function app:option(id,name,opts,def)
    self.ids[#self.ids+1]=id
    params:add_option(id,name,opts,def)
  end

  local function save()
    if not alive then return end
    local state={version=1,script=app.name,settings={},data=app:export()}
    for _,id in ipairs(app.ids) do state.settings[id]=params:get(id) end
    local ok,err=pcall(tab.save,state,file..".tmp")
    if ok and not err then
      local renamed
      renamed,err=os.rename(file..".tmp",file)
      if renamed then return true end
    end
    print(app.name.." save: "..tostring(err))
    return false
  end
  local function restore()
    local ok,s=pcall(tab.load,file)
    if not ok or type(s)~="table" or s.version~=1 or s.script~=app.name then return end
    for _,id in ipairs(app.ids) do
      local v=(s.settings or {})[id]
      if type(v)=="number" then params:set(id,v) end
    end
    if type(s.data)=="table" then app:restore(s.data) end
  end

  local function layout()
    local g=app.grid
    local usable=(g.cols or 0)>=16 and (g.rows or 0)>=8
    local rows=usable and (g.rows>=16 and 4 or 2) or app.rows
    -- vports survive hot-plugging. Never keep a held finger or brake
    -- attached to a device that is no longer present.
    if rows~=app.rows or app.device~=g.device or usable~=app.usable then
      app:release()
      app.rows,app.device,app.usable=rows,g.device,usable
    end
  end
  local function gridkey(x,y,z)
    layout()
    if not app.usable or x<1 or x>16 or y<1 or y>4*app.rows then return end
    local i=floor((y-1)/app.rows)+1
    local r=(y-1)%app.rows+1
    if z==1 then app.focus=i end
    app:pad(i,r,x,z)
  end
  local function turn(i,d)
    if i>=1 and i<=4 and d~=0 then
      app.focus=i
      app:turn(i,d)
    end
  end
  local function physical_turn(i,d)
    if not app.shift then return turn(i,d) end
    local ctrl=controls[i]
    if not ctrl or d==0 then return end
    selected=i
    if i==1 and params:get("clock_source")~=1 then
      app:notice(params:string("clock_source").." clock")
      return
    end
    local sum=pending[i]+d
    local n=floor(math.abs(sum)/ctrl[3])*(sum<0 and -1 or 1)
    pending[i]=sum-n*ctrl[3]
    if n~=0 then params:delta(ctrl[1],n*ctrl[4]) end
  end
  local function draw_settings()
    for i,ctrl in ipairs(controls) do
      local y=20+(i-1)*13
      local bright=i==selected and 15 or 9
      T.txt(2,y,i,bright)
      T.txt(15,y,ctrl[2],bright)
      T.txt(126,y,params:string(ctrl[1]),15,true)
    end
  end
  local function draw_dial(a,i)
    local id=controls[i][1]
    local p=params:lookup_param(id)
    local lo,hi=p.min or 1,p.max or p.count
    local mark=T.round(48*T.clamp((params:get(id)-lo)/max(1,hi-lo),0,1))
    for j=0,48 do
      local level=j==mark and 15 or (j<mark and 6 or (j%8==0 and 2 or 0))
      T.led(a,i,40+j,level)
    end
  end

  function redraw()
    if not alive then return end
    screen.clear()
    screen.font_face(1)
    screen.font_size(8)
    T.txt(1,7,app.name,15)
    local hint=app.shift and "K2 + arc" or app:status()
    if app.deadline and util.time()<app.deadline then hint=app.message
    elseif not app.usable then hint="grid 128 / 256"
    elseif not app.arc.device then hint="no arc" end
    T.txt(127,7,hint,9,true)
    T.line(0,10,127,10,3)
    if app.shift then draw_settings() else app:screen() end
    screen.update()
  end
  local function paint()
    local g,a=app.grid,app.arc
    layout()
    if app.usable then g:all(0) end
    if a.device then a:all(0) end
    for i=1,4 do
      if app.usable then app:draw_grid(g,i,(i-1)*app.rows) end
      if a.device then
        if app.shift then draw_dial(a,i) else app:draw_arc(a,i) end
      end
    end
    if app.usable then g:refresh() end
    if a.device then a:refresh() end
    if not norns.menu.status() then redraw() end
  end
  local function tick()
    local now=util.time()
    local dt=T.clamp(now-last,0,0.08)
    last=now
    if dt>0 then app:tick(dt) end
    if now>=nextdraw then
      paint()
      nextdraw=now+1/30
    end
  end

  function init()
    app.grid=grid.connect(1)
    app.arc=arc.connect(1)
    file=norns.state.data..app.name.."-session.data"
    params:add_separator("cl_section",app.name)
    app:number("cl_main","level",0,100,70)
    app:number("cl_space","space",0,100,22)
    app:setup()
    restore()
    layout()
    local function mix()
      engine.clutchMix(1.60*params:get("cl_main")/100,params:get("cl_space")/100)
    end
    params:set_action("cl_main",mix)
    params:set_action("cl_space",mix)
    mix()
    app.grid.key=gridkey
    app.arc.delta=physical_turn
    alive=true
    last=util.time()
    nextdraw=last
    timer=metro.init(tick,0.01,-1)
    timer:start()
    paint()
  end
  function enc(n,d)
    if app.shift and n==1 then
      local id="cl_speed"
      params:delta(id,d)
      app:notice(params:lookup_param(id).name.." "..params:string(id))
    elseif (app.shift or app.clocked) and n==2 then
      app.focus=T.clamp(app.focus+d,1,4)
      app:notice("ring "..app.focus)
    elseif app.clocked and n==3 then
      app:steps(app.focus,d)
    elseif app.shift and n==3 then
      turn(app.focus,d*10)
    else
      local id=({"cl_main","cl_drag","cl_force"})[n]
      if id then
        params:delta(id,d)
        app:notice(params:lookup_param(id).name.." "..params:string(id))
      end
    end
  end
  function key(n,z)
    if n==2 then
      app.shift=z==1
      pending,selected={0,0,0,0},nil
    end
    if n==3 and z==1 then
      if app.shift then app:notice(save() and "saved" or "save failed")
      else app:action() end
    end
  end
  function cleanup()
    if not alive then return end
    timer:stop()
    app.grid.key=nil
    app.arc.delta=nil
    for _,device in ipairs({app.grid,app.arc}) do
      if device.device then device:all(0); device:refresh() end
    end
    save()
    alive=false
  end
  return app
end

return T
