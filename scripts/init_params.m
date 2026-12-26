function params = init_params()
% INIT_PARAMS 初始化单相交流调压加热炉仿真参数（并写入基础工作区）
% 用法：
%   params = init_params();
%   可在 MATLAB Project 启动时或手工运行各仿真前执行。

params = struct();

% 1. 电网与主电路基准参数
params.U_rms = 220;                      % 单相电源电压有效值 (V)
params.U_m   = params.U_rms * sqrt(2);   % 单相电源电压峰值 (V)
params.f0    = 50;                       % 工频频率 (Hz)
params.T0    = 1 / params.f0;            % 电网周期 (s)
params.R_load = 24.2;                    % 额定加热炉丝电阻 (Ohm), 220^2 / 2000 = 24.2
params.P_rated = 2000;                   % 额定功率 (W)

% 2. 晶闸管及缓冲电路参数（典型工业反并联晶闸管参数）
params.Thy_Ron = 0.01;                   % 通态内阻 (Ohm)
params.Thy_Vf  = 0.8;                    % 正向通态管压降 (V)
params.Thy_Rs  = 500;                    % RC 缓冲电阻 (Ohm)
params.Thy_Cs  = 250e-9;                 % RC 缓冲电容 (F)

% 3. 离散仿真求解与触发脉宽参数
params.Ts_sim          = 50e-6;          % 离散仿真步长 50 us (400 点/周期)
params.alpha_deg       = 90;             % 开环默认触发角 (deg)
params.pulse_width_deg = 10;             % 触发脉冲宽度 (deg)

% 4. PI 功率闭环控制默认参数
params.P_ref_0        = 500;             % 初始功率设定 (W)
params.P_step1_time   = 0.30;            % 第一次阶跃时刻 (s)
params.P_step1_delta  = 700;             % 500 -> 1200 W
params.P_step2_time   = 0.60;            % 第二次阶跃时刻 (s)
params.P_step2_delta  = 800;             % 1200 -> 2000 W
params.P_step3_time   = 10.0;            % 默认不触发第三阶跃（用于20欧过载保护测试）
params.P_step3_delta  = 0;

params.alpha_min_deg  = 0;               % 最小触发角限幅 (deg)
params.alpha_max_deg  = 175;             % 最大触发角限幅 (deg)
params.alpha_init_deg = 128;             % 积分器初始触发角 (deg，略高于500W点以抑制Mean滑窗启动超调)
params.Kp_pi          = 0.018;           % 比例增益 (deg/W)
params.Ki_pi          = 1.6;             % 积分增益 (deg/(W*s))

% 写入基础工作区以便 Simulink 模型直接引用变量
fn = fieldnames(params);
for k = 1:numel(fn)
    assignin('base', fn{k}, params.(fn{k}));
end

end
