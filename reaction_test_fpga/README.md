# DE2-115 反应速度与注意力测试

四个独立的 Quartus 工程共用 Verilog 源码。每次选择一个工程编译或下载到开发板。自适应模块用按键模拟测试结果，可单独观察难度变化。

## 快速开始

使用 Terasic DE2-115（Cyclone IV E EP4CE115F29C7，50 MHz）和 Quartus Prime Lite 20.1.1。保留完整目录结构，子工程通过相对路径引用共享源码。

| 代号 | 测试 | Quartus 工程 | 操作 |
|---|---|---|---|
| m1 | 视觉反应时间 | [pker.qpf](pker.qpf) | KEY0 复位，KEY1 开始，看到 LEDR0 亮后按 KEY2 |
| m2 | Stroop 色词干扰 | [pker_stroop.qpf](proj_stroop/pker_stroop.qpf) | 接 VGA，KEY0 开始。按字的显示颜色选择，KEY0 至 KEY3 依次为红、蓝、绿、黄 |
| m3 | 视听双任务 | [pker_dual.qpf](proj_dual/pker_dual.qpf) | SW1 从低拨到高启动，KEY0 至 KEY3 对应答案 1 至 4 |
| m4 | 自适应难度演示 | [pker_adaptive.qpf](proj_adaptive/pker_adaptive.qpf) | KEY0 快速答对，KEY1 慢速答对，KEY2 答错，KEY3 极快答对 |

m2 至 m4 将 SW0 拨高复位，再拨低运行。Stroop 按键在等待作答时锁存，下一时钟周期判分，避免丢失单周期按键脉冲。

## 编译与上板

1. 在 Quartus 打开表中对应的工程，选择 Processing → Start Compilation。每个工程的 .qsf 定义顶层和引脚，.sdc 定义时序约束。
2. 也可以直接使用各工程 output_files 下随附的 .sof。连接 USB-Blaster 到 JTAG 接口并给板卡供电，在 Programmer 中选中对应文件，勾选 Program/Configure 后启动。JTAG 配置断电后丢失。
3. Windows 用户可将 quartus_pgm.exe 所在目录加入 PATH，或设置 QUARTUS_ROOTDIR，在仓库根目录运行以下命令。多条下载线时用 -Cable 指定设备。

~~~powershell
.\flash.ps1 m2
~~~

## 源码和仿真

[rtl](reaction_test_fpga/rtl) 包含控制器、按键消抖、数码管、LCD 和 VGA 模块。[sim](reaction_test_fpga/sim) 包含测试平台和 ModelSim 脚本。运行前检查 .do 中的编译列表及端口版本，并使用独立仿真工作目录，脚本会重建 work 库。

随附的 .sof 来自原工程。发布整理未重新综合或进行上板验证。
