# DE2-115 反应、记忆与双人对抗

在 DE2-115 上将 VGA 接到显示器。下载 [四合一烧录文件](reaction_test_fpga/proj_tasks/output_files/pker_tasks.sof) 后，SW17、SW16 选择任务，SW15 选择新玩法。下为 0，上为 1。仅使用 50 MHz 板载时钟、按键、LED、数码管、LCD 与 VGA，无需音频设备。

## 快速操作

| SW17 | SW16 | SW15 | 任务 | 操作 |
|---|---|---|---|---|
| 0 | 0 | 任意 | 视觉反应 | KEY0 复位，KEY1 开始，VGA 变绿或 LEDR0 亮后按 KEY2 |
| 0 | 1 | 任意 | 色词干扰 | 按墨水颜色作答，KEY0 红、KEY1 蓝、KEY2 绿、KEY3 黄 |
| 1 | 0 | 0 | 空间记忆 | 从左到右为 KEY3、KEY2、KEY1、KEY0。等提示“请依次按键”后再输入 |
| 1 | 0 | 1 | 动态追踪 | 记住金色球。停止后按 A、B、C、D 对应的 KEY3、KEY2、KEY1、KEY0 |
| 1 | 1 | 0 | 移动靶射击 | P1 按 KEY3，P2 按 KEY0。瞄准竖线，每人每靶一次 |
| 1 | 1 | 1 | 极速反应 | P1 按 KEY3，P2 按 KEY0。绿色 GO 抢答，红色 STOP 保持不动 |

任务二至四用 SW0 拨上复位，再拨下运行。开始前先把 SW1 拨下，选定玩法后拨上。任务四用 SW14 下选单人，上选双人。双人射击上方为 P1，下方为 P2。新玩法有三秒倒计时，结算后将 SW1 拨下再拨上重开。中途切换新玩法或人数会返回待机，SW0 可随时中止。

新玩法左四位数码管显示 P1 得分，右四位显示单人最佳或 P2 得分。高位红灯指示模式，低位红灯显示进度，记忆闪烁由 LEDR13 到 LEDR10 对应。绿灯显示答题、结算与反馈状态。各模式分开保存本次通电最高分，重新配置或掉电清空。


## 下载到开发板

在仓库根目录打开 PowerShell，确认 Quartus 的 bin64 已加入 PATH 或设置好 QUARTUS_ROOTDIR。将 USB-Blaster 接到 JTAG，板上开关拨到 RUN 后上电。

~~~powershell
cd reaction_test_fpga
.\flash.ps1 all
~~~

JTAG 配置断电失效。四合一工程入口为 [pker_tasks.qpf](reaction_test_fpga/proj_tasks/pker_tasks.qpf)。详见[任务规则、干扰指标与仿真步骤](reaction_test_fpga/README.md)。仓库保留旧版 proj_dual 和 proj_adaptive 供查阅，当前任务三、四使用四合一工程。
