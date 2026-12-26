# 单相交流调压加热炉仿真（MATLAB / Simulink）

电力电子技术课程仿真：用单相交流调压电路（双向晶闸管相位控制）调节加热炉功率，功率范围 0.5–2 kW，对比开环与闭环两种控制方式。

## 内容

- `models/`：Simulink 模型
  - `AC_Regulator_OpenLoop.slx` 开环模型：给定触发角 α，测输出电压、电流与功率
  - `AC_Regulator_ClosedLoop.slx` 闭环模型：功率反馈调节触发角，跟踪功率给定
  - `compat_R2022b/` 为 R2022b 兼容版模型
- `scripts/`：MATLAB 脚本
  - `init_params.m` 参数初始化（电源、负载电阻、功率范围等）
  - `build_models.m` 程序化搭建 Simulink 模型
  - `calc_theoretical.m` 理论计算（触发角与输出电压/功率关系）
  - `solve_alpha_for_power.m` 由目标功率反解触发角
  - `run_all_simulations.m` 批量跑仿真并导出结果
- `results/`：仿真结果图与数据（模型截图、波形、功率-触发角曲线、FFT 频谱、闭环跟踪曲线等）

## 原理要点

- 触发角 α 越大，导通角越小，输出电压有效值越低，功率随之下降
- 开环时功率对 α 非线性，且负载电阻变化会直接改变实际功率
- 闭环以实测功率为反馈修正 α，能抑制负载变化带来的功率偏差，跟踪给定功率

## 运行

1. MATLAB 打开 `scripts/init_params.m` 先初始化参数
2. 打开 `models/` 下对应 `.slx` 模型运行，或运行 `run_all_simulations.m` 批量出结果
3. 结果图与数据输出到 `results/`
