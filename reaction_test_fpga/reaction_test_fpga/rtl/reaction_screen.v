// 640x480, one pixel of lookahead for the registered glyph ROM.
// History is committed only when the controller displays a finished trial.
module reaction_screen(input wire clk,rst_n,input wire [9:0] x,y,
 input wire [3:0] state,digit,input wire [2:0] trial,
 input wire lit,invalid,input wire [15:0] elapsed,result,avg,
 output wire [23:0] rgb);
 localparam NAVY=24'h040e24,FACE=24'h0b1e40,LINE=24'h21456a,
 ICE=24'h35deff,TEXT=24'he3f7ff,SOFT=24'h8eafd6,
 AMBER=24'hffbf52,MINT=24'h43ffad,RED=24'hff536e;
 reg [15:0] values[0:4];
 reg [4:0] valid,completed;
 reg [15:0] minimum,best;
 reg [2:0] fastest;
 reg [3:0] last;
 integer i;
 always @(posedge clk) begin
  last<=state;
  if(!rst_n || state==0)begin
   valid<=0;completed<=0;minimum<=16'hffff;fastest<=7;best<=0;
   for(i=0;i<5;i=i+1)values[i]<=0;
  end else if(state==6 && last!=6 && trial<5)begin
   values[trial]<=result;
   completed[trial]<=1;
   valid[trial]<=!invalid;
   if(!invalid && elapsed<minimum)begin
    minimum<=elapsed;best<=result;fastest<=trial;
   end
  end
 end
 function [7:0] number;
  input [15:0] b;
  input [1:0] p;
  begin
   case(p)
    0:number=b[15:12]==0?0:48+b[15:12];
    1:number=b[15:8]==0?0:48+b[11:8];
    2:number=b[15:4]==0?0:48+b[7:4];
    3:number=48+b[3:0];
   endcase
  end
 endfunction
 wire [9:0] u=x==799?0:x+10'd1;
 wire [9:0] v=x==799?(y==524?0:y+10'd1):y;
 wire summary=state==9;
 wire bad=(state==10 || (state==6 && invalid));
 wire [23:0] accent=lit?MINT:bad?RED:state==2?AMBER:state==6?MINT:ICE;
 wire [23:0] field=lit?24'h00c978:bad?24'h48172f:state==2?24'h362714:FACE;
 wire [2:0] card=u[9:7];
 wire [6:0] inside_x=u[6:0];
 wire [9:0] dx=u<320?320-u:u-320;
 wire [9:0] dy=v<200?200-v:v-200;
 wire [19:0] rr=dx*dx+dy*dy;
 reg [23:0] bg,fg;
 reg [7:0] ch;
 wire head=v<64;
 wire zoom4=v>=128 && v<256 && !summary;
 wire zoom2=head || (v>=96 && v<320 && !zoom4);
 wire [5:0] col=zoom4?{2'b0,u[9:6]}:zoom2?{1'b0,u[9:5]}:u[9:4];
 wire [4:0] row=zoom4?{2'b0,v[8:6]}:zoom2?{1'b0,v[8:5]}:v[8:4];
 wire [3:0] fx=zoom4?u[5:2]:zoom2?u[4:1]:u[3:0];
 wire [3:0] fy=zoom4?v[5:2]-4'd8:zoom2?v[4:1]:v[3:0];
 wire [23:0] card_color=completed[card]?(valid[card]?(fastest==card?MINT:ICE):RED):
         (card==trial && !summary?accent:LINE);
 wire [15:0] history=values[card];
 always @* begin
  bg=(u[4:0]==0 || v[4:0]==0)?24'h0b1d39:NAVY;
  fg=TEXT;ch=0;
  if(head)begin
   bg=24'h081a36;
   if(row==0)begin
    fg=ICE; case(col)
     1:ch=8'd128;
     2:ch=8'd129;
     3:ch=8'd130;
     4:ch=8'd131;
     5:ch=8'd132;
     6:ch=8'd133;
     default: ;
    endcase

    fg=col>=13?TEXT:ICE;
    case(col)
     13:ch=8'd134;
     default: ;
    endcase
 if(col==14)ch=49+trial; case(col)
     15:ch=8'd135;
     16:ch=8'd47;
     17:ch=8'd53;
     default: ;
    endcase

   end else begin
    fg=SOFT; case(col)
     1:ch=8'd82;
     2:ch=8'd69;
     3:ch=8'd65;
     4:ch=8'd67;
     5:ch=8'd84;
     6:ch=8'd73;
     7:ch=8'd79;
     8:ch=8'd78;
     default: ;
    endcase

    if(summary)begin case(col)
     13:ch=8'd136;
     14:ch=8'd137;
     15:ch=8'd138;
     default: ;
    endcase
 end
    else begin case(col)
     13:ch=8'd139;
     14:ch=8'd135;
     15:ch=8'd140;
     16:ch=8'd141;
     default: ;
    endcase
 end
   end
  end else if(v<80)begin
   if(v>=70 && v<75 && inside_x>=6 && inside_x<122) bg=card_color;
  end else if(v<320)begin
   if(u>=16 && u<624 && v>=88 && v<=311)begin
    bg=field;
    if(u<19 || u>620 || v<90 || v>309)bg=accent;
    if((u<48 || u>=592) && (v<94 || v>305))bg=accent;
    if(summary && dx<1 && v>=120 && v<281)bg=LINE;
    if(state==1 && ((rr>=7890 && rr<8281)||(rr>9400 && rr<9604)))bg=ICE;
   end
   if(summary)begin
    if(row==4)begin fg=ICE; case(col)
     3:ch=8'd142;
     4:ch=8'd143;
     5:ch=8'd144;
     6:ch=8'd145;
     default: ;
    endcase
 case(col)
     13:ch=8'd146;
     14:ch=8'd147;
     15:ch=8'd144;
     16:ch=8'd145;
     default: ;
    endcase
 end
    if(row==6)begin
     if(|valid)begin
      if(col>=2 && col<6)ch=number(avg,col-2);
      if(col>=12 && col<16)ch=number(best,col-12);
      fg=col<10?TEXT:MINT;
      case(col)
     6:ch=8'd77;
     7:ch=8'd83;
     default: ;
    endcase
 case(col)
     16:ch=8'd77;
     17:ch=8'd83;
     default: ;
    endcase

     end else begin fg=RED; case(col)
     6:ch=8'd148;
     7:ch=8'd149;
     8:ch=8'd150;
     9:ch=8'd151;
     10:ch=8'd138;
     11:ch=8'd152;
     default: ;
    endcase
 end
    end
    if(row==8)begin fg=SOFT; case(col)
     6:ch=8'd153;
     7:ch=8'd154;
     8:ch=8'd155;
     9:ch=8'd150;
     10:ch=8'd151;
     11:ch=8'd135;
     12:ch=8'd156;
     default: ;
    endcase
 end
   end else if(zoom4)begin
    fg=lit?NAVY:bad?RED:state==2?AMBER:TEXT;
    if(v>=160 && v<224)begin
     if(lit)begin case(col)
     4:ch=8'd71;
     5:ch=8'd79;
     default: ;
    endcase
 end
     else case(state)
      0:begin case(col)
     3:ch=8'd157;
     4:ch=8'd158;
     5:ch=8'd140;
     6:ch=8'd141;
     default: ;
    endcase
 end
      1:if(col==4)ch=digit>=1 && digit<=3?48+digit:51;
      2,3:begin case(col)
     3:ch=8'd159;
     4:ch=8'd160;
     5:ch=8'd161;
     6:ch=8'd162;
     default: ;
    endcase
 end
      6:if(invalid)begin case(col)
     3:ch=8'd163;
     4:ch=8'd135;
     5:ch=8'd164;
     6:ch=8'd145;
     default: ;
    endcase
 end else begin
       if(col>=2 && col<=5)ch=number(result,col-2);
       case(col)
     6:ch=8'd77;
     7:ch=8'd83;
     default: ;
    endcase

      end
      10:begin case(col)
     3:ch=8'd165;
     4:ch=8'd166;
     5:ch=8'd167;
     6:ch=8'd141;
     default: ;
    endcase
 end
      default:ch=0;
     endcase
    end
    if(state==1)begin
     ch=0;
     if(u>=288 && u<352 && v>=168 && v<232)ch=digit>=1 && digit<=3?48+digit:51;
    end
   end else if(row==8)begin
    fg=lit?NAVY:bad?RED:SOFT;
    if(lit)begin case(col)
     5:ch=8'd168;
     6:ch=8'd169;
     7:ch=8'd170;

     9:ch=8'd75;
     10:ch=8'd69;
     11:ch=8'd89;
     12:ch=8'd50;
     default: ;
    endcase
 end
    else case(state)
     0:begin case(col)
     5:ch=8'd170;

     7:ch=8'd75;
     8:ch=8'd69;
     9:ch=8'd89;
     10:ch=8'd49;

     12:ch=8'd157;
     13:ch=8'd158;
     default: ;
    endcase
 end
     2:begin case(col)
     6:ch=8'd171;
     7:ch=8'd172;
     8:ch=8'd173;
     9:ch=8'd174;
     10:ch=8'd170;
     11:ch=8'd175;
     default: ;
    endcase
 end
     6:begin case(col)
     6:ch=8'd163;
     7:ch=8'd135;
     8:ch=8'd140;
     9:ch=8'd141;
     10:ch=8'd176;
     11:ch=8'd177;
     default: ;
    endcase
 end
     10:begin case(col)
     5:ch=8'd178;
     6:ch=8'd179;
     7:ch=8'd157;

     9:ch=8'd75;
     10:ch=8'd69;
     11:ch=8'd89;
     12:ch=8'd50;
     default: ;
    endcase
 end
     default:ch=0;
    endcase
   end
  end else if(v<426)begin
   if(inside_x>=6 && inside_x<122 && v>=332 && v<415)begin
    bg=FACE;
    if(v<335)bg=card_color;
   end
   if(row==22)begin
    fg=card_color==LINE?SOFT:card_color;
    if(col[2:0]==2)ch=48;
    if(col[2:0]==3)ch=49+card;
    if(fastest==card && col[2:0]==5)ch="*";
   end
   if(row==24)begin
    fg=valid[card]?TEXT:completed[card]?RED:SOFT;
    if(!completed[card])begin if(col[2:0]==3 || col[2:0]==4)ch="-";end
    else if(!valid[card])begin if(col[2:0]==3)ch=164;if(col[2:0]==4)ch=145;end
    else if(col[2:0]>=1 && col[2:0]<=4)ch=number(history,col[2:0]-1);
    else if(col[2:0]==5)ch="M";else if(col[2:0]==6)ch="S";
   end
  end else begin
   bg=24'h091a34;
   if(row==28)begin
    fg=SOFT; case(col)
     2:ch=8'd75;
     3:ch=8'd69;
     4:ch=8'd89;
     5:ch=8'd48;

     7:ch=8'd180;
     8:ch=8'd181;
     default: ;
    endcase
 case(col)
     14:ch=8'd75;
     15:ch=8'd69;
     16:ch=8'd89;
     17:ch=8'd49;

     19:ch=8'd157;
     20:ch=8'd158;
     default: ;
    endcase
 case(col)
     26:ch=8'd161;
     27:ch=8'd162;
     28:ch=8'd170;

     30:ch=8'd75;
     31:ch=8'd69;
     32:ch=8'd89;
     33:ch=8'd50;
     default: ;
    endcase

   end
  end
 end
 reg [7:0] code;
 reg [3:0] cx,cy,bitcol;
 reg [23:0] bg1,bg2,fg1,fg2;
 wire [15:0] pixels;
 reaction_font font(clk,{code,cy},pixels);
 always @(posedge clk)begin
  code<=ch;cx<=state==1 && zoom4?u[5:2]+4'd8:fx;
  cy<=state==1 && zoom4?v[5:2]-4'd10:fy;bitcol<=cx;
  bg1<=bg;bg2<=bg1;fg1<=fg;fg2<=fg1;
 end
 assign rgb=pixels[15-bitcol]?fg2:bg2;
endmodule

module reaction_font(input wire clk,input wire [11:0] addr, output reg [15:0] line);
 (* ramstyle = "M9K" *) reg [15:0] bitmap[0:4095];
 integer i;
 initial begin
  for(i=0;i<4096;i=i+1)bitmap[i]=0;
  // *
  bitmap[674]=16'h0180;
  bitmap[675]=16'h05e0;
  bitmap[676]=16'h07e0;
  bitmap[677]=16'h0380;
  bitmap[678]=16'h06c0;
  bitmap[679]=16'h0440;
  // -
  bitmap[725]=16'h07c0;
  bitmap[726]=16'h07c0;
  // /
  bitmap[753]=16'h0070;
  bitmap[754]=16'h0060;
  bitmap[755]=16'h00e0;
  bitmap[756]=16'h00c0;
  bitmap[757]=16'h01c0;
  bitmap[758]=16'h01c0;
  bitmap[759]=16'h0180;
  bitmap[760]=16'h0380;
  bitmap[761]=16'h0300;
  bitmap[762]=16'h0700;
  bitmap[763]=16'h0600;
  bitmap[764]=16'h0e00;
  bitmap[765]=16'h0c00;
  // 0
  bitmap[770]=16'h0380;
  bitmap[771]=16'h07c0;
  bitmap[772]=16'h0ee0;
  bitmap[773]=16'h0c60;
  bitmap[774]=16'h0c60;
  bitmap[775]=16'h0c60;
  bitmap[776]=16'h0c60;
  bitmap[777]=16'h0c60;
  bitmap[778]=16'h0ee0;
  bitmap[779]=16'h07c0;
  bitmap[780]=16'h0380;
  // 1
  bitmap[786]=16'h0180;
  bitmap[787]=16'h0780;
  bitmap[788]=16'h0f80;
  bitmap[789]=16'h0d80;
  bitmap[790]=16'h0180;
  bitmap[791]=16'h0180;
  bitmap[792]=16'h0180;
  bitmap[793]=16'h0180;
  bitmap[794]=16'h0180;
  bitmap[795]=16'h0180;
  bitmap[796]=16'h0180;
  // 2
  bitmap[802]=16'h03c0;
  bitmap[803]=16'h07e0;
  bitmap[804]=16'h0460;
  bitmap[805]=16'h0060;
  bitmap[806]=16'h00e0;
  bitmap[807]=16'h01c0;
  bitmap[808]=16'h0380;
  bitmap[809]=16'h0700;
  bitmap[810]=16'h0e00;
  bitmap[811]=16'h0fe0;
  bitmap[812]=16'h0fe0;
  // 3
  bitmap[818]=16'h0f80;
  bitmap[819]=16'h0fc0;
  bitmap[820]=16'h08c0;
  bitmap[821]=16'h01c0;
  bitmap[822]=16'h0780;
  bitmap[823]=16'h07c0;
  bitmap[824]=16'h00e0;
  bitmap[825]=16'h0060;
  bitmap[826]=16'h08e0;
  bitmap[827]=16'h0fc0;
  bitmap[828]=16'h0f80;
  // 4
  bitmap[834]=16'h00c0;
  bitmap[835]=16'h01c0;
  bitmap[836]=16'h03c0;
  bitmap[837]=16'h03c0;
  bitmap[838]=16'h06c0;
  bitmap[839]=16'h0cc0;
  bitmap[840]=16'h1cc0;
  bitmap[841]=16'h1ff0;
  bitmap[842]=16'h1ff0;
  bitmap[843]=16'h00c0;
  bitmap[844]=16'h00c0;
  // 5
  bitmap[850]=16'h0fe0;
  bitmap[851]=16'h0fe0;
  bitmap[852]=16'h0c00;
  bitmap[853]=16'h0c00;
  bitmap[854]=16'h0fc0;
  bitmap[855]=16'h0fe0;
  bitmap[856]=16'h00e0;
  bitmap[857]=16'h0060;
  bitmap[858]=16'h00e0;
  bitmap[859]=16'h0fc0;
  bitmap[860]=16'h0f80;
  // 6
  bitmap[866]=16'h03c0;
  bitmap[867]=16'h07c0;
  bitmap[868]=16'h0600;
  bitmap[869]=16'h0c00;
  bitmap[870]=16'h0fc0;
  bitmap[871]=16'h0fe0;
  bitmap[872]=16'h0c60;
  bitmap[873]=16'h0c60;
  bitmap[874]=16'h0c60;
  bitmap[875]=16'h07c0;
  bitmap[876]=16'h03c0;
  // 7
  bitmap[882]=16'h1fe0;
  bitmap[883]=16'h1fe0;
  bitmap[884]=16'h00e0;
  bitmap[885]=16'h01c0;
  bitmap[886]=16'h01c0;
  bitmap[887]=16'h0380;
  bitmap[888]=16'h0380;
  bitmap[889]=16'h0380;
  bitmap[890]=16'h0700;
  bitmap[891]=16'h0700;
  bitmap[892]=16'h0700;
  // 8
  bitmap[898]=16'h07c0;
  bitmap[899]=16'h0fe0;
  bitmap[900]=16'h0c60;
  bitmap[901]=16'h0c60;
  bitmap[902]=16'h07c0;
  bitmap[903]=16'h07c0;
  bitmap[904]=16'h0ee0;
  bitmap[905]=16'h0c60;
  bitmap[906]=16'h0c60;
  bitmap[907]=16'h0fe0;
  bitmap[908]=16'h07c0;
  // 9
  bitmap[914]=16'h0380;
  bitmap[915]=16'h07c0;
  bitmap[916]=16'h0ce0;
  bitmap[917]=16'h0c60;
  bitmap[918]=16'h0ee0;
  bitmap[919]=16'h0fe0;
  bitmap[920]=16'h0360;
  bitmap[921]=16'h0060;
  bitmap[922]=16'h00e0;
  bitmap[923]=16'h07c0;
  bitmap[924]=16'h0780;
  // A
  bitmap[1042]=16'h0300;
  bitmap[1043]=16'h0780;
  bitmap[1044]=16'h0780;
  bitmap[1045]=16'h07c0;
  bitmap[1046]=16'h0ec0;
  bitmap[1047]=16'h0ce0;
  bitmap[1048]=16'h0c60;
  bitmap[1049]=16'h1ff0;
  bitmap[1050]=16'h1ff0;
  bitmap[1051]=16'h3830;
  bitmap[1052]=16'h3838;
  // B
  bitmap[1058]=16'h0fe0;
  bitmap[1059]=16'h0ff0;
  bitmap[1060]=16'h0c70;
  bitmap[1061]=16'h0cf0;
  bitmap[1062]=16'h0fc0;
  bitmap[1063]=16'h0fe0;
  bitmap[1064]=16'h0c70;
  bitmap[1065]=16'h0c30;
  bitmap[1066]=16'h0c70;
  bitmap[1067]=16'h0ff0;
  bitmap[1068]=16'h0fc0;
  // C
  bitmap[1074]=16'h01f8;
  bitmap[1075]=16'h03f8;
  bitmap[1076]=16'h0708;
  bitmap[1077]=16'h0e00;
  bitmap[1078]=16'h0c00;
  bitmap[1079]=16'h0c00;
  bitmap[1080]=16'h0c00;
  bitmap[1081]=16'h0e00;
  bitmap[1082]=16'h0718;
  bitmap[1083]=16'h07f8;
  bitmap[1084]=16'h01f8;
  // D
  bitmap[1090]=16'h1fc0;
  bitmap[1091]=16'h1ff0;
  bitmap[1092]=16'h18f0;
  bitmap[1093]=16'h1878;
  bitmap[1094]=16'h1838;
  bitmap[1095]=16'h1838;
  bitmap[1096]=16'h1838;
  bitmap[1097]=16'h1878;
  bitmap[1098]=16'h18f0;
  bitmap[1099]=16'h1fe0;
  bitmap[1100]=16'h1fc0;
  // E
  bitmap[1106]=16'h0fe0;
  bitmap[1107]=16'h0fe0;
  bitmap[1108]=16'h0e00;
  bitmap[1109]=16'h0e00;
  bitmap[1110]=16'h0fc0;
  bitmap[1111]=16'h0fc0;
  bitmap[1112]=16'h0e00;
  bitmap[1113]=16'h0e00;
  bitmap[1114]=16'h0e00;
  bitmap[1115]=16'h0fe0;
  bitmap[1116]=16'h0fe0;
  // F
  bitmap[1122]=16'h07e0;
  bitmap[1123]=16'h07e0;
  bitmap[1124]=16'h0600;
  bitmap[1125]=16'h0600;
  bitmap[1126]=16'h0600;
  bitmap[1127]=16'h07e0;
  bitmap[1128]=16'h07e0;
  bitmap[1129]=16'h0600;
  bitmap[1130]=16'h0600;
  bitmap[1131]=16'h0600;
  bitmap[1132]=16'h0600;
  // G
  bitmap[1138]=16'h03f0;
  bitmap[1139]=16'h07f0;
  bitmap[1140]=16'h0e10;
  bitmap[1141]=16'h1c00;
  bitmap[1142]=16'h1800;
  bitmap[1143]=16'h18f0;
  bitmap[1144]=16'h18f0;
  bitmap[1145]=16'h1c30;
  bitmap[1146]=16'h0e30;
  bitmap[1147]=16'h0ff0;
  bitmap[1148]=16'h03e0;
  // H
  bitmap[1154]=16'h1830;
  bitmap[1155]=16'h1830;
  bitmap[1156]=16'h1830;
  bitmap[1157]=16'h1830;
  bitmap[1158]=16'h1ff0;
  bitmap[1159]=16'h1ff0;
  bitmap[1160]=16'h1830;
  bitmap[1161]=16'h1830;
  bitmap[1162]=16'h1830;
  bitmap[1163]=16'h1830;
  bitmap[1164]=16'h1830;
  // I
  bitmap[1170]=16'h0300;
  bitmap[1171]=16'h0300;
  bitmap[1172]=16'h0300;
  bitmap[1173]=16'h0300;
  bitmap[1174]=16'h0300;
  bitmap[1175]=16'h0300;
  bitmap[1176]=16'h0300;
  bitmap[1177]=16'h0300;
  bitmap[1178]=16'h0300;
  bitmap[1179]=16'h0300;
  bitmap[1180]=16'h0300;
  // J
  bitmap[1186]=16'h0180;
  bitmap[1187]=16'h0180;
  bitmap[1188]=16'h0180;
  bitmap[1189]=16'h0180;
  bitmap[1190]=16'h0180;
  bitmap[1191]=16'h0180;
  bitmap[1192]=16'h0180;
  bitmap[1193]=16'h0180;
  bitmap[1194]=16'h0380;
  bitmap[1195]=16'h0f00;
  bitmap[1196]=16'h0e00;
  // K
  bitmap[1202]=16'h0c38;
  bitmap[1203]=16'h0c70;
  bitmap[1204]=16'h0ce0;
  bitmap[1205]=16'h0dc0;
  bitmap[1206]=16'h0f80;
  bitmap[1207]=16'h0f80;
  bitmap[1208]=16'h0fc0;
  bitmap[1209]=16'h0dc0;
  bitmap[1210]=16'h0ce0;
  bitmap[1211]=16'h0c70;
  bitmap[1212]=16'h0c78;
  // L
  bitmap[1218]=16'h0600;
  bitmap[1219]=16'h0600;
  bitmap[1220]=16'h0600;
  bitmap[1221]=16'h0600;
  bitmap[1222]=16'h0600;
  bitmap[1223]=16'h0600;
  bitmap[1224]=16'h0600;
  bitmap[1225]=16'h0600;
  bitmap[1226]=16'h0600;
  bitmap[1227]=16'h07f0;
  bitmap[1228]=16'h07f0;
  // M
  bitmap[1234]=16'h7038;
  bitmap[1235]=16'h7878;
  bitmap[1236]=16'h7878;
  bitmap[1237]=16'h7c78;
  bitmap[1238]=16'h6cd8;
  bitmap[1239]=16'h6cd8;
  bitmap[1240]=16'h6ed8;
  bitmap[1241]=16'h6798;
  bitmap[1242]=16'h6798;
  bitmap[1243]=16'h6798;
  bitmap[1244]=16'h6318;
  // N
  bitmap[1250]=16'h3818;
  bitmap[1251]=16'h3c18;
  bitmap[1252]=16'h3e18;
  bitmap[1253]=16'h3f18;
  bitmap[1254]=16'h3f18;
  bitmap[1255]=16'h3b98;
  bitmap[1256]=16'h39d8;
  bitmap[1257]=16'h38f8;
  bitmap[1258]=16'h38f8;
  bitmap[1259]=16'h3878;
  bitmap[1260]=16'h3838;
  // O
  bitmap[1266]=16'h03e0;
  bitmap[1267]=16'h0ff0;
  bitmap[1268]=16'h0e70;
  bitmap[1269]=16'h1c38;
  bitmap[1270]=16'h1818;
  bitmap[1271]=16'h1818;
  bitmap[1272]=16'h1818;
  bitmap[1273]=16'h1c38;
  bitmap[1274]=16'h0e70;
  bitmap[1275]=16'h0ff0;
  bitmap[1276]=16'h03c0;
  // P
  bitmap[1282]=16'h0fe0;
  bitmap[1283]=16'h0ff8;
  bitmap[1284]=16'h0e78;
  bitmap[1285]=16'h0e38;
  bitmap[1286]=16'h0e78;
  bitmap[1287]=16'h0ff0;
  bitmap[1288]=16'h0fe0;
  bitmap[1289]=16'h0e00;
  bitmap[1290]=16'h0e00;
  bitmap[1291]=16'h0e00;
  bitmap[1292]=16'h0e00;
  // Q
  bitmap[1297]=16'h03e0;
  bitmap[1298]=16'h0ff0;
  bitmap[1299]=16'h0e70;
  bitmap[1300]=16'h1c38;
  bitmap[1301]=16'h1c38;
  bitmap[1302]=16'h1818;
  bitmap[1303]=16'h1c38;
  bitmap[1304]=16'h1c38;
  bitmap[1305]=16'h0e70;
  bitmap[1306]=16'h0ff0;
  bitmap[1307]=16'h03f0;
  bitmap[1308]=16'h0038;
  bitmap[1309]=16'h003c;
  // R
  bitmap[1314]=16'h0fe0;
  bitmap[1315]=16'h0ff0;
  bitmap[1316]=16'h0c70;
  bitmap[1317]=16'h0c70;
  bitmap[1318]=16'h0cf0;
  bitmap[1319]=16'h0fe0;
  bitmap[1320]=16'h0fc0;
  bitmap[1321]=16'h0ce0;
  bitmap[1322]=16'h0c70;
  bitmap[1323]=16'h0c70;
  bitmap[1324]=16'h0c38;
  // S
  bitmap[1330]=16'h03e0;
  bitmap[1331]=16'h0fe0;
  bitmap[1332]=16'h0c20;
  bitmap[1333]=16'h0e00;
  bitmap[1334]=16'h0f80;
  bitmap[1335]=16'h07c0;
  bitmap[1336]=16'h01e0;
  bitmap[1337]=16'h0060;
  bitmap[1338]=16'h0860;
  bitmap[1339]=16'h0fe0;
  bitmap[1340]=16'h0f80;
  // T
  bitmap[1346]=16'h1ff0;
  bitmap[1347]=16'h1ff0;
  bitmap[1348]=16'h0380;
  bitmap[1349]=16'h0380;
  bitmap[1350]=16'h0380;
  bitmap[1351]=16'h0380;
  bitmap[1352]=16'h0380;
  bitmap[1353]=16'h0380;
  bitmap[1354]=16'h0380;
  bitmap[1355]=16'h0380;
  bitmap[1356]=16'h0380;
  // U
  bitmap[1362]=16'h1c38;
  bitmap[1363]=16'h1c38;
  bitmap[1364]=16'h1c38;
  bitmap[1365]=16'h1c38;
  bitmap[1366]=16'h1c38;
  bitmap[1367]=16'h1c38;
  bitmap[1368]=16'h1c38;
  bitmap[1369]=16'h1c38;
  bitmap[1370]=16'h1e78;
  bitmap[1371]=16'h0ff0;
  bitmap[1372]=16'h07e0;
  // V
  bitmap[1378]=16'h3838;
  bitmap[1379]=16'h3838;
  bitmap[1380]=16'h1c30;
  bitmap[1381]=16'h1c70;
  bitmap[1382]=16'h0c60;
  bitmap[1383]=16'h0e60;
  bitmap[1384]=16'h0ee0;
  bitmap[1385]=16'h06c0;
  bitmap[1386]=16'h07c0;
  bitmap[1387]=16'h07c0;
  bitmap[1388]=16'h0380;
  // W
  bitmap[1394]=16'hc386;
  bitmap[1395]=16'hc386;
  bitmap[1396]=16'he7ce;
  bitmap[1397]=16'he7cc;
  bitmap[1398]=16'he7cc;
  bitmap[1399]=16'h66cc;
  bitmap[1400]=16'h7e7c;
  bitmap[1401]=16'h7e78;
  bitmap[1402]=16'h7c78;
  bitmap[1403]=16'h3c78;
  bitmap[1404]=16'h3c38;
  // X
  bitmap[1410]=16'h3870;
  bitmap[1411]=16'h1ce0;
  bitmap[1412]=16'h1ce0;
  bitmap[1413]=16'h0fc0;
  bitmap[1414]=16'h0780;
  bitmap[1415]=16'h0780;
  bitmap[1416]=16'h0780;
  bitmap[1417]=16'h0fc0;
  bitmap[1418]=16'h1ce0;
  bitmap[1419]=16'h1ce0;
  bitmap[1420]=16'h3870;
  // Y
  bitmap[1426]=16'h1c38;
  bitmap[1427]=16'h0e30;
  bitmap[1428]=16'h0e70;
  bitmap[1429]=16'h0760;
  bitmap[1430]=16'h07e0;
  bitmap[1431]=16'h03c0;
  bitmap[1432]=16'h03c0;
  bitmap[1433]=16'h0180;
  bitmap[1434]=16'h0180;
  bitmap[1435]=16'h0180;
  bitmap[1436]=16'h0180;
  // Z
  bitmap[1442]=16'h1ff8;
  bitmap[1443]=16'h1ff8;
  bitmap[1444]=16'h0070;
  bitmap[1445]=16'h00e0;
  bitmap[1446]=16'h01c0;
  bitmap[1447]=16'h01c0;
  bitmap[1448]=16'h0380;
  bitmap[1449]=16'h0700;
  bitmap[1450]=16'h0e00;
  bitmap[1451]=16'h1ff8;
  bitmap[1452]=16'h1ff8;
  // 视
  bitmap[2049]=16'h23fc;
  bitmap[2050]=16'h73fc;
  bitmap[2051]=16'h336c;
  bitmap[2052]=16'hfb6c;
  bitmap[2053]=16'hfb6c;
  bitmap[2054]=16'h3b6c;
  bitmap[2055]=16'h73ec;
  bitmap[2056]=16'hffec;
  bitmap[2057]=16'hfffc;
  bitmap[2058]=16'h3ff0;
  bitmap[2059]=16'h31f4;
  bitmap[2060]=16'h33fe;
  bitmap[2061]=16'h373e;
  bitmap[2062]=16'h363c;
  // 觉
  bitmap[2065]=16'h1310;
  bitmap[2066]=16'h1bb8;
  bitmap[2067]=16'h7ffc;
  bitmap[2068]=16'h7ffc;
  bitmap[2069]=16'h7ffc;
  bitmap[2070]=16'h7ff8;
  bitmap[2071]=16'h3838;
  bitmap[2072]=16'h3b38;
  bitmap[2073]=16'h3b38;
  bitmap[2074]=16'h3bf8;
  bitmap[2075]=16'h07c6;
  bitmap[2076]=16'h1fce;
  bitmap[2077]=16'hfcfc;
  bitmap[2078]=16'hf078;
  // 反
  bitmap[2081]=16'h00fc;
  bitmap[2082]=16'h3ffc;
  bitmap[2083]=16'h3fe0;
  bitmap[2084]=16'h3000;
  bitmap[2085]=16'h3ffc;
  bitmap[2086]=16'h3ffc;
  bitmap[2087]=16'h361c;
  bitmap[2088]=16'h3738;
  bitmap[2089]=16'h33f0;
  bitmap[2090]=16'h71e0;
  bitmap[2091]=16'h77f8;
  bitmap[2092]=16'hff7e;
  bitmap[2093]=16'h4c0c;
  // 应
  bitmap[2096]=16'h0180;
  bitmap[2097]=16'h01c0;
  bitmap[2098]=16'h7ffe;
  bitmap[2099]=16'h7ffe;
  bitmap[2100]=16'h7180;
  bitmap[2101]=16'h71cc;
  bitmap[2102]=16'h7ccc;
  bitmap[2103]=16'h7cdc;
  bitmap[2104]=16'h6ed8;
  bitmap[2105]=16'h66f8;
  bitmap[2106]=16'h6638;
  bitmap[2107]=16'h6030;
  bitmap[2108]=16'hfffe;
  bitmap[2109]=16'h5ffe;
  // 速
  bitmap[2113]=16'h60c0;
  bitmap[2114]=16'h6ffc;
  bitmap[2115]=16'h7ffc;
  bitmap[2116]=16'h27fc;
  bitmap[2117]=16'h07fc;
  bitmap[2118]=16'hf6cc;
  bitmap[2119]=16'hf7fc;
  bitmap[2120]=16'h77fc;
  bitmap[2121]=16'h73c0;
  bitmap[2122]=16'h77dc;
  bitmap[2123]=16'h74c4;
  bitmap[2124]=16'h7800;
  bitmap[2125]=16'hdffe;
  bitmap[2126]=16'h4ffc;
  // 度
  bitmap[2129]=16'h0180;
  bitmap[2130]=16'h7ffe;
  bitmap[2131]=16'h7ffe;
  bitmap[2132]=16'h6638;
  bitmap[2133]=16'h7ffe;
  bitmap[2134]=16'h7ffc;
  bitmap[2135]=16'h67f8;
  bitmap[2136]=16'h67f0;
  bitmap[2137]=16'h7ff8;
  bitmap[2138]=16'h6ff8;
  bitmap[2139]=16'h6770;
  bitmap[2140]=16'he3f0;
  bitmap[2141]=16'hff7e;
  bitmap[2142]=16'h580c;
  // 第
  bitmap[2145]=16'h3060;
  bitmap[2146]=16'h3ffe;
  bitmap[2147]=16'h7ffc;
  bitmap[2148]=16'hcc98;
  bitmap[2149]=16'h7ffc;
  bitmap[2150]=16'h3ffc;
  bitmap[2151]=16'h3ffc;
  bitmap[2152]=16'h7ffc;
  bitmap[2153]=16'h7ffe;
  bitmap[2154]=16'h7ffc;
  bitmap[2155]=16'h1f8c;
  bitmap[2156]=16'hfb8c;
  bitmap[2157]=16'h63fc;
  bitmap[2158]=16'h0038;
  // 轮
  bitmap[2161]=16'h3070;
  bitmap[2162]=16'h30f0;
  bitmap[2163]=16'hfef8;
  bitmap[2164]=16'hff9c;
  bitmap[2165]=16'h630e;
  bitmap[2166]=16'h7f84;
  bitmap[2167]=16'hfb98;
  bitmap[2168]=16'hffb8;
  bitmap[2169]=16'hfdf0;
  bitmap[2170]=16'h19ec;
  bitmap[2171]=16'hff8c;
  bitmap[2172]=16'hffcc;
  bitmap[2173]=16'h19fc;
  bitmap[2174]=16'h18f8;
  // 已
  bitmap[2177]=16'h7ff8;
  bitmap[2178]=16'h7ff8;
  bitmap[2179]=16'h0018;
  bitmap[2180]=16'h0018;
  bitmap[2181]=16'h7018;
  bitmap[2182]=16'h7ff8;
  bitmap[2183]=16'h7ff8;
  bitmap[2184]=16'h7000;
  bitmap[2185]=16'h700c;
  bitmap[2186]=16'h700e;
  bitmap[2187]=16'h700e;
  bitmap[2188]=16'h300c;
  bitmap[2189]=16'h3ffc;
  bitmap[2190]=16'h1ff8;
  // 完
  bitmap[2193]=16'h0380;
  bitmap[2194]=16'h0380;
  bitmap[2195]=16'h7ffc;
  bitmap[2196]=16'h7ffc;
  bitmap[2197]=16'h600c;
  bitmap[2198]=16'h3ff8;
  bitmap[2199]=16'h3ff8;
  bitmap[2201]=16'h7ffe;
  bitmap[2202]=16'h7ffc;
  bitmap[2203]=16'h0cc4;
  bitmap[2204]=16'h3cce;
  bitmap[2205]=16'h78fc;
  bitmap[2206]=16'h607c;
  // 成
  bitmap[2208]=16'h00c8;
  bitmap[2209]=16'h00cc;
  bitmap[2210]=16'h7ffe;
  bitmap[2211]=16'h7ffe;
  bitmap[2212]=16'h7fec;
  bitmap[2213]=16'h7ffc;
  bitmap[2214]=16'h6778;
  bitmap[2215]=16'h6778;
  bitmap[2216]=16'h6674;
  bitmap[2217]=16'h7e76;
  bitmap[2218]=16'h6ef6;
  bitmap[2219]=16'he3fe;
  bitmap[2220]=16'h413c;
  bitmap[2221]=16'h001c;
  // 五
  bitmap[2225]=16'h7ffc;
  bitmap[2226]=16'h7ffc;
  bitmap[2227]=16'h0600;
  bitmap[2228]=16'h0600;
  bitmap[2229]=16'h0e00;
  bitmap[2230]=16'h7ff8;
  bitmap[2231]=16'h7ff8;
  bitmap[2232]=16'h0c38;
  bitmap[2233]=16'h0c38;
  bitmap[2234]=16'h0c38;
  bitmap[2235]=16'h1c38;
  bitmap[2236]=16'h1c38;
  bitmap[2237]=16'hfffe;
  bitmap[2238]=16'hfffe;
  // 测
  bitmap[2241]=16'h400c;
  bitmap[2242]=16'h6fcc;
  bitmap[2243]=16'h7fcc;
  bitmap[2244]=16'h2cfc;
  bitmap[2245]=16'h4ffc;
  bitmap[2246]=16'h6ffc;
  bitmap[2247]=16'h2ffc;
  bitmap[2248]=16'h0ffc;
  bitmap[2249]=16'h2efc;
  bitmap[2250]=16'h773c;
  bitmap[2251]=16'h678c;
  bitmap[2252]=16'h7dfc;
  bitmap[2253]=16'h68dc;
  // 试
  bitmap[2257]=16'h6078;
  bitmap[2258]=16'h707c;
  bitmap[2259]=16'h7074;
  bitmap[2260]=16'h2ffe;
  bitmap[2261]=16'hfffe;
  bitmap[2262]=16'hf030;
  bitmap[2263]=16'h7ff0;
  bitmap[2264]=16'h7ff0;
  bitmap[2265]=16'h7330;
  bitmap[2266]=16'h7336;
  bitmap[2267]=16'h7bfe;
  bitmap[2268]=16'h7ffe;
  bitmap[2269]=16'h2f9c;
  // 平
  bitmap[2273]=16'h7ffc;
  bitmap[2274]=16'h7ffc;
  bitmap[2275]=16'h0380;
  bitmap[2276]=16'h2388;
  bitmap[2277]=16'h3b9c;
  bitmap[2278]=16'h1bb8;
  bitmap[2279]=16'h1ba0;
  bitmap[2280]=16'h0380;
  bitmap[2281]=16'hfffe;
  bitmap[2282]=16'hfffe;
  bitmap[2283]=16'h0380;
  bitmap[2284]=16'h0380;
  bitmap[2285]=16'h0380;
  // 均
  bitmap[2288]=16'h3180;
  bitmap[2289]=16'h3180;
  bitmap[2290]=16'h33fc;
  bitmap[2291]=16'h33fc;
  bitmap[2292]=16'hff0c;
  bitmap[2293]=16'hfe0c;
  bitmap[2294]=16'h30cc;
  bitmap[2295]=16'h30cc;
  bitmap[2296]=16'h383c;
  bitmap[2297]=16'h79fc;
  bitmap[2298]=16'hf3ec;
  bitmap[2299]=16'hc30c;
  bitmap[2300]=16'h00fc;
  bitmap[2301]=16'h0078;
  // 用
  bitmap[2304]=16'h7ffc;
  bitmap[2305]=16'h7ffc;
  bitmap[2306]=16'h718c;
  bitmap[2307]=16'h718c;
  bitmap[2308]=16'h7ffc;
  bitmap[2309]=16'h7ffc;
  bitmap[2310]=16'h718c;
  bitmap[2311]=16'h718c;
  bitmap[2312]=16'h7ffc;
  bitmap[2313]=16'h7ffc;
  bitmap[2314]=16'h718c;
  bitmap[2315]=16'h618c;
  bitmap[2316]=16'he1fc;
  bitmap[2317]=16'h61b8;
  // 时
  bitmap[2320]=16'h001c;
  bitmap[2321]=16'h7e1c;
  bitmap[2322]=16'h7e1c;
  bitmap[2323]=16'h67fe;
  bitmap[2324]=16'h67fe;
  bitmap[2325]=16'h661c;
  bitmap[2326]=16'h7f9c;
  bitmap[2327]=16'h7fdc;
  bitmap[2328]=16'h66dc;
  bitmap[2329]=16'h66fc;
  bitmap[2330]=16'h665c;
  bitmap[2331]=16'h661c;
  bitmap[2332]=16'h7e1c;
  bitmap[2333]=16'h7efc;
  bitmap[2334]=16'h66f8;
  // 最
  bitmap[2337]=16'h3ff8;
  bitmap[2338]=16'h3018;
  bitmap[2339]=16'h3ff8;
  bitmap[2340]=16'h3018;
  bitmap[2341]=16'hfffe;
  bitmap[2342]=16'h7ffc;
  bitmap[2343]=16'h7ffc;
  bitmap[2344]=16'h67fc;
  bitmap[2345]=16'h7fcc;
  bitmap[2346]=16'h6778;
  bitmap[2347]=16'h6778;
  bitmap[2348]=16'hff78;
  bitmap[2349]=16'h7fce;
  bitmap[2350]=16'h0004;
  // 快
  bitmap[2353]=16'h30c0;
  bitmap[2354]=16'h30c0;
  bitmap[2355]=16'h37fc;
  bitmap[2356]=16'hfffc;
  bitmap[2357]=16'hfccc;
  bitmap[2358]=16'hfccc;
  bitmap[2359]=16'h3ffe;
  bitmap[2360]=16'h37fe;
  bitmap[2361]=16'h31e0;
  bitmap[2362]=16'h33f0;
  bitmap[2363]=16'h3738;
  bitmap[2364]=16'h3e1c;
  bitmap[2365]=16'h340c;
  // 暂
  bitmap[2369]=16'h301c;
  bitmap[2370]=16'hfefc;
  bitmap[2371]=16'hfec0;
  bitmap[2372]=16'h7efe;
  bitmap[2373]=16'h7efc;
  bitmap[2374]=16'hffd8;
  bitmap[2375]=16'h7c98;
  bitmap[2376]=16'h3ff8;
  bitmap[2377]=16'h3ff8;
  bitmap[2378]=16'h3ff8;
  bitmap[2379]=16'h3ff8;
  bitmap[2380]=16'h3ff8;
  bitmap[2381]=16'h3ff8;
  // 无
  bitmap[2385]=16'h7ffc;
  bitmap[2386]=16'h7ffc;
  bitmap[2387]=16'h0300;
  bitmap[2388]=16'h0300;
  bitmap[2389]=16'hfffe;
  bitmap[2390]=16'hfffe;
  bitmap[2391]=16'h0700;
  bitmap[2392]=16'h07c0;
  bitmap[2393]=16'h0fc0;
  bitmap[2394]=16'h0fc4;
  bitmap[2395]=16'h1dce;
  bitmap[2396]=16'h79ce;
  bitmap[2397]=16'hf0fc;
  bitmap[2398]=16'h60f8;
  // 有
  bitmap[2401]=16'h0600;
  bitmap[2402]=16'h0600;
  bitmap[2403]=16'hfffe;
  bitmap[2404]=16'hfffe;
  bitmap[2405]=16'h1ff8;
  bitmap[2406]=16'h3ff8;
  bitmap[2407]=16'h7818;
  bitmap[2408]=16'hfff8;
  bitmap[2409]=16'hdff8;
  bitmap[2410]=16'h1ff8;
  bitmap[2411]=16'h1ff8;
  bitmap[2412]=16'h1818;
  bitmap[2413]=16'h18f8;
  bitmap[2414]=16'h18f8;
  // 效
  bitmap[2417]=16'h1860;
  bitmap[2418]=16'h1860;
  bitmap[2419]=16'hfffe;
  bitmap[2420]=16'hfffe;
  bitmap[2421]=16'h77cc;
  bitmap[2422]=16'h67cc;
  bitmap[2423]=16'he3fc;
  bitmap[2424]=16'h4678;
  bitmap[2425]=16'h3c78;
  bitmap[2426]=16'h3c78;
  bitmap[2427]=16'h3efc;
  bitmap[2428]=16'hffde;
  bitmap[2429]=16'h6184;
  // 绩
  bitmap[2433]=16'h3060;
  bitmap[2434]=16'h37fc;
  bitmap[2435]=16'h6860;
  bitmap[2436]=16'h7ffc;
  bitmap[2437]=16'hf860;
  bitmap[2438]=16'hfffe;
  bitmap[2439]=16'h3000;
  bitmap[2440]=16'h63fc;
  bitmap[2441]=16'hff6c;
  bitmap[2442]=16'h7b6c;
  bitmap[2443]=16'h3fec;
  bitmap[2444]=16'hfbfc;
  bitmap[2445]=16'h4f9e;
  bitmap[2446]=16'h0704;
  // 仅
  bitmap[2449]=16'h1800;
  bitmap[2450]=16'h3ffc;
  bitmap[2451]=16'h37fc;
  bitmap[2452]=16'h731c;
  bitmap[2453]=16'h731c;
  bitmap[2454]=16'hf318;
  bitmap[2455]=16'hf3b8;
  bitmap[2456]=16'h71f0;
  bitmap[2457]=16'h30f0;
  bitmap[2458]=16'h31f0;
  bitmap[2459]=16'h33f8;
  bitmap[2460]=16'h3fbe;
  bitmap[2461]=16'h360c;
  // 统
  bitmap[2464]=16'h30c0;
  bitmap[2465]=16'h30e0;
  bitmap[2466]=16'h37fe;
  bitmap[2467]=16'h67fc;
  bitmap[2468]=16'h6980;
  bitmap[2469]=16'hff98;
  bitmap[2470]=16'hfb1c;
  bitmap[2471]=16'h37fc;
  bitmap[2472]=16'h7ffc;
  bitmap[2473]=16'h79b0;
  bitmap[2474]=16'h63b0;
  bitmap[2475]=16'h3f34;
  bitmap[2476]=16'hff36;
  bitmap[2477]=16'hc63e;
  bitmap[2478]=16'h003c;
  // 计
  bitmap[2480]=16'h2060;
  bitmap[2481]=16'h7060;
  bitmap[2482]=16'h3060;
  bitmap[2483]=16'h0060;
  bitmap[2484]=16'hf7fe;
  bitmap[2485]=16'hf7fe;
  bitmap[2486]=16'h3060;
  bitmap[2487]=16'h3060;
  bitmap[2488]=16'h3060;
  bitmap[2489]=16'h3460;
  bitmap[2490]=16'h3c60;
  bitmap[2491]=16'h3c60;
  bitmap[2492]=16'h7860;
  bitmap[2493]=16'h2060;
  // 次
  bitmap[2497]=16'h0380;
  bitmap[2498]=16'h6300;
  bitmap[2499]=16'h67fe;
  bitmap[2500]=16'h77fe;
  bitmap[2501]=16'h2ecc;
  bitmap[2502]=16'h04cc;
  bitmap[2503]=16'h30c0;
  bitmap[2504]=16'h31e0;
  bitmap[2505]=16'h71f0;
  bitmap[2506]=16'he3b0;
  bitmap[2507]=16'h671c;
  bitmap[2508]=16'h0e1e;
  bitmap[2509]=16'h0c04;
  // 开
  bitmap[2513]=16'h7ffc;
  bitmap[2514]=16'h7ffc;
  bitmap[2515]=16'h0c30;
  bitmap[2516]=16'h0c30;
  bitmap[2517]=16'h0c30;
  bitmap[2518]=16'h0c30;
  bitmap[2519]=16'hfffe;
  bitmap[2520]=16'hfffe;
  bitmap[2521]=16'h1c30;
  bitmap[2522]=16'h1c30;
  bitmap[2523]=16'h1830;
  bitmap[2524]=16'h3830;
  bitmap[2525]=16'h7030;
  bitmap[2526]=16'h6030;
  // 始
  bitmap[2529]=16'h3060;
  bitmap[2530]=16'h30e0;
  bitmap[2531]=16'hfcd8;
  bitmap[2532]=16'hfdd8;
  bitmap[2533]=16'h6f8c;
  bitmap[2534]=16'h6ffe;
  bitmap[2535]=16'h6ffe;
  bitmap[2536]=16'h6dfc;
  bitmap[2537]=16'h7dfc;
  bitmap[2538]=16'h398c;
  bitmap[2539]=16'h3f8c;
  bitmap[2540]=16'h7ffc;
  bitmap[2541]=16'he5fc;
  bitmap[2542]=16'h418c;
  // 等
  bitmap[2545]=16'h3060;
  bitmap[2546]=16'h7ffe;
  bitmap[2547]=16'hfffc;
  bitmap[2548]=16'h4b98;
  bitmap[2549]=16'h7ffc;
  bitmap[2550]=16'h7ffc;
  bitmap[2551]=16'hfffe;
  bitmap[2552]=16'hfffe;
  bitmap[2553]=16'h7ffc;
  bitmap[2554]=16'h7ffc;
  bitmap[2555]=16'h1c70;
  bitmap[2556]=16'h0870;
  bitmap[2557]=16'h01f0;
  bitmap[2558]=16'h01e0;
  // 待
  bitmap[2561]=16'h1060;
  bitmap[2562]=16'h3860;
  bitmap[2563]=16'h77fc;
  bitmap[2564]=16'h67fc;
  bitmap[2565]=16'h5060;
  bitmap[2566]=16'h3ffe;
  bitmap[2567]=16'h7ffe;
  bitmap[2568]=16'hf018;
  bitmap[2569]=16'hf7fe;
  bitmap[2570]=16'h77fe;
  bitmap[2571]=16'h3398;
  bitmap[2572]=16'h3118;
  bitmap[2573]=16'h30f8;
  bitmap[2574]=16'h30f0;
  // 变
  bitmap[2576]=16'h0380;
  bitmap[2577]=16'hfffe;
  bitmap[2578]=16'h7ffc;
  bitmap[2579]=16'h1ef0;
  bitmap[2580]=16'h3ef8;
  bitmap[2581]=16'he6ce;
  bitmap[2582]=16'h46c4;
  bitmap[2583]=16'h3ff8;
  bitmap[2584]=16'h3ff0;
  bitmap[2585]=16'h0c70;
  bitmap[2586]=16'h07e0;
  bitmap[2587]=16'h0ff0;
  bitmap[2588]=16'hfefe;
  bitmap[2589]=16'h703c;
  // 绿
  bitmap[2593]=16'h3000;
  bitmap[2594]=16'h33fc;
  bitmap[2595]=16'h63f8;
  bitmap[2596]=16'h63f8;
  bitmap[2597]=16'hdbf8;
  bitmap[2598]=16'hfffe;
  bitmap[2599]=16'hfffe;
  bitmap[2600]=16'h737c;
  bitmap[2601]=16'h78fc;
  bitmap[2602]=16'h7bf8;
  bitmap[2603]=16'hf77e;
  bitmap[2604]=16'hfe64;
  bitmap[2605]=16'h01e0;
  bitmap[2606]=16'h01c0;
  // 本
  bitmap[2609]=16'h0380;
  bitmap[2610]=16'h0380;
  bitmap[2611]=16'h0380;
  bitmap[2612]=16'h7ffc;
  bitmap[2613]=16'h7ffc;
  bitmap[2614]=16'h07c0;
  bitmap[2615]=16'h07c0;
  bitmap[2616]=16'h0fe0;
  bitmap[2617]=16'h1bb0;
  bitmap[2618]=16'h73bc;
  bitmap[2619]=16'hfffe;
  bitmap[2620]=16'h5fe4;
  bitmap[2621]=16'h0380;
  // 超
  bitmap[2625]=16'h19fc;
  bitmap[2626]=16'h19fc;
  bitmap[2627]=16'h7ecc;
  bitmap[2628]=16'h7ecc;
  bitmap[2629]=16'h19fc;
  bitmap[2630]=16'hffb8;
  bitmap[2631]=16'hfffc;
  bitmap[2632]=16'h79fc;
  bitmap[2633]=16'h7f8c;
  bitmap[2634]=16'h7f8c;
  bitmap[2635]=16'hf9fc;
  bitmap[2636]=16'hfffe;
  bitmap[2637]=16'h5ffc;
  // 抢
  bitmap[2641]=16'h30e0;
  bitmap[2642]=16'h31f0;
  bitmap[2643]=16'hfbb8;
  bitmap[2644]=16'hff1e;
  bitmap[2645]=16'h3ffc;
  bitmap[2646]=16'h3ff8;
  bitmap[2647]=16'h7b18;
  bitmap[2648]=16'hf318;
  bitmap[2649]=16'hb3f8;
  bitmap[2650]=16'h3376;
  bitmap[2651]=16'h3306;
  bitmap[2652]=16'h330e;
  bitmap[2653]=16'hf3fc;
  bitmap[2654]=16'h61f8;
  // 跑
  bitmap[2657]=16'h7dc0;
  bitmap[2658]=16'h7d80;
  bitmap[2659]=16'h6ffc;
  bitmap[2660]=16'h6ffc;
  bitmap[2661]=16'h7fec;
  bitmap[2662]=16'h7fec;
  bitmap[2663]=16'h1b6c;
  bitmap[2664]=16'h5b6c;
  bitmap[2665]=16'h5ffc;
  bitmap[2666]=16'h5ffc;
  bitmap[2667]=16'h5b06;
  bitmap[2668]=16'h7f8e;
  bitmap[2669]=16'hfffc;
  bitmap[2670]=16'hf9f8;
  // 重
  bitmap[2673]=16'h7ffc;
  bitmap[2674]=16'h0380;
  bitmap[2675]=16'hfffe;
  bitmap[2676]=16'h0380;
  bitmap[2677]=16'h3ff8;
  bitmap[2678]=16'h3398;
  bitmap[2679]=16'h3ff8;
  bitmap[2680]=16'h3398;
  bitmap[2681]=16'h3ff8;
  bitmap[2682]=16'h0380;
  bitmap[2683]=16'h7ffc;
  bitmap[2684]=16'h0380;
  bitmap[2685]=16'hfffe;
  // 立
  bitmap[2689]=16'h0300;
  bitmap[2690]=16'h0380;
  bitmap[2691]=16'h0380;
  bitmap[2692]=16'h7ffc;
  bitmap[2693]=16'h7ffc;
  bitmap[2695]=16'h3018;
  bitmap[2696]=16'h3838;
  bitmap[2697]=16'h1c30;
  bitmap[2698]=16'h0c70;
  bitmap[2699]=16'h0ce0;
  bitmap[2700]=16'h00c0;
  bitmap[2701]=16'hfffe;
  bitmap[2702]=16'hfffe;
  // 即
  bitmap[2705]=16'h7ffc;
  bitmap[2706]=16'h7ffc;
  bitmap[2707]=16'h67cc;
  bitmap[2708]=16'h7fcc;
  bitmap[2709]=16'h7fcc;
  bitmap[2710]=16'h67cc;
  bitmap[2711]=16'h7fcc;
  bitmap[2712]=16'h7fcc;
  bitmap[2713]=16'h6ccc;
  bitmap[2714]=16'h66cc;
  bitmap[2715]=16'h7ffc;
  bitmap[2716]=16'h7ff8;
  bitmap[2717]=16'h60c0;
  // 按
  bitmap[2721]=16'h30e0;
  bitmap[2722]=16'h30e0;
  bitmap[2723]=16'h37fe;
  bitmap[2724]=16'hfffe;
  bitmap[2725]=16'hffce;
  bitmap[2726]=16'h37c0;
  bitmap[2727]=16'h7ffe;
  bitmap[2728]=16'hfffe;
  bitmap[2729]=16'hf318;
  bitmap[2730]=16'h33f8;
  bitmap[2731]=16'h31f0;
  bitmap[2732]=16'hf7fc;
  bitmap[2733]=16'he78c;
  // 不
  bitmap[2737]=16'h7ffc;
  bitmap[2738]=16'h7ffc;
  bitmap[2739]=16'h0380;
  bitmap[2740]=16'h0380;
  bitmap[2741]=16'h0700;
  bitmap[2742]=16'h0fa0;
  bitmap[2743]=16'h1ff0;
  bitmap[2744]=16'h3bfc;
  bitmap[2745]=16'h7b9e;
  bitmap[2746]=16'hf38c;
  bitmap[2747]=16'h4380;
  bitmap[2748]=16'h0380;
  bitmap[2749]=16'h0380;
  // 要
  bitmap[2753]=16'hfffe;
  bitmap[2754]=16'h7ffc;
  bitmap[2755]=16'h7ffc;
  bitmap[2756]=16'h7ffc;
  bitmap[2757]=16'h66cc;
  bitmap[2758]=16'h7ffc;
  bitmap[2759]=16'h7ffc;
  bitmap[2760]=16'hfffe;
  bitmap[2761]=16'hfffe;
  bitmap[2762]=16'h1c60;
  bitmap[2763]=16'h1fe0;
  bitmap[2764]=16'h1ff0;
  bitmap[2765]=16'h7e3c;
  bitmap[2766]=16'h700c;
  // 提
  bitmap[2769]=16'h33fc;
  bitmap[2770]=16'h33fc;
  bitmap[2771]=16'hfbfc;
  bitmap[2772]=16'hfb0c;
  bitmap[2773]=16'h33fc;
  bitmap[2774]=16'h33fc;
  bitmap[2775]=16'h7ffe;
  bitmap[2776]=16'hfffe;
  bitmap[2777]=16'hf060;
  bitmap[2778]=16'h337c;
  bitmap[2779]=16'h337c;
  bitmap[2780]=16'h37e0;
  bitmap[2781]=16'hfffe;
  bitmap[2782]=16'he47c;
  // 前
  bitmap[2785]=16'h1830;
  bitmap[2786]=16'h1c70;
  bitmap[2787]=16'hfffe;
  bitmap[2788]=16'hfffe;
  bitmap[2789]=16'h7f0c;
  bitmap[2790]=16'h7f6c;
  bitmap[2791]=16'h7f6c;
  bitmap[2792]=16'h7f6c;
  bitmap[2793]=16'h7f6c;
  bitmap[2794]=16'h7f6c;
  bitmap[2795]=16'h636c;
  bitmap[2796]=16'h630c;
  bitmap[2797]=16'h6f7c;
  bitmap[2798]=16'h6e78;
  // 键
  bitmap[2801]=16'h6030;
  bitmap[2802]=16'h6ffc;
  bitmap[2803]=16'h7f7c;
  bitmap[2804]=16'hf7fe;
  bitmap[2805]=16'hfe7c;
  bitmap[2806]=16'h7ffc;
  bitmap[2807]=16'h6770;
  bitmap[2808]=16'hfbfc;
  bitmap[2809]=16'hff7c;
  bitmap[2810]=16'h6ffe;
  bitmap[2811]=16'h66fc;
  bitmap[2812]=16'h7f80;
  bitmap[2813]=16'h7dfe;
  bitmap[2814]=16'h687c;
  // 结
  bitmap[2817]=16'h3060;
  bitmap[2818]=16'h3060;
  bitmap[2819]=16'h77fe;
  bitmap[2820]=16'heffe;
  bitmap[2821]=16'hfc60;
  bitmap[2822]=16'h3bfc;
  bitmap[2823]=16'h73fc;
  bitmap[2824]=16'hfbfc;
  bitmap[2825]=16'h73fc;
  bitmap[2826]=16'h030c;
  bitmap[2827]=16'h3f0c;
  bitmap[2828]=16'hfffc;
  bitmap[2829]=16'he3fc;
  bitmap[2830]=16'h030c;
  // 束
  bitmap[2833]=16'h0380;
  bitmap[2834]=16'h0380;
  bitmap[2835]=16'hfffe;
  bitmap[2836]=16'hfffe;
  bitmap[2837]=16'h7ffc;
  bitmap[2838]=16'h7ffc;
  bitmap[2839]=16'h7ffc;
  bitmap[2840]=16'h3ff8;
  bitmap[2841]=16'h0fe0;
  bitmap[2842]=16'h1ff0;
  bitmap[2843]=16'h3bb8;
  bitmap[2844]=16'hf39e;
  bitmap[2845]=16'h4384;
  // 请
  bitmap[2848]=16'h60c0;
  bitmap[2849]=16'h6ffe;
  bitmap[2850]=16'h70e0;
  bitmap[2851]=16'h27fc;
  bitmap[2852]=16'h00e0;
  bitmap[2853]=16'hfffe;
  bitmap[2854]=16'he000;
  bitmap[2855]=16'h67fc;
  bitmap[2856]=16'h67fc;
  bitmap[2857]=16'h67fc;
  bitmap[2858]=16'h661c;
  bitmap[2859]=16'h7ffc;
  bitmap[2860]=16'h761c;
  bitmap[2861]=16'h767c;
  bitmap[2862]=16'h6670;
  // 松
  bitmap[2865]=16'h30b0;
  bitmap[2866]=16'h31f8;
  bitmap[2867]=16'hfd98;
  bitmap[2868]=16'hff9c;
  bitmap[2869]=16'h330c;
  bitmap[2870]=16'h7f6e;
  bitmap[2871]=16'h7ee4;
  bitmap[2872]=16'hf8c0;
  bitmap[2873]=16'hf1d8;
  bitmap[2874]=16'h3198;
  bitmap[2875]=16'h339c;
  bitmap[2876]=16'h33fc;
  bitmap[2877]=16'h33fc;
  bitmap[2878]=16'h3004;
  // 复
  bitmap[2881]=16'h3800;
  bitmap[2882]=16'h3ffe;
  bitmap[2883]=16'h7ffc;
  bitmap[2884]=16'hfffc;
  bitmap[2885]=16'hf01c;
  bitmap[2886]=16'h3ffc;
  bitmap[2887]=16'h301c;
  bitmap[2888]=16'h3ffc;
  bitmap[2889]=16'h1c00;
  bitmap[2890]=16'h3ffc;
  bitmap[2891]=16'h7e78;
  bitmap[2892]=16'h47e0;
  bitmap[2893]=16'h7ffe;
  bitmap[2894]=16'h701c;
  // 位
  bitmap[2897]=16'h18c0;
  bitmap[2898]=16'h18e0;
  bitmap[2899]=16'h30e0;
  bitmap[2900]=16'h37fc;
  bitmap[2901]=16'h77fc;
  bitmap[2902]=16'h701c;
  bitmap[2903]=16'h731c;
  bitmap[2904]=16'hf318;
  bitmap[2905]=16'hf318;
  bitmap[2906]=16'h33b8;
  bitmap[2907]=16'h31b0;
  bitmap[2908]=16'h3030;
  bitmap[2909]=16'h3ffe;
  bitmap[2910]=16'h3ffe;
 end
 always @(posedge clk)line<=bitmap[addr];
endmodule

