# DE2-115 反应速度与注意力测试

四个任务共用一个 Verilog 代码库。**推荐烧写 `proj_tasks` 工程：一个比特流含全部四个任务，用板上 SW17/SW16 开关切换，不用重新编译或烧写。**

详细说明见 [reaction_test_fpga/README.md](./reaction_test_fpga/README.md)。

## 快速开始

~~~powershell
# 编译四任务合一工程
cd reaction_test_fpga\proj_tasks
D:\quartus\quartus\bin64\quartus_sh.exe --flow compile pker_tasks

# 下载到板子
cd ..\..
.\flash.ps1 all
~~~

| 开关 SW17 SW16 | 任务 | 操作 |
|---|---|---|
| 0 0 | 任务一 视觉反应速度 | KEY0 复位，KEY1 开始，LEDR0 亮后按 KEY2 |
| 0 1 | 任务二 色词干扰 | 接 VGA。按字的显示颜色选键：KEY0 红 / KEY1 蓝 / KEY2 绿 / KEY3 黄 |
| 1 0 | 任务三 视听双任务 | SW1 拨上启动，KEY0~KEY3 对应答案 1~4 |
| 1 1 | 任务四 自适应难度 | KEY0 快速答对 / KEY1 慢速答对 / KEY2 答错 / KEY3 极快答对 |

每个任务也有独立的 Quartus 工程，用 `flash.ps1 m1`~`m4` 单独下载。

## 任务二的干扰指标

任务二按下面的定义计算并显示（单位毫秒）：

```
认知干扰效应 = 不一致条件平均反应时间 − 一致条件平均反应时间
```

VGA 报告页同时给出 一致 / 不一致 / 干扰效应 / 平均 四项数值。

## 本次修正摘要

- **黄字不显示**：旧字形 ROM 里根本没有“黄”字，刺激字又用墨色去索引 ROM，所以黄色永远画不出来。已重新生成字形表并改用固定索引。
- **干扰效应不显示**：旧代码把它放进 8 位 BCD 字段，宽度不够；且平均值算法有截断错误。已重写。
- **答题后卡死**：1 ms 时基靠组合比较产生，同一拍就被清零，消费者永远看不到。模块一/二/三都有此问题，已统一改为寄存器脉冲。
- **Quartus 综合失败**：`key_latch` 被两个 always 块同时驱动，已修正。
- **不能切换任务**：新增 `task_select_top.v`，同时例化四个任务并用开关选择。

编译结果（Quartus 20.1.1 Lite，EP4CE115F29C7）：全部工程 0 error，四任务工程 setup slack +1.943 ns。
仿真结果：四个任务与切换逻辑的测试平台全部通过（ModelSim SE 10.6e）。