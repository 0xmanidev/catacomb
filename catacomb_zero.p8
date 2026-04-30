pico-8 cartridge // http://www.pico-8.com
version 16
__lua__
-- catacomb zero
-- scary dungeon survival
-- arrows: move / bump attack
-- z: confirm / instructions
-- x: relight torch

local tw=8
local mw=16
local mh=14
local world_w=mw*tw
local world_h=mh*tw
local screen_w=128
local screen_h=128

local gstate
local player
local enemies
local map_tiles
local torches
local particles
local screenshake
local flash_timer
local floor_num
local scare_msg
local scare_timer
local heartbeat
local hb_timer
local cam_x
local cam_y
local title_t         -- title animation timer
local darkness_timer  -- penalty timer when torch is out
local step_count      -- total steps taken (flavor)
local kills           -- enemies defeated

-- ===== MAP DATA =====
-- tile key: 0=floor, 1=wall, 3=exit stairs
local floors={
 -- floor 1: intro maze
 {
  "1111111111111111",
  "1000010000100001",
  "1011010110010111",
  "1000000000000001",
  "1010110111011011",
  "1000100001000001",
  "1010111101011011",
  "1000000000000001",
  "1011011010110111",
  "1000010100000001",
  "1010110011011011",
  "1000000000000001",
  "1000000030000001",
  "1111111111111111",
 },
 -- floor 2: tighter passages
 {
  "1111111111111111",
  "1000000000000001",
  "1011111011110111",
  "1010000010000101",
  "1010111010110101",
  "1000101000000001",
  "1111101011111101",
  "1000001000001001",
  "1011101011110101",
  "1000000000100001",
  "1011011111011111",
  "1000000000000001",
  "1000000030000001",
  "1111111111111111",
 },
 -- floor 3: the final descent
 {
  "1111111111111111",
  "1000100010001001",
  "1011101011011101",
  "1000000000000001",
  "1110111101111011",
  "1000000000000001",
  "1011011110110111",
  "1000100000001001",
  "1011101111011011",
  "1000000000000001",
  "1011111011011101",
  "1000000010000001",
  "1000000030000001",
  "1111111111111111",
 },
}

local scare_msgs={
 "it's behind you...",
 "run.",
 "don't look back.",
 "it knows you're here.",
 "the walls bleed.",
 "you are not alone.",
 "something breathes.",
 "it's getting closer.",
 "your torch grows dim.",
 "escape. now.",
 "it smells your fear.",
 "there is no way out.",
}

-- ===== UTILITIES =====

function clamp(v,lo,hi)
 if v<lo then return lo
 elseif v>hi then return hi
 else return v
 end
end

-- correct centering: pico-8 font is 4px wide + 1px gap = ~4px per char
function center_text(txt,y,col)
 local w=#txt*4
 print(txt,64-w/2,y,col)
end

function sgn(v)
 if v>0 then return 1
 elseif v<0 then return -1
 else return 0 end
end

function mdist(ax,ay,bx,by)
 return abs(ax-bx)+abs(ay-by)
end

function tile_at(tx,ty)
 if tx<0 or ty<0 or tx>=mw or ty>=mh then return 1 end
 return map_tiles[ty+1][tx+1]
end

function is_wall(tx,ty)
 return tile_at(tx,ty)==1
end

-- ===== PARTICLES =====

function add_particle(x,y,dx,dy,col,life)
 add(particles,{x=x,y=y,dx=dx,dy=dy,col=col,life=life,maxlife=life})
end

function add_blood(x,y,n)
 for i=1,n do
  local ang=rnd(1)
  local spd=rnd(1.5)+0.3
  add_particle(x,y,cos(ang)*spd,sin(ang)*spd,8,flr(rnd(6))+4)
 end
end

function add_sparks(x,y,n)
 for i=1,n do
  local ang=rnd(1)
  local spd=rnd(1)+0.2
  local col=({9,10,7})[flr(rnd(3))+1]
  add_particle(x,y,cos(ang)*spd,sin(ang)*spd,col,flr(rnd(8))+4)
 end
end

-- ===== INIT =====

function init_game()
 floor_num=1
 gstate="title"
 particles={}
 screenshake=0
 flash_timer=0
 scare_timer=0
 scare_msg=""
 heartbeat=false
 hb_timer=0
 cam_x=0
 cam_y=0
 title_t=0
 darkness_timer=0
 step_count=0
 kills=0
end

function start_floor(n)
 floor_num=n
 gstate="play"
 particles={}
 screenshake=0
 darkness_timer=0
 scare_timer=0
 scare_msg=""
 heartbeat=false
 hb_timer=0

 -- parse map
 map_tiles={}
 local src=floors[n]
 for y=1,mh do
  map_tiles[y]={}
  for x=1,mw do
   local ch=sub(src[y],x,x)
   map_tiles[y][x]=tonum(ch)
  end
 end

 -- place player near center of open floor
 local px,py=1,1
 local best_d=999
 for ty=1,mh do
  for tx=1,mw do
   if map_tiles[ty][tx]==0 then
    local d=abs((tx-1)-flr(mw/2))+abs((ty-1)-flr(mh/2))
    if d<best_d then
     best_d=d
     px=tx-1
     py=ty-1
    end
   end
  end
 end

 -- preserve hp/torch when moving to next floor (reward survival)
 local prev_hp=5
 local prev_torch=30
 if player then
  prev_hp=player.hp
  prev_torch=min(player.maxtorch,player.torch+10) -- small torch bonus
 end

 player={
  x=px,y=py,
  hp=prev_hp,maxhp=5,
  torch=prev_torch,maxtorch=30,
  hurt_timer=0,
  facing=1,
  move_anim=0,
 }

 -- spawn enemies
 enemies={}
 local ecounts={3,5,7}
 local ec=ecounts[n] or 3
 local placed=0
 local tries=0
 while placed<ec and tries<500 do
  tries+=1
  local ex=flr(rnd(mw-2))+1
  local ey=flr(rnd(mh-2))+1
  if map_tiles[ey][ex]==0 then
   -- keep away from player start
   if mdist(ex-1,ey-1,player.x,player.y)>5 then
    local etype=1
    if n>=2 and rnd(1)<0.4 then etype=2 end
    if n>=3 and rnd(1)<0.25 then etype=3 end
    local ehp=2
    local edelay=18  -- frames between moves (turn-based feel)
    local eatk=1
    if etype==2 then ehp=4 edelay=24 eatk=2 end
    if etype==3 then ehp=6 edelay=14 eatk=1 end  -- fast glass cannon
    add(enemies,{
     x=ex-1,y=ey-1,
     hp=ehp,maxhp=ehp,
     atk=eatk,
     etype=etype,
     move_timer=flr(rnd(edelay)), -- stagger so they don't all move at once
     move_delay=edelay,
     hurt_timer=0,
     anim=flr(rnd(30)),
     awake=false,
    })
    placed+=1
   end
  end
 end

 -- scatter wall torches
 torches={}
 local dirs={{0,-1},{0,1},{-1,0},{1,0}}
 for ty=0,mh-1 do
  for tx=0,mw-1 do
   if map_tiles[ty+1][tx+1]==1 then
    local adj=false
    for di=1,4 do
     local d=dirs[di]
     if tile_at(tx+d[1],ty+d[2])==0 then adj=true end
    end
    if adj and rnd(1)<0.1 then
     add(torches,{x=tx,y=ty,flicker=rnd(1),phase=rnd(6.28)})
    end
   end
  end
 end
end

-- ===== CAMERA =====

function set_camera()
 -- world fits exactly on screen (128x112 playfield + 8 HUD)
 -- cam just follows player with clamping
 local tx=player.x*tw+tw/2-screen_w/2
 local ty=player.y*tw+tw/2-screen_h/2
 cam_x=clamp(tx,0,max(0,world_w-screen_w))
 cam_y=clamp(ty,0,max(0,world_h-screen_h))
end

-- ===== LIGHTING =====

function get_light(tx,ty)
 local best=0
 -- player torch
 if player.torch>0 then
  local r=3.5+(player.torch/player.maxtorch)*1.0
  if player.torch<=8 then r=1.5 end
  local d=sqrt((tx-player.x)^2+(ty-player.y)^2)
  if d<r then
   local lv=3-flr(d*0.9)
   if lv>best then best=lv end
  end
 end
 -- wall torches
 for i=1,#torches do
  local t=torches[i]
  local d=sqrt((tx-t.x)^2+(ty-t.y)^2)
  if d<3.5 then
   local lv=3-flr(d*0.9)
   if lv>best then best=lv end
  end
 end
 return clamp(best,0,3)
end

-- ===== DRAWING =====

function draw_tile(tx,ty)
 local t=map_tiles[ty+1][tx+1]
 local sx=tx*tw
 local sy=ty*tw
 if t==1 then
  -- stone wall
  rectfill(sx,sy,sx+tw-1,sy+tw-1,5)
  -- subtle brick pattern
  if ty%2==0 then
   if tx%3==0 then
    line(sx,sy+3,sx+tw-1,sy+3,6)
    pset(sx,sy,6) pset(sx+tw-1,sy+tw-1,6)
   else
    pset(sx+3,sy+1,6)
   end
  else
   if (tx+1)%3==0 then
    line(sx,sy+3,sx+tw-1,sy+3,6)
   else
    pset(sx+1,sy+5,6)
   end
  end
  -- shadow edge
  line(sx,sy+tw-1,sx+tw-1,sy+tw-1,1)
  line(sx+tw-1,sy,sx+tw-1,sy+tw-2,1)
 elseif t==0 then
  -- stone floor
  rectfill(sx,sy,sx+tw-1,sy+tw-1,1)
  -- subtle texture
  if (tx*5+ty*3)%7==0 then
   pset(sx+2,sy+3,2)
  elseif (tx*3+ty*7)%11==0 then
   pset(sx+5,sy+5,2)
  end
 elseif t==3 then
  -- exit stairs
  rectfill(sx,sy,sx+tw-1,sy+tw-1,1)
  -- animated shimmer based on time
  local tc=flr(time()*4)%2==0 and 11 or 3
  rectfill(sx+1,sy+5,sx+6,sy+6,tc)
  rectfill(sx+2,sy+3,sx+5,sy+4,tc)
  rectfill(sx+3,sy+1,sx+4,sy+2,tc)
  line(sx,sy+6,sx+tw-1,sy+6,2)
  -- downward arrow hint
  pset(sx+3,sy+2,7)
  pset(sx+4,sy+2,7)
 end
end

function draw_dark(tx,ty)
 local lv=get_light(tx,ty)
 local sx=tx*tw
 local sy=ty*tw
 if lv==0 then
  rectfill(sx,sy,sx+tw-1,sy+tw-1,0)
 elseif lv==1 then
  -- heavy dither: darken every other pixel (checkerboard)
  for dy=0,tw-1 do
   for dx=0,tw-1 do
    if (dx+dy)%2==0 then pset(sx+dx,sy+dy,0) end
   end
  end
 elseif lv==2 then
  -- light dither: sparse darkening
  for dy=0,tw-1 do
   for dx=0,tw-1 do
    if (dx+dy)%4==0 then pset(sx+dx,sy+dy,0) end
   end
  end
 end
 -- lv==3: fully lit, no overlay
end

function draw_player()
 local px=player.x*tw
 local py=player.y*tw
 -- body color: white normally, red when hurt
 local c=7
 if player.hurt_timer>0 then c=8 end
 -- legs (animated bob when recently moved)
 local leg=player.move_anim>0 and (flr(time()*8)%2) or 0
 rectfill(px+2,py+5,px+3,py+7,c)
 rectfill(px+4,py+5+leg,px+5,py+7+leg,c)
 -- body
 rectfill(px+2,py+3,px+5,py+5,c)
 -- head
 rectfill(px+2,py+1,px+5,py+3,c)
 -- eye
 if player.facing>0 then
  pset(px+4,py+2,0)
 else
  pset(px+3,py+2,0)
 end
 -- torch
 if player.torch>0 then
  local ftx=player.facing>0 and px+6 or px+1
  line(ftx,py+3,ftx,py+6,9)
  -- flicker
  local fl=flr(sin(time()*7)*1)
  circfill(ftx,py+3+fl,1,10)
  -- dim torch: smaller flame
  if player.torch<=8 then
   pset(ftx,py+3+fl,9)
  end
 end
end

function draw_enemy(e)
 local lv=get_light(e.x,e.y)
 if lv==0 then return end
 local px=e.x*tw
 local py=e.y*tw
 -- colors by type: 1=purple wraith, 2=dark red brute, 3=teal specter
 local cc={13,2,11}
 local c=cc[e.etype] or 13
 if e.hurt_timer>0 then c=7 end

 if e.etype==1 then
  -- wraith: hooded ghost shape
  local bob=flr(sin(time()*3+e.anim*0.1))
  rectfill(px+2,py+4+bob,px+5,py+7,c)
  circfill(px+3,py+3+bob,2,c)
  -- eyes
  pset(px+2,py+3+bob,8)
  pset(px+4,py+3+bob,8)
  -- robe tendrils (animated)
  if e.anim%20<10 then
   pset(px+1,py+7,c) pset(px+5,py+6,c)
  else
   pset(px+2,py+7,c) pset(px+6,py+7,c)
  end

 elseif e.etype==2 then
  -- brute: large hulking shape
  local bob=flr(sin(time()*2+e.anim*0.05))
  rectfill(px+1,py+3+bob,px+6,py+7,c)
  circfill(px+3,py+2+bob,3,c)
  -- hollow dark eyes
  pset(px+2,py+2+bob,0)
  pset(px+4,py+2+bob,0)
  -- big arms
  if e.anim%24<12 then
   rectfill(px,py+3+bob,px+1,py+5+bob,c)
   rectfill(px+6,py+3+bob,px+7,py+5+bob,c)
  end

 elseif e.etype==3 then
  -- specter: wispy fast mover
  local bob=flr(sin(time()*5+e.anim*0.2)*2)
  -- translucent-ish wisp shape
  circfill(px+3,py+4+bob,3,c)
  circfill(px+4,py+3+bob,2,c)
  pset(px+3,py+3+bob,0)
  pset(px+5,py+3+bob,0)
  -- trailing tail
  if e.anim%10<5 then
   pset(px+2,py+6+bob,c)
   pset(px+4,py+7+bob,c)
  end
 end

 -- hp bar (only when damaged)
 if e.hp<e.maxhp then
  local bw=tw-2
  local f=flr(e.hp/e.maxhp*bw)
  local bar_y=max(0,py-3)
  rectfill(px+1,bar_y,px+bw,bar_y+1,0)
  rectfill(px+1,bar_y,px+1+f,bar_y+1,8)
 end
end

function draw_torch(t)
 local lv=get_light(t.x,t.y)
 if lv==0 then return end
 local tx2=t.x*tw+4
 local ty2=t.y*tw+5  -- was +7 (bottom edge), now +5 so handle+flame are visible
 -- torch handle
 rectfill(tx2-1,ty2-3,tx2+1,ty2,9)
 -- flame with phase offset per torch
 local bob=sin(t.phase+time()*4)*1
 circfill(tx2,ty2-4+bob,2,10)
 circfill(tx2,ty2-3+bob,1,9)
 -- occasional spark
 if rnd(1)<0.05 then
  add_sparks(tx2,ty2-4,1)
 end
 t.phase+=0.02
end

function draw_particles()
 for i=1,#particles do
  local p=particles[i]
  -- fade out near end of life
  if p.life>1 then
   pset(p.x,p.y,p.col)
  end
 end
end

function draw_hud()
 -- solid HUD bar at y=112-119 (below 14-tile playfield of 112px)
 rectfill(0,112,127,119,0)
 line(0,112,127,112,5)

 -- HP hearts
 local hx=2
 for i=1,player.maxhp do
  local c=i<=player.hp and 8 or 2
  -- simple heart shape
  pset(hx+1,113,c)   pset(hx+3,113,c)
  pset(hx,114,c) pset(hx+1,114,c)
  pset(hx+2,114,c) pset(hx+3,114,c)
  pset(hx+4,114,c)
  pset(hx+1,115,c)   pset(hx+2,115,c) pset(hx+3,115,c)
  pset(hx+2,116,c)
  hx+=7
 end

 -- floor number
 print("f"..floor_num,58,113,5)

 -- torch bar
 local tbw=32
 local tf=flr(player.torch/player.maxtorch*tbw)
 rectfill(88,114,120,117,2)
 local tc=player.torch<=8 and 8 or (player.torch<=16 and 9 or 10)
 if tf>0 then
  rectfill(88,114,88+tf,117,tc)
 end
 -- flame icon
 pset(85,115,9) pset(85,114,10) pset(86,113,10)

 -- scare message (mid-screen, not on HUD)
 if scare_timer>0 then
  local mc=flr(scare_timer)%6<3 and 8 or 7
  center_text(scare_msg,56,mc)
 end

 -- darkness warning (separate row to avoid overlap with scare msg)
 if player.torch==0 then
  if flr(time()*4)%2==0 then
   center_text("darkness...",68,2)
  end
 end
end

function draw_title()
 cls(0)
 title_t=title_t+0.02
 -- grid backdrop
 for x=0,127,8 do line(x,0,x,127,1) end
 for y=0,127,8 do line(0,y,127,y,1) end

 -- animated skull
 local bob=sin(title_t)*3
 local sx=64
 local sy=38+bob
 circfill(sx,sy,13,5)         -- cranium
 circfill(sx,sy+11,9,5)       -- jaw
 circfill(sx-5,sy-1,4,0)      -- left eye socket
 circfill(sx+5,sy-1,4,0)
 circfill(sx,sy+4,2,0)        -- nose
 for i=0,4 do                 -- teeth
  rectfill(sx-6+i*3,sy+13,sx-5+i*3,sy+16,0)
 end
 -- glowing eyes
 local ec=flr(title_t*3)%2==0 and 8 or 2
 circfill(sx-5,sy-1,2,ec)
 circfill(sx+5,sy-1,2,ec)

 -- title text
 center_text("catacomb zero",64,7)
 center_text("scary dungeon survival",74,5)

 -- blinking prompts
 if flr(title_t*2)%2==0 then
  center_text("z: instructions",90,13)
 end
 center_text("x: start game",100,6)
end

function draw_instructions()
 cls(0)
 rectfill(10,8,117,119,1)
 rect(10,8,117,119,5)
 rect(11,9,116,118,2)
 center_text("instructions",16,7)
 line(10,24,117,24,5)

 print("* arrows",18,30,7)   -- bullet
 print("  move through the dungeon",18,38,5)
 print("* bump enemies",18,50,7)
 print("  to attack them",18,58,5)
 print("* x near a wall torch",18,70,7)
 print("  relights your torch",18,78,5)
 print("* find the glowing stairs",18,90,7)
 print("  to descend",18,98,5)

 line(10,108,117,108,5)
 if flr(time()*2)%2==0 then
  center_text("z: begin   x: title",113,13)
 end
end

function draw_dead()
 cls(0)
 if flash_timer>0 then
  rectfill(0,0,127,127,8)
  return
 end
 -- dead skull (red)
 circfill(64,36,13,2)
 circfill(64,47,9,2)
 circfill(59,35,4,0)
 circfill(69,35,4,0)
 circfill(64,41,2,0)
 for i=0,4 do
  rectfill(57+i*3,48,58+i*3,52,0)
 end
 -- x eyes (track the skull's eye socket positions)
 print("x",56,33,0) print("x",66,33,0)

 center_text("you died.",62,7)
 center_text("the darkness took you.",72,5)

 -- stats
 print("floors: "..floor_num,38,85,5)
 print("kills:  "..kills,38,93,5)
 print("steps:  "..step_count,38,101,5)

 if flr(time()*2)%2==0 then
  center_text("z: try again",113,5)
 end
end

function draw_win()
 cls(0)
 for x=0,127,4 do line(x,0,x,127,1) end
 -- victory skull (green-ish)
 local t=time()
 local bob=flr(sin(t)*2)
 circfill(64,32+bob,13,3)
 circfill(64,44+bob,9,3)
 circfill(59,31+bob,4,0)
 circfill(69,31+bob,4,0)
 circfill(64,37+bob,2,0)
 for i=0,4 do
  rectfill(57+i*3,45+bob,58+i*3,49+bob,0)
 end
 -- gleaming eyes
 local ec2=flr(t*3)%2==0 and 11 or 7
 circfill(59,31+bob,2,ec2)
 circfill(69,31+bob,2,ec2)

 center_text("you escaped.",56,7)
 center_text("barely.",66,11)
 center_text("the catacombs remember",80,5)
 center_text("those who linger.",88,5)

 print("kills:  "..kills,38,100,5)
 print("steps:  "..step_count,38,108,5)

 if flr(t*2)%2==0 then
  center_text("z: play again",120,13)
 end
end

-- ===== GAMEPLAY =====

function try_move(dx,dy)
 if dx>0 then player.facing=1
 elseif dx<0 then player.facing=-1 end
 local nx=player.x+dx
 local ny=player.y+dy
 if nx<0 or ny<0 or nx>=mw or ny>=mh then return end
 local t=tile_at(nx,ny)
 if t==1 then
  screenshake=max(screenshake,1)
  return
 end

 -- attack any enemy on target tile
 local hit=false
 for i=#enemies,1,-1 do
  local e=enemies[i]
  if e.x==nx and e.y==ny then
   e.hp-=1
   e.hurt_timer=6
   screenshake=max(screenshake,3)
   add_blood(nx*tw+4,ny*tw+4,6)
   if e.hp<=0 then
    deli(enemies,i)
    kills+=1
    -- killing an enemy refills a tiny bit of torch
    player.torch=min(player.maxtorch,player.torch+1)
   end
   hit=true
   break
  end
 end
 if hit then return end

 -- step on exit tile
 if t==3 then
  if floor_num<#floors then
   start_floor(floor_num+1)
  else
   gstate="win"
  end
  return
 end

 -- move
 player.x=nx
 player.y=ny
 player.move_anim=4
 step_count+=1

 -- passive torch drain on move
 player.torch=max(0,player.torch-0.25)

 -- random atmospheric scare message
 if rnd(1)<0.06 and scare_timer<=0 then
  scare_msg=scare_msgs[flr(rnd(#scare_msgs))+1]
  scare_timer=80
 end

 -- wake nearby enemies when player moves (noise)
 for i=1,#enemies do
  local e=enemies[i]
  if mdist(e.x,e.y,player.x,player.y)<5 then
   e.awake=true
  end
 end
end

function try_relight()
 -- allow relighting whenever near a wall torch (not just when torch < 5)
 local refilled=false
 for i=1,#torches do
  local t=torches[i]
  if mdist(t.x,t.y,player.x,player.y)<=1 then
   player.torch=player.maxtorch
   refilled=true
   add_sparks(player.x*tw+4,player.y*tw+4,8)
   break
  end
 end
 return refilled
end

function update_enemies()
 for i=#enemies,1,-1 do
  local e=enemies[i]
  e.anim=(e.anim+1)%30
  if e.hurt_timer>0 then e.hurt_timer-=1 end

  -- wake on proximity or line of sight (simple: proximity only)
  local pd=mdist(e.x,e.y,player.x,player.y)
  if pd<7 then e.awake=true end
  -- also wake if player torch is out (they sense darkness)
  if player.torch==0 and pd<10 then e.awake=true end

  if e.awake then
   e.move_timer+=1
   if e.move_timer>=e.move_delay then
    e.move_timer=0

    -- basic pathfinding: prefer axis with greater distance
    local ddx=player.x-e.x
    local ddy=player.y-e.y
    local dx=sgn(ddx)
    local dy=sgn(ddy)
    if abs(ddx)>abs(ddy) then
     dy=0
    elseif abs(ddy)>abs(ddx) then
     dx=0
    else
     -- equal distance: random axis
     if rnd(1)<0.5 then dy=0 else dx=0 end
    end

    local nx=e.x+dx
    local ny=e.y+dy

    if nx==player.x and ny==player.y then
     -- attack player
     player.hp-=e.atk
     player.hurt_timer=8
     screenshake=max(screenshake,4)
     add_blood(player.x*tw+4,player.y*tw+4,4)
     if player.hp<=0 then
      gstate="dead"
      flash_timer=15
      return
     end
    elseif not is_wall(nx,ny) and tile_at(nx,ny)~=3 then
     -- check not blocked by other enemy
     local blocked=false
     for j=1,#enemies do
      if enemies[j]~=e and enemies[j].x==nx and enemies[j].y==ny then
       blocked=true break
      end
     end
     if not blocked then
      e.x=nx
      e.y=ny
     else
      -- try perpendicular slide if blocked
      local ax,ay=0,0
      if dx~=0 then ay=sgn(ddy) else ax=sgn(ddx) end
      local bx=e.x+ax
      local by_=e.y+ay
      if not is_wall(bx,by_) then
       local blocked2=false
       for j=1,#enemies do
        if enemies[j]~=e and enemies[j].x==bx and enemies[j].y==by_ then
         blocked2=true break
        end
       end
       if not blocked2 then
        e.x=bx e.y=by_
       end
      end
     end
    end
   end
  end
 end
end

function update_particles()
 for i=#particles,1,-1 do
  local p=particles[i]
  p.x+=p.dx
  p.y+=p.dy
  p.dy+=0.08
  p.dx*=0.88
  p.life-=1
  if p.life<=0 then deli(particles,i) end
 end
end

function update_player()
 if player.hurt_timer>0 then player.hurt_timer-=1 end
 if player.move_anim>0 then player.move_anim-=1 end

 -- passive torch drain (per frame)
 player.torch=max(0,player.torch-0.008)

 -- darkness penalty: take damage over time when torch is out
 if player.torch==0 then
  darkness_timer+=1
  if darkness_timer>=120 then  -- 2 seconds in darkness = 1 damage
   darkness_timer=0
   player.hp-=1
   screenshake=max(screenshake,2)
   if player.hp<=0 then
    gstate="dead"
    flash_timer=15
    return
   end
  end
 else
  darkness_timer=0
 end

 -- heartbeat warning at low HP
 if hb_timer>0 then hb_timer-=1 end
 if player.hp<=2 then
  if hb_timer<=0 then
   heartbeat=not heartbeat
   hb_timer=heartbeat and 6 or 18
  end
 else
  heartbeat=false
 end
end

-- ===== MAIN LOOP =====

function _init()
 init_game()
end

function _update()
 if gstate=="title" then
  if btnp(4) then gstate="instructions" end
  if btnp(5) then start_floor(1) end
  return
 end

 if gstate=="instructions" then
  if btnp(4) then start_floor(1) end
  if btnp(5) then gstate="title" end
  return
 end

 if gstate=="dead" then
  if flash_timer>0 then
   flash_timer-=1
   return
  end
  if btnp(4) then
   kills=0 step_count=0
   start_floor(1)
   player.hp=5
   player.torch=30
  end
  return
 end

 if gstate=="win" then
  if btnp(4) then gstate="title" end
  return
 end

 -- play state
 if screenshake>0 then screenshake=max(0,screenshake-0.4) end
 if scare_timer>0 then scare_timer-=1 end

 if btnp(0) then try_move(-1,0) end
 if btnp(1) then try_move(1,0) end
 if btnp(2) then try_move(0,-1) end
 if btnp(3) then try_move(0,1) end

 -- relight: X button, anytime near a torch
 if btnp(5) then
  try_relight()
 end

 if gstate~="play" then return end
 update_player()
 if gstate~="play" then return end
 update_enemies()
 if gstate~="play" then return end
 update_particles()
end

function _draw()
 cls(0)

 if gstate=="title" then draw_title() return end
 if gstate=="instructions" then draw_instructions() return end
 if gstate=="dead" then draw_dead() return end
 if gstate=="win" then draw_win() return end

 -- game camera with screenshake
 set_camera()
 local shx=0
 local shy=0
 if screenshake>0.3 then
  shx=flr(rnd(screenshake*2)-screenshake)
  shy=flr(rnd(screenshake*2)-screenshake)
 end
 camera(cam_x+shx,cam_y+shy)

 -- draw tiles
 for ty=0,mh-1 do
  for tx=0,mw-1 do
   draw_tile(tx,ty)
  end
 end

 -- draw wall torches
 for i=1,#torches do
  draw_torch(torches[i])
 end

 -- draw darkness overlay
 for ty=0,mh-1 do
  for tx=0,mw-1 do
   draw_dark(tx,ty)
  end
 end

 -- draw entities
 for i=1,#enemies do
  draw_enemy(enemies[i])
 end
 draw_player()
 draw_particles()

 -- heartbeat: red vignette borders only (not full screen blind)
 if player.hp<=2 and heartbeat then
  local bw=4
  -- top/bottom/left/right edge strips (screen-space 0-based, camera already set)
  rectfill(0,0,127,bw,8)
  rectfill(0,123,127,127,8)
  rectfill(0,0,bw,127,8)
  rectfill(123,0,127,127,8)
 end

 -- HUD drawn in screen space
 camera(0,0)
 draw_hud()
end

__gfx__
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
__map__
__sfx__
__music__
