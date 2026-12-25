-- clutch
-- four geared sequencers
-- for grid and arc
--
-- tap a gear to start
-- 1 stop / 8 normal
-- 1 + speed: reverse
-- hold two rows to link
-- gear + arc: direction
-- turn to slip a branch
--
-- 256: steps, accents,
-- gears, pitch
-- 128: steps, gears
-- K2 + arc: settings
-- K2 + K3: save
-- K3: stop / push

engine.name="Clutch"
local T=include("lib/clutch_ui")
local C={name="clutch"}
local abs,floor,max,min=math.abs,math.floor,math.max,math.min
local function sign(x) return x<0 and -1 or 1 end
local function bits(list)
  local b=T.array(16,function() return false end)
  for _,x in ipairs(list) do b[x]=true end
  return b
end
local pitches={-12,-10,-9,-7,-5,-2,0,2,3,5,7,10,12,14,15,19}
local pulse_time=0.16
local base={38,50,57,65}
local pattern={{1,7,11},{5,13,16},{1,4,8,10,14},{3,6,12,15}}
local cap=1.55 -- maximum turns/second when coasting
-- Signed turns per four beats. Linked followers can also have gear-derived rates.
local rates={0,1/4,1/3,1/2,2/3,3/4,1,5/4,4/3,3/2,5/3,2,5/2,3,4}
local presets={0,1/4,1/3,1/2,2/3,3/4,7/8,1,9/8,5/4,4/3,3/2,5/3,7/4,15/8,2}
local ticks=16
local brake_time=0.35
-- At 1.0x, a 1x speed gap takes 2.4 beats (the old feel at 120 BPM).
local settle_beats=2.4
local function wrapped(x) return (x+0.5)%1-0.5 end
local function rate_label(rate)
  if rate==0 then return "-" end
  local prefix=rate<0 and "-" or ""
  rate=abs(rate)
  for d=1,64 do
    local n=T.round(rate*d)
    if abs(rate*d-n)<1e-7 then
      local label=prefix..n..(d==1 and "x" or "/"..d)
      -- Long fractions from chained gears must fit above one rotor.
      if #label>7 then return prefix..string.format("%.4g",rate) end
      return label
    end
  end
  return prefix..string.format("%.2g",rate)
end

-- The selector follows norns MIDI ports, including devices plugged in later.
local function port_label(p)
  local n=p:get()
  local port=midi.connect(n)
  if not port or not port.device then return n.." (offline)" end
  return n.." "..util.trim_string_to_width(port.name,60)
end

-- Keep the original destination until note-off. A hot-plugged replacement
-- on the same port must never receive a previous device's note-off.
local function release_note(w)
  local held=w.held_note
  if not held then return end
  w.held_note=nil
  if held.port.device==held.device or midi.devices[held.device.id]==held.device then
    held.device:note_off(held.note,0,held.channel)
  end
end

function C:add_midi()
  params:add_group("cl_midi","MIDI output",16)
  for i,w in ipairs(self.w) do
    local label=i.."  "
    local output,port="cl_output"..i,"cl_port"..i
    local channel,length="cl_channel"..i,"cl_length"..i
    self:option(output,label.."output",{"internal","MIDI","both"},1)
    self.ids[#self.ids+1]=port
    params:add_number(port,label.."port",1,16,1,port_label)
    self:number(channel,label.."channel",1,16,i)
    self.ids[#self.ids+1]=length
    local spec=require("core/controlspec").new(10,2000,"lin",10,100,"ms",1/199)
    params:add_control(length,label.."length",spec,
      function(p) return string.format("%.0f ms",p:get()) end)
    local function release() release_note(w) end
    params:set_action(output,release)
    params:set_action(port,release)
    params:set_action(channel,release)
    params:set_action("cl_level"..i,function(level) if level==0 then release() end end)
  end
end

function C:send_note(i,note,force)
  local w=self.w[i]
  release_note(w)
  local port=midi.connect(params:get("cl_port"..i))
  if not port or not port.device then return end
  local channel=params:get("cl_channel"..i)
  note=T.clamp(T.round(note),0,127)
  -- A retrigger on a shared key replaces its old gate, even across rotors.
  for _,other in ipairs(self.w) do
    local held=other.held_note
    if held and held.device==port.device and held.channel==channel and held.note==note then
      release_note(other)
    end
  end
  port:note_on(note,T.clamp(T.round(force*127),1,127),channel)
  w.held_note={port=port,device=port.device,note=note,channel=channel,
    deadline=util.time()+params:get("cl_length"..i)/1000}
end

function C:add_levels()
  for i=1,4 do
    self:number("cl_level"..i,"rotor "..i.." level",0,100,100)
  end
end
function C:set_level(i,x)
  local level=T.round((x-1)*100/15)
  params:set("cl_level"..i,level)
  self:notice("rotor "..i.."  "..(level==0 and "mute" or level.."%"),0.9)
end
function C:setup()
  -- Leave the action out of both session storage and parameter presets.
  params:add_trigger("cl_new_pattern","new pattern")
  params:set_save("cl_new_pattern",false)
  self.new_pattern=params:lookup_param("cl_new_pattern")
  params:set_action("cl_new_pattern",function()
    if not norns.menu.status() then return end
    local now=util.time()
    if self.confirm_until and now<self.confirm_until then
      self.confirm_until=nil
      self:clear_pattern()
      self.new_pattern.name="pattern cleared"
      self.cleared_until=now+1
    elseif not self.cleared_until then
      self.confirm_until=now+4
      self.new_pattern.name="K3 again to clear?"
    end
  end)
  self:option("cl_speed","speed mode",{"free","clocked"},1)
  self:option("cl_pulse","link pulse",{"off","on"},1)
  self:option("cl_slip","gear slip",{"on","motors only","off"},1)
  local spec=require("core/controlspec").new(0,4,"lin",0.1,1,"x",1/40)
  -- Sessions and PSETs used whole milliseconds in increments of 50.
  -- Convert before clamping. Keep the smallest nonzero setting engaged.
  local unmap=spec.unmap
  function spec:unmap(v)
    if v>=50 and v<=4000 and v%50==0 then v=max(0.1,v/1200) end
    return unmap(self,v)
  end
  self.ids[#self.ids+1]="cl_settle"
  params:add_control("cl_settle","settle",spec,
    function(p) return string.format("%.1fx",p:get()) end)
  self:number("cl_return","motor return ms",120,2500,850)
  self:number("cl_drag","friction",0,100,22)
  self:number("cl_force","push",1,100,55)
  self:number("cl_ring","decay",5,100,54)
  self:number("cl_root","transpose",-12,12,0)
  self.w=T.array(4,function(i)
    local w={pos=-0.002,velocity=0,rate=0,dir=1,delta=0,offset=0,slip=0,hits=bits(pattern[i]),accent=bits({1,9}),
      pitch=7,offsets={},edits={},glow={},flash=0,step=0,lo=1,hi=16}
    self:option("cl_pitch"..i,"rotor "..i.." pitch",
      T.array(16,function(x) return string.format("%+d st",pitches[x]) end),7)
    params:set_action("cl_pitch"..i,function(x) w.pitch=x end)
    return w
  end)
  self.edges={}
  self.held={}
  self.groups={}
  self:add_levels()
  params:add_group("cl_directions","direction",4)
  for i=1,4 do
    self:option("cl_dir"..i,"rotor "..i,{"forward","reverse"},1)
    params:set_action("cl_dir"..i,function(x) self:direct(i,x==1 and 1 or -1) end)
  end
  self:add_midi()
  self:rebuild()
  params:set_action("cl_speed",function(x) self:set_clocked(x==2) end)
  params:set_action("cl_settle",function(factor)
    if factor~=0 then return end
    -- Finish an active shift silently, without sweeping through notes.
    for i,w in ipairs(self.w) do
      local s=w.engage
      if s then
        local left=s.distance-s.travel
        w.offset,w.pos=(w.offset+left)%1,(w.pos+left)%1
        w.velocity=w.group.v*w.group.r[i]
        w.engage=nil
      end
    end
  end)
end

-- Give each edge its own stem at each end. Short links sit closest to
-- the rotors, with longer links routed around them.
function C:layout_links()
  local links,stems={},{ {},{},{},{} }
  for _,e in ipairs(self.edges) do
    local a,b=min(e.a,e.b),max(e.a,e.b)
    links[#links+1]={a=a,b=b,y=56}
  end
  table.sort(links,function(l,r)
    if l.b-l.a==r.b-r.a then return l.a<r.a end
    return l.b-l.a<r.b-r.a
  end)
  for n=#links,1,-1 do
    local l=links[n]
    table.insert(stems[l.a],l)
    table.insert(stems[l.b],1,l)
  end
  for i,list in ipairs(stems) do
    for n,l in ipairs(list) do
      l[i]=16+(i-1)*32+(n-(#list+1)/2)*(#list==3 and 6 or 8)
    end
  end
  for n,l in ipairs(links) do
    for j=1,n-1 do
      local r=links[j]
      if r[r.b]>=l[l.a] and l[l.b]>=r[r.a] then l.y=max(l.y,r.y+3) end
    end
  end
  self.links,self.stems=links,stems
end

-- Only the magnitude travels through a link. Each rotor owns its sign.
-- A forest prevents incompatible ratios around a closed loop.
function C:rebuild(driver,keep_first)
  self.groups={}
  local function visit(group,i,r)
    if group.r[i] then return end
    group.r[i]=r*self.w[i].dir
    group.mass=group.mass+r*r
    group.peak=max(group.peak,abs(r))
    self.w[i].group=group
    for _,edge in ipairs(self.edges) do
      if edge.a==i then visit(group,edge.b,r*edge.x/edge.y)
      elseif edge.b==i then visit(group,edge.a,r*edge.y/edge.x) end
    end
  end
  local old,actual={},{}
  for j,rotor in ipairs(self.w) do
    old[j],actual[j]=rotor.group,rotor.velocity
    rotor.group=nil
  end
  for i,w in ipairs(self.w) do
    if not w.group then
      local g={r={},mass=0,peak=0,bend=0}
      self.groups[#self.groups+1]=g
      visit(g,i,1)
      -- Keep the motor with its own rotor when splitting a train. If two
      -- motors join, the group whose gear was held first runs the train.
      local first=g.r[driver] and driver or i
      local prev=old[first]
      g.driver=(prev and g.r[prev.driver] and prev.driver) or first
      local lead=keep_first and g.r[driver]
      if not lead and (not prev or not prev.motor or not g.r[prev.driver]) then
        for j=1,4 do
          if g.r[j] and old[j] and old[j].motor and old[j].driver==j then
            prev=old[j]; break
          end
        end
      end
      if prev and prev.motor and g.r[prev.driver] then
        g.driver,g.motor=prev.driver,prev.motor
        local ratio=prev.r[g.driver]/g.r[g.driver]
        g.bend=prev.bend*ratio
        self:set_rate(g.driver,presets[g.motor]*self.w[g.driver].dir)
      elseif self.clocked then
        local source=first
        if self.w[source].rate==0 then
          for j in pairs(g.r) do if self.w[j].rate~=0 then source=j; break end end
        end
        self:set_rate(source,self.w[source].rate)
      elseif lead then
        -- When two coasting trains meet, the first supplies the speed.
        self:speed(g,prev.v*prev.r[first]/g.r[first])
        for j in pairs(g.r) do self.w[j].rate=0 end
      else
        local p=0
        for j,r in pairs(g.r) do
          local v=old[j] and old[j].v*old[j].r[j] or self.w[j].velocity
          if self.w[j].engage and not g.r[old[j].driver] then v=actual[j] end
          p=p+v*r
        end
        self:speed(g,p/g.mass)
      end
      for j in pairs(g.r) do
        -- A detached rotor coasts away without finishing the old shift.
        if old[j] and not g.r[old[j].driver] then self.w[j].engage=nil
        elseif self.w[j].engage then self.w[j].velocity=actual[j] end
      end
    end
  end
  self:layout_links()
  -- Links sharing one physical key must also share a pulse.
  self.pulses={}
  for n,e in ipairs(self.edges) do
    self.pulses[n]=n
    for k=1,n-1 do
      local f=self.edges[k]
      if (e.a==f.a and e.x==f.x) or (e.a==f.b and e.x==f.y)
        or (e.b==f.b and e.y==f.y) or (e.b==f.a and e.y==f.x) then
        local from,to=self.pulses[n],self.pulses[k]
        for m=1,n do if self.pulses[m]==from then self.pulses[m]=to end end
      end
    end
  end
end
function C:cancel_settle(g)
  for j in pairs(g.r) do self.w[j].engage=nil end
end
function C:stop_group(g)
  g.motor,g.bend=nil,0
  self:cancel_settle(g)
  for j in pairs(g.r) do
    local w=self.w[j]
    release_note(w)
    w.rate,w.delta,w.slip=0,0,0
  end
  self:speed(g,0)
end
function C:direct(i,dir)
  local w=self.w[i]
  if dir==w.dir then return end
  local g=w.group
  w.dir=dir
  g.r[i]=-g.r[i]
  w.rate,w.velocity=-w.rate,-w.velocity
  w.delta,w.slip=0,0
  -- Reverse around this exact position. The rest of the group keeps its
  -- clock, even when the rotor being turned is the motor or mid-chain.
  if (g.motor or self.clocked) and w.rate~=0 then
    w.offset=(w.pos-(self.beat or clock.get_beats())*w.rate/4)%1
  end
  if w.engage then
    local s=w.engage
    s.slope,s.distance,s.travel=-s.slope,-s.distance,-s.travel
  end
end
function C:preset(i,x,reverse)
  local w=self.w[i]
  local g=w.group
  if x==1 then
    self:stop_group(g)
    self:notice("stop "..i,0.65)
    return
  end
  local direction=reverse and -1 or w.dir
  self:cancel_settle(g)
  -- Repeating a signed preset syncs the group. Changing direction alone
  -- must not erase the timing played into the followers.
  local reset=g.motor==x and g.driver==i and sign(w.rate)==direction
  if reverse then params:set("cl_dir"..i,2) end
  g.driver,g.motor,g.bend=i,x,0
  for j in pairs(g.r) do
    self.w[j].slip=0
    if reset then self.w[j].offset=0 end
  end
  self.beat=self.beat or clock.get_beats()
  self:set_rate(i,direction*presets[x])
  self:notice((reset and "sync " or "motor ")..i.."  "..rate_label(w.rate),0.7)
end
function C:set_rate(i,rate)
  local g=self.w[i].group
  if rate~=0 and sign(rate)~=self.w[i].dir then
    params:set("cl_dir"..i,rate<0 and 2 or 1)
  end
  local v=rate/g.r[i]
  -- Only unpowered clocked motion is limited to the manual speed range.
  if not g.motor then
    while abs(v)*g.peak>rates[#rates]+1e-7 do v=v/2 end
  end
  g.v=v*clock.get_tempo()/240
  for j,r in pairs(g.r) do
    local w=self.w[j]
    w.rate=(g.motor and j==i) and rate or v*r
    w.velocity,w.delta=g.v*r,0
  end
end
function C:set_clocked(on)
  if self.clocked==on then return end
  self.clocked=on
  self.beat=clock.get_beats()
  for _,g in ipairs(self.groups) do
    self:cancel_settle(g)
    if g.motor then
      self:set_rate(g.driver,self.w[g.driver].rate)
    elseif on then
      local i=g.r[self.focus] and self.focus or next(g.r)
      local target=self.w[i].velocity*240/max(1,clock.get_tempo())
      local closest=0
      for _,r in ipairs(rates) do
        if abs(abs(target)-r)<abs(abs(target)-closest) then closest=r end
      end
      self:set_rate(i,sign(target)*closest)
    else self:speed(g,g.v) end
  end
end
function C:step_rate(i,dir)
  local w=self.w[i]
  local limit=rates[#rates]*abs(w.group.r[i])/w.group.peak
  local value=w.rate*dir
  local next_rate=limit
  for n=1-#rates,#rates-1 do
    local r=sign(n)*rates[abs(n)+1]
    if r>value+1e-7 then next_rate=min(r,limit); break end
  end
  self:set_rate(i,dir*next_rate)
end
function C:steps(i,count)
  if count==0 then return end
  local g=self.w[i].group
  self:cancel_settle(g)
  if g.motor then g.motor,g.bend=nil,0 end
  for k=1,min(abs(count),#rates*2) do self:step_rate(i,sign(count)) end
end
function C:speed(g,v)
  g.v=T.clamp(v,-cap/g.peak,cap/g.peak)
  for j,r in pairs(g.r) do self.w[j].velocity=g.v*r end
end
function C:impulse(i,dv)
  local g=self.w[i].group
  local speed=g.v+dv*g.r[i]/g.mass
  if speed<0 then params:set("cl_dir"..i,self.w[i].dir==1 and 2 or 1) end
  self:speed(g,abs(speed))
end
function C:turn(i,d)
  local w=self.w[i]
  local g=w.group
  local held=self.held[i]
  if held and not held.mod and not self.shift then
    held.used=true
    params:set("cl_dir"..i,d<0 and 2 or 1)
    self:notice("rotor "..i..(d<0 and "  reverse" or "  forward"),0.8)
    return
  end
  if not g.motor and g.v==0 then g.driver=i end
  local slip=params:get("cl_slip")
  if i~=g.driver and g.v~=0 and (slip==1 or (slip==2 and g.motor)) then
    -- Queue the hand motion once. Descendants inherit its actual travel.
    w.slip=T.clamp(w.slip+d/256,-1,1)
    self:notice("slip "..i,0.35)
    return
  end
  if g.motor then
    local push=d*params:get("cl_force")/4400
    local limit=3/abs(g.r[g.driver])
    g.bend=T.clamp(g.bend+push/g.r[i],-limit,limit)
    return
  end
  if self.clocked then
    local delta=w.delta+d
    local dir=sign(delta)
    local count=floor(abs(delta)/ticks)
    self:steps(i,dir*count)
    w.delta=delta-dir*count*ticks
    return
  end
  self:impulse(i,d*params:get("cl_force")/4400)
end
function C:unlink(i)
  for n=#self.edges,1,-1 do
    local e=self.edges[n]
    if e.a==i or e.b==i then table.remove(self.edges,n) end
  end
  self:rebuild()
end
-- Keep the driver's downbeat as the common origin, even when the link
-- was made halfway round a turn or the driver has been bent by hand.
function C:engage(g,incoming,j,before,factor)
  local driver=self.w[g.driver]
  local beat=self.beat or clock.get_beats()
  local timed=self.clocked or g.motor
  -- Leave the powered side on its original downbeat.
  if timed then
    for k in pairs(g.r) do
      local w=self.w[k]
      if incoming.r[k] or (not g.motor and w.rate~=before[k].rate) then
        w.offset=(w.pos-beat*w.rate/4)%1
      end
    end
  end
  local origin=timed and (beat*driver.rate/4+wrapped(driver.offset)) or driver.pos
  local seconds_per_beat=60/max(1,clock.get_tempo())
  local gap=abs(before[j].velocity-(g.v+g.bend)*g.r[j])*4*seconds_per_beat
  local distance=0
  for k in pairs(incoming.r) do
    local phase=wrapped(origin*g.r[k]/g.r[g.driver]-self.w[k].pos)
    distance=max(distance,abs(phase))
    before[k].phase=phase
  end
  -- Allow a phase-only move when the rates already match.
  local effort=min(2,math.sqrt(max(gap,2*distance)))
  local beats=max(distance*1.5,settle_beats*factor*effort)
  for k in pairs(incoming.r) do
    local w=self.w[k]
    local delta=before[k].velocity-(g.v+g.bend)*g.r[k]
    local phase=before[k].phase
    w.engage=nil
    if beats>0.0001 and (abs(delta)>1e-8 or abs(phase)>1e-8) then
      -- Pick the whole turn nearest the travel of a plain speed glide.
      local slope=delta*seconds_per_beat*beats
      local travel=phase+T.round(0.5*slope-phase)
      -- The nearest downbeat can lie behind a slow follower. Choose the
      -- next one in its direction if the cubic would backtrack to reach it.
      local a,b=before[k].velocity,(g.v+g.bend)*g.r[k]
      if a*b>0 then
        local duration=seconds_per_beat*beats
        local least=duration*(abs(a)+abs(b)-math.sqrt(a*b))/3
        if sign(b)*(b*duration+travel)<least then travel=travel+sign(b) end
      end
      w.engage={elapsed=0,beats=beats,slope=slope,distance=travel,travel=0}
      w.velocity=before[k].velocity
    end
  end
end
function C:mesh(i,x,j,y)
  local factor=params:get("cl_settle")
  local ease=factor>0 and abs(self.w[i].velocity)>0.0001 and abs(self.w[j].velocity)>0.0001
  local before={}
  if ease then
    for k,w in ipairs(self.w) do before[k]={velocity=w.velocity,rate=w.rate} end
  end
  for n,e in ipairs(self.edges) do
    if (e.a==i and e.b==j) or (e.a==j and e.b==i) then
      if (e.a==i and e.x==x and e.y==y) or (e.b==i and e.x==y and e.y==x) then
        table.remove(self.edges,n)
        self:rebuild()
        self:notice("unlinked")
        return
      end
      table.remove(self.edges,n)
      self:rebuild()
      break
    end
  end
  if self.w[i].group==self.w[j].group then
    self:notice("already linked")
    return
  end
  -- Resolve ownership after splitting the old link. A sole motor always
  -- leads. If both sides have motors, the first side held wins.
  if not self.w[i].group.motor and self.w[j].group.motor then
    i,x,j,y=j,y,i,x
  end
  local incoming=self.w[j].group
  self.edges[#self.edges+1]={a=i,x=x,b=j,y=y}
  self:rebuild(i,ease)
  if ease then
    self:engage(self.w[i].group,incoming,j,before,factor)
  else
    for k in pairs(incoming.r) do self.w[k].engage=nil end
  end
  self:notice(i.." > "..j.."   "..x..":"..y)
end
-- Defer toggles until release, so a two-pad range never changes either bit.
function C:accent_pad(i,x,z)
  local w=self.w[i]
  local a=w.anchor
  if z==0 then
    if a and x==a.x then
      if not a.used then w.accent[x]=not w.accent[x] end
      w.anchor=nil
    end
  elseif not a then w.anchor={x=x}
  elseif x~=a.x then
    a.used=true
    w.lo,w.hi=min(a.x,x),max(a.x,x)
    w.cursor,w.last_step=nil,nil
    self:notice("acc "..i.."  "..w.lo.."-"..w.hi.."  ("..(w.hi-w.lo+1)..")",1.1)
  end
end
function C:pad(i,r,x,z)
  local w=self.w[i]
  local gear=self.rows==4 and 3 or 2
  if self.rows==4 and r==2 then
    if self.shift and z==1 then self:set_level(i,x)
    else self:accent_pad(i,x,z) end
    return
  end
  if z==0 then
    if r==1 then
      for k=#w.edits,1,-1 do
        local edit=w.edits[k]
        if edit.step==x then
          if not edit.used then w.hits[x]=not w.hits[x] end
          table.remove(w.edits,k)
        end
      end
    end
    local h=self.held[i]
    if r==gear and h and h.x==x then
      self.held[i]=nil
      if h.mod and not h.braking then
        self:unlink(i)
        self:notice("free "..i)
      elseif not h.mod and not h.used and h.time<brake_time then
        self:preset(i,x)
      end
    end
    return
  end
  if r==1 and self.shift then w.accent[x]=not w.accent[x]
  elseif r==1 and self.rows==4 then
    -- A tap toggles on release. Holding to tune never drops an existing hit.
    w.edits[#w.edits+1]={step=x}
  elseif r==1 then w.hits[x]=not w.hits[x]
  elseif r==gear then
    -- Column 1 stays down as a modifier. Consume the stop on the first
    -- speed press, so either release order and repeated speed taps work.
    local held=self.held[i]
    -- The first link pad stays in charge until its own release. A second
    -- finger rolling across the partner row can replace even column 1.
    if held and held.anchor then return end
    if held and held.x==1 and not held.partner then
      if x>1 and not held.mod and not self.shift
        and (not held.used or held.reverse) then
        held.used,held.reverse=true,x
        self:preset(i,x,true)
      end
      return
    end
    local h={x=x,time=0,mod=self.shift}
    self.held[i]=h
    if h.mod then return end
    for j=1,4 do
      local a=self.held[j]
      if j~=i and a and not a.mod and (a.anchor or not a.used) then
        h.used,a.used=true,true
        a.anchor,h.partner=true,true
        self:mesh(j,a.x,i,x)
        break
      end
    end
  elseif r==4 then
    local edit=w.edits[#w.edits]
    if edit then
      local step=edit.step
      edit.used=true
      w.hits[step]=true
      w.offsets[step]=x
      self:notice(string.format("%d.%d  %s  %+d st",i,step,T.note(self:note(i,step)),pitches[x]),0.8)
    else params:set("cl_pitch"..i,x) end
  end
end
function C:release()
  self.held={}
  for _,w in ipairs(self.w) do w.edits={}; w.anchor=nil end
end
function C:clear_pattern()
  self:release()
  for _,g in ipairs(self.groups) do self:stop_group(g) end
  self.edges,self.focus={},1
  params:set("cl_root",0)
  for i,w in ipairs(self.w) do
    params:set("cl_dir"..i,1)
    params:set("cl_pitch"..i,7)
    w.hits,w.accent,w.offsets=bits({}),bits({}),{}
    w.lo,w.hi,w.cursor,w.last_step=1,16,nil,nil
    w.pos,w.offset,w.nudge=-0.002,0,0
    w.flash,w.glow,w.step=0,{},nil
  end
  self:rebuild()
  self:notice("pattern cleared")
end
function C:moving()
  for _,w in ipairs(self.w) do
    if w.group.motor or (self.clocked and w.rate~=0) or abs(w.velocity)>0.0001 then return true end
  end
  return false
end
function C:action()
  if self:moving() then
    for _,g in ipairs(self.groups) do self:stop_group(g) end
  elseif self.clocked then self:set_rate(self.focus,self.w[self.focus].dir)
  else self:impulse(self.focus,0.75*self.w[self.focus].dir) end
end
function C:note(i,step)
  local w=self.w[i]
  return base[i]+pitches[w.pitch]+pitches[w.offsets[step] or 7]+params:get("cl_root")
end
-- The whole stripe moves with the global transpose. Prefer the sounding
-- note, then the same note in another octave, then the step's offset pad.
local function pitch_pad(w,step)
  local offset=w.offsets[step] or 7
  if offset==7 then return w.pitch end
  if w.pitch==7 then return offset end
  local target=pitches[w.pitch]+pitches[offset]
  local pad,distance=offset,math.huge
  for col,st in ipairs(pitches) do
    local d=abs(st-target)
    if d==0 then return col end
    if d%12==0 and d<distance then pad,distance=col,d end
  end
  return pad
end
-- Project accent brightness for the upcoming lap in the playing direction.
local function accented(w,x)
  if w.lo==1 and w.hi==16 then return w.accent[x] end
  local back=w.velocity<0
  local head=w.cursor or (back and w.hi or w.lo)
  local ref=w.last_step or ((back and math.ceil(16*w.pos)-1 or floor(16*w.pos)+1)%16+1)
  local distance=back and -((ref-x)%16) or (x-ref)%16
  return w.accent[w.lo+(head-w.lo+distance)%(w.hi-w.lo+1)]
end
function C:cross(i,x,steps,skip_midi)
  local w=self.w[i]
  -- Advance through rests, mutes and the step-16 seam without restarting.
  if w.lo~=1 or w.hi~=16 then
    local dir=sign(w.velocity)
    local prev=w.cursor or (dir<0 and w.hi+1 or w.lo-1)
    w.cursor=w.lo+(prev-w.lo+dir*(steps or 1))%(w.hi-w.lo+1)
    w.last_step=x
  end
  if not w.hits[x] then return end
  -- Muted rotors still drive their partners and show each hit.
  w.flash,w.step=0.092,x
  local level=params:get("cl_level"..i)
  if level==0 then return end
  if self.rows==4 then w.glow[pitch_pad(w,x)]=pulse_time end
  local force=(0.36+0.46*min(1,abs(w.velocity)))*(accented(w,x) and 1.2 or 0.77)
  local output=params:get("cl_output"..i)
  local note=self:note(i,x)
  force=force*(level/100)
  if output~=1 and not skip_midi then self:send_note(i,note,force) end
  if output~=2 then
    local decay=({0.68,0.21,0.36,0.86})[i]*params:get("cl_ring")/54
    engine.strike(i,T.hz(note),force,decay,(i-1)/3,sign(w.velocity))
  end
end
function C:crossings(i,first,last,dir)
  -- A fast chain can turn many times in one timer tick. Keep up to four
  -- hits from the latest lap, counting all skipped steps in the accent loop.
  local count=(last-first)*dir+1
  local start=first
  -- Simultaneous hits share one MIDI voice. Send just the newest one.
  local latest
  if count>1 then
    local hits=0
    for n=0,min(count,16)-1 do
      start=last-n*dir
      if self.w[i].hits[start%16+1] then
        latest=latest or start
        hits=hits+1
        if hits==4 then break end
      end
    end
  end
  local steps=(start-first)*dir+1
  for k=start,last,dir do
    self:cross(i,k%16+1,steps,latest and k~=latest)
    steps=1
  end
end
-- Cubic Hermite displacement relative to the moving target. Start at
-- the incoming speed and end at the exact phase with zero relative speed.
-- Differences of positions keep the last partial timer tick continuous.
local function settle(w,beat_delta)
  local s=w.engage
  if not s then return 0 end
  s.elapsed=min(s.elapsed+beat_delta,s.beats)
  local u=s.elapsed/s.beats
  local last=s.travel
  s.travel=s.slope*u*(1-u)^2+s.distance*u*u*(3-2*u)
  if u>=1 then w.engage=nil end
  return s.travel-last
end
-- Follow the same parent links as the screen, starting at the current
-- driver. Smooth and limit the hand once, before applying signed ratios.
-- A child can add a slip of its own without feeding it upstream.
function C:slip_branch(i,from,inherited,fraction,limit)
  local w=self.w[i]
  if not from then w.slip=0 end
  local own=T.clamp(w.slip*fraction,-limit,limit)
  if abs(w.slip-own)<0.000001 then own=w.slip end
  w.slip=w.slip-own
  w.nudge=inherited+own
  local r=w.group.r
  for _,l in ipairs(self.stems[i]) do
    local child=l.a==i and l.b or l.a
    if child~=from then
      self:slip_branch(child,i,w.nudge*r[child]/r[i],fraction,limit)
    end
  end
end
function C:tick(dt)
  local now=util.time()
  local deadline=self.confirm_until or self.cleared_until
  if deadline and (now>=deadline or not norns.menu.status()) then
    self.confirm_until,self.cleared_until=nil,nil
    self.new_pattern.name="new pattern"
  end
  for _,w in ipairs(self.w) do
    local held=w.held_note
    if held and (now>=held.deadline or held.port.device~=held.device) then
      release_note(w)
    end
  end
  for i,h in pairs(self.held) do
    h.time=h.time+dt
    if h.mod and h.time>=brake_time then
      if not h.braking then
        self:cancel_settle(self.w[i].group)
        self:notice("brake "..i,0.6)
        h.braking=true
      end
      if self.clocked or self.w[i].group.motor then self:stop_group(self.w[i].group) end
    end
  end
  local previous=self.beat
  self.beat=clock.get_beats()
  -- A reset or seek moves the playheads without firing missed notes.
  if not previous or self.beat<previous or self.beat-previous>0.25 then previous=self.beat end
  local scale=clock.get_tempo()/240
  local drag=params:get("cl_drag")/105
  local recovery=6908/params:get("cl_return")
  local slip_fraction=1-math.exp(-dt/0.024)
  for _,g in ipairs(self.groups) do
    g.travel=0
    if self.clocked or g.motor then
      g.v=self.w[g.driver].rate*scale/g.r[g.driver]
      if g.bend~=0 then
        -- Integrate the speed change exactly, even across uneven timer ticks.
        local v=g.bend*math.exp(-recovery*dt)
        if abs(v*g.r[g.driver])<0.0001 then v=0 end
        g.travel=(g.bend-v)/recovery
        g.bend=v
      end
    else
      local loss=drag
      for j in pairs(g.r) do
        local h=self.held[j]
        if h and h.braking then loss=loss+12 end
      end
      local v=g.v*math.exp(-loss*dt)
      if abs(v)*g.peak<0.009 then
        if g.v~=0 then self:cancel_settle(g) end
        v=0
      end
      self:speed(g,v)
    end
    self:slip_branch(g.driver,nil,0,slip_fraction,dt*3)
  end
  if params:get("cl_pulse")==2 then
    self.phase=(self.clocked and self.beat/3 or util.time()/1.5)%1
  else self.phase=nil end
  for i,w in ipairs(self.w) do
    w.flash=max(0,w.flash-dt)
    for col,left in pairs(w.glow) do
      if left<=dt then w.glow[col]=nil else w.glow[col]=left-dt end
    end
    local g=w.group
    local shifting=w.engage
    -- Motor transitions follow the live beat, including tempo changes.
    -- Coasting rotors still settle if an external transport is stopped.
    local beat_delta=(self.clocked or g.motor) and self.beat-previous or dt*scale*4
    local extra=w.nudge+g.travel*g.r[i]+settle(w,beat_delta)
    if shifting and not w.engage and abs(wrapped(w.offset+extra))<1e-10 then
      extra=T.round(w.offset+extra)-w.offset
    end
    w.velocity=g.v*g.r[i]+extra/dt
    if w.velocity==0 then release_note(w) end
    local a=w.pos*16
    local b=a+w.velocity*16*dt
    if (self.clocked or g.motor) and w.rate~=0 then
      -- A motor returns to the original speed, keeping the phase played by hand.
      -- Use the same rate at both endpoints so preset changes never sweep hits.
      a=previous*w.rate*4+w.offset*16
      b=self.beat*w.rate*4+(w.offset+extra)*16
    end
    w.offset=(w.offset+extra)%1
    -- Cross unwrapped boundaries before reducing the rotor modulo one.
    if b>a then
      self:crossings(i,floor(a)+1,floor(b),1)
    elseif b<a then
      self:crossings(i,math.ceil(a)-1,math.ceil(b),-1)
    end
    w.pos=(b/16)%1
  end
end
-- A shared pad reveals all direct partners. If the driver speed has
-- its own pad, holding it reveals the pairs attached to that rotor.
function C:inspect_gear(i,x)
  local h=self.held[i]
  if not h then return false end
  local pad=h.reverse or h.x
  if pad==x then return true end
  local group=self.w[i].group
  if group.driver~=i or group.motor~=pad then return false end
  for _,e in ipairs(self.edges) do
    if (e.a==i and e.x==pad) or (e.b==i and e.y==pad) then return false end
  end
  return true
end
-- Reserve separate brightness bands, even at the peak of a link pulse.
-- A pad that also sets the motor is painted last, in the highest band.
local function link_light(group,i,pulse)
  if not group.motor then return pulse and 7+T.round(8*pulse) or 12 end
  if group.driver==i then return pulse and 7+T.round(3*pulse) or 9 end
  return pulse and 4+T.round(2*pulse) or 5
end
function C:spotlight(g,i,y,gear)
  -- Wait until release can no longer set a speed. A two-key gesture
  -- already consumed the tap, so show both rows immediately in that case.
  local active=false
  for _,h in pairs(self.held) do
    if h.used or h.time>=brake_time then active=true;break end
  end
  if not active then return false end
  local w=self.w[i]
  local group=w.group
  local lit={}
  local held=self.held[i]
  if held then
    lit[held.x]=15
    if held.reverse then lit[held.reverse]=15 end
  end
  for _,e in ipairs(self.edges) do
    if self:inspect_gear(e.a,e.x) or self:inspect_gear(e.b,e.y) then
      local l=group.motor and link_light(group,i) or 15
      if i==e.a then lit[e.x]=l end
      if i==e.b then lit[e.y]=l end
      if group.motor and group.driver==i and group.r[e.a] then lit[group.motor]=15 end
    end
  end
  for x=1,16 do
    g:led(x,y+1,w.hits[x] and 1 or 0)
    local guide=(x==1 or x%4==0) and 2 or 1
    g:led(x,y+gear,lit[x] or guide)
    if self.rows==4 then
      g:led(x,y+2,w.accent[x] and x>=w.lo and x<=w.hi and 1 or 0)
      g:led(x,y+4,x==w.pitch and 0 or 1)
    end
  end
  return true
end
function C:draw_grid(g,i,y)
  local gear=self.rows==4 and 3 or 2
  if next(self.held) and self:spotlight(g,i,y,gear) then return end
  local w=self.w[i]
  local current=T.round(w.pos*16)%16+1
  local edit=w.edits[#w.edits]
  local pitch=edit and (w.offsets[edit.step] or 7) or w.pitch
  local group=w.group
  local motor=group.driver==i and group.motor
  local powered=group.motor and group.mass>1
  local fader
  if self.shift and self.rows==4 then
    local level=params:get("cl_level"..i)
    fader=level==0 and 1 or max(2,1+T.round(level*15/100))
  end
  for x=1,16 do
    local l=w.hits[x] and (accented(w,x) and 11 or 7) or 0
    if x==current then l=max(l,3) end
    if w.flash>0 and w.step==x then l=15 end
    if edit and edit.step==x then l=15 end
    g:led(x,y+1,l)
    local guide=(x==1 or x%4==0) and 2 or 1
    g:led(x,y+gear,powered and guide or guide*2)
    if self.rows==4 then
      if fader then
        g:led(x,y+2,x==fader and 15 or (x<fader and 6 or 0))
      else
        local acc=w.accent[x] and 9 or (w.hits[x] and 2 or 1)
        if w.lo~=1 or w.hi~=16 then
          if x<w.lo or x>w.hi then acc=0
          elseif w.cursor==x then acc=w.accent[x] and 15 or 8
          elseif w.accent[x] then acc=11
          else acc=(x==w.lo or x==w.hi) and 5 or 3 end
        end
        if w.anchor and w.anchor.x==x then acc=15 end
        g:led(x,y+2,acc)
      end
      -- Keep the tuning notch darker than the stripe, even at the peak.
      local light=pitch==x and 0 or (x==7 and 7 or 12)
      if not edit and w.glow[x] then
        local lift=pitch==x and 5 or (x==7 and 4 or 3)
        light=light+T.round(lift*w.glow[x]/pulse_time)
      end
      g:led(x,y+4,light)
    end
  end
  local motor_pulse
  if self.held[i] then g:led(self.held[i].x,y+gear,15) end
  for n,e in ipairs(self.edges) do
    if e.a==i or e.b==i then
      local col=e.a==i and e.x or e.y
      local pulse
      if self.phase then
        local t=(self.phase-(self.pulses[n]-1)/3)%1
        pulse=math.cos(math.pi*t)^6
      end
      if col==motor then motor_pulse=pulse
      else g:led(col,y+gear,link_light(group,i,pulse)) end
    end
  end
  if motor then
    local level=15
    if w.rate<0 then
      local breath=(1+math.cos(util.time()*math.pi*0.8))/2
      local low=powered and 11 or 9
      level=low+(15-low)*breath
    end
    if motor_pulse then
      local low=w.rate<0 and (level+11)/2 or 12
      level=low+(15-low)*motor_pulse
    end
    g:led(motor,y+gear,T.round(level))
  end
end
function C:draw_arc(a,i)
  local w=self.w[i]
  for x,on in ipairs(w.hits) do
    if on then T.led(a,i,(x-1)*4,accented(w,x) and 11 or 6) end
  end
  for k=min(10,T.round(abs(w.velocity)*6)),1,-1 do
    T.led(a,i,w.pos*64-k*sign(w.velocity),11-k)
  end
  T.led(a,i,w.pos*64,15)
end
function C:status()
  local w=self.w[self.focus]
  local edit=w.edits[#w.edits]
  if edit then return "step "..edit.step.."  "..T.note(self:note(self.focus,edit.step)) end
  if w.group.motor then
    return string.format("motor %d  %.0f bpm",w.group.driver,clock.get_tempo())
  end
  if self.clocked then
    return string.format("%s   %.0f bpm",T.note(self:note(self.focus)),clock.get_tempo())
  end
  return string.format("%s   %+.1f rpm",T.note(self:note(self.focus)),self.w[self.focus].velocity*60)
end
-- Trace outwards from the current driver, independent of press order.
function C:mark_parents(i,from)
  for _,l in ipairs(self.stems[i]) do
    local child=l.a==i and l.b or l.a
    if child~=from then
      T.box(l[i]-2,51,5,1,15)
      self:mark_parents(child,i)
    end
  end
end
function C:screen()
  for _,l in ipairs(self.links) do
    local a,b=l[l.a],l[l.b]
    -- Leave a pixel of space on each side of a crossing.
    if l.y>56 then
      T.box(a-1,55,3,l.y-55,0)
      T.box(b-1,55,3,l.y-55,0)
    end
    T.box(a,51,1,l.y-51,7)
    T.box(b,51,1,l.y-51,7)
    T.box(a,l.y,b-a+1,1,9)
  end
  for _,g in ipairs(self.groups) do self:mark_parents(g.driver) end
  for i,w in ipairs(self.w) do
    local cx=16+(i-1)*32
    screen.level(i==self.focus and 9 or 3)
    -- Start at the rim so the arc cannot pick up the previous label's cursor.
    screen.move(cx+11,33)
    screen.circle(cx,33,11); screen.stroke()
    for x,on in ipairs(w.hits) do
      if on then
        local theta=(x-1)*math.pi/8
        T.pixel(cx+13*math.sin(theta),33-13*math.cos(theta),14)
      end
    end
    local theta=w.pos*math.pi*2
    T.line(cx,33,cx+10*math.sin(theta),33-10*math.cos(theta),15)
    if w.flash>0 then T.box(cx-1,32,3,3,15) end
    local label=(self.clocked or w.group.motor) and rate_label(w.rate) or tostring(i)
    if w.engage then
      local speed=w.velocity*240/max(1,clock.get_tempo())
      label=string.format("%+.1f",abs(speed)<0.05 and 0 or speed)
    end
    T.txt(cx-2*#label,18,label,(w.engage or i==self.focus) and 15 or 6)
    if w.group.motor and w.group.driver==i then T.line(cx-6,48,cx+6,48,15) end
  end
end
function C:export()
  local drivers={}
  for _,g in ipairs(self.groups) do drivers[#drivers+1]=g.driver end
  return {edges=self.edges,drivers=drivers,wheels=T.array(4,function(i)
    local w=self.w[i]
    return {hits=w.hits,accent=w.accent,pos=w.pos,offsets=w.offsets,phase=w.offset,
      lo=w.lo,hi=w.hi,cursor=w.cursor,last_step=w.last_step}
  end)}
end
function C:restore(d)
  if not d.wheels then return end
  for i,w in ipairs(self.w) do
    local s=d.wheels[i]
    if s then
      w.hits,w.accent,w.pos=s.hits,s.accent,s.pos
      w.offsets=s.offsets or {}
      w.offset=s.phase or 0
      w.lo,w.hi=s.lo or 1,s.hi or 16
      w.cursor,w.last_step=s.cursor,s.last_step
    end
  end
  self.edges=d.edges or {}
  self:rebuild()
  for _,i in ipairs(d.drivers or {}) do
    if self.w[i] then self.w[i].group.driver=i end
  end
end

T.bind(C)
local finish=cleanup
function cleanup()
  if C.w then for _,w in ipairs(C.w) do release_note(w) end end
  finish()
end
return C
