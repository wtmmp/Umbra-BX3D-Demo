local m=manager.machine
local cpu=m.devices[':maincpu']
local screen=m.screens[':screen']
local ram,bus=cpu.spaces.program,cpu.spaces.io
local video=m.devices[':upd7220'].spaces.videoram
local function now() return m.time:as_double() end
local function snap(s) screen:snapshot(dir..s..'.png') end
local watch={'view','demo','beam','shake','kills','swung'}
local log=io.open(dir..'frames.tsv','w')
log:write('time\tms\trmw\twrites\tswing\tmoving\tfoes\torbs\thp\tx\tz\t'..table.concat(watch,'\t')..'\tlift\tripple\n')
local low={} do local lo=io.open(builddir..'pondlow.inc','r') if lo then for line in lo:lines() do local k,v=line:match('^(%w+) equ (%d+)') if k then low[k]=tonumber(v) end end lo:close() end end
local function ripple() return low.RBOX and ram:read_u8(low.RBOX) or 0 end          -- is a ripple's picture on the screen
local function boxes() local o={} for _,j in ipairs({0,4,3}) do local a=sy.OBJ+32*j o[#o+1]=string.format('%d:%02x%02x.%02x-%02x.%02x-%02x',ram:read_u8(a),ram:read_u8(a+1),ram:read_u8(a+4),ram:read_u8(a+13),ram:read_u8(a+14),ram:read_u8(a+15),ram:read_u8(a+16)) end return table.concat(o,' ') end
local entry,start,active,swing,writes,burst,peak,faults,images=nil,nil,nil,0,0,0,0,0,0
local samples=0
timertrap=bus:install_read_tap(0x82,0x82,'timer fault test',function(p,v)
    if entry then samples=samples+1 if stuck then return 255 end end
end)
if busy then
    busytrap=bus:install_read_tap(0x41,0x41,'busy speaker',function(p,v)
        if entry then return v|2 end
    end)
end
local timing=io.open(dir..'runtime.tsv','w')
timing:write('time\tdt\tlock\tcool\tclockreads\twaveclock\n')
local bootio,playio,motors=0,0,0
-- Sample the real Z80 routine at its CALL and RET. The taps only observe.
local water,startstep,inputid,xin,yin,pressure,lastredraw=io.open(dir..'water.tsv','w')
water:write('time\tms\tactor\tx\ty\tpressure\tupdated\tactive\n')
if low.PONDGO then
  watertap=ram:install_read_tap(low.PONDGO,low.PONDGO+3,'water',function(p,v)
    if not start or p~=cpu.state.PC.value then return end
    if p==low.PONDGO then
      startstep=now()
      inputid=ram:read_u8(low.POKES)~=0 and ram:read_u8(low.PVIEW) or 0
      xin=ram:read_u16(low.POKES+1) yin=ram:read_u16(low.POKES+3)
      pressure=ram:read_u8(low.POKES+5)
    elseif p==low.PONDGO+3 and startstep then
      water:write(string.format('%.6f\t%.4f\t%d\t%d\t%d\t%d\t%d\t%d\n',
        startstep-start,(now()-startstep)*1000,inputid,xin,yin,pressure,(cpu.state.AF.value>>8),ripple()))
      startstep=nil
    end
  end)
end
local notes=io.open(dir..'tones.tsv','w')
toneprobe=bus:install_write_tap(0x41,0x41,'tone bytes',function(p,v)
    if start then notes:write(string.format('%.6f\t%d\t%d\t%d\t%d\t%d\n',now()-start,v,ram:read_u8(sy['lake.mleft']),ram:read_u8(sy['lake.armed']),ram:read_u16(sy['lake.mwait']),ram:read_u16(sy['lake.mat']))) end
end)
local reading,angleio,events,iofrom=false,0,0,0
local rotating=false
local ioevents=io.open(dir..'io.tsv','w')
ioevents:write('time\tevent\trecord\tcount\tfdc\n')
local function ioe(event)
    if start then ioevents:write(string.format('%.6f\t%s\t%d\t%d\t%d\n',now()-start,event,cpu.state.HL.value,cpu.state.BC.value>>8,angleio)) end
end
local function fdcport(p,v)

    if start and reading and rotating then angleio=angleio+1 elseif start then playio=playio+1 else bootio=bootio+1 end
end
fdcr=bus:install_read_tap(0x50,0x51,'floppy read',fdcport)
fdcw=bus:install_write_tap(0x50,0x51,'floppy write',fdcport)
local motorreport=false
sysprobe=bus:install_read_tap(0x13,0x13,'drive status',function(p,v)
    if start and motorreport then print('MOTOR',now()-start,v) motorreport=false end
end)
motor=bus:install_write_tap(0x14,0x14,'motor',function() if start and not (reading and rotating) then motors=motors+1 end end)
local fields,held={},{}
for _,port in pairs(m.ioport.ports) do for _,f in pairs(port.fields) do
    local key=f.name:lower()
    local c=key:match('^(%w)%s') or key
    if c:match('^%w$') or c=='space' then fields[c]=f end
end end
-- Count the read-modify-write cycles the real chip would need: one per drawn
-- pixel and one per written word. MAME performs them in no time at all.
local stream=nil
local rmw,rcmd,rn,rdc,wframe=0,0,0,0,0
gdc=bus:install_write_tap(0xa0,0xa1,'video',function(p,v)
    if stream then stream=(stream*65599+p*256+v)&0xffffffff end
    if p==0xa1 then
        if v==0x6c then rmw=rmw+rdc+1 rdc=0 end
        rcmd,rn=v,0
    else
        rn=rn+1
        if rcmd==0x4c then
            if rn==2 then rdc=v elseif rn==3 then rdc=rdc+(v&0x3f)*256 end
        elseif rcmd&0xe4==0x20 and rn%2==0 then rmw=rmw+rdc+1 rdc=0 end
    end
    if not entry then return end
    writes=writes+1 burst=burst+1
    if burst>peak then peak=burst end
    if burst==17 then faults=faults+1 if faults<6 then print('FIFO',now(),p,v,string.format('%x',cpu.state.PC.value)) end end
end)
fifo=bus:install_read_tap(0xa0,0xa0,'fifo',function(p,v) if v&4~=0 then burst=0 end end)
local cost,phase,since,count={},0,0,{}
prof=bus:install_write_tap(0xf1,0xf1,'prof',function(p,v)
    local t=now() cost[phase]=(cost[phase] or 0)+t-since count[phase]=(count[phase] or 0)+1
    phase,since=v,t
end)

-- Optional timing replay for identical-work benchmarks only. Normal runs,
-- recordings and the interactive launcher never override timer samples.
local clockfile,playback,limit=nil,false,nil
if cadence~='' then
    playback=cadence~='record'
    if playback then
        clockfile=assert(io.open(cadence..'/ticks.tsv','r'))
        local f=assert(io.open(cadence..'/frames.tsv','r')) limit=-1
        for line in f:lines() do limit=limit+1 end f:close()
    else clockfile=assert(io.open(dir..'ticks.tsv','w')) end
    -- Every gameplay clock sample must agree. The smaller
    -- shoreline projection can retire the wave earlier. Associate
    -- water samples with their own update, never a following update.
    local pending=nil
    local function tick(kind,v)
        if playback then
            local row=pending or clockfile:read('l')
            pending=nil
            if kind=='C' then
                while row and row:sub(1,1)=='W' do row=clockfile:read('l') end
            elseif row and row:sub(1,1)=='C' then
                pending=row
                return v
            end
            if not row then return v end
            return tonumber(row:sub(2))
        end
        clockfile:write(kind..v..'\n')
        return v
    end
    ctap=bus:install_read_tap(0x82,0x82,'game time',function(p,v)
        if start and cpu.state.PC.value==sy.clock+8 then return tick('C',v) end
    end)
    rtap=ram:install_read_tap(sy['lake.rclock'],sy['lake.rclock']+1,'wave time',function(p,v)
        local pc=cpu.state.PC.value
        if start and pc>=sy['lake.step'] and pc<sy['lake.step.time'] then return tick('W',v) end
    end)
end
local meters={}
if boxeslog then
    local cost=io.open(dir..'cost.tsv','w')
    local labels={'foe.alive','orb','lake.solve','lake.step.render','shoot','burn','comp.stream','cel.overlay','cells','layers','moving','wake','spin'}
    cost:write(table.concat(labels,'\t')..'\n')
    meters.values={}
    function meters:log()
        local row={}
        for i,k in ipairs(labels) do row[i]=meters.values[k] or 0 end
        cost:write(table.concat(row,'\t')..'\n')
        meters.values={}
    end
    local function hit(k,n) meters.values[k]=(meters.values[k] or 0)+(n or 1) end
    for i=1,8 do
        local k=labels[i]
        local a=assert(sy[k],k)
        meters[k]=ram:install_read_tap(a,a,k,function(p,v)
            if start and cpu.state.PC.value==a then
                hit(k)
                if k=='comp.stream' then hit('cells',ram:read_u8(sy.RH)*ram:read_u8(sy.RW)) end
                if k=='cel.overlay' then hit('layers',ram:read_u8(sy.OROWS)*ram:read_u8(sy.OCOLS)) end
            end
        end)
    end
    meters.hit=hit
    local rectangles=io.open(dir..'rects.tsv','w')
    boxesprobe=ram:install_read_tap(sy.VIEWRES,sy.VIEWRES+1024,'damage',function(p,v)
        if p==sy['stage.vfill'] and p==cpu.state.PC.value then
            rectangles:write(string.format('%d %d %d %d %d %d %d %d\n',updates or 0,ram:read_u8(sy.RX0),ram:read_u8(sy.RW),ram:read_u8(sy.RY0),ram:read_u8(sy.RH),cpu.state.IX.value,ram:read_u8(sy.ringbox),ram:read_u8(sy.beam)))
        end
    end)
end
-- Read-only check of every completed DMA, including the boot view.
-- ANGLES.BIN is the actual CP/M file decoded from the serialized disk.
local transfer,ndma,nview,iofault= nil,0,0,0
local function readall(name)
    local f=assert(io.open(builddir..name,'rb'))
    local data=f:read('a') f:close() return data
end
local native=sy.WIRE==0xd000
local ondisk=sy['mesh.motor'] and readall('angles.bin')
local function audit(v)
    if v==0xd5 and native then
        if ram:read_range(0xd000,0xffff,8)~=readall('resident.bin') then iofault=iofault+1 print('upper payload discrepancy') end
    elseif v==0xd7 then
        if ram:read_range(256,sy.endcore-1,8)~=readall('ORBIT.COM') then iofault=iofault+1 end
    elseif v==0xb1 then
        local hl=cpu.state.HL.value
        local bc=cpu.state.BC.value
        local off=((hl&127)-(native and 5 or 12))*4096+((bc&255)-1)*512
        transfer={hl&0xff00,ondisk:sub(off+1,off+512*(bc>>8))}
    elseif v==0xb2 then
        local p,expected=transfer[1],transfer[2]
        if #expected<2048 or ram:read_range(p,p+#expected-1,8)~=expected then iofault=iofault+1 print('DMA ERROR',p,now()) end
        ndma=ndma+1 transfer=nil
    elseif v==0xb4 or (v==0xdb and not start) then
        local k=ram:read_u8(sy.view)
        local expected=readall('live'..k..'.bin')
        local actual=ram:read_range(sy.MASKS,sy.VARS-1,8)
        if actual~=expected then iofault=iofault+1 print('VIEW ERROR',k,now()) end
        nview=nview+1
    end
end
local lastx,lastz=0,0
tap=bus:install_write_tap(0xf0,0xf0,'marks',function(p,v)
    if ondisk then audit(v) end
    if v==0xb3 then rotating=true ioe('turn') end
    if v==0xb4 then rotating=false ioe('done') end
    if v==0xb1 then motorreport=true ioe('load') reading=true iofrom=now() if start then print("LOAD",now()-start,cpu.state.HL.value,cpu.state.BC.value>>8) end end
    if v==0xb2 then ioe('return') reading=false if start then events=events+1 print("READ",now()-iofrom) end end
    if v==0xec then print("READ ERROR",now(),cpu.state.HL.value, cpu.state.BC.value,cpu.state.DE.value,ram:read_u16(cpu.state.SP.value)) m:exit() end
    if v==0xd7 then entry=now() print('ENTRY',entry,string.format('BDOS %04x WBOOT %04x',ram:read_u16(6),ram:read_u16(1))) end
    if not entry then return end
    if v==0xdb and not start then start=now() print('READY',start,screen.frame_period) end
    if v==0xdd then stream=0 wlast=now() wframe=rmw turns=(turns or 0)+1
    elseif v==0xdc then
        -- Fingerprint the 126 baked/interpolated vertices and 115 visibility bits.
        -- The moving droids are recorded separately from camera geometry.
        local function fingerprint(addr,n)
            local h=0
            for j=addr,addr+n-1 do h=(h*65599+ram:read_u8(j))&0xffffffff end
            return h
        end
        mesh=mesh or io.open(dir..'mesh.tsv','w')
        mesh:write(string.format('%08x\t%08x\t%08x\n',fingerprint(sy.CUR,504),fingerprint(sy.CUR+544,15),stream))
        if duration<=10 then
            pose=pose or io.open(dir..'pose.tsv','w')
            local xy={}
            for j=0,3 do
                xy[#xy+1]=ram:read_u16(sy.CUR+504+4*j)
                xy[#xy+1]=ram:read_u16(sy.CUR+506+4*j)
            end
            pose:write(ram:read_u8(sy.hero+11)..'\t'..table.concat(xy,'\t')..'\n')
        end
        stream=0
        wire=wire or io.open(dir..'wire.tsv','w')
        wire:write(string.format('%.6f\t%.3f\t%d\t%d\n',now()-start,1000*(now()-wlast),turns,rmw-wframe)) wlast=now() wframe=rmw
    end
    if v==0xd9 then active=now() writes=0 swing=0 uframe=rmw
    elseif v==0xda then swing=now()
    elseif v==0xde then stream=nil swing=(now()-swing)*1000
    elseif v==0xd8 and active then
        local x,z=ram:read_i16(sy.hero+1),ram:read_i16(sy.hero+3)
        local foes,orbs=0,0
        for i=0,sy.FOES-1 do foes=foes+ram:read_u8(sy.foes+16*i) end
        for i=0,2 do orbs=orbs+ram:read_u8(sy.orbs+16*i) end
        local s={}
        for _,n in ipairs(watch) do s[#s+1]=ram:read_u8(sy[n]) end
        if boxeslog then meters.hit('moving',ram:read_u8(sy.walk)~=255 and 1 or 0) meters.hit('wake',ram:read_u8(sy['lake.live'])~=0 and 1 or 0) meters.hit('spin',swing>0 and 1 or 0) meters:log() end
        timing:write(string.format('%.6f\t%d\t%d\t%d\t%d\t%d\n',active-start,ram:read_u8(sy.dt),ram:read_u8(sy.aiming),ram:read_u8(sy.hero+12),samples,ram:read_u16(sy['lake.rclock'])))
        log:write(string.format('%.6f\t%.4f\t%d\t%d\t%.2f\t%d\t%d\t%d\t%d\t%d\t%d\t%s\n',active-start,1000*(now()-active),rmw-(uframe or rmw),writes,swing,(x~=lastx or z~=lastz) and 1 or 0,foes,orbs,ram:read_u8(sy.hero+7),x,z,table.concat(s,'\t')..'\t'..ram:read_u16(sy.JUMP)..'\t'..ripple()))
        lastx,lastz=x,z active=nil
        updates=(updates or 0)+1
        if every>0 and updates%every==0 then
            fx=fx or io.open(dir..'effects.bin','wb')
            local function block(a,n) fx:write(ram:read_range(a,a+n-1,8)) end
            block(sy.JUMP,2)
            block(low.RBOX,7)
            block(low.RB,392) fx:write(string.rep(string.char(0),312))
            fx:write(string.char(ram:read_u8(sy.beam),ram:read_u8(sy.ringbox)))
            block(sy.STRIPS,256)
            block(sy.RSTRIP,32)
            block(sy.particle_base,9*17)
            block(sy.dfrom,60)
            block(sy.from,8)
            checks=checks or io.open(dir..'check.bin','wb')
            checks:write(video:read_range(0,16383,16)) checks:write(ram:read_range(sy.OBJ,sy.OBJ+255,8))
            checks:write(ram:read_range(sy.hero,sy.hero+16*(1+sy.FOES)-1,8)) checks:write(string.char(ram:read_u8(sy.view),ram:read_u8(sy.beam)|ram:read_u8(sy.ring)|ram:read_u8(sy.ringbox)|ram:read_u8(sy.GAME+43),ram:read_u8(sy.heading),sy.FOES))
        end
    end
end)
local bank,pcs=0,{}
banktap=bus:install_write_tap(0xe0,0xe7,'bank',function(p,v) bank=p-0xe0 if entry then print('BANK WRITE',bank) end end)
-- A jump into the restart at 38h means the program has run off into empty memory: say where from.
-- Monitor writes from program code into the reserved system area. BDOS
-- itself can legitimately update its buffers while reading a record.
local lowstack,overrun=0xcff0,0
ramguard=ram:install_write_tap(0xcf00,0xffff,'reserve',function(p,v)
    if not entry then return end
    if p<0xd000 then
        if start then lowstack=math.min(lowstack,p) end
    elseif native then
        local pc=cpu.state.PC.value
        local anchor=sy.MASKS==0x8700 and 0xd800 or 0xd7b0
        if p>=anchor+519 or p>=sy.wireend and p<anchor or pc<0xd000 or pc>=sy.wireend then
            overrun=overrun+1
            if overrun<4 then print('BOUNDS',p,pc) end
        end
    elseif cpu.state.PC.value>=0x100 and cpu.state.PC.value<0xd000 then overrun=overrun+1 end
end)
local crashed=false
local prog=cpu.spaces['program']
crashtap=prog:install_read_tap(0x38,0x38,'crash',function(o,v)
    if crashed or cpu.state.PC.value~=0x38 then return end
    crashed=true
    local sp=cpu.state.SP.value local s={}
    for i=0,15 do s[#s+1]=string.format('%04x',prog:read_u16((sp+2*i)&0xffff)) end
    print('CRASH bank',bank,'sp',string.format('%04x',sp),'stack',table.concat(s,' '))
    for j=0,7 do local o={} for i=0,17 do o[#o+1]=string.format('%02x',prog:read_u8(sy.OBJ+32*j+i)) end print('OBJ',j,table.concat(o,' ')) end
    local o={} for i=0,19 do o[#o+1]=string.format('%02x',prog:read_u8(sy.VARS+i)) end print('VARS',table.concat(o,' '))
end)
local boots=0
sub=emu.add_machine_frame_notifier(function()
    if not start then
        if bootfilm and entry then boots=boots+1 if boots%28==0 then snap(string.format('boot%03d',boots//28)) end end
        if now()>110 then print('TIMEOUT',string.format('%x',cpu.state.PC.value)) snap('boot') m:exit() end
        return
    end
    local t=now()-start
    do local q=string.format('%d %x',rotating and 1 or ((swing~=0 or t<.39) and 2 or 0),cpu.state.PC.value) pcs[q]=(pcs[q] or 0)+1 end
    -- The emulated speaker can trail video by a refresh at exit. Keep
    -- clocking it after the last captured image for two more refreshes.
    if limit and updates and updates>=limit then duration=t end
    if film and t>=duration and t<duration+2*screen.frame_period then return end
    if t>=duration then print('VERIFY',ndma,nview,iofault) print('MEMORY',string.format('%04x',lowstack),overrun) print('ROTATE',events,angleio) print('DISK',bootio,playio,motors) print('FINISHED',t,'peak FIFO',peak,'faults',faults,'fields',images) water:close() notes:close() if clockfile then clockfile:close() end ioevents:close() log:close() if checks then checks:close() fx:close() end if wire then wire:close() mesh:close() end if pose then pose:close() end
        local pf=io.open(dir..'pc.tsv','w') for k,v in pairs(pcs) do pf:write(k,' ',v,'\n') end pf:close()
        for k,v in pairs(cost) do print('PROF',k,v,count[k],v/count[k]*1000) end
        m:exit() return end
    for k,stop in pairs(held) do if t>=stop then fields[k]:set_value(0) held[k]=nil end end
    while #keys>0 and t>=keys[1][1] do
        local k=table.remove(keys,1)
        assert(fields[k[2]],'missing key '..k[2]):set_value(1) held[k[2]]=t+.1
    end
    for j,d in ipairs(stills) do if d and t>=d then snap(string.format('still%02d',j)) stills[j]=false end end
    for j,d in ipairs(dumps) do if d and t>=d then
        local f=io.open(string.format('%sdump%02d.bin',dir,j),'wb') f:write(video:read_range(0,16383,16)) f:write(ram:read_range(0,65535,8)) f:close() dumps[j]=false
    end end
    if film then
        images=images+1
        if images==1 then print('STARTFILM',now()) end
        snap(string.format('img%06d',images))
    end
end)
