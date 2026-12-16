# DE2-115 反应速度与注意力测试

四个独立的 Quartus 工程共用 Verilog 源码。**推荐直接用 `proj_tasks` 工程：一个比特流包含全部四个任务，板上一拨开关就能切换，不用重新编译、重新烧写。**

平台：Terasic DE2-115（Cyclone IV E EP4CE115F29C7，50 MHz），Quartus Prime Lite 20.1.1。

## 一、推荐用法：一个比特流切换四个任务

### 编译与下载

~~~powershell
# 在 Quartus 里打开 proj_tasks\pker_tasks.qpf，或者：
cd proj_tasks
D:\quartus\quartus\bin64\quartus_sh.exe --flow compile pker_tasks

# 下载（仓库根目录）
.\flash.ps1 all
~~~

实测结果：Analysis & Synthesis / Fitter / Assembler / Timing Analyzer 全部 0 error，
setup slack **+1.943 ns**、hold slack +0.401 ns（50 MHz 时序达标）。

### 切换任务

用板上任意两个滑动开关 **SW17 / SW16** 选择当前任务，拨动即可切换，无需复位：

| SW17 | SW16 | 任务 |
|---|---|---|
| 0 | 0 | 任务一 视觉反应速度 |
| 0 | 1 | 任务二 色词干扰（Stroop） |
| 1 | 0 | 任务三 视听双任务 |
| 1 | 1 | 任务四 自适应难度 |

> 注意开关顺序是 SW17 在高位。板上 SW17 在 SW16 的左边/上方，具体以板子丝印为准。
> 每个任务保留自己的内部状态；切换回来会从原状态继续，按该任务自己的复位（SW0）可重新开始。

四个任务的按键含义与原独立工程一致，见下节。

## 二、各任务的完整工程（单独使用）

| 代号 | 测试 | Quartus 工程 | 操作 |
|---|---|---|---|
| m1 | 视觉反应速度 | [pker.qpf](pker.qpf) | KEY0 复位，KEY1 开始，看到 LEDR0 亮后按 KEY2 |
| m2 | 色词干扰（Stroop） | [pker_stroop.qpf](proj_stroop/pker_stroop.qpf) | 接 VGA，SW1 开始。按字的**显示颜色**选键：KEY0 红、KEY1 蓝、KEY2 绿、KEY3 黄 |
| m3 | 视听双任务 | [pker_dual.qpf](proj_dual/pker_dual.qpf) | SW1 从低拨到高启动，KEY0~KEY3 对应答案 1~4 |
| m4 | 自适应难度演示 | [pker_adaptive.qpf](proj_adaptive/pker_adaptive.qpf) | KEY0 快速答对，KEY1 慢速答对，KEY2 答错，KEY3 极快答对 |
| all | 四任务切换 | [pker_tasks.qpf](proj_tasks/pker_tasks.qpf) | SW17/SW16 选任务，见上表 |

m2~m4 用 SW0 拨高复位、拨低运行。

## 三、任务二的指标定义（本次修正）

任务二计算并显示以下四项，都按毫秒显示：

```
一致题     = 字形与墨色相同的试次
不一致题   = 字形与墨色不同的试次
一致平均   = 一致题反应时间总和 / 一致题数
不一致平均 = 不一致题反应时间总和 / 不一致题数
平均       = 全部试次反应时间总和 / 试次数
认知干扰效应 = 不一致平均 − 一致平均        ← 就是要求的定义
```

VGA 报告页会同时列出 一致 / 不一致 / 干扰效应 / 平均 四行数值。
7 段数码管在报告状态交替显示 `1`(干扰效应) 和 `A`(平均) 两组三位数。

仿真验证结果（8 题）：

```
congruent avg   : 387 ms (expected 387)
incongruent avg : 420 ms (expected 420)
overall avg     : 395 ms (expected 395)
interference    = 420 - 387 = 33 ms (expected 33)
```

## 四、本次修复的主要问题

| 问题 | 现象 | 原因与修复 |
|---|---|---|
| 外接显示屏看不到黄字 | 屏幕上从不出黄色字符 | 旧的字形 ROM **没有“黄”这个字形**（索引 3 是空的），且刺激字的索引取的是**墨色**。现在刺激字固定用 `word_color + k`（红/蓝/绿/黄都是 ROM 实有字形），墨色只做 RGB 混合。仿真确认黄字有 1474 个像素、黄色标记条 96583 个像素 |
| 干扰效应没显示 | 报告页没有干扰值 | 旧代码把干扰值塞进 8 位 BCD 字段，宽度不够；且除以 n 的算法有截断错误。已改为 64 位中间量计算，并从 VGA 与数码管两处输出 |
| 应答后冻结阶段卡死 | 做完一题就不再进入下一题 | 1 ms 时基 `ms_tick` 用组合比较 `clk_div == N-1` 产生，而同一拍 `clk_div` 就被清零，消费者永远看不到；已改为**寄存器脉冲**。这个问题在模块 1/2/3 都存在，已统一修正 |
| 冻结计数不可靠 | 结果页永不退出 | 正向计数 + 参数比较有歧义，改成**倒计时**（进 S_CHECK 时装 `RESULT_HOLD`，每毫秒减 1，到 0 退出） |
| Quartus 综合失败 | `multiple constant drivers for net key_latch` | `key_latch` 被两个 always 块驱动，删除主状态机里的重复赋值 |
| 无法切换任务 | 每次换任务都要重新编译烧写 | 新增 `task_select_top.v`：同时例化四个任务，用 SW17/SW16 多路选择输出。另有上电复位脉冲保证 VGA 首帧确定 |

## 五、仿真

`sim/` 下提供四个任务 + 切换逻辑的测试平台，ModelSim SE-64 10.6e 实测通过：

~~~powershell
cd reaction_test_fpga\sim
vsim -do sim_all.do

vsim -c work.tb_stroop_test   -do "run -all"
vsim -c work.tb_reaction_test -do "run -all"
vsim -c work.tb_dual_attn     -do "run -all"
vsim -c work.tb_adaptive      -do "run -all"
vsim -c work.tb_task_select   -do "run -all"
~~~

实测结果：

- `tb_stroop_test`：8 题全部完成，均值/干扰效应/黄字全部 PASS
- `tb_reaction_test`：刺激出现、反应时间 270 ms 在合理区间内
- `tb_dual_attn`：15 题跑完，视觉/听觉/双任务各 5/5 正确
- `tb_adaptive`：正确率变化时难度收敛到 level 5
- `tb_task_select`：四种开关组合全部正确选中对应任务，VGA 同步正常

**关于 time 单位**：所有测试台都是 `timescale 1ns/1ps`，`run` 的时长要写完整单位（`run 30000ms`），
并且长等待要用循环展开（如 `repeat (30000) #1_000_000`），因为 Verilog 的 32 位字面量装不下超过约 4.29 秒的数值。

## 六、源码结构

```
reaction_test_fpga/
├── rtl/
│   ├── 任务一  reaction_test_top.v reaction_ctrl.v random_wait.v reaction_timer.v
│   │           lcd_driver.v lcd_msg_gen.v
│   ├── 任务二  stroop_top.v stroop_ctrl.v vga_stroop.v vga_timing.v cjk_glyph.v
│   ├── 任务三  dual_attn_top.v dual_attn_ctrl.v buzzer_pwm.v
│   ├── 任务四  adaptive_demo_top.v adaptive_ctrl.v
│   ├── 任务切换 task_select_top.v
│   └── 公共    button_debounce.v seg7_driver.v bin_to_bcd.v
├── sim/       tb_*.v 与 sim_all.do
├── tools/     gen_glyph_rom.py      # 从 Windows 楷体生成 cjk_glyph.v
├── proj_tasks/                      # 四任务合一工程（推荐）
├── proj_stroop/  proj_dual/  proj_adaptive/
└── pker.qpf / pker.qsf              # 任务一独立工程
```

`cjk_glyph.v` 由 `tools/gen_glyph_rom.py` 生成，不要手改。要加新汉字，在脚本的
`STROOP_EXT` 字典里加索引和字符，然后运行：

~~~powershell
python tools/gen_glyph_rom.py
~~~

## 七、引脚来源

所有引脚均取自 `DE2_115_User_manual.pdf`（Table 4-1/4-2/4-4/4-6）：
CLOCK_50=Y2，KEY0~3=M23/M21/N21/R24，SW0/SW1=AB28/AC28，SW16/SW17=Y24/Y23，
LEDR[17:0]、LEDG[8:0]、HEX0~7、VGA_RGB、LCD 均与手册一致。