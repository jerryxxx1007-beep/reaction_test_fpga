// 640x480 Stroop display. Native 32px labels and one 8x stimulus.
module vga_stroop (
    input  wire        clk50,
    input  wire        rst_n,
    // ---- test data ----
    input  wire [2:0]  page,          // 0 idle, 1 stimulus, 2 result, 3 report
    input  wire [1:0]  word_color,    // 0 red 1 blue 2 green 3 yellow
    input  wire [1:0]  ink_color,     // ink colour of the word
    input  wire        reveal_word,   // enable stimulus or feedback word
    input  wire [1:0]  judge,         // 1 right, 2 wrong, 3 timeout
    input  wire [7:0]  trial_no,      // 1..NUM_TRIALS
    input  wire [15:0] rt_ms,
    input  wire [15:0] avg_cong,
    input  wire [15:0] avg_incong,
    input  wire [15:0] avg_all,
    input  wire [15:0] interference,  // magnitude of 不一致 - 一致
    output wire frame_tick,
    input wire negative,
    input wire [7:0] score,
    input wire [15:0] elapsed,
    output wire [7:0] vga_r,vga_g,vga_b,
    output wire vga_clk,vga_hs,vga_vs,vga_blank_n,vga_sync_n
);
    wire [9:0] x,y;
    wire active;
    assign vga_sync_n=1;
    vga_timing u_timing(.clk50(clk50),.rst_n(rst_n),.x(x),.y(y),.active(active),
        .vga_clk(vga_clk),.hsync(vga_hs),.vsync(vga_vs),.blank_n(vga_blank_n));
    assign frame_tick=x==796 && y==524 && vga_clk;

    localparam [23:0] cyan=24'h42eeff, white=24'he8f5ff, muted=24'h8fadd3,
        gold=24'hffda39, mint=24'h38f591, coral=24'hff516a;
    function [23:0] color;
        input [1:0] k;
        case(k)
            0: color=24'hff384d;
            1: color=24'h388aff;
            2: color=24'h20f586;
            3: color=gold;
        endcase
    endfunction
    wire [19:0] qt,sc,rt,ac,ai,av,ef;
    bin_to_bcd q(.bin({8'd0,trial_no}),.bcd(qt));
    bin_to_bcd s(.bin({8'd0,score}),.bcd(sc));
    bin_to_bcd t(.bin(rt_ms),.bcd(rt));
    bin_to_bcd c(.bin(avg_cong),.bcd(ac));
    bin_to_bcd i(.bin(avg_incong),.bcd(ai));
    bin_to_bcd a(.bin(avg_all),.bcd(av));
    bin_to_bcd e(.bin(interference),.bcd(ef));
    reg [15:0] value,ca,ia,aa,fx;
    reg [7:0] question,points;
    reg [9:0] remaining;
    always @(posedge clk50) begin
        value<=rt[15:0]; ca<=ac[15:0];ia<=ai[15:0];aa<=av[15:0];fx<=ef[15:0];
        question<=qt[7:0];points<=sc[7:0];
        if(frame_tick) remaining<=page!=1 ? 10'd500 : elapsed>=8000 ? 10'd0 : 10'd500-elapsed[13:4];
    end
    wire [23:0] accent=judge==1 ? mint : judge==2 ? coral : gold;
    wire [5:0] col=x[9:4];
    wire [4:0] row=y[8:4];
    wire [1:0] card=x<176 ? 3 : x<320 ? 2 : x<464 ? 1 : 0;
    wire [9:0] local_x=x-(card==3 ? 32 : card==2 ? 176 : card==1 ? 320 : 464);
    wire [15:0] digits=page==2 ? value : row==11 ? ca : row==14 ? ia : row==17 ? fx : aa;
    reg [7:0] ch;
    reg [23:0] fg,bg;
    always @* begin
        bg=(x[4:0]==0 || y[4:0]==0) ? 24'h0b1c39 : 24'h07132c;
        if(x>=24 && x<616 && y>=80 && y<384) begin
            bg=24'h0c2141;
            if(x==24 || x==615 || y==80 || y==383) bg=24'h205687;
            if((x<54 || x>=586) && (y<83 || y>=381) ||
               (x<27 || x>=613) && (y<109 || y>=355)) bg=page==2 ? accent : cyan;
        end
        if(y>=56 && y<61 && x>=40 && x<600)
            bg=(page==3 || (page!=0 && x<40+trial_no*28)) ? cyan : 24'h1a385c;
        if(page==1 && y>=356 && y<364 && x>=70 && x<570)
            bg=x<70+remaining ? (remaining<125 ? coral : cyan) : 24'h233f61;
        if(page!=3 && y>=402 && y<462 && local_x>=4 && local_x<140) begin
            bg=(page==2 && card==ink_color) ? 24'h214264 : 24'h102747;
            if(y>=457 || (page==2 && card==ink_color && (local_x<7 || local_x>=137 || y<405)))
                bg=color(card);
        end
        if(page==3 && x>=100 && x<540 && (row==11 || row==17)) bg=24'h143158;
        if(page==0 && x>=168 && x<472 && y>=281 && y<327) bg=24'h104268;
        ch=0; fg=white;
        if(row==1) begin
            fg=cyan;
            if(col==2)ch=48; if(col==3)ch=50; if(col==5)ch=47; if(col==7)ch=131; if(col==8)ch=132; if(col==9)ch=133; if(col==10)ch=134;
            if(page==0) begin if(col==30)ch=50; if(col==31)ch=48; if(col==33)ch=135; if(col==34)ch=136; if(col==35)ch=137; end
            else begin
                if(col==24)ch=138; if(col==34)ch=47; if(col==35)ch=50; if(col==36)ch=48;
                if(col==26) ch=48+points[7:4];
                if(col==27) ch=48+points[3:0];
                if(col==32) ch=48+question[7:4];
                if(col==33) ch=48+question[3:0];
            end
        end
        if(page==0) begin
            case(row)
                8: begin fg=cyan; if(col==15)ch=139; if(col==16)ch=140; if(col==17)ch=131; if(col==19)ch=47; if(col==21)ch=141; if(col==22)ch=142; if(col==23)ch=143; if(col==24)ch=144; end
                12: begin if(col==10)ch=145; if(col==11)ch=146; if(col==15)ch=147; if(col==18)ch=148; if(col==19)ch=149; if(col==20)ch=131; if(col==21)ch=150; if(col==24)ch=151; if(col==26)ch=75; if(col==27)ch=69; if(col==28)ch=89; if(col==29)ch=49; 
                    if(col==15 || col>=26) fg=color(1);
                end
                14: begin fg=muted; if(col==10)ch=152; if(col==11)ch=135; if(col==12)ch=153; if(col==13)ch=150; if(col==15)ch=56; if(col==17)ch=154; if(col==19)ch=47; if(col==21)ch=155; if(col==23)ch=50; if(col==24)ch=48; if(col==26)ch=135; end
                18: begin fg=cyan; if(col==15)ch=156; if(col==16)ch=157; if(col==18)ch=83; if(col==19)ch=87; if(col==20)ch=49; if(col==22)ch=158; if(col==23)ch=159; end
                21: begin fg=muted; if(col==16)ch=160; if(col==17)ch=161; if(col==18)ch=138; if(col==19)ch=162; if(col==20)ch=163; if(col==21)ch=164; if(col==22)ch=151; if(col==23)ch=165; end
            endcase
        end
        if(page==2 && row==22) begin
            fg=accent;
            case(judge)
                1: begin if(col==9)ch=166; if(col==10)ch=167; end
                2: begin if(col==9)ch=168; if(col==10)ch=169; end
                3: begin if(col==9)ch=170; if(col==10)ch=150; end
            endcase
            if(col==14)ch=162; if(col==15)ch=151; if(col==17)ch=75; if(col==18)ch=69; if(col==19)ch=89;
            if(col==20) ch=48+ink_color;
        end
        if(page!=3 && row==26) begin
            fg=color(card);
            if(col==3)ch=75; if(col==4)ch=69; if(col==5)ch=89; if(col==6)ch=51; if(col==8)ch=171; if(col==12)ch=75; if(col==13)ch=69; if(col==14)ch=89; if(col==15)ch=50; if(col==17)ch=172; if(col==21)ch=75; if(col==22)ch=69; if(col==23)ch=89; if(col==24)ch=49; if(col==26)ch=149; if(col==30)ch=75; if(col==31)ch=69; if(col==32)ch=89; if(col==33)ch=48; if(col==35)ch=147;
        end
        if(page==3) begin
            case(row)
                7: begin fg=cyan; if(col==12)ch=173; if(col==13)ch=174; if(col==14)ch=175; if(col==15)ch=176; if(col==18)ch=177; if(col==19)ch=138; if(col==24)ch=47; if(col==26)ch=50; if(col==27)ch=48; if(col==29)ch=135;
                    if(col==22) ch=48+points[7:4];
                    if(col==23) ch=48+points[3:0];
                end
                11: begin if(col==8)ch=129; if(col==9)ch=130; if(col==10)ch=178; if(col==11)ch=179; end
                14: begin if(col==8)ch=128; if(col==9)ch=129; if(col==10)ch=130; if(col==11)ch=178; if(col==12)ch=179; end
                17: begin fg=gold; if(col==8)ch=133; if(col==9)ch=134; if(col==10)ch=180; if(col==11)ch=181; 
                    if(col==(fx[15:12]!=0 ? 23 : fx[15:8]!=0 ? 24 : fx[15:4]!=0 ? 25 : 26))ch=negative ? 45 : 43;
                end
                20: begin if(col==8)ch=182; if(col==9)ch=178; if(col==10)ch=179; end
                25: begin fg=muted; if(col==7)ch=180; if(col==8)ch=181; if(col==9)ch=183; if(col==10)ch=128; if(col==11)ch=129; if(col==12)ch=130; if(col==13)ch=184; if(col==14)ch=129; if(col==15)ch=130; if(col==17)ch=47; if(col==19)ch=170; if(col==20)ch=150; if(col==21)ch=151; if(col==23)ch=56; if(col==24)ch=48; if(col==25)ch=48; if(col==26)ch=48; if(col==28)ch=185; if(col==29)ch=154; end
                27: begin fg=cyan; if(col==12)ch=186; if(col==13)ch=160; if(col==14)ch=187; if(col==15)ch=156; if(col==16)ch=157; if(col==18)ch=83; if(col==19)ch=87; if(col==20)ch=49; if(col==22)ch=188; if(col==23)ch=173; end
            endcase
        end
        if((page==2 && row==22 && judge!=3) ||
           (page==3 && (row==11 || row==14 || row==17 || row==20))) begin
            if(col==29)ch=185; if(col==30)ch=154;
            case(col)
                24: if(digits[15:12]!=0) ch=48+digits[15:12];
                25: if(digits[15:8]!=0) ch=48+digits[11:8];
                26: if(digits[15:4]!=0) ch=48+digits[7:4];
                27: ch=48+digits[3:0];

            endcase
        end
    end
    wire [15:0] line;
    stroop_font font(clk50,{ch,y[3:0]},line);
    wire [9:0] dx=x-192,dy=y-96;
    wire [31:0] bits;
    cjk_glyph glyph(.c({5'd0,word_color}),.row(dy[7:3]),.bits(bits));
    wire stimulus=reveal_word && x>=192 && x<448 && y>=96 && y<352;
    wire [23:0] rgb=stimulus ? (bits[~dx[7:3]] ? color(ink_color) : bg) :
        line[~x[3:0]] ? fg : bg;
    assign {vga_r,vga_g,vga_b}=active ? rgb : 24'd0;
endmodule


module stroop_font(input wire clk,input wire [11:0] addr, output reg [15:0] line);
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
  // +
  bitmap[692]=16'h0180;
  bitmap[693]=16'h0180;
  bitmap[694]=16'h0180;
  bitmap[695]=16'h0ff0;
  bitmap[696]=16'h0ff0;
  bitmap[697]=16'h0180;
  bitmap[698]=16'h0180;
  bitmap[699]=16'h0180;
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
  // 不
  bitmap[2049]=16'h7ffc;
  bitmap[2050]=16'h7ffc;
  bitmap[2051]=16'h0380;
  bitmap[2052]=16'h0380;
  bitmap[2053]=16'h0700;
  bitmap[2054]=16'h0fa0;
  bitmap[2055]=16'h1ff0;
  bitmap[2056]=16'h3bfc;
  bitmap[2057]=16'h7b9e;
  bitmap[2058]=16'hf38c;
  bitmap[2059]=16'h4380;
  bitmap[2060]=16'h0380;
  bitmap[2061]=16'h0380;
  // 一
  bitmap[2069]=16'hfffe;
  bitmap[2070]=16'h7ffc;
  // 致
  bitmap[2081]=16'hfe60;
  bitmap[2082]=16'hfee0;
  bitmap[2083]=16'h34fe;
  bitmap[2084]=16'h66fe;
  bitmap[2085]=16'h7fcc;
  bitmap[2086]=16'hfecc;
  bitmap[2087]=16'h785c;
  bitmap[2088]=16'hfe78;
  bitmap[2089]=16'hfe78;
  bitmap[2090]=16'h1870;
  bitmap[2091]=16'h18fc;
  bitmap[2092]=16'hffce;
  bitmap[2093]=16'hf984;
  // 色
  bitmap[2097]=16'h0e00;
  bitmap[2098]=16'h1ff0;
  bitmap[2099]=16'h3ff0;
  bitmap[2100]=16'h70e0;
  bitmap[2101]=16'hfff8;
  bitmap[2102]=16'h7ff8;
  bitmap[2103]=16'h3398;
  bitmap[2104]=16'h3398;
  bitmap[2105]=16'h3ff8;
  bitmap[2106]=16'h3ffc;
  bitmap[2107]=16'h3006;
  bitmap[2108]=16'h300c;
  bitmap[2109]=16'h3ffc;
  bitmap[2110]=16'h1ff8;
  // 词
  bitmap[2112]=16'h67fc;
  bitmap[2113]=16'h77fc;
  bitmap[2114]=16'h300c;
  bitmap[2115]=16'h0fec;
  bitmap[2116]=16'hf7ec;
  bitmap[2117]=16'hf7ec;
  bitmap[2118]=16'h77ec;
  bitmap[2119]=16'h766c;
  bitmap[2120]=16'h766c;
  bitmap[2121]=16'h7fec;
  bitmap[2122]=16'h7fec;
  bitmap[2123]=16'h7e0c;
  bitmap[2124]=16'h707c;
  bitmap[2125]=16'h2078;
  // 干
  bitmap[2129]=16'h7ffc;
  bitmap[2130]=16'h7ffc;
  bitmap[2131]=16'h0380;
  bitmap[2132]=16'h0380;
  bitmap[2133]=16'h0380;
  bitmap[2134]=16'h0380;
  bitmap[2135]=16'hfffe;
  bitmap[2136]=16'hfffe;
  bitmap[2137]=16'h0380;
  bitmap[2138]=16'h0380;
  bitmap[2139]=16'h0380;
  bitmap[2140]=16'h0380;
  bitmap[2141]=16'h0380;
  // 扰
  bitmap[2145]=16'h31b0;
  bitmap[2146]=16'h31b8;
  bitmap[2147]=16'hf988;
  bitmap[2148]=16'hfffe;
  bitmap[2149]=16'h37fe;
  bitmap[2150]=16'h31b0;
  bitmap[2151]=16'h39b0;
  bitmap[2152]=16'hf9b0;
  bitmap[2153]=16'hf3b6;
  bitmap[2154]=16'h3336;
  bitmap[2155]=16'h3736;
  bitmap[2156]=16'hf63e;
  bitmap[2157]=16'hf43c;
  // 题
  bitmap[2161]=16'h7ffe;
  bitmap[2162]=16'h7efc;
  bitmap[2163]=16'h7ffc;
  bitmap[2164]=16'h67fc;
  bitmap[2165]=16'h7fbc;
  bitmap[2166]=16'h7dbc;
  bitmap[2167]=16'hffbc;
  bitmap[2168]=16'h7ffc;
  bitmap[2169]=16'h7e70;
  bitmap[2170]=16'h7cfc;
  bitmap[2171]=16'h79ce;
  bitmap[2172]=16'hfd84;
  bitmap[2173]=16'h4ffe;
  bitmap[2174]=16'h03fc;
  // 挑
  bitmap[2177]=16'h31b0;
  bitmap[2178]=16'h31b0;
  bitmap[2179]=16'h37b4;
  bitmap[2180]=16'hffbc;
  bitmap[2181]=16'hffbc;
  bitmap[2182]=16'h33b0;
  bitmap[2183]=16'h3bb8;
  bitmap[2184]=16'h7fbc;
  bitmap[2185]=16'hffbe;
  bitmap[2186]=16'hf7b4;
  bitmap[2187]=16'h31b6;
  bitmap[2188]=16'h3336;
  bitmap[2189]=16'hf73e;
  bitmap[2190]=16'he61c;
  // 战
  bitmap[2192]=16'h38f8;
  bitmap[2193]=16'h38fc;
  bitmap[2194]=16'h3ee8;
  bitmap[2195]=16'h3efe;
  bitmap[2196]=16'h39fe;
  bitmap[2197]=16'h39ec;
  bitmap[2198]=16'h7e6c;
  bitmap[2199]=16'h7e78;
  bitmap[2200]=16'h6678;
  bitmap[2201]=16'h66f0;
  bitmap[2202]=16'h67f4;
  bitmap[2203]=16'h7fb6;
  bitmap[2204]=16'h7e3e;
  bitmap[2205]=16'h663c;
  bitmap[2206]=16'h001c;
  // 对
  bitmap[2208]=16'hfe1c;
  bitmap[2209]=16'hfe1c;
  bitmap[2210]=16'h47fe;
  bitmap[2211]=16'h6ffe;
  bitmap[2212]=16'h7c1c;
  bitmap[2213]=16'h3d9c;
  bitmap[2214]=16'h3d9c;
  bitmap[2215]=16'h1ddc;
  bitmap[2216]=16'h3cfc;
  bitmap[2217]=16'h3e5c;
  bitmap[2218]=16'h761c;
  bitmap[2219]=16'h661c;
  bitmap[2220]=16'hc0f8;
  bitmap[2221]=16'h40f8;
  // 看
  bitmap[2225]=16'h7ffc;
  bitmap[2226]=16'h7ffc;
  bitmap[2227]=16'h7ffc;
  bitmap[2228]=16'h0600;
  bitmap[2229]=16'hfffe;
  bitmap[2230]=16'h1c00;
  bitmap[2231]=16'h3ff8;
  bitmap[2232]=16'h7ff8;
  bitmap[2233]=16'hfff8;
  bitmap[2234]=16'h5818;
  bitmap[2235]=16'h1818;
  bitmap[2236]=16'h1ff8;
  bitmap[2237]=16'h1ff8;
  // 颜
  bitmap[2241]=16'h19fe;
  bitmap[2242]=16'h18fe;
  bitmap[2243]=16'h7ffc;
  bitmap[2244]=16'h7ffc;
  bitmap[2245]=16'h7fcc;
  bitmap[2246]=16'h7ffc;
  bitmap[2247]=16'h7cfc;
  bitmap[2248]=16'h60fc;
  bitmap[2249]=16'h6efc;
  bitmap[2250]=16'h7cfc;
  bitmap[2251]=16'hc678;
  bitmap[2252]=16'hffee;
  bitmap[2253]=16'h4084;
  // 忽
  bitmap[2257]=16'h1c00;
  bitmap[2258]=16'h1ffc;
  bitmap[2259]=16'h3ffc;
  bitmap[2260]=16'h6ecc;
  bitmap[2261]=16'h4ddc;
  bitmap[2262]=16'h1d9c;
  bitmap[2263]=16'h7778;
  bitmap[2264]=16'h6378;
  bitmap[2265]=16'h0380;
  bitmap[2266]=16'h7d88;
  bitmap[2267]=16'h6cbe;
  bitmap[2268]=16'hec74;
  bitmap[2269]=16'h4ff0;
  bitmap[2270]=16'h0fe0;
  // 略
  bitmap[2272]=16'h00c0;
  bitmap[2273]=16'h7efc;
  bitmap[2274]=16'h7ffc;
  bitmap[2275]=16'h57cc;
  bitmap[2276]=16'h57f8;
  bitmap[2277]=16'h5678;
  bitmap[2278]=16'h7ffc;
  bitmap[2279]=16'h7f8e;
  bitmap[2280]=16'h57fc;
  bitmap[2281]=16'h57fc;
  bitmap[2282]=16'h578c;
  bitmap[2283]=16'h578c;
  bitmap[2284]=16'h7ffc;
  bitmap[2285]=16'h7ffc;
  bitmap[2286]=16'h018c;
  // 字
  bitmap[2289]=16'h0380;
  bitmap[2290]=16'h0380;
  bitmap[2291]=16'h7ffe;
  bitmap[2292]=16'h600e;
  bitmap[2293]=16'h600e;
  bitmap[2294]=16'h7ffc;
  bitmap[2295]=16'h00e0;
  bitmap[2296]=16'h01c0;
  bitmap[2297]=16'hfffe;
  bitmap[2298]=16'h0180;
  bitmap[2299]=16'h0180;
  bitmap[2300]=16'h0180;
  bitmap[2301]=16'h0380;
  bitmap[2302]=16'h0f00;
  // 义
  bitmap[2305]=16'h0300;
  bitmap[2306]=16'h3398;
  bitmap[2307]=16'h3198;
  bitmap[2308]=16'h39b8;
  bitmap[2309]=16'h1830;
  bitmap[2310]=16'h1c70;
  bitmap[2311]=16'h0c60;
  bitmap[2312]=16'h0ee0;
  bitmap[2313]=16'h07c0;
  bitmap[2314]=16'h07c0;
  bitmap[2315]=16'h0fe0;
  bitmap[2316]=16'h3ef8;
  bitmap[2317]=16'hf87e;
  bitmap[2318]=16'h601c;
  // 例
  bitmap[2321]=16'h300c;
  bitmap[2322]=16'h3f8c;
  bitmap[2323]=16'h3f8c;
  bitmap[2324]=16'h663c;
  bitmap[2325]=16'h67fc;
  bitmap[2326]=16'hefbc;
  bitmap[2327]=16'hfdbc;
  bitmap[2328]=16'hffbc;
  bitmap[2329]=16'h7fbc;
  bitmap[2330]=16'h233c;
  bitmap[2331]=16'h270c;
  bitmap[2332]=16'h3e3c;
  bitmap[2333]=16'h2c3c;
  // 如
  bitmap[2337]=16'h3000;
  bitmap[2338]=16'h30fc;
  bitmap[2339]=16'h30fc;
  bitmap[2340]=16'hfecc;
  bitmap[2341]=16'hfecc;
  bitmap[2342]=16'h76cc;
  bitmap[2343]=16'h66cc;
  bitmap[2344]=16'h6ecc;
  bitmap[2345]=16'h7ccc;
  bitmap[2346]=16'h3ccc;
  bitmap[2347]=16'h3ccc;
  bitmap[2348]=16'h7ffc;
  bitmap[2349]=16'h66fc;
  // 红
  bitmap[2353]=16'h1000;
  bitmap[2354]=16'h3bfc;
  bitmap[2355]=16'h33fc;
  bitmap[2356]=16'h7060;
  bitmap[2357]=16'h6c60;
  bitmap[2358]=16'hfc60;
  bitmap[2359]=16'hf860;
  bitmap[2360]=16'h3060;
  bitmap[2361]=16'h7c60;
  bitmap[2362]=16'hfc60;
  bitmap[2363]=16'h6060;
  bitmap[2364]=16'h3c60;
  bitmap[2365]=16'hfffe;
  bitmap[2366]=16'he7fe;
  // 是
  bitmap[2369]=16'h3ff8;
  bitmap[2370]=16'h3ff8;
  bitmap[2371]=16'h3ff8;
  bitmap[2372]=16'h3018;
  bitmap[2373]=16'h3ff8;
  bitmap[2374]=16'h3ff8;
  bitmap[2375]=16'hfffe;
  bitmap[2376]=16'hfffe;
  bitmap[2377]=16'h3980;
  bitmap[2378]=16'h31fc;
  bitmap[2379]=16'h39f8;
  bitmap[2380]=16'h7d80;
  bitmap[2381]=16'heffe;
  bitmap[2382]=16'h43fc;
  // 蓝
  bitmap[2385]=16'h0c60;
  bitmap[2386]=16'hfffe;
  bitmap[2387]=16'hfffe;
  bitmap[2388]=16'h0c60;
  bitmap[2389]=16'h00fe;
  bitmap[2390]=16'h01fc;
  bitmap[2391]=16'h6db8;
  bitmap[2392]=16'h0018;
  bitmap[2393]=16'h7ffc;
  bitmap[2394]=16'h7ffc;
  bitmap[2395]=16'h76dc;
  bitmap[2396]=16'h76dc;
  bitmap[2397]=16'hfffe;
  bitmap[2398]=16'hfffe;
  // 时
  bitmap[2400]=16'h001c;
  bitmap[2401]=16'h7e1c;
  bitmap[2402]=16'h7e1c;
  bitmap[2403]=16'h67fe;
  bitmap[2404]=16'h67fe;
  bitmap[2405]=16'h661c;
  bitmap[2406]=16'h7f9c;
  bitmap[2407]=16'h7fdc;
  bitmap[2408]=16'h66dc;
  bitmap[2409]=16'h66fc;
  bitmap[2410]=16'h665c;
  bitmap[2411]=16'h661c;
  bitmap[2412]=16'h7e1c;
  bitmap[2413]=16'h7efc;
  bitmap[2414]=16'h66f8;
  // 按
  bitmap[2417]=16'h30e0;
  bitmap[2418]=16'h30e0;
  bitmap[2419]=16'h37fe;
  bitmap[2420]=16'hfffe;
  bitmap[2421]=16'hffce;
  bitmap[2422]=16'h37c0;
  bitmap[2423]=16'h7ffe;
  bitmap[2424]=16'hfffe;
  bitmap[2425]=16'hf318;
  bitmap[2426]=16'h33f8;
  bitmap[2427]=16'h31f0;
  bitmap[2428]=16'hf7fc;
  bitmap[2429]=16'he78c;
  // 每
  bitmap[2433]=16'h1800;
  bitmap[2434]=16'h3ffe;
  bitmap[2435]=16'h7ffc;
  bitmap[2436]=16'hfff8;
  bitmap[2437]=16'h7ff8;
  bitmap[2438]=16'h3398;
  bitmap[2439]=16'hfffe;
  bitmap[2440]=16'hfffe;
  bitmap[2441]=16'h3318;
  bitmap[2442]=16'h7398;
  bitmap[2443]=16'h7ffc;
  bitmap[2444]=16'h7ffc;
  bitmap[2445]=16'h01f8;
  bitmap[2446]=16'h01e0;
  // 限
  bitmap[2449]=16'h7ffc;
  bitmap[2450]=16'h7ffc;
  bitmap[2451]=16'h7b0c;
  bitmap[2452]=16'h7bfc;
  bitmap[2453]=16'h7bfc;
  bitmap[2454]=16'h7bfc;
  bitmap[2455]=16'h7bfc;
  bitmap[2456]=16'h6f6c;
  bitmap[2457]=16'h6f7c;
  bitmap[2458]=16'h7f78;
  bitmap[2459]=16'h7bbc;
  bitmap[2460]=16'h63fe;
  bitmap[2461]=16'h638c;
  // 秒
  bitmap[2465]=16'h1c60;
  bitmap[2466]=16'hfc60;
  bitmap[2467]=16'hf068;
  bitmap[2468]=16'h316c;
  bitmap[2469]=16'hff6e;
  bitmap[2470]=16'hff64;
  bitmap[2471]=16'h776c;
  bitmap[2472]=16'h726c;
  bitmap[2473]=16'hf878;
  bitmap[2474]=16'hfc70;
  bitmap[2475]=16'h3060;
  bitmap[2476]=16'h33c0;
  bitmap[2477]=16'h3300;
  // 共
  bitmap[2481]=16'h1c70;
  bitmap[2482]=16'h1c70;
  bitmap[2483]=16'h1c70;
  bitmap[2484]=16'h7ffc;
  bitmap[2485]=16'h7ffc;
  bitmap[2486]=16'h1c70;
  bitmap[2487]=16'hfffe;
  bitmap[2488]=16'hfffe;
  bitmap[2489]=16'h0c60;
  bitmap[2490]=16'h1c70;
  bitmap[2491]=16'h383c;
  bitmap[2492]=16'hf01e;
  bitmap[2493]=16'h4004;
  // 拨
  bitmap[2497]=16'h30d8;
  bitmap[2498]=16'h33dc;
  bitmap[2499]=16'h36cc;
  bitmap[2500]=16'hfffe;
  bitmap[2501]=16'hfffe;
  bitmap[2502]=16'h31fe;
  bitmap[2503]=16'h3dfc;
  bitmap[2504]=16'hffcc;
  bitmap[2505]=16'hf7f8;
  bitmap[2506]=16'h3e78;
  bitmap[2507]=16'h3cf8;
  bitmap[2508]=16'hf3fe;
  bitmap[2509]=16'h718c;
  // 起
  bitmap[2513]=16'h18fc;
  bitmap[2514]=16'h18fc;
  bitmap[2515]=16'h7e0c;
  bitmap[2516]=16'h7e0c;
  bitmap[2517]=16'h18fc;
  bitmap[2518]=16'hfffc;
  bitmap[2519]=16'hffc0;
  bitmap[2520]=16'h6ccc;
  bitmap[2521]=16'h6fce;
  bitmap[2522]=16'h6fcc;
  bitmap[2523]=16'h7cfc;
  bitmap[2524]=16'hfc78;
  bitmap[2525]=16'hfffe;
  bitmap[2526]=16'h4ffc;
  // 开
  bitmap[2529]=16'h7ffc;
  bitmap[2530]=16'h7ffc;
  bitmap[2531]=16'h0c30;
  bitmap[2532]=16'h0c30;
  bitmap[2533]=16'h0c30;
  bitmap[2534]=16'h0c30;
  bitmap[2535]=16'hfffe;
  bitmap[2536]=16'hfffe;
  bitmap[2537]=16'h1c30;
  bitmap[2538]=16'h1c30;
  bitmap[2539]=16'h1830;
  bitmap[2540]=16'h3830;
  bitmap[2541]=16'h7030;
  bitmap[2542]=16'h6030;
  // 始
  bitmap[2545]=16'h3060;
  bitmap[2546]=16'h30e0;
  bitmap[2547]=16'hfcd8;
  bitmap[2548]=16'hfdd8;
  bitmap[2549]=16'h6f8c;
  bitmap[2550]=16'h6ffe;
  bitmap[2551]=16'h6ffe;
  bitmap[2552]=16'h6dfc;
  bitmap[2553]=16'h7dfc;
  bitmap[2554]=16'h398c;
  bitmap[2555]=16'h3f8c;
  bitmap[2556]=16'h7ffc;
  bitmap[2557]=16'he5fc;
  bitmap[2558]=16'h418c;
  // 下
  bitmap[2562]=16'hfffe;
  bitmap[2563]=16'hfffe;
  bitmap[2564]=16'h0300;
  bitmap[2565]=16'h0340;
  bitmap[2566]=16'h03e0;
  bitmap[2567]=16'h0370;
  bitmap[2568]=16'h0338;
  bitmap[2569]=16'h031c;
  bitmap[2570]=16'h0308;
  bitmap[2571]=16'h0300;
  bitmap[2572]=16'h0300;
  bitmap[2573]=16'h0300;
  // 方
  bitmap[2576]=16'h0380;
  bitmap[2577]=16'h0380;
  bitmap[2578]=16'hfffe;
  bitmap[2579]=16'hfffe;
  bitmap[2580]=16'h0c00;
  bitmap[2581]=16'h0c00;
  bitmap[2582]=16'h0ff8;
  bitmap[2583]=16'h0ff8;
  bitmap[2584]=16'h1c38;
  bitmap[2585]=16'h1c38;
  bitmap[2586]=16'h3838;
  bitmap[2587]=16'h7838;
  bitmap[2588]=16'hf3f8;
  bitmap[2589]=16'h61f0;
  // 应
  bitmap[2592]=16'h0180;
  bitmap[2593]=16'h01c0;
  bitmap[2594]=16'h7ffe;
  bitmap[2595]=16'h7ffe;
  bitmap[2596]=16'h7180;
  bitmap[2597]=16'h71cc;
  bitmap[2598]=16'h7ccc;
  bitmap[2599]=16'h7cdc;
  bitmap[2600]=16'h6ed8;
  bitmap[2601]=16'h66f8;
  bitmap[2602]=16'h6638;
  bitmap[2603]=16'h6030;
  bitmap[2604]=16'hfffe;
  bitmap[2605]=16'h5ffe;
  // 板
  bitmap[2609]=16'h303c;
  bitmap[2610]=16'h33fe;
  bitmap[2611]=16'h33f8;
  bitmap[2612]=16'hff00;
  bitmap[2613]=16'hfffc;
  bitmap[2614]=16'h3ffc;
  bitmap[2615]=16'h7f4c;
  bitmap[2616]=16'hf3dc;
  bitmap[2617]=16'hf778;
  bitmap[2618]=16'h3778;
  bitmap[2619]=16'h36fc;
  bitmap[2620]=16'h3ffe;
  bitmap[2621]=16'h348c;
  // 上
  bitmap[2625]=16'h0300;
  bitmap[2626]=16'h0300;
  bitmap[2627]=16'h0300;
  bitmap[2628]=16'h03fc;
  bitmap[2629]=16'h03fc;
  bitmap[2630]=16'h0300;
  bitmap[2631]=16'h0300;
  bitmap[2632]=16'h0300;
  bitmap[2633]=16'h0300;
  bitmap[2634]=16'h0300;
  bitmap[2635]=16'h0300;
  bitmap[2636]=16'hfffe;
  bitmap[2637]=16'hfffe;
  // 键
  bitmap[2641]=16'h6030;
  bitmap[2642]=16'h6ffc;
  bitmap[2643]=16'h7f7c;
  bitmap[2644]=16'hf7fe;
  bitmap[2645]=16'hfe7c;
  bitmap[2646]=16'h7ffc;
  bitmap[2647]=16'h6770;
  bitmap[2648]=16'hfbfc;
  bitmap[2649]=16'hff7c;
  bitmap[2650]=16'h6ffe;
  bitmap[2651]=16'h66fc;
  bitmap[2652]=16'h7f80;
  bitmap[2653]=16'h7dfe;
  bitmap[2654]=16'h687c;
  // 正
  bitmap[2657]=16'h7ffc;
  bitmap[2658]=16'h7ffc;
  bitmap[2659]=16'h01c0;
  bitmap[2660]=16'h01c0;
  bitmap[2661]=16'h39c0;
  bitmap[2662]=16'h39c0;
  bitmap[2663]=16'h39fc;
  bitmap[2664]=16'h39fc;
  bitmap[2665]=16'h39c0;
  bitmap[2666]=16'h39c0;
  bitmap[2667]=16'h39c0;
  bitmap[2668]=16'h39c0;
  bitmap[2669]=16'hfffe;
  bitmap[2670]=16'hfffe;
  // 确
  bitmap[2673]=16'h00c0;
  bitmap[2674]=16'hfdc0;
  bitmap[2675]=16'h7ff8;
  bitmap[2676]=16'h33f8;
  bitmap[2677]=16'h67fc;
  bitmap[2678]=16'h7ffc;
  bitmap[2679]=16'hfb6c;
  bitmap[2680]=16'hfbfc;
  bitmap[2681]=16'h7b6c;
  bitmap[2682]=16'h7bfc;
  bitmap[2683]=16'h7f6c;
  bitmap[2684]=16'h7f6c;
  bitmap[2685]=16'h7e7c;
  bitmap[2686]=16'h027c;
  // 错
  bitmap[2689]=16'h3198;
  bitmap[2690]=16'h6198;
  bitmap[2691]=16'h7bfe;
  bitmap[2692]=16'h7bfc;
  bitmap[2693]=16'hfffe;
  bitmap[2694]=16'hfbfe;
  bitmap[2695]=16'h3000;
  bitmap[2696]=16'hfffc;
  bitmap[2697]=16'hfbfc;
  bitmap[2698]=16'h3bfc;
  bitmap[2699]=16'h3ffc;
  bitmap[2700]=16'h3bfc;
  bitmap[2701]=16'h23fc;
  // 误
  bitmap[2704]=16'h67fc;
  bitmap[2705]=16'h77fc;
  bitmap[2706]=16'h360c;
  bitmap[2707]=16'h07fc;
  bitmap[2708]=16'hf7fc;
  bitmap[2709]=16'hf7fc;
  bitmap[2710]=16'h70e0;
  bitmap[2711]=16'h7ffe;
  bitmap[2712]=16'h77fe;
  bitmap[2713]=16'h71f0;
  bitmap[2714]=16'h7bb8;
  bitmap[2715]=16'h7f1e;
  bitmap[2716]=16'h7404;
  bitmap[2717]=16'h2000;
  // 超
  bitmap[2721]=16'h19fc;
  bitmap[2722]=16'h19fc;
  bitmap[2723]=16'h7ecc;
  bitmap[2724]=16'h7ecc;
  bitmap[2725]=16'h19fc;
  bitmap[2726]=16'hffb8;
  bitmap[2727]=16'hfffc;
  bitmap[2728]=16'h79fc;
  bitmap[2729]=16'h7f8c;
  bitmap[2730]=16'h7f8c;
  bitmap[2731]=16'hf9fc;
  bitmap[2732]=16'hfffe;
  bitmap[2733]=16'h5ffc;
  // 黄
  bitmap[2737]=16'h0c60;
  bitmap[2738]=16'h7ffc;
  bitmap[2739]=16'h7ffc;
  bitmap[2740]=16'hfffe;
  bitmap[2741]=16'h7ffc;
  bitmap[2742]=16'h3ff8;
  bitmap[2743]=16'h3ff8;
  bitmap[2744]=16'h3ff8;
  bitmap[2745]=16'h3398;
  bitmap[2746]=16'h3ff8;
  bitmap[2747]=16'h3ff8;
  bitmap[2748]=16'h1c70;
  bitmap[2749]=16'h7c7c;
  bitmap[2750]=16'h600c;
  // 绿
  bitmap[2753]=16'h3000;
  bitmap[2754]=16'h33fc;
  bitmap[2755]=16'h63f8;
  bitmap[2756]=16'h63f8;
  bitmap[2757]=16'hdbf8;
  bitmap[2758]=16'hfffe;
  bitmap[2759]=16'hfffe;
  bitmap[2760]=16'h737c;
  bitmap[2761]=16'h78fc;
  bitmap[2762]=16'h7bf8;
  bitmap[2763]=16'hf77e;
  bitmap[2764]=16'hfe64;
  bitmap[2765]=16'h01e0;
  bitmap[2766]=16'h01c0;
  // 测
  bitmap[2769]=16'h400c;
  bitmap[2770]=16'h6fcc;
  bitmap[2771]=16'h7fcc;
  bitmap[2772]=16'h2cfc;
  bitmap[2773]=16'h4ffc;
  bitmap[2774]=16'h6ffc;
  bitmap[2775]=16'h2ffc;
  bitmap[2776]=16'h0ffc;
  bitmap[2777]=16'h2efc;
  bitmap[2778]=16'h773c;
  bitmap[2779]=16'h678c;
  bitmap[2780]=16'h7dfc;
  bitmap[2781]=16'h68dc;
  // 试
  bitmap[2785]=16'h6078;
  bitmap[2786]=16'h707c;
  bitmap[2787]=16'h7074;
  bitmap[2788]=16'h2ffe;
  bitmap[2789]=16'hfffe;
  bitmap[2790]=16'hf030;
  bitmap[2791]=16'h7ff0;
  bitmap[2792]=16'h7ff0;
  bitmap[2793]=16'h7330;
  bitmap[2794]=16'h7336;
  bitmap[2795]=16'h7bfe;
  bitmap[2796]=16'h7ffe;
  bitmap[2797]=16'h2f9c;
  // 完
  bitmap[2801]=16'h0380;
  bitmap[2802]=16'h0380;
  bitmap[2803]=16'h7ffc;
  bitmap[2804]=16'h7ffc;
  bitmap[2805]=16'h600c;
  bitmap[2806]=16'h3ff8;
  bitmap[2807]=16'h3ff8;
  bitmap[2809]=16'h7ffe;
  bitmap[2810]=16'h7ffc;
  bitmap[2811]=16'h0cc4;
  bitmap[2812]=16'h3cce;
  bitmap[2813]=16'h78fc;
  bitmap[2814]=16'h607c;
  // 成
  bitmap[2816]=16'h00c8;
  bitmap[2817]=16'h00cc;
  bitmap[2818]=16'h7ffe;
  bitmap[2819]=16'h7ffe;
  bitmap[2820]=16'h7fec;
  bitmap[2821]=16'h7ffc;
  bitmap[2822]=16'h6778;
  bitmap[2823]=16'h6778;
  bitmap[2824]=16'h6674;
  bitmap[2825]=16'h7e76;
  bitmap[2826]=16'h6ef6;
  bitmap[2827]=16'he3fe;
  bitmap[2828]=16'h413c;
  bitmap[2829]=16'h001c;
  // 答
  bitmap[2833]=16'h3860;
  bitmap[2834]=16'h3ffe;
  bitmap[2835]=16'h7ffc;
  bitmap[2836]=16'hffb8;
  bitmap[2837]=16'h4fd8;
  bitmap[2838]=16'h1ee0;
  bitmap[2839]=16'hfff8;
  bitmap[2840]=16'h7ffe;
  bitmap[2841]=16'h3ffc;
  bitmap[2842]=16'h3ff8;
  bitmap[2843]=16'h3818;
  bitmap[2844]=16'h3ff8;
  bitmap[2845]=16'h3ff8;
  // 平
  bitmap[2849]=16'h7ffc;
  bitmap[2850]=16'h7ffc;
  bitmap[2851]=16'h0380;
  bitmap[2852]=16'h2388;
  bitmap[2853]=16'h3b9c;
  bitmap[2854]=16'h1bb8;
  bitmap[2855]=16'h1ba0;
  bitmap[2856]=16'h0380;
  bitmap[2857]=16'hfffe;
  bitmap[2858]=16'hfffe;
  bitmap[2859]=16'h0380;
  bitmap[2860]=16'h0380;
  bitmap[2861]=16'h0380;
  // 均
  bitmap[2864]=16'h3180;
  bitmap[2865]=16'h3180;
  bitmap[2866]=16'h33fc;
  bitmap[2867]=16'h33fc;
  bitmap[2868]=16'hff0c;
  bitmap[2869]=16'hfe0c;
  bitmap[2870]=16'h30cc;
  bitmap[2871]=16'h30cc;
  bitmap[2872]=16'h383c;
  bitmap[2873]=16'h79fc;
  bitmap[2874]=16'hf3ec;
  bitmap[2875]=16'hc30c;
  bitmap[2876]=16'h00fc;
  bitmap[2877]=16'h0078;
  // 差
  bitmap[2881]=16'h1c70;
  bitmap[2882]=16'h0c70;
  bitmap[2883]=16'h7ffc;
  bitmap[2884]=16'h7ffc;
  bitmap[2885]=16'h7ffc;
  bitmap[2886]=16'h3ff8;
  bitmap[2887]=16'hfffe;
  bitmap[2888]=16'h7ffc;
  bitmap[2889]=16'h1ff8;
  bitmap[2890]=16'h3ff8;
  bitmap[2891]=16'hf1c0;
  bitmap[2892]=16'he1c0;
  bitmap[2893]=16'h7ffe;
  bitmap[2894]=16'h3ffe;
  // 值
  bitmap[2897]=16'h30c0;
  bitmap[2898]=16'h3ffe;
  bitmap[2899]=16'h37fc;
  bitmap[2900]=16'h77fc;
  bitmap[2901]=16'h67fc;
  bitmap[2902]=16'he7fc;
  bitmap[2903]=16'he7fc;
  bitmap[2904]=16'he7fc;
  bitmap[2905]=16'h67fc;
  bitmap[2906]=16'h67fc;
  bitmap[2907]=16'h67fc;
  bitmap[2908]=16'h660c;
  bitmap[2909]=16'h7ffe;
  bitmap[2910]=16'h7ffe;
  // 总
  bitmap[2913]=16'h0c70;
  bitmap[2914]=16'h0ee0;
  bitmap[2915]=16'h3ff8;
  bitmap[2916]=16'h3ff8;
  bitmap[2917]=16'h3018;
  bitmap[2918]=16'h3018;
  bitmap[2919]=16'h3ff8;
  bitmap[2920]=16'h3ff8;
  bitmap[2921]=16'h0380;
  bitmap[2922]=16'h7d8c;
  bitmap[2923]=16'h7cbc;
  bitmap[2924]=16'hec3e;
  bitmap[2925]=16'h4ff4;
  bitmap[2926]=16'h0fe0;
  // 为
  bitmap[2928]=16'h3300;
  bitmap[2929]=16'h3b00;
  bitmap[2930]=16'h1300;
  bitmap[2931]=16'hfffc;
  bitmap[2932]=16'hfffc;
  bitmap[2933]=16'h070c;
  bitmap[2934]=16'h07cc;
  bitmap[2935]=16'h07ec;
  bitmap[2936]=16'h0e4c;
  bitmap[2937]=16'h1c0c;
  bitmap[2938]=16'h1c1c;
  bitmap[2939]=16'h781c;
  bitmap[2940]=16'hf1f8;
  bitmap[2941]=16'h61f8;
  // 减
  bitmap[2945]=16'h003c;
  bitmap[2946]=16'h403c;
  bitmap[2947]=16'hfffe;
  bitmap[2948]=16'h7ffe;
  bitmap[2949]=16'h7ff4;
  bitmap[2950]=16'h7fbc;
  bitmap[2951]=16'h183c;
  bitmap[2952]=16'h7ffc;
  bitmap[2953]=16'h7ff8;
  bitmap[2954]=16'hfafe;
  bitmap[2955]=16'h5bfe;
  bitmap[2956]=16'h1bfe;
  bitmap[2957]=16'h384c;
  bitmap[2958]=16'h1000;
  // 毫
  bitmap[2960]=16'h0380;
  bitmap[2961]=16'hfffe;
  bitmap[2963]=16'h3ff8;
  bitmap[2964]=16'h3018;
  bitmap[2965]=16'h3ff8;
  bitmap[2967]=16'h7ffc;
  bitmap[2968]=16'h63fc;
  bitmap[2969]=16'h7ffc;
  bitmap[2970]=16'h03f8;
  bitmap[2971]=16'h7fc0;
  bitmap[2972]=16'h07fe;
  bitmap[2973]=16'hffec;
  bitmap[2974]=16'h03fc;
  bitmap[2975]=16'h00f8;
  // 放
  bitmap[2977]=16'h1860;
  bitmap[2978]=16'h18e0;
  bitmap[2979]=16'hfffe;
  bitmap[2980]=16'hfffe;
  bitmap[2981]=16'h7fcc;
  bitmap[2982]=16'h7fcc;
  bitmap[2983]=16'h67dc;
  bitmap[2984]=16'h66f8;
  bitmap[2985]=16'h6678;
  bitmap[2986]=16'h6670;
  bitmap[2987]=16'heef8;
  bitmap[2988]=16'hfffe;
  bitmap[2989]=16'h5d8c;
  // 再
  bitmap[2993]=16'hfffe;
  bitmap[2994]=16'h7ffc;
  bitmap[2995]=16'h0380;
  bitmap[2996]=16'h3ff8;
  bitmap[2997]=16'h3ff8;
  bitmap[2998]=16'h3398;
  bitmap[2999]=16'h3ff8;
  bitmap[3000]=16'h3ff8;
  bitmap[3001]=16'h3398;
  bitmap[3002]=16'hfffe;
  bitmap[3003]=16'hfffe;
  bitmap[3004]=16'h3018;
  bitmap[3005]=16'h3078;
  bitmap[3006]=16'h3078;
  // 重
  bitmap[3009]=16'h7ffc;
  bitmap[3010]=16'h0380;
  bitmap[3011]=16'hfffe;
  bitmap[3012]=16'h0380;
  bitmap[3013]=16'h3ff8;
  bitmap[3014]=16'h3398;
  bitmap[3015]=16'h3ff8;
  bitmap[3016]=16'h3398;
  bitmap[3017]=16'h3ff8;
  bitmap[3018]=16'h0380;
  bitmap[3019]=16'h7ffc;
  bitmap[3020]=16'h0380;
  bitmap[3021]=16'hfffe;
 end
 always @(posedge clk)line<=bitmap[addr];
endmodule
