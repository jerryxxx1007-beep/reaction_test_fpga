// Four visual activities, single 50 MHz domain. Times are in milliseconds.
module neuro_arcade #(parameter TICKS=50000)(
 input logic clk, power_ok, reset, enabled, mode, sub, two, start,
 input logic [3:0] buttons,
 input logic [9:0] x,y,
 output logic [23:0] rgb,
 output logic [17:0] red,
 output logic [8:0] green,
 output wire [55:0] hex
);
localparam MEM=0, TRACK=1, AIM=2, RACE=3;
localparam IDLE=0, COUNT=1, SHOW=2, INPUTS=3, MOVE=4, PICK=5,
           FIRE=6, WAITING=7, STOP=8, GO=9, FEED=10, DONE=11, GAP=12;
reg [3:0] state;
reg [2:0] cfg;
wire [1:0] game=cfg[2:1];
wire duo=cfg[0];
wire [2:0] requested={mode,sub,mode & two};
reg [15:0] divider;
wire tick=divider==TICKS-1;
reg [31:0] rng=32'h72561ad3;
reg [15:0] clock_ms;
reg [3:0] pending;
reg start_pending;
wire [3:0] key=pending | buttons;
wire [1:0] choice=key[3]?0:key[2]?1:key[1]?2:3;
wire multiple=|(key & (key-4'd1));
wire [1:0] shots={key[0]&duo,key[3]};
wire restart=!power_ok || reset || !enabled || cfg!=requested;
always @(posedge clk) begin
 rng <= {rng[30:0],rng[31]^rng[21]^rng[1]^rng[0]};
 cfg<=requested;
 if(!power_ok) begin divider<=0; clock_ms<=0; end
 else if(tick) begin divider<=0;clock_ms<=clock_ms+1'b1;end
 else divider<=divider+1'b1;
 if(restart || tick) begin pending<=0;start_pending<=0;end
 else begin pending<=key;start_pending<=start_pending|start;end
end
reg [13:0] timer;
reg [4:0] level,step,span;
reg [23:0] pattern;
wire [1:0] symbol=pattern[step*2 +: 2];
wire [4:0] length=level+5'd2;
wire [9:0] dwell=10'd660-level*10'd35;
reg [3:0] lit;
reg [9:0] light_time;
reg [1:0] verdict;
reg [3:0] target;
reg [1:0] slot;
reg [3:0] balls;
reg [1:0] speed;
reg [9:0] bx[0:11];
reg [8:0] by[0:11];
reg signed [5:0] vx[0:11],vy[0:11];
reg [11:0] flipx,flipy,reflect_x,reflect_y;
reg [9:0] aim[0:1];
reg [3:0] stride[0:1];
reg [1:0] reverse;
reg [1:0] used;
reg [2:0] rating[0:1];
reg [9:0] spark[0:1];
reg [13:0] score[0:1];
reg [7:0] hits[0:1],tries[0:1],streak[0:1],peak[0:1],faults[0:1];
reg [21:0] total[0:1];
reg [13:0] fastest[0:1],rt[0:1];
reg [13:0] best[0:7];
wire [13:0] record=best[cfg];
wire [13:0] highscore=score[0]>score[1]?score[0]:score[1];
wire [9:0] error_px[0:1];
assign error_px[0]=aim[0]>320?aim[0]-320:320-aim[0];
assign error_px[1]=aim[1]>320?aim[1]-320:320-aim[1];
function automatic [2:0] accuracy(input [9:0] err);
 accuracy=err<=10?4:err<=25?3:err<=48?2:1;
endfunction
function automatic [8:0] award(input [2:0] rank,input [7:0] combo);
 award=(rank==4?100:rank==3?70:40)*(combo>=4?2:1);
endfunction
function automatic [13:0] penalty(input [13:0] points);
 penalty=points<20?0:points-20;
endfunction
integer i,bi;
always @(posedge clk) begin
 if(!power_ok) for(bi=0;bi<8;bi=bi+1) best[bi]<=0;
 else if(enabled && state==DONE && cfg==requested && highscore>record) best[cfg]<=highscore;
end

// Pairwise collisions use an octagonal contact test. A pair is reflected only while approaching.
integer a,b;
reg [9:0] dx,dy;
always @* begin
 flipx=0;flipy=0;
 for(a=0;a<12;a=a+1) for(b=a+1;b<12;b=b+1) begin
  dx=bx[a]>bx[b]?bx[a]-bx[b]:bx[b]-bx[a];
  dy=by[a]>by[b]?by[a]-by[b]:by[b]-by[a];
  if(b<balls && dx<31 && dy<31 && dx+dy<=42) begin
   if(dx>=dy) begin
    if((bx[a]<bx[b]) != vx[a][5]) flipx[a]=1;
    if((bx[b]<bx[a]) != vx[b][5]) flipx[b]=1;
   end else begin
    if((by[a]<by[b]) != vy[a][5]) flipy[a]=1;
    if((by[b]<by[a]) != vy[b][5]) flipy[b]=1;
   end
  end
 end
end
// Independent frame step in the vertical blank interval.
reg vblank;
always @(posedge clk) begin reflect_x<=flipx;reflect_y<=flipy;end
wire frame=(y==480 && !vblank);
always @(posedge clk) vblank<=y==480;
integer j;
always @(posedge clk) begin
 if(state==GAP && game==TRACK) begin
  for(j=0;j<12;j=j+1) begin
   bx[j]<=95+(j%4)*150;
   by[j]<=140+(j/4)*106;
   vx[j]<=pattern[j] ? -(3+speed+j%2) : 3+speed+j%2;
   vy[j]<=pattern[12+j] ? -(2+speed+j%3) : 2+speed+j%3;
  end
 end else if(state==MOVE && frame) begin
  for(j=0;j<12;j=j+1) begin
   if((bx[j]<=55 && vx[j][5]) || (bx[j]>=585 && !vx[j][5]) ||
      (reflect_x[j] && bx[j]>55 && bx[j]<585)) vx[j]<=-vx[j];
   else bx[j]<=bx[j]+{{4{vx[j][5]}},vx[j]};
   if((by[j]<=128 && vy[j][5]) || (by[j]>=365 && !vy[j][5]) ||
      (reflect_y[j] && by[j]>128 && by[j]<365)) vy[j]<=-vy[j];
   else by[j]<=by[j]+{{3{vy[j][5]}},vy[j]};
  end
 end
end
wire [1:0] response=used|shots;
wire [13:0] ra=used[0]?rt[0]:timer;
wire [13:0] rb=used[1]?rt[1]:timer;
wire [1:0] winner= !duo ? (response[0]?1:0) :
 response!=3 ? response : ra==rb?0:ra<rb?1:2;
reg decoy;
reg [3:0] motion;
always @(posedge clk) begin
 if(restart || (tick && (start || start_pending) && (state==IDLE || state==DONE))) begin
  state<=restart?IDLE:COUNT;
  level<=1;span<=0; step<=0;timer<=0;lit<=0;light_time<=0;
  verdict<=0;pattern<=0;balls<=8;target<=0;slot<=0;speed<=0;
  used<=0;motion<=0;reverse<=0;decoy<=0;
  for(i=0;i<2;i=i+1) begin
   score[i]<=0;hits[i]<=0;tries[i]<=0;streak[i]<=0;peak[i]<=0;faults[i]<=0;
   total[i]<=0;fastest[i]<=0;rt[i]<=0;rating[i]<=0;spark[i]<=0;aim[i]<=0;stride[i]<=0;
  end
 end else if(tick) begin
  if(timer<16000)timer<=timer+1'b1;
  if(light_time!=0)light_time<=light_time-1'b1;else lit<=0;
  for(i=0;i<2;i=i+1) if(spark[i]!=0)spark[i]<=spark[i]-1'b1;
  case(state)
   IDLE,DONE: timer<=0;
   COUNT: if(timer==2999) begin state<=GAP;timer<=0;end
   GAP: begin
    if(timer==0) begin
     pattern<=rng[23:0];target<={1'b0,rng[29:27]};slot<=rng[26:25];
     balls<=level<4?8:level<7?10:12;speed<=level<4?0:level<7?1:2;
     step<=0;used<=0;verdict<=0;motion<=0;
     reverse<=rng[3:2];decoy<=rng[12];
     for(i=0;i<2;i=i+1)begin
      aim[i]<=rng[2+i]?570:70;stride[i]<=4+rng[5+2*i +: 2];
      rating[i]<=0;rt[i]<=0;
     end
    end
    if(timer==299)begin
     timer<=0;
     case(game)
      MEM,TRACK: state<=SHOW;
      AIM: state<=FIRE;
      RACE: begin state<=WAITING;timer<=1000+(rng[11:0]>4000?4000:rng[11:0]);end
     endcase
    end
   end
   SHOW: if(game==MEM)begin
    if(timer==dwell+160)begin
     timer<=0;
     if(step+1==length)begin state<=INPUTS;step<=0;end
     else step<=step+1'b1;
    end
   end else if(timer==1999)begin state<=MOVE;timer<=0;end
   MOVE: if(timer==4999) begin state<=PICK;timer<=0;end
   INPUTS,PICK: if(key!=0 || timer==7999)begin
    tries[0]<=tries[0]+1'b1;total[0]<=total[0]+timer+1'b1;
    lit<=key;light_time<=180;timer<=0;
    if(key!=0 && !multiple && choice==(game==MEM?symbol:slot))begin
     hits[0]<=hits[0]+1'b1;
     if(game==TRACK || step+1==length)begin
      if(game==MEM)span<=length;
      verdict<=1;state<=FEED;
      score[0]<=score[0]+(game==MEM?length*10:100);
     end else step<=step+1'b1;
    end else begin verdict<=2;state<=FEED;end
   end
   FIRE: begin
    motion<=motion==9?0:motion+1'b1;
    for(i=0;i<2;i=i+1)if((i==0 || duo) && !used[i])begin
     if(shots[i] || timer==1499)begin
      used[i]<=1; tries[i]<=tries[i]+1'b1;
      rating[i]<=shots[i]?accuracy(error_px[i]):1;spark[i]<=450;
      total[i]<=total[i]+(shots[i]?error_px[i]:10'd250);
      if(shots[i] && error_px[i]<=48)begin
       score[i]<=score[i]+award(accuracy(error_px[i]),streak[i]);
       hits[i]<=hits[i]+1'b1;streak[i]<=streak[i]+1'b1;
       if(streak[i]>=peak[i])peak[i]<=streak[i]+1'b1;
      end else begin score[i]<=penalty(score[i]);streak[i]<=0;end
     end else if(motion==9)begin
      if(reverse[i]) aim[i]<=(aim[i]<=70+stride[i])?70:aim[i]-stride[i];
      else aim[i]<=aim[i]>=570-stride[i]?570:aim[i]+stride[i];
     end
    end
    if(timer==1499)begin timer<=0;state<=FEED;end
   end
   WAITING,STOP: begin
    if(shots!=0)begin
     for(i=0;i<2;i=i+1)if(shots[i])faults[i]<=faults[i]+1'b1;
     verdict<=shots==3?3:shots[0]?2:1;
     if(duo && shots==1)score[1]<=score[1]+1'b1;
     if(duo && shots==2)score[0]<=score[0]+1'b1;
     state<=FEED;timer<=0;
    end else if(timer==1) begin
     if(state==STOP)begin state<=WAITING;timer<=1000+rng[9:0];decoy<=0;end
     else if(decoy)begin state<=STOP;timer<=700;end
     else begin state<=GO;timer<=0;end
    end else timer<=timer-1'b1;
   end
   GO: begin
    used<=response;
    for(i=0;i<2;i=i+1)if(shots[i] && !used[i])begin
     rt[i]<=timer;total[i]<=total[i]+timer;hits[i]<=hits[i]+1'b1;
     if(hits[i]==0 || timer<fastest[i])fastest[i]<=timer;
    end
    if((duo?response==3:response[0]) || timer==1999)begin
     if(winner==1)score[0]<=score[0]+1'b1;
     if(winner==2)score[1]<=score[1]+1'b1;
     verdict<=winner;timer<=0;state<=FEED;
    end
   end
   FEED: if(timer==(game==AIM?299:1199))begin
    timer<=0;
    if((game==MEM && (verdict==2 || level==10)) ||
       (game==TRACK && level==10) || (game==AIM && level==20) ||
       (game==RACE && (duo?(score[0]>=4 || score[1]>=4):level>=7))) state<=DONE;
    else begin
     if(game!=RACE || !duo || verdict==1 || verdict==2)level<=level+1'b1;
     state<=GAP;
    end
   end
   default: state<=IDLE;
  endcase
 end
end

// Time-multiplexed restoring divider for report statistics. No combinational /.
reg [1:0] channel;
reg [4:0] phase;
reg [21:0] numerator;
reg [7:0] denom;
reg [8:0] remain;
reg [15:0] stats[0:3];
wire [8:0] shifted={remain[7:0],numerator[21]};
wire [7:0] attempts=tries[channel[1]];
wire [7:0] successes=hits[channel[1]];
always @(posedge clk)begin
 if(!power_ok) begin channel<=0;phase<=0;end
 else if(phase==0)begin
  numerator<=channel[0]?successes*100:total[channel[1]];
  denom<=game==RACE?successes:attempts;remain<=0;phase<=1;
 end else if(phase<=22)begin
  remain<=shifted>=denom?shifted-denom:shifted;
  numerator<={numerator[20:0],shifted>=denom};
  phase<=phase+1'b1;
 end else begin
  stats[channel]<=denom==0?0:numerator[15:0];channel<=channel+1'b1;phase<=0;
 end
end
// Shared decimal formatter for the HUD, seven-segment display and reports.
reg [3:0] field;
reg [15:0] binary;
reg [3:0] field_q;
wire [19:0] decimal_digits;
reg [15:0] bcd[0:15];
bin_to_bcd convert(.bin(binary),.bcd(decimal_digits));
always @(posedge clk) begin
 if(!power_ok)field<=0;else field<=field+1'b1;
 field_q<=field;
 case(field)
  0,1:binary<=score[field[0]];
  2:binary<=level;
  3:binary<=record;
  4,5:binary<=stats[{field[0],1'b0}];
  6,7:binary<=game==RACE?fastest[field[0]]:stats[{field[0],1'b1}];
  8,9:binary<=game==RACE?faults[field[0]]:game==AIM?peak[field[0]]:game==MEM?span:hits[0];
  10,11:binary<=rt[field[0]];
  12:binary<=length;
  13:binary<=step+1'b1;
  14:binary<=balls;
  15:binary<=tries[0];
 endcase
 bcd[field_q]<=decimal_digits[15:0];
end
wire [31:0] digits={bcd[0],duo?bcd[1]:bcd[3]};
seg7_driver display(.display_data(digits),.blank_mask(8'd0),.dp_mask(8'd0),
 .hex0(hex[6:0]),.hex1(hex[13:7]),.hex2(hex[20:14]),.hex3(hex[27:21]),
 .hex4(hex[34:28]),.hex5(hex[41:35]),.hex6(hex[48:42]),.hex7(hex[55:49]),.dp_out());
wire [3:0] lamps=(state==SHOW && game==MEM && timer<dwell)?(4'b1000>>symbol):lit;
assign red={cfg,1'b0,lamps,10'h3ff>>(10-(game==AIM?level[4:1]:level))};
assign green={state==DONE,state==GO || state==INPUTS || state==PICK,state==STOP,
              used[0],used[1],verdict==1,verdict==2,|spark[0],|spark[1]};

// Measure elapsed fraction, expressed as pixels across the 576px rail.
reg [9:0] progress;
always @(posedge clk)begin
 case(state)
  COUNT:progress<=timer*196>>10;
  MOVE:progress<=timer*117>>10;
  FIRE:progress<=timer*393>>10;
  GO,SHOW:progress<=game==MEM?(step*48):(timer*294>>10);
  PICK,INPUTS:progress<=timer*73>>10;
  default:progress<=0;
 endcase
end

// Render the next pixel in two 50 MHz cycles; the DAC samples on VGA rising edges.
// Prefetch two pixels. Two geometry stages run before the two text stages.
wire [9:0] ahead=x>=798?x-10'd798:x+10'd2;
reg [9:0] px,py,px1,py1;
always @(posedge clk)begin
 px1<=ahead;py1<=x>=798?(y==524?10'd0:y+10'd1):y;
 px<=px1;py<=py1;
end
wire [5:0] cx=px[9:4];
wire [4:0] cy=py[8:4];
function automatic [9:0] dist10(input [9:0] u,input [9:0] v);
 dist10=u>v?u-v:v-u;
endfunction
localparam [23:0] AQUA=24'h32edff, MINT=24'h39ffc5, WHITE=24'he4f6ff,
 PINK=24'hff548a, GOLD=24'hffce56, SKY=24'h549dff, VIOLET=24'hb396ff;
function automatic [23:0] tone(input [1:0] idx);
 case(idx)
  0:tone=PINK;1:tone=SKY;2:tone=MINT;default:tone=GOLD;
 endcase
endfunction
function automatic [7:0] grade(input [13:0] pts);
 integer full;
 begin
  case(game)
   MEM:full=750; TRACK:full=1000; AIM:full=3600; default:full=duo?4:7;
  endcase
  grade=pts*100>=full*90?"S":pts*100>=full*75?"A":pts*100>=full*55?"B":pts*100>=full*35?"C":"D";
 end
endfunction
// Assignment of one target plus three distinct distractors to physical keys.
function automatic [3:0] candidate(input [1:0] idx);
 reg [1:0] delta;
 begin
  delta=idx-slot;
  candidate={1'b0,target[2:0]+(delta==0?3'd0:delta==1?3'd1:delta==2?3'd3:3'd5)};
 end
endfunction
wire [9:0] zone=px-64;
wire [1:0] pad=zone[8:7];
wire [6:0] localx=zone[6:0];
wire lane=duo && py>=240;
wire [9:0] mid=duo?(lane?310:170):240;
wire [9:0] adx=dist10(px,aim[lane]),ady=dist10(py,mid);
wire [9:0] center=dist10(px,320);
wire [19:0] radius2=adx*adx+ady*ady;
wire [9:0] pulse=(450-spark[lane])>>3;
wire [23:0] effect_color=rating[lane]==4?GOLD:rating[lane]==3?MINT:rating[lane]==2?SKY:PINK;
wire [9:0] drift=clock_ms[13:4];
wire [9:0] twinkle=px+drift;
wire [9:0] twinkley=py+clock_ms[14:5];
reg [23:0] scene;
reg [7:0] ball_letter;
reg [3:0] lx,ly;
integer k,h;
reg [11:0] draw_ball,ring,core_dot,label_on,selected;
reg [7:0] letters[0:11];
reg [3:0] offx[0:11],offy[0:11];
genvar z;
generate for(z=0;z<12;z=z+1)begin: circle
 reg [9:0] ax,ay;
 reg [3:0] ix,iy;
 wire [9:0] next_y=x>=798?(y==524?10'd0:y+10'd1):y;
 wire [9:0] r2=ax[3:0]*ax[3:0]+ay[3:0]*ay[3:0];
 wire near_ball=ax<=15 && ay<=15;
 always @(posedge clk)begin
  ax<=dist10(ahead,bx[z]);ay<=dist10(next_y,by[z]);
  ix<=ahead-bx[z]+8;iy<=next_y-by[z]+8;
  offx[z]<=ix;offy[z]<=iy;
  draw_ball[z]<=z<balls && near_ball && r2<=225;
  ring[z]<=r2>170;core_dot[z]<=r2<95;
  selected[z]<=target==z && (state==SHOW || state==FEED);
  label_on[z]<=ax<8 && ay<8;
  letters[z]<=candidate(0)==z?"A":candidate(1)==z?"B":candidate(2)==z?"C":candidate(3)==z?"D":0;
 end
end endgenerate
reg [23:0] dots;
reg [7:0] tag_char;
reg [3:0] tag_x,tag_y;
always @* begin
 dots=0;tag_char=0;tag_x=0;tag_y=0;
 for(h=0;h<12;h=h+1)if(draw_ball[h])begin
  dots=dots | (selected[h]?(ring[h]?WHITE:GOLD):
       ((state==PICK || state==FEED) && letters[h]!=0)?WHITE:
       ring[h]?AQUA:core_dot[h]?24'h8adfff:24'h337cc1);
  if((state==PICK || state==FEED) && label_on[h] && letters[h]!=0)begin
   tag_char=tag_char|letters[h];tag_x=tag_x|offx[h];tag_y=tag_y|offy[h];
  end
 end
end
always @* begin
 scene=24'h050e24;ball_letter=0;lx=0;ly=0;
 if(px[4:0]==0 || py[4:0]==0)scene=24'h0b1b37;
 if(twinkle[6:0]=={py[7:5],px[9:7],1'b0} && twinkley[5:0]<2)scene=24'h4f9fc9;
 if(py<78 || py>=406)scene=24'h091934;
 if(px>=20 && px<620 && py>=88 && py<394)begin
  if(px<24 || px>=616 || py<92 || py>=390)scene=24'h135079;
  if(px==22 || px==617 || py==90 || py==391)scene=24'h248bc4;
  if((px<60 || px>=580) && (py==90 || py==391) ||
     (py<116 || py>=365) && (px==22 || px==617))scene=AQUA;
 end
 if(px>=32 && px<608 && py>=74 && py<=77)scene=px-32<progress?MINT:24'h1f466c;
 if(py>=405 && py<=407)scene=24'h154469;
 if(game==MEM && (state==SHOW || state==INPUTS || state==IDLE || state==FEED) &&
    px>=64 && px<576 && localx>=6 && localx<122 && py>=170 && py<290)begin
  scene=lamps[3-pad]?tone(pad):((tone(pad)>>3)&24'h1f1f1f)|24'h081226;
  if(localx<9 || localx>=119 || py<173 || py>=287)scene=tone(pad);
  if(lamps[3-pad] && (localx<12 || localx>=116 || py<176 || py>=284))scene=WHITE;
 end
 if(game==TRACK && (state==SHOW || state==MOVE || state==PICK || state==FEED))begin
  if(|draw_ball)begin scene=dots;ball_letter=tag_char;lx=tag_x;ly=tag_y;end
 end
 if(game==AIM && (state==FIRE || state==FEED || state==IDLE))begin
  if(duo && py==240)scene=24'h215387;
  if(ady==0 && px>50 && px<590)scene=24'h386389;
  if(ady<6 && px[4:0]==0 && px>50 && px<590)scene=24'h4374a0;
  if(center<=48 && ady<40)scene=24'h103052;
  if(center<=25 && ady<40)scene=24'h125072;
  if(center<=10 && ady<40)scene=24'h12678a;
  if(!used[lane] && state==FIRE && radius2<529)
   scene=radius2<49?WHITE:radius2<169?PINK:radius2<324?24'h6d2453:GOLD;
  if((center<2 && ady<50)||(ady<2 && center<55))scene=AQUA;
  if(spark[lane]!=0 && (dist10(ady+center,pulse)<3 ||
    (dist10(ady,center)<3 && dist10(center,pulse)<6) ||
    (dist10(ady+center,pulse+17)<5 && (center<3 || ady<3))))scene=effect_color;
 end
 if(game==RACE && (state==WAITING || state==GO || state==STOP) &&
    px>=176 && px<464 && py>=176 && py<304)begin
  scene=state==GO?24'h005c45:state==STOP?24'h781c40:24'h122850;
  if(px<180 || px>459 || py<180 || py>299)scene=state==GO?MINT:state==STOP?PINK:SKY;
 end
end
reg [7:0] glyph;
reg [23:0] fg;
wire big=py<64 || ((state==COUNT || (game==RACE && state>=WAITING && state<=GO)) && py>=192 && py<288);
wire [5:0] tx=big?{1'b0,px[9:5]}:cx;
wire [4:0] ty=big?{1'b0,py[8:5]}:cy;
function automatic [7:0] num(input [15:0] data,input [1:0] pos);
 case(pos)
  0:num=data[15:12]==0?0:48+data[15:12];
  1:num=data[15:8]==0?0:48+data[11:8];
  2:num=data[15:4]==0?0:48+data[7:4];
  3:num=48+data[3:0];
 endcase
endfunction
always @* begin
 glyph=0;fg=WHITE;
 if(py<64)begin
  if(ty==0)begin
   fg=AQUA;
   case(game)
    MEM:begin case(tx)
     1: glyph=8'd120;
     2: glyph=8'd121;
     3: glyph=8'd122;
     4: glyph=8'd123;
     5: glyph=8'd124;
     6: glyph=8'd125;
     default: ;
    endcase  end
    TRACK:begin case(tx)
     1: glyph=8'd126;
     2: glyph=8'd127;
     3: glyph=8'd128;
     4: glyph=8'd129;
     5: glyph=8'd130;
     6: glyph=8'd131;
     default: ;
    endcase  end
    AIM:begin case(tx)
     1: glyph=8'd132;
     2: glyph=8'd126;
     3: glyph=8'd133;
     4: glyph=8'd134;
     5: glyph=8'd135;
     default: ;
    endcase  end
    RACE:begin case(tx)
     1: glyph=8'd136;
     2: glyph=8'd137;
     3: glyph=8'd138;
     4: glyph=8'd139;
     5: glyph=8'd140;
     6: glyph=8'd141;
     default: ;
    endcase  end
   endcase
   case(tx)
     10: glyph=8'd80;
     11: glyph=8'd49;
     default: ;
    endcase 
   if(tx>=13 && tx<=16)glyph=num(bcd[0],tx-13);
  end else begin
   fg=VIOLET;
   case(tx)
     1: glyph=8'd142;
     default: ;
    endcase 
   if(tx==2 || tx==3)glyph=num(bcd[2],tx);
   case(tx)
     4: glyph=8'd143;
     default: ;
    endcase 
   if(duo)begin case(tx)
     10: glyph=8'd80;
     11: glyph=8'd50;
     default: ;
    endcase  end else begin case(tx)
     10: glyph=8'd144;
     11: glyph=8'd145;
     default: ;
    endcase  end
   if(tx>=13 && tx<=16)glyph=num(duo?bcd[1]:bcd[3],tx-13);
  end
 end else if(py>=406)begin
  if(ty==26)begin
   fg=AQUA;
   case(game)
    MEM:begin case(tx)
     4: glyph=8'd146;
     5: glyph=8'd147;
     6: glyph=8'd148;
     7: glyph=8'd149;
     8: glyph=8'd150;
     9: glyph=8'd151;
     default: ;
    endcase  case(tx)
     13: glyph=8'd75;
     14: glyph=8'd69;
     15: glyph=8'd89;
     16: glyph=8'd51;



     20: glyph=8'd75;
     21: glyph=8'd69;
     22: glyph=8'd89;
     23: glyph=8'd50;



     27: glyph=8'd75;
     28: glyph=8'd69;
     29: glyph=8'd89;
     30: glyph=8'd49;



     34: glyph=8'd75;
     35: glyph=8'd69;
     36: glyph=8'd89;
     37: glyph=8'd48;
     default: ;
    endcase  end
    TRACK:begin case(tx)
     3: glyph=8'd65;


     6: glyph=8'd75;
     7: glyph=8'd69;
     8: glyph=8'd89;
     9: glyph=8'd51;



     13: glyph=8'd66;


     16: glyph=8'd75;
     17: glyph=8'd69;
     18: glyph=8'd89;
     19: glyph=8'd50;



     23: glyph=8'd67;


     26: glyph=8'd75;
     27: glyph=8'd69;
     28: glyph=8'd89;
     29: glyph=8'd49;



     33: glyph=8'd68;


     36: glyph=8'd75;
     37: glyph=8'd69;
     38: glyph=8'd89;
     39: glyph=8'd48;
     default: ;
    endcase  end
    default:begin case(tx)
     5: glyph=8'd80;
     6: glyph=8'd49;



     10: glyph=8'd75;
     11: glyph=8'd69;
     12: glyph=8'd89;
     13: glyph=8'd51;
     default: ;
    endcase  if(duo)begin case(tx)
     25: glyph=8'd80;
     26: glyph=8'd50;



     30: glyph=8'd75;
     31: glyph=8'd69;
     32: glyph=8'd89;
     33: glyph=8'd48;
     default: ;
    endcase  end end
   endcase
  end
  if(ty==28)begin
   fg=24'h8da9da;
   case(tx)
     3: glyph=8'd83;
     4: glyph=8'd87;
     5: glyph=8'd48;

     7: glyph=8'd152;
     8: glyph=8'd153;
     default: ;
    endcase  case(tx)
     14: glyph=8'd83;
     15: glyph=8'd87;
     16: glyph=8'd49;

     18: glyph=8'd154;
     19: glyph=8'd155;
     default: ;
    endcase  case(tx)
     25: glyph=8'd83;
     26: glyph=8'd87;
     27: glyph=8'd49;
     28: glyph=8'd53;

     30: glyph=8'd156;
     31: glyph=8'd157;
     32: glyph=8'd158;
     33: glyph=8'd159;
     default: ;
    endcase 
  end
 end else if(state==DONE)begin
  case(ty)
   7:begin
    fg=GOLD;
    if(!duo)begin case(tx)
     15: glyph=8'd160;
     16: glyph=8'd143;
     17: glyph=8'd161;
     18: glyph=8'd162;
     19: glyph=8'd163;
     20: glyph=8'd164;
     default: ;
    endcase  end
    else if(score[0]==score[1])begin case(tx)
     18: glyph=8'd165;
     19: glyph=8'd166;
     default: ;
    endcase  end
    else if(score[0]>score[1])begin case(tx)
     16: glyph=8'd80;
     17: glyph=8'd49;

     19: glyph=8'd167;
     20: glyph=8'd168;
     default: ;
    endcase  end
    else begin case(tx)
     16: glyph=8'd80;
     17: glyph=8'd50;

     19: glyph=8'd167;
     20: glyph=8'd168;
     default: ;
    endcase  end
   end
   10:begin fg=AQUA;case(tx)
     6: glyph=8'd169;
     7: glyph=8'd170;
     default: ;
    endcase  case(tx)
     17: glyph=8'd80;
     18: glyph=8'd49;
     default: ;
    endcase  if(duo)begin case(tx)
     28: glyph=8'd80;
     29: glyph=8'd50;
     default: ;
    endcase  end end
   12:begin
    case(tx)
     6: glyph=8'd171;
     7: glyph=8'd172;
     default: ;
    endcase 
    if(tx>=15 && tx<19)glyph=num(bcd[0],tx-15);
    if(duo && tx>=26 && tx<30)glyph=num(bcd[1],tx-26);
   end
   14:begin
    if(game==AIM)begin case(tx)
     6: glyph=8'd165;
     7: glyph=8'd173;
     8: glyph=8'd174;
     9: glyph=8'd175;

     11: glyph=8'd80;
     12: glyph=8'd88;
     default: ;
    endcase  end else begin case(tx)
     6: glyph=8'd165;
     7: glyph=8'd173;
     8: glyph=8'd176;
     9: glyph=8'd177;

     11: glyph=8'd77;
     12: glyph=8'd83;
     default: ;
    endcase  end
    if(tx>=15 && tx<19)glyph=num(bcd[4],tx-15);
    if(duo && tx>=26 && tx<30)glyph=num(bcd[5],tx-26);
   end
   16:begin
    if(game==RACE)begin case(tx)
     6: glyph=8'd144;
     7: glyph=8'd178;
     8: glyph=8'd176;
     9: glyph=8'd177;

     11: glyph=8'd77;
     12: glyph=8'd83;
     default: ;
    endcase  end else begin case(tx)
     6: glyph=8'd179;
     7: glyph=8'd180;
     8: glyph=8'd181;

     10: glyph=8'd37;
     default: ;
    endcase  end
    if(tx>=15 && tx<19)glyph=num(bcd[6],tx-15);
    if(duo && tx>=26 && tx<30)glyph=num(bcd[7],tx-26);
   end
   18:begin
    if(game==RACE)begin case(tx)
     6: glyph=8'd182;
     7: glyph=8'd183;
     8: glyph=8'd184;
     9: glyph=8'd185;
     default: ;
    endcase  end else if(game==AIM)begin case(tx)
     6: glyph=8'd144;
     7: glyph=8'd186;
     8: glyph=8'd187;
     9: glyph=8'd135;
     default: ;
    endcase  end
    else if(game==MEM)begin case(tx)
     6: glyph=8'd122;
     7: glyph=8'd123;
     8: glyph=8'd188;
     9: glyph=8'd189;
     default: ;
    endcase  end else begin case(tx)
     6: glyph=8'd190;
     7: glyph=8'd140;
     8: glyph=8'd184;
     9: glyph=8'd185;
     default: ;
    endcase  end
    if(tx>=15 && tx<19)glyph=num(bcd[8],tx-15);
    if(duo && tx>=26 && tx<30)glyph=num(bcd[9],tx-26);
   end
   20:begin fg=MINT;case(tx)
     6: glyph=8'd191;
     7: glyph=8'd192;
     default: ;
    endcase  if(tx==18)glyph=grade(score[0]);if(duo && tx==29)glyph=grade(score[1]);end
   22:begin fg=SKY; case(tx)
     11: glyph=8'd193;
     12: glyph=8'd194;
     13: glyph=8'd195;
     14: glyph=8'd193;
     15: glyph=8'd196;

     17: glyph=8'd83;
     18: glyph=8'd87;
     19: glyph=8'd49;

     21: glyph=8'd195;
     22: glyph=8'd197;
     23: glyph=8'd198;
     24: glyph=8'd166;
     default: ;
    endcase  end
   default:glyph=0;
  endcase
 end else if(state==COUNT)begin
  if(big && ty==7 && tx==9)begin fg=GOLD;glyph=timer<1000?"3":timer<2000?"2":"1";end
  if(!big && ty==20)begin case(tx)
     17: glyph=8'd179;
     18: glyph=8'd199;
     19: glyph=8'd154;
     20: glyph=8'd155;
     default: ;
    endcase  end
 end else if(state==IDLE)begin
  if(ty==7)begin fg=MINT; case(tx)
     13: glyph=8'd193;
     14: glyph=8'd196;

     16: glyph=8'd83;
     17: glyph=8'd87;
     18: glyph=8'd49;

     20: glyph=8'd154;
     21: glyph=8'd155;
     22: glyph=8'd124;
     23: glyph=8'd125;
     default: ;
    endcase  end
  if(ty==21)begin
   case(game)
    MEM:begin case(tx)
     8: glyph=8'd122;
     9: glyph=8'd200;
     10: glyph=8'd201;
     11: glyph=8'd202;
     12: glyph=8'd203;
     13: glyph=8'd204;



     17: glyph=8'd205;
     18: glyph=8'd206;
     19: glyph=8'd207;
     20: glyph=8'd208;
     21: glyph=8'd184;
     22: glyph=8'd150;
     23: glyph=8'd151;
     default: ;
    endcase  end
    TRACK:begin case(tx)
     7: glyph=8'd122;
     8: glyph=8'd200;
     9: glyph=8'd209;
     10: glyph=8'd210;
     11: glyph=8'd211;



     15: glyph=8'd212;
     16: glyph=8'd213;
     17: glyph=8'd207;
     18: glyph=8'd214;
     19: glyph=8'd215;
     20: glyph=8'd140;
     21: glyph=8'd139;
     22: glyph=8'd216;
     23: glyph=8'd217;
     default: ;
    endcase  end
    AIM:begin case(tx)
     7: glyph=8'd133;
     8: glyph=8'd218;
     9: glyph=8'd219;
     10: glyph=8'd220;
     11: glyph=8'd221;
     12: glyph=8'd222;
     13: glyph=8'd177;
     14: glyph=8'd134;
     15: glyph=8'd135;



     19: glyph=8'd223;
     20: glyph=8'd133;
     21: glyph=8'd224;
     22: glyph=8'd198;
     23: glyph=8'd184;
     default: ;
    endcase  end
    RACE:begin case(tx)
     8: glyph=8'd225;
     9: glyph=8'd148;

     11: glyph=8'd71;
     12: glyph=8'd79;

     14: glyph=8'd182;
     15: glyph=8'd190;



     19: glyph=8'd83;
     20: glyph=8'd84;
     21: glyph=8'd79;
     22: glyph=8'd80;

     24: glyph=8'd226;
     25: glyph=8'd213;
     26: glyph=8'd150;
     27: glyph=8'd151;
     default: ;
    endcase  end
   endcase
  end
  if(game==TRACK && ty==14)begin fg=GOLD; case(tx)
     11: glyph=8'd227;
     12: glyph=8'd228;
     13: glyph=8'd229;
     14: glyph=8'd230;



     18: glyph=8'd130;
     19: glyph=8'd131;
     20: glyph=8'd231;
     21: glyph=8'd232;
     default: ;
    endcase  end
  if(game==RACE && ty==14)begin fg=MINT; case(tx)
     12: glyph=8'd71;
     13: glyph=8'd79;
     default: ;
    endcase  fg=tx>16?PINK:MINT; case(tx)
     23: glyph=8'd83;
     24: glyph=8'd84;
     25: glyph=8'd79;
     26: glyph=8'd80;
     default: ;
    endcase  end
  if(game>=AIM && ty==23)begin fg=VIOLET;
   if(duo)begin case(tx)
     10: glyph=8'd233;
     11: glyph=8'd234;
     12: glyph=8'd235;
     13: glyph=8'd236;



     17: glyph=8'd83;
     18: glyph=8'd87;
     19: glyph=8'd49;
     20: glyph=8'd52;

     22: glyph=8'd193;
     23: glyph=8'd194;
     24: glyph=8'd237;
     25: glyph=8'd234;
     default: ;
    endcase  end
   else begin case(tx)
     10: glyph=8'd237;
     11: glyph=8'd234;
     12: glyph=8'd235;
     13: glyph=8'd236;



     17: glyph=8'd83;
     18: glyph=8'd87;
     19: glyph=8'd49;
     20: glyph=8'd52;

     22: glyph=8'd193;
     23: glyph=8'd196;
     24: glyph=8'd233;
     25: glyph=8'd234;
     default: ;
    endcase  end
  end
 end else if(state==GAP)begin
  if(ty==14)begin case(tx)
     17: glyph=8'd179;
     18: glyph=8'd199;
     default: ;
    endcase  end
 end else if(game==MEM)begin
  if(ty==8)begin
   if(state==SHOW)begin fg=GOLD;case(tx)
     15: glyph=8'd238;
     16: glyph=8'd122;
     17: glyph=8'd200;
     18: glyph=8'd203;
     19: glyph=8'd204;
     default: ;
    endcase  end
   else if(state==INPUTS)begin fg=MINT;case(tx)
     15: glyph=8'd238;
     16: glyph=8'd208;
     17: glyph=8'd184;
     18: glyph=8'd150;
     19: glyph=8'd151;
     default: ;
    endcase  end
   else if(verdict==1)begin fg=MINT;case(tx)
     16: glyph=8'd124;
     17: glyph=8'd125;
     18: glyph=8'd169;
     19: glyph=8'd239;
     default: ;
    endcase  end
   else begin fg=PINK;case(tx)
     16: glyph=8'd124;
     17: glyph=8'd125;
     18: glyph=8'd205;
     19: glyph=8'd206;
     default: ;
    endcase  end
  end
  if(ty==20)begin
   case(tx)
     13: glyph=8'd240;
     14: glyph=8'd189;
     default: ;
    endcase 
   if(tx==17 || tx==18)glyph=num(bcd[13],tx-15);
   case(tx)
     20: glyph=8'd47;
     default: ;
    endcase 
   if(tx==22 || tx==23)glyph=num(bcd[12],tx-20);
  end
 end else if(game==TRACK)begin
  if(ty==6)begin
   if(state==SHOW)begin fg=GOLD; case(tx)
     15: glyph=8'd122;
     16: glyph=8'd200;
     17: glyph=8'd209;
     18: glyph=8'd210;
     19: glyph=8'd211;
     default: ;
    endcase  end
   if(state==MOVE)begin case(tx)
     16: glyph=8'd241;
     17: glyph=8'd242;
     18: glyph=8'd130;
     19: glyph=8'd131;
     default: ;
    endcase  end
   if(state==PICK)begin case(tx)
     13: glyph=8'd243;
     14: glyph=8'd198;
     15: glyph=8'd244;
     16: glyph=8'd245;
     17: glyph=8'd229;
     18: glyph=8'd230;
     19: glyph=8'd211;
     default: ;
    endcase  end
   if(state==FEED)begin
    if(verdict==1)begin fg=MINT;case(tx)
     17: glyph=8'd246;
     18: glyph=8'd180;
     default: ;
    endcase  end else begin fg=PINK;case(tx)
     17: glyph=8'd247;
     18: glyph=8'd248;
     default: ;
    endcase  end
   end
  end
 end else if(game==AIM)begin
  if(ty==(duo?8:12))begin fg=AQUA;case(tx)
     3: glyph=8'd80;
     4: glyph=8'd49;
     default: ;
    endcase  end
  if(duo && ty==17)begin fg=VIOLET;case(tx)
     3: glyph=8'd80;
     4: glyph=8'd50;
     default: ;
    endcase  end
  if(ty==(duo?(lane?22:13):19)) begin
   fg=effect_color;
   case(rating[lane])
    4:begin case(tx)
     16: glyph=8'd80;
     17: glyph=8'd69;
     18: glyph=8'd82;
     19: glyph=8'd70;
     20: glyph=8'd69;
     21: glyph=8'd67;
     22: glyph=8'd84;
     default: ;
    endcase  end
    3:begin case(tx)
     17: glyph=8'd71;
     18: glyph=8'd82;
     19: glyph=8'd69;
     20: glyph=8'd65;
     21: glyph=8'd84;
     default: ;
    endcase  end
    2:begin case(tx)
     18: glyph=8'd71;
     19: glyph=8'd79;
     20: glyph=8'd79;
     21: glyph=8'd68;
     default: ;
    endcase  end
    1:begin case(tx)
     18: glyph=8'd77;
     19: glyph=8'd73;
     20: glyph=8'd83;
     21: glyph=8'd83;
     default: ;
    endcase  end
    default:glyph=0;
   endcase
  end
 end else if(game==RACE)begin
  if(big && ty==7)begin
   if(state==GO)begin fg=MINT; case(tx)
     9: glyph=8'd71;
     10: glyph=8'd79;
     default: ;
    endcase  end
   else if(state==STOP)begin fg=PINK; case(tx)
     8: glyph=8'd83;
     9: glyph=8'd84;
     10: glyph=8'd79;
     11: glyph=8'd80;
     default: ;
    endcase  end
   else begin case(tx)
     8: glyph=8'd249;
     9: glyph=8'd250;
     default: ;
    endcase  end
  end
  if(state==FEED)begin
   if(ty==12)begin fg=GOLD;
    if(!duo)begin if(verdict==1)begin case(tx)
     17: glyph=8'd169;
     18: glyph=8'd239;
     default: ;
    endcase  end else begin case(tx)
     17: glyph=8'd251;
     18: glyph=8'd252;
     default: ;
    endcase  end end
    else if(verdict==1)begin case(tx)
     16: glyph=8'd80;
     17: glyph=8'd49;

     19: glyph=8'd167;
     20: glyph=8'd168;
     default: ;
    endcase  end else if(verdict==2)begin case(tx)
     16: glyph=8'd80;
     17: glyph=8'd50;

     19: glyph=8'd167;
     20: glyph=8'd168;
     default: ;
    endcase  end else begin case(tx)
     16: glyph=8'd165;
     17: glyph=8'd166;
     18: glyph=8'd253;
     19: glyph=8'd254;
     default: ;
    endcase  end
   end
   if(ty==16)begin
    if(used[0])begin case(tx)
     4: glyph=8'd80;
     5: glyph=8'd49;
     default: ;
    endcase  if(tx>=7 && tx<11)glyph=num(bcd[10],tx-7); case(tx)
     12: glyph=8'd77;
     13: glyph=8'd83;
     default: ;
    endcase  end
    if(duo && used[1])begin case(tx)
     24: glyph=8'd80;
     25: glyph=8'd50;
     default: ;
    endcase  if(tx>=27 && tx<31)glyph=num(bcd[11],tx-27); case(tx)
     32: glyph=8'd77;
     33: glyph=8'd83;
     default: ;
    endcase  end
   end
  end
 end
 if(game==MEM && (state==IDLE || state==SHOW || state==INPUTS || state==FEED) && ty==14)begin
  fg=lamps[3-pad]?24'h071735:WHITE;
  case(tx)
     6: glyph=8'd75;
     7: glyph=8'd69;
     8: glyph=8'd89;
     9: glyph=8'd51;
     default: ;
    endcase  case(tx)
     14: glyph=8'd75;
     15: glyph=8'd69;
     16: glyph=8'd89;
     17: glyph=8'd50;
     default: ;
    endcase  case(tx)
     22: glyph=8'd75;
     23: glyph=8'd69;
     24: glyph=8'd89;
     25: glyph=8'd49;
     default: ;
    endcase  case(tx)
     30: glyph=8'd75;
     31: glyph=8'd69;
     32: glyph=8'd89;
     33: glyph=8'd48;
     default: ;
    endcase 
 end
 if(ball_letter!=0)begin glyph=ball_letter;fg=24'h06122b;end
end
reg [7:0] char_q;
reg [3:0] gx,gy;
reg [23:0] bg1,bg2,fg1,fg2;
reg [3:0] bit_q;
wire [15:0] glyph_line;
arcade_font rom(clk,{char_q,gy},glyph_line);
always @(posedge clk)begin
 char_q<=glyph;
 gx<=ball_letter!=0?lx:big?px[4:1]:px[3:0];
 gy<=ball_letter!=0?ly:big?py[4:1]:py[3:0];
 bit_q<=gx;
 bg1<=scene;bg2<=bg1;fg1<=fg;fg2<=fg1;
end
assign rgb=glyph_line[15-bit_q]?fg2:bg2;
endmodule
