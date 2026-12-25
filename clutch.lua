-- clutch
-- four geared sequencers
-- for grid and arc
--
-- tap a gear to start
-- 1 stop / 8 normal
-- 1 + speed: reverse
-- hold two rows to link
-- turn follower to slip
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
local cap=1.55 -- maximum turns/second, even on the smallest gear
-- Signed turns per four beats. Linked followers can also have gear-derived rates.
local rates={0,1/4,1/3,1/2,2/3,3/4,1,5/4,4/3,3/2,5/3,2,5/2,3,4}
local presets={0,1/4,1/3,1/2,2/3,3/4,7/8,1,9/8,5/4,4/3,3/2,5/3,7/4,15/8,2}
local ticks=16
local brake_time=0.35
local function rate_label(rate)
  if rate==0 then return "-" end
  local prefix=rate<0 and "-" or ""
  rate=abs(rate)
  for d=1,64 do
    local n=T.round(rate*d)
    if abs(rate*d-n)<1e-7 then
      return prefix..n..(d==1 and "x" or "/"..d)
    end
  end
  return prefix..string.format("%.2g",rate)
end

function C:add_levels()
  for i=1,4 do
    self:number("cl_level"..i,"wheel "..i.." level",0,100,100)
  end
end
function C:set_level(i,x)
  local level=T.round((x-1)*100/15)
  params:set("cl_level"..i,level)
  self:notice("wheel "..i.."  "..(level==0 and "mute" or level.."%"),0.9)
end
function C:setup()
  self:option("cl_speed","speed mode",{"free","clocked"},1)
  self:option("cl_pulse","link pulse",{"off","on"},1)
  self:option("cl_slip","gear slip",{"on","motors only","off"},1)
  self:number("cl_return","motor return ms",120,2500,850)
  self:number("cl_drag","friction",0,100,22)
  self:number("cl_force","push",1,100,55)
  self:number("cl_ring","decay",5,100,54)
  self:number("cl_root","transpose",-12,12,0)
  self.w=T.array(4,function(i)
    local w={pos=-0.002,velocity=0,rate=0,delta=0,offset=0,slip=0,hits=bits(pattern[i]),accent=bits({1,9}),
      pitch=7,offsets={},edits={},glow={},flash=0,step=0,lo=1,hi=16}
    self:option("cl_pitch"..i,"wheel "..i.." pitch",
      T.array(16,function(x) return string.format("%+d st",pitches[x]) end),7)
    params:set_action("cl_pitch"..i,function(x) w.pitch=x end)
    return w
  end)
  self.edges={}
  self.held={}
  self.groups={}
  self:add_levels()
  self:rebuild()
  params:set_action("cl_speed",function(x) self:set_clocked(x==2) end)
end

-- Each group has a signed ratio per wheel relative to its first wheel.
-- A forest prevents incompatible ratios around a closed loop.
function C:rebuild(driver)
  self.groups={}
  local function visit(group,i,r)
    if group.r[i] then return end
    group.r[i]=r
    group.mass=group.mass+r*r
    group.peak=max(group.peak,abs(r))
    self.w[i].group=group
    for _,edge in ipairs(self.edges) do
      if edge.a==i then visit(group,edge.b,-r*edge.x/edge.y)
      elseif edge.b==i then visit(group,edge.a,-r*edge.y/edge.x) end
    end
  end
  local old={}
  for j,wheel in ipairs(self.w) do old[j]=wheel.group; wheel.group=nil end
  for i,w in ipairs(self.w) do
    if not w.group then
      local g={r={},mass=0,peak=0,bend=0}
      self.groups[#self.groups+1]=g
      visit(g,i,1)
      -- Keep the motor with its own wheel when splitting a train. If two
      -- motors join, the group whose gear was held first runs the train.
      local first=g.r[driver] and driver or i
      local prev=old[first]
      g.driver=(prev and g.r[prev.driver] and prev.driver) or first
      if not prev or not prev.motor or not g.r[prev.driver] then
        for j=1,4 do
          if g.r[j] and old[j] and old[j].motor and old[j].driver==j then
            prev=old[j]; break
          end
        end
      end
      if prev and prev.motor and g.r[prev.driver] then
        g.driver,g.motor=prev.driver,prev.motor
        local ratio=prev.r[g.driver]/g.r[g.driver]
        g.bend=T.clamp(prev.bend*ratio,-3/g.peak,3/g.peak)
        self:set_rate(g.driver,presets[g.motor]*sign(self.w[g.driver].rate))
      elseif self.clocked then
        local source=first
        if self.w[source].rate==0 then
          for j in pairs(g.r) do if self.w[j].rate~=0 then source=j; break end end
        end
        self:set_rate(source,self.w[source].rate)
      else
        local p=0
        for j,r in pairs(g.r) do
          local v=old[j] and old[j].v*old[j].r[j] or self.w[j].velocity
          p=p+v*r
        end
        self:speed(g,p/g.mass)
      end
    end
  end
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
function C:stop_group(g)
  g.motor,g.bend=nil,0
  for j in pairs(g.r) do
    local w=self.w[j]
    w.rate,w.delta,w.slip=0,0,0
  end
  self:speed(g,0)
end
function C:preset(i,x,reverse)
  local w=self.w[i]
  local g=w.group
  if x==1 then
    self:stop_group(g)
    self:notice("stop "..i,0.65)
    return
  end
  local direction=reverse and -1 or 1
  -- Repeating a signed preset syncs the group. Changing direction alone
  -- must not erase the timing played into the followers.
  local reset=g.motor==x and g.driver==i and sign(w.rate)==direction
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
  local v=rate/g.r[i]
  -- Transpose an extreme gear train down by octaves, preserving every ratio.
  while abs(v)*g.peak>rates[#rates]+1e-7 do v=v/2 end
  g.v=v*clock.get_tempo()/240
  for j,r in pairs(g.r) do
    local w=self.w[j]
    w.rate,w.velocity,w.delta=v*r,g.v*r,0
  end
end
function C:set_clocked(on)
  if self.clocked==on then return end
  self.clocked=on
  self.beat=clock.get_beats()
  for _,g in ipairs(self.groups) do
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
  if g.motor then g.motor,g.bend=nil,0 end
  for k=1,min(abs(count),#rates*2) do self:step_rate(i,sign(count)) end
end
function C:speed(g,v)
  g.v=T.clamp(v,-cap/g.peak,cap/g.peak)
  for j,r in pairs(g.r) do self.w[j].velocity=g.v*r end
end
function C:impulse(i,dv)
  local g=self.w[i].group
  self:speed(g,g.v+dv*g.r[i]/g.mass)
end
function C:turn(i,d)
  local w=self.w[i]
  local g=w.group
  if not g.motor and g.v==0 then g.driver=i end
  local slip=params:get("cl_slip")
  if i~=g.driver and g.v~=0 and (slip==1 or (slip==2 and g.motor)) then
    -- A hand on a follower moves just that playhead. No change to the train.
    w.slip=T.clamp(w.slip+d/256,-1,1)
    self:notice("slip "..i,0.35)
    return
  end
  if g.motor then
    local push=d*params:get("cl_force")/4400
    g.bend=T.clamp(g.bend+push/g.r[i],-3/g.peak,3/g.peak)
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
function C:mesh(i,x,j,y)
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
  self.edges[#self.edges+1]={a=i,x=x,b=j,y=y}
  self:rebuild(i)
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
    if held and held.x==1 then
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
      if j~=i and a and not a.mod and not a.used then
        h.used,a.used=true,true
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
function C:moving()
  for _,w in ipairs(self.w) do
    if w.group.motor or (self.clocked and w.rate~=0) or abs(w.velocity)>0.0001 then return true end
  end
  return false
end
function C:action()
  if self:moving() then
    for _,g in ipairs(self.groups) do self:stop_group(g) end
  elseif self.clocked then self:set_rate(self.focus,1)
  else self:impulse(self.focus,0.75) end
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
function C:cross(i,x)
  local w=self.w[i]
  -- Advance through rests, mutes and the step-16 seam without restarting.
  if w.lo~=1 or w.hi~=16 then
    local dir=sign(w.velocity)
    if w.cursor then w.cursor=w.lo+(w.cursor-w.lo+dir)%(w.hi-w.lo+1)
    else w.cursor=dir<0 and w.hi or w.lo end
    w.last_step=x
  end
  if not w.hits[x] then return end
  -- Muted wheels still drive their partners and show each hit.
  w.flash,w.step=0.092,x
  local level=params:get("cl_level"..i)
  if level==0 then return end
  if self.rows==4 then w.glow[pitch_pad(w,x)]=pulse_time end
  local force=(0.36+0.46*min(1,abs(w.velocity)))*(accented(w,x) and 1.2 or 0.77)
  local decay=({0.68,0.21,0.36,0.86})[i]*params:get("cl_ring")/54
  engine.strike(i,T.hz(self:note(i,x)),force*(level/100),decay,(i-1)/3,sign(w.velocity))
end
function C:tick(dt)
  for i,h in pairs(self.held) do
    h.time=h.time+dt
    if h.mod and h.time>=brake_time then
      if not h.braking then self:notice("brake "..i,0.6); h.braking=true end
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
        if abs(v)*g.peak<0.0001 then v=0 end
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
      if abs(v)*g.peak<0.009 then v=0 end
      self:speed(g,v)
    end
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
    local slip=T.clamp(w.slip*slip_fraction,-dt*3,dt*3)
    if abs(w.slip-slip)<0.000001 then slip=w.slip end
    w.slip=w.slip-slip
    local extra=slip+g.travel*g.r[i]
    w.velocity=g.v*g.r[i]+extra/dt
    local a=w.pos*16
    local b=a+w.velocity*16*dt
    if (self.clocked or g.motor) and w.rate~=0 then
      -- A motor returns to the original speed, keeping the phase played by hand.
      -- Use the same rate at both endpoints so preset changes never sweep hits.
      a=previous*w.rate*4+w.offset*16
      b=self.beat*w.rate*4+(w.offset+extra)*16
    end
    w.offset=(w.offset+extra)%1
    -- Cross unwrapped boundaries before reducing the wheel modulo one.
    if b>a then
      for k=floor(a)+1,floor(b) do self:cross(i,k%16+1) end
    elseif b<a then
      for k=math.ceil(a)-1,math.ceil(b),-1 do self:cross(i,k%16+1) end
    end
    w.pos=(b/16)%1
  end
end
-- A shared pad reveals all direct partners. If the driver speed has
-- its own pad, holding it reveals the pairs attached to that wheel.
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
function C:spotlight(g,i,y,gear)
  -- Wait until release can no longer set a speed. A two-key gesture
  -- already consumed the tap, so show both rows immediately in that case.
  local active=false
  for _,h in pairs(self.held) do
    if h.used or h.time>=brake_time then active=true;break end
  end
  if not active then return false end
  local lit={}
  local held=self.held[i]
  if held then
    lit[held.x]=true
    if held.reverse then lit[held.reverse]=true end
  end
  for _,e in ipairs(self.edges) do
    if self:inspect_gear(e.a,e.x) or self:inspect_gear(e.b,e.y) then
      if i==e.a then lit[e.x]=true end
      if i==e.b then lit[e.y]=true end
    end
  end
  local w=self.w[i]
  for x=1,16 do
    g:led(x,y+1,w.hits[x] and 1 or 0)
    local guide=(x==1 or x%4==0) and 7 or 5
    g:led(x,y+gear,lit[x] and 15 or guide)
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
    g:led(x,y+gear,(x==1 or x%4==0) and 4 or 2)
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
  local motor=w.group.driver==i and w.group.motor
  local reverse=motor and w.rate<0
  local breath=reverse and (1+math.cos(util.time()*math.pi*0.8))/2
  local linked=false
  for n,e in ipairs(self.edges) do
    if e.a==i or e.b==i then
      local col=e.a==i and e.x or e.y
      local level=12
      if col==motor then linked=true end
      if self.phase then
        local t=(self.phase-(self.pulses[n]-1)/3)%1
        -- Keep the link peaks together while the reverse motor breathes
        -- between them. Followers never display a motor of their own.
        local low=reverse and col==motor and (8+4*breath) or 7
        level=T.round(low+(15-low)*math.cos(math.pi*t)^6)
      end
      g:led(col,y+gear,level)
    end
  end
  if reverse and not (linked and self.phase) then
    g:led(motor,y+gear,9+T.round(6*breath))
  elseif motor and not linked then
    g:led(motor,y+gear,15)
  end
  if self.held[i] then g:led(self.held[i].x,y+gear,15) end
end
function C:draw_arc(a,i)
  local w=self.w[i]
  for x,on in ipairs(w.hits) do
    if on then T.led(a,i,(x-1)*4,accented(w,x) and 11 or 6) end
  end
  for k=T.round(abs(w.velocity)*6),1,-1 do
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
function C:screen()
  for _,e in ipairs(self.edges) do
    local a,b=min(e.a,e.b),max(e.a,e.b)
    local y=56+3*(b-a-1)
    T.line(16+(a-1)*32,49,16+(a-1)*32,y,7)
    T.line(16+(b-1)*32,49,16+(b-1)*32,y,7)
    T.line(16+(a-1)*32,y,16+(b-1)*32,y,9)
  end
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
    T.txt(cx-2*#label,18,label,i==self.focus and 15 or 6)
    if w.group.motor and w.group.driver==i then T.line(cx-6,48,cx+6,48,15) end
  end
end
function C:export()
  return {edges=self.edges,wheels=T.array(4,function(i)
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
end

return T.bind(C)
