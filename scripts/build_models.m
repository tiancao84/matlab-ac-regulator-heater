function build_models()
% BUILD_MODELS 自动构建单相交流调压加热炉开环/闭环 Simulink 模型、导出 R2022b 兼容版并创建 MATLAB Project

rootDir = fileparts(fileparts(mfilename('fullpath')));
cd(rootDir);
addpath(fullfile(rootDir, 'scripts'));
init_params();

if ~exist(fullfile(rootDir, 'models'), 'dir'), mkdir(fullfile(rootDir, 'models')); end
if ~exist(fullfile(rootDir, 'models', 'compat_R2022b'), 'dir'), mkdir(fullfile(rootDir, 'models', 'compat_R2022b')); end
if ~exist(fullfile(rootDir, 'results', 'figures'), 'dir'), mkdir(fullfile(rootDir, 'results', 'figures')); end
if ~exist(fullfile(rootDir, 'results', 'data'), 'dir'), mkdir(fullfile(rootDir, 'results', 'data')); end

load_system('simulink');
load_system('sps_lib');

%% 1. 构建开环模型 AC_Regulator_OpenLoop
mdlOpen = 'AC_Regulator_OpenLoop';
build_single_model(mdlOpen, false, fullfile(rootDir, 'models', [mdlOpen '.slx']));

%% 2. 构建 PI 功率闭环模型 AC_Regulator_ClosedLoop
mdlClosed = 'AC_Regulator_ClosedLoop';
build_single_model(mdlClosed, true, fullfile(rootDir, 'models', [mdlClosed '.slx']));

%% 3. 导出模型框图用于实验报告
load_system(fullfile(rootDir, 'models', [mdlOpen '.slx']));
set_param(mdlOpen, 'ZoomFactor', 'FitSystem');
print(['-s' mdlOpen], '-dpng', '-r300', fullfile(rootDir, 'results', 'figures', 'fig1_model_openloop.png'));

load_system(fullfile(rootDir, 'models', [mdlClosed '.slx']));
set_param(mdlClosed, 'ZoomFactor', 'FitSystem');
print(['-s' mdlClosed], '-dpng', '-r300', fullfile(rootDir, 'results', 'figures', 'fig2_model_closedloop.png'));

%% 4. 导出 R2022b 兼容版本（方便教师端低版本 MATLAB 打开）
export_compat(mdlOpen, fullfile(rootDir, 'models', 'compat_R2022b', [mdlOpen '_R2022b.slx']));
export_compat(mdlClosed, fullfile(rootDir, 'models', 'compat_R2022b', [mdlClosed '_R2022b.slx']));

%% 5. 冒烟验证：校验双向全波导通与正负半周对称性
fprintf('\n=== 正在执行模型冒烟校验 ===\n');
init_params();
assignin('base', 'alpha_deg', 0);
simOut0 = sim(mdlOpen, 'StopTime', '0.10');
t0 = simOut0.tout;
u0 = simOut0.Uo_ts.Data;
i0 = simOut0.Io_ts.Data;
mask0 = t0 >= 0.06 & t0 <= 0.10;
P_test0 = trapz(t0(mask0), u0(mask0).*i0(mask0)) / (t0(find(mask0,1,'last')) - t0(find(mask0,1,'first')));
U_test0 = sqrt(trapz(t0(mask0), u0(mask0).^2) / (t0(find(mask0,1,'last')) - t0(find(mask0,1,'first'))));
fprintf('开环 alpha=0 deg 校验: Uo_rms = %.2f V, Po = %.2f W (理论 ~2000 W)\n', U_test0, P_test0);
if P_test0 < 1800
    error('冒烟校验失败：alpha=0 deg 时功率 %.2f W 异常偏低，请检查晶闸管反并联方向或触发逻辑！', P_test0);
end

assignin('base', 'alpha_deg', 90);
simOut90 = sim(mdlOpen, 'StopTime', '0.10');
t90 = simOut90.tout;
u90 = simOut90.Uo_ts.Data;
i90 = simOut90.Io_ts.Data;
mask90 = t90 >= 0.06 & t90 <= 0.10;
P_test90 = trapz(t90(mask90), u90(mask90).*i90(mask90)) / (t90(find(mask90,1,'last')) - t90(find(mask90,1,'first')));
fprintf('开环 alpha=90 deg 校验: Po = %.2f W (理论 ~1000 W)\n', P_test90);
if abs(P_test90 - 1000) > 80
    error('冒烟校验失败：alpha=90 deg 时功率 %.2f W 偏离 1000 W 过大！', P_test90);
end

simOutC = sim(mdlClosed, 'StopTime', '0.90');
P_endC = mean(simOutC.Po_ts.Data(simOutC.Po_ts.Time >= 0.80));
fprintf('闭环阶跃终段 (P_ref=2000W) 校验: Po_steady = %.2f W\n', P_endC);

close_system(mdlOpen, 0);
close_system(mdlClosed, 0);

%% 6. 创建/更新 MATLAB Project (.prj)
create_or_update_project(rootDir);
fprintf('=== build_models 全部完成 ===\n');
end

%% ========================================================================
function build_single_model(mdlName, isClosedLoop, savePath)
if bdIsLoaded(mdlName), close_system(mdlName, 0); end
if exist(savePath, 'file'), delete(savePath); end

new_system(mdlName);
load_system(mdlName);

set_param(mdlName, ...
    'SolverType', 'Fixed-step', ...
    'Solver', 'FixedStepDiscrete', ...
    'FixedStep', 'Ts_sim', ...
    'StopTime', ternary(isClosedLoop, '0.90', '0.16'));

% powergui
add_block('sps_lib/powergui', [mdlName '/powergui'], ...
    'Position', [30, 20, 120, 60], ...
    'SimulationMode', 'Discrete', ...
    'SampleTime', 'Ts_sim', ...
    'SolverType', 'Tustin/Backward Euler (TBE)');

% 电源 AC Voltage Source (LConn1 在下侧 '-', RConn1 在上侧 '+')
add_block('sps_lib/Sources/AC Voltage Source', [mdlName '/AC_Source'], ...
    'Position', [90, 210, 130, 260], ...
    'Orientation', 'up', ...
    'Amplitude', 'U_m', ...
    'Phase', '0', ...
    'Frequency', 'f0');

% 电源接地参考
add_block('sps_lib/Utilities/Ground', [mdlName '/Ground'], ...
    'Position', [95, 360, 125, 390], ...
    'Orientation', 'down');

% 电源电压测量 Us_meas (LConn1='+', LConn2='-')
add_block('sps_lib/Sensors and Measurements/Voltage Measurement', [mdlName '/Us_meas'], ...
    'Position', [200, 225, 225, 255], ...
    'Orientation', 'right', ...
    'PhasorSimulation', 'off');

% 反并联晶闸管 VT1 (正向向右: LConn1=a 在左, RConn1=k 在右)
add_block('sps_lib/Power Electronics/Thyristor', [mdlName '/VT1'], ...
    'Position', [310, 110, 380, 150], ...
    'Orientation', 'right', ...
    'Ron', 'Thy_Ron', ...
    'Lon', '0', ...
    'Vf', 'Thy_Vf', ...
    'IC', '0', ...
    'Rs', 'Thy_Rs', ...
    'Cs', 'Thy_Cs', ...
    'Measurements', 'off');

% 反并联晶闸管 VT2 (反向向左: LConn1=a 在右, RConn1=k 在左)
add_block('sps_lib/Power Electronics/Thyristor', [mdlName '/VT2'], ...
    'Position', [310, 195, 380, 235], ...
    'Orientation', 'left', ...
    'Ron', 'Thy_Ron', ...
    'Lon', '0', ...
    'Vf', 'Thy_Vf', ...
    'IC', '0', ...
    'Rs', 'Thy_Rs', ...
    'Cs', 'Thy_Cs', ...
    'Measurements', 'off');

% 电流测量 I_meas (LConn1 进, RConn1 出, Outport1 为 i_o)
add_block('sps_lib/Sensors and Measurements/Current Measurement', [mdlName '/I_meas'], ...
    'Position', [450, 125, 480, 155], ...
    'Orientation', 'right', ...
    'PhasorSimulation', 'off');

% 加热炉丝阻性负载 R_load (竖直向下)
add_block('sps_lib/Passives/Series RLC Branch', [mdlName '/R_load'], ...
    'Position', [575, 200, 615, 270], ...
    'Orientation', 'down', ...
    'BranchType', 'R', ...
    'Resistance', 'R_load');

% 负载电压测量 Uo_meas
add_block('sps_lib/Sensors and Measurements/Voltage Measurement', [mdlName '/Uo_meas'], ...
    'Position', [675, 220, 700, 250], ...
    'Orientation', 'right', ...
    'PhasorSimulation', 'off');

% 物理电路连线
phSrc  = get_param([mdlName '/AC_Source'], 'PortHandles');
phGnd  = get_param([mdlName '/Ground'], 'PortHandles');
phUs   = get_param([mdlName '/Us_meas'], 'PortHandles');
phVT1  = get_param([mdlName '/VT1'], 'PortHandles');
phVT2  = get_param([mdlName '/VT2'], 'PortHandles');
phIm   = get_param([mdlName '/I_meas'], 'PortHandles');
phR    = get_param([mdlName '/R_load'], 'PortHandles');
phUo   = get_param([mdlName '/Uo_meas'], 'PortHandles');

% 电源 '+' 端 -> VT1阳极(LConn1), VT2阴极(RConn1), Us_meas '+'(LConn1)
add_line(mdlName, phSrc.RConn(1), phVT1.LConn(1), 'autorouting', 'on');
add_line(mdlName, phSrc.RConn(1), phVT2.RConn(1), 'autorouting', 'on');
add_line(mdlName, phSrc.RConn(1), phUs.LConn(1),  'autorouting', 'on');

% 晶闸管输出侧合并 -> 电流表进线 (VT1阴极 RConn1 & VT2阳极 LConn1 -> I_meas LConn1)
add_line(mdlName, phVT1.RConn(1), phIm.LConn(1),  'autorouting', 'on');
add_line(mdlName, phVT2.LConn(1), phIm.LConn(1),  'autorouting', 'on');

% 电流表出线 -> 负载上端 & Uo_meas '+'(LConn1)
add_line(mdlName, phIm.RConn(1), phR.LConn(1),    'autorouting', 'on');
add_line(mdlName, phIm.RConn(1), phUo.LConn(1),   'autorouting', 'on');

% 下母线回流：负载下端 & Uo_meas '-' & Us_meas '-' & Ground -> 电源 '-' 端
add_line(mdlName, phR.RConn(1),  phSrc.LConn(1),  'autorouting', 'on');
add_line(mdlName, phUo.LConn(2), phSrc.LConn(1),  'autorouting', 'on');
add_line(mdlName, phUs.LConn(2), phSrc.LConn(1),  'autorouting', 'on');
add_line(mdlName, phGnd.LConn(1), phSrc.LConn(1), 'autorouting', 'on');

%% 搭建触发脉冲子系统 Phase_Trigger_Unit
build_trigger_subsystem([mdlName '/Phase_Trigger_Unit'], [260, 320, 390, 390]);
phTrig = get_param([mdlName '/Phase_Trigger_Unit'], 'PortHandles');
add_line(mdlName, phTrig.Outport(1), phVT1.Inport(1), 'autorouting', 'on');
add_line(mdlName, phTrig.Outport(2), phVT2.Inport(1), 'autorouting', 'on');

%% 测量与记录单元 (RMS, Power=Mean(Uo*Io), Display, To Workspace, Scope)
add_block('sps_lib/Sensors and Measurements/RMS', [mdlName '/RMS_Uo'], ...
    'Position', [770, 145, 835, 185], ...
    'TrueRMS', 'on', 'Freq', 'f0', 'RMSInit', '0', 'Ts', 'Ts_sim');
add_block('sps_lib/Sensors and Measurements/RMS', [mdlName '/RMS_Io'], ...
    'Position', [770, 225, 835, 265], ...
    'TrueRMS', 'on', 'Freq', 'f0', 'RMSInit', '0', 'Ts', 'Ts_sim');
add_block('simulink/Math Operations/Product', [mdlName '/Inst_Power'], ...
    'Position', [770, 305, 810, 345], ...
    'Inputs', '2');
add_block('sps_lib/Sensors and Measurements/Mean', [mdlName '/Mean_Po'], ...
    'Position', [845, 305, 910, 345], ...
    'Freq', 'f0', 'Vinit', '0', 'Ts', 'Ts_sim');

phRmsU  = get_param([mdlName '/RMS_Uo'], 'PortHandles');
phRmsI  = get_param([mdlName '/RMS_Io'], 'PortHandles');
phMulP  = get_param([mdlName '/Inst_Power'], 'PortHandles');
phMeanP = get_param([mdlName '/Mean_Po'], 'PortHandles');

add_line(mdlName, phUo.Outport(1), phRmsU.Inport(1),  'autorouting', 'on');
add_line(mdlName, phIm.Outport(1), phRmsI.Inport(1),  'autorouting', 'on');
add_line(mdlName, phUo.Outport(1), phMulP.Inport(1),  'autorouting', 'on');
add_line(mdlName, phIm.Outport(1), phMulP.Inport(2),  'autorouting', 'on');
add_line(mdlName, phMulP.Outport(1), phMeanP.Inport(1), 'autorouting', 'on');

% Display 显示框
add_block('simulink/Sinks/Display', [mdlName '/Disp_Uo_RMS'], 'Position', [960, 145, 1045, 175]);
add_block('simulink/Sinks/Display', [mdlName '/Disp_Io_RMS'], 'Position', [960, 225, 1045, 255]);
add_block('simulink/Sinks/Display', [mdlName '/Disp_Po_W'],   'Position', [960, 305, 1045, 335]);
add_line(mdlName, phRmsU.Outport(1),  get_param([mdlName '/Disp_Uo_RMS'], 'PortHandles').Inport(1), 'autorouting', 'on');
add_line(mdlName, phRmsI.Outport(1),  get_param([mdlName '/Disp_Io_RMS'], 'PortHandles').Inport(1), 'autorouting', 'on');
add_line(mdlName, phMeanP.Outport(1), get_param([mdlName '/Disp_Po_W'],   'PortHandles').Inport(1), 'autorouting', 'on');

% To Workspace 数据记录
add_to_ws(mdlName, 'Log_Us',     'Us_ts',     [770, 50,  845, 80],  phUs.Outport(1));
add_to_ws(mdlName, 'Log_Uo',     'Uo_ts',     [770, 95,  845, 125], phUo.Outport(1));
add_to_ws(mdlName, 'Log_Io',     'Io_ts',     [770, 385, 845, 415], phIm.Outport(1));
add_to_ws(mdlName, 'Log_G1',     'G1_ts',     [430, 395, 505, 425], phTrig.Outport(1));
add_to_ws(mdlName, 'Log_G2',     'G2_ts',     [430, 440, 505, 470], phTrig.Outport(2));
add_to_ws(mdlName, 'Log_Uo_rms', 'Uo_rms_ts', [960, 190, 1045, 215], phRmsU.Outport(1));
add_to_ws(mdlName, 'Log_Io_rms', 'Io_rms_ts', [960, 265, 1045, 290], phRmsI.Outport(1));
add_to_ws(mdlName, 'Log_Po',     'Po_ts',     [960, 355, 1045, 380], phMeanP.Outport(1));

% 示波器（供用户在 Simulink 界面直观观测）
add_block('simulink/Signal Routing/Mux', [mdlName '/Mux_U'], 'Position', [905, 55, 912, 115], 'Inputs', '2');
add_block('simulink/Sinks/Scope', [mdlName '/Scope_Voltage'], 'Position', [960, 65, 1005, 105]);
phMuxU = get_param([mdlName '/Mux_U'], 'PortHandles');
add_line(mdlName, phUs.Outport(1), phMuxU.Inport(1), 'autorouting', 'on');
add_line(mdlName, phUo.Outport(1), phMuxU.Inport(2), 'autorouting', 'on');
add_line(mdlName, phMuxU.Outport(1), get_param([mdlName '/Scope_Voltage'], 'PortHandles').Inport(1), 'autorouting', 'on');

add_block('simulink/Sinks/Scope', [mdlName '/Scope_Current'], 'Position', [960, 395, 1005, 435]);
add_line(mdlName, phIm.Outport(1), get_param([mdlName '/Scope_Current'], 'PortHandles').Inport(1), 'autorouting', 'on');

%% 触发角控制分支：开环给定 vs PI 功率闭环
if ~isClosedLoop
    add_block('simulink/Sources/Constant', [mdlName '/Alpha_deg'], ...
        'Position', [100, 335, 165, 370], 'Value', 'alpha_deg');
    phAlp = get_param([mdlName '/Alpha_deg'], 'PortHandles');
    add_line(mdlName, phAlp.Outport(1), phTrig.Inport(1), 'autorouting', 'on');
else
    % 功率阶跃参考 P_ref = P_ref_0 + step1 + step2 + step3
    add_block('simulink/Sources/Constant', [mdlName '/P_base'], ...
        'Position', [30, 445, 95, 475], 'Value', 'P_ref_0');
    add_block('simulink/Sources/Step', [mdlName '/P_Step1'], ...
        'Position', [30, 495, 95, 525], 'Time', 'P_step1_time', 'Before', '0', 'After', 'P_step1_delta', 'SampleTime', '0');
    add_block('simulink/Sources/Step', [mdlName '/P_Step2'], ...
        'Position', [30, 545, 95, 575], 'Time', 'P_step2_time', 'Before', '0', 'After', 'P_step2_delta', 'SampleTime', '0');
    add_block('simulink/Sources/Step', [mdlName '/P_Step3'], ...
        'Position', [30, 595, 95, 625], 'Time', 'P_step3_time', 'Before', '0', 'After', 'P_step3_delta', 'SampleTime', '0');
    add_block('simulink/Math Operations/Sum', [mdlName '/Sum_Pref'], ...
        'Position', [145, 495, 175, 565], 'Inputs', '++++');

    phPb = get_param([mdlName '/P_base'], 'PortHandles');
    phS1 = get_param([mdlName '/P_Step1'], 'PortHandles');
    phS2 = get_param([mdlName '/P_Step2'], 'PortHandles');
    phS3 = get_param([mdlName '/P_Step3'], 'PortHandles');
    phSumRef = get_param([mdlName '/Sum_Pref'], 'PortHandles');

    add_line(mdlName, phPb.Outport(1), phSumRef.Inport(1), 'autorouting', 'on');
    add_line(mdlName, phS1.Outport(1), phSumRef.Inport(2), 'autorouting', 'on');
    add_line(mdlName, phS2.Outport(1), phSumRef.Inport(3), 'autorouting', 'on');
    add_line(mdlName, phS3.Outport(1), phSumRef.Inport(4), 'autorouting', 'on');

    % 功率偏差 e = P_meas - P_ref (e<0 时减小 alpha 以增大功率)
    add_block('simulink/Math Operations/Sum', [mdlName '/Error_P'], ...
        'Position', [225, 515, 255, 545], 'Inputs', '+-');
    phErr = get_param([mdlName '/Error_P'], 'PortHandles');
    add_line(mdlName, phMeanP.Outport(1), phErr.Inport(1), 'autorouting', 'on');
    add_line(mdlName, phSumRef.Outport(1), phErr.Inport(2), 'autorouting', 'on');

    % 离散 PI 控制器（带独立限幅抗饱和）
    add_block('simulink/Math Operations/Gain', [mdlName '/Kp_Gain'], ...
        'Position', [310, 485, 365, 515], 'Gain', 'Kp_pi');
    add_block('simulink/Discrete/Discrete-Time Integrator', [mdlName '/Ki_Integrator'], ...
        'Position', [310, 545, 375, 585], ...
        'gainval', 'Ki_pi', ...
        'InitialCondition', 'alpha_init_deg', ...
        'LimitOutput', 'on', ...
        'UpperSaturationLimit', 'alpha_max_deg', ...
        'LowerSaturationLimit', 'alpha_min_deg', ...
        'SampleTime', 'Ts_sim');
    add_block('simulink/Math Operations/Sum', [mdlName '/PI_Sum'], ...
        'Position', [420, 510, 445, 550], 'Inputs', '++');
    add_block('simulink/Discontinuities/Saturation', [mdlName '/Alpha_Limiter'], ...
        'Position', [480, 515, 520, 545], ...
        'UpperLimit', 'alpha_max_deg', ...
        'LowerLimit', 'alpha_min_deg');

    phKp  = get_param([mdlName '/Kp_Gain'], 'PortHandles');
    phKi  = get_param([mdlName '/Ki_Integrator'], 'PortHandles');
    phPIs = get_param([mdlName '/PI_Sum'], 'PortHandles');
    phSat = get_param([mdlName '/Alpha_Limiter'], 'PortHandles');

    add_line(mdlName, phErr.Outport(1), phKp.Inport(1),  'autorouting', 'on');
    add_line(mdlName, phErr.Outport(1), phKi.Inport(1),  'autorouting', 'on');
    add_line(mdlName, phKp.Outport(1),  phPIs.Inport(1), 'autorouting', 'on');
    add_line(mdlName, phKi.Outport(1),  phPIs.Inport(2), 'autorouting', 'on');
    add_line(mdlName, phPIs.Outport(1), phSat.Inport(1), 'autorouting', 'on');

    % 输出送入触发子系统
    add_line(mdlName, phSat.Outport(1), phTrig.Inport(1), 'autorouting', 'on');

    % 记录 P_ref 与 alpha(t)，并接闭环示波器
    add_to_ws(mdlName, 'Log_Pref',  'Pref_ts',  [225, 455, 300, 480], phSumRef.Outport(1));
    add_to_ws(mdlName, 'Log_Alpha', 'Alpha_ts', [565, 515, 640, 545], phSat.Outport(1));

    add_block('simulink/Signal Routing/Mux', [mdlName '/Mux_Power'], 'Position', [710, 465, 717, 515], 'Inputs', '2');
    add_block('simulink/Sinks/Scope', [mdlName '/Scope_Power_Track'], 'Position', [765, 470, 810, 510]);
    phMuxP = get_param([mdlName '/Mux_Power'], 'PortHandles');
    add_line(mdlName, phSumRef.Outport(1), phMuxP.Inport(1), 'autorouting', 'on');
    add_line(mdlName, phMeanP.Outport(1),  phMuxP.Inport(2), 'autorouting', 'on');
    add_line(mdlName, phMuxP.Outport(1), get_param([mdlName '/Scope_Power_Track'], 'PortHandles').Inport(1), 'autorouting', 'on');

    add_block('simulink/Sinks/Scope', [mdlName '/Scope_Alpha'], 'Position', [580, 575, 625, 615]);
    add_line(mdlName, phSat.Outport(1), get_param([mdlName '/Scope_Alpha'], 'PortHandles').Inport(1), 'autorouting', 'on');
end

save_system(mdlName, savePath);
fprintf('已生成模型: %s\n', savePath);
end

%% ========================================================================
function build_trigger_subsystem(subPath, pos)
add_block('simulink/Ports & Subsystems/Subsystem', subPath, 'Position', pos);
% 清空默认连线和模块
Simulink.SubSystem.deleteContents(subPath);

add_block('simulink/Sources/In1',  [subPath '/alpha_deg'], 'Position', [30, 120, 60, 134]);
add_block('simulink/Discontinuities/Saturation', [subPath '/Sat_Alpha'], ...
    'Position', [100, 112, 135, 142], 'LowerLimit', '0', 'UpperLimit', '178');

% 电网同步相位 theta = rem(t * 360 * f0, 360)
add_block('simulink/Sources/Clock', [subPath '/Clock'], 'Position', [30, 35, 60, 55]);
add_block('simulink/Math Operations/Gain', [subPath '/Deg_Per_Sec'], ...
    'Position', [100, 30, 165, 60], 'Gain', '360*f0');
add_block('simulink/Sources/Constant', [subPath '/Period_360'], ...
    'Position', [100, 72, 145, 92], 'Value', '360');
add_block('simulink/Math Operations/Math Function', [subPath '/Rem_360'], ...
    'Position', [200, 35, 240, 75], 'Operator', 'rem');

% 正半周脉冲 g1: (theta >= alpha) & (theta < min(alpha + pulse_width_deg, 180))
add_block('simulink/Sources/Constant', [subPath '/PW_1'], 'Position', [100, 170, 150, 195], 'Value', 'pulse_width_deg');
add_block('simulink/Sources/Constant', [subPath '/Lim_180'], 'Position', [185, 205, 225, 225], 'Value', '180');
add_block('simulink/Math Operations/Sum', [subPath '/Sum_End1'], 'Position', [190, 155, 215, 185], 'Inputs', '++');
add_block('simulink/Math Operations/MinMax', [subPath '/Min_180'], 'Position', [255, 165, 290, 200], 'Function', 'min', 'Inputs', '2');
add_block('simulink/Logic and Bit Operations/Relational Operator', [subPath '/Cmp_G1_Start'], ...
    'Position', [330, 100, 365, 130], 'Operator', '>=');
add_block('simulink/Logic and Bit Operations/Relational Operator', [subPath '/Cmp_G1_End'], ...
    'Position', [330, 155, 365, 185], 'Operator', '<');
add_block('simulink/Logic and Bit Operations/Logical Operator', [subPath '/And_G1'], ...
    'Position', [405, 125, 435, 160], 'Operator', 'AND', 'Inputs', '2');
add_block('simulink/Signal Attributes/Data Type Conversion', [subPath '/Dbl_G1'], ...
    'Position', [470, 128, 520, 158], 'OutDataTypeStr', 'double');
add_block('simulink/Sinks/Out1', [subPath '/g1'], 'Position', [560, 135, 590, 150]);

% 负半周脉冲 g2: (theta >= alpha+180) & (theta < min(alpha+180+pulse_width_deg, 360))
add_block('simulink/Sources/Constant', [subPath '/Off_180'], 'Position', [100, 255, 145, 275], 'Value', '180');
add_block('simulink/Math Operations/Sum', [subPath '/Alpha_Neg'], 'Position', [190, 240, 215, 270], 'Inputs', '++');
add_block('simulink/Math Operations/Sum', [subPath '/Sum_End2'], 'Position', [255, 275, 280, 305], 'Inputs', '++');
add_block('simulink/Sources/Constant', [subPath '/Lim_360'], 'Position', [255, 325, 295, 345], 'Value', '360');
add_block('simulink/Math Operations/MinMax', [subPath '/Min_360'], 'Position', [315, 285, 350, 320], 'Function', 'min', 'Inputs', '2');
add_block('simulink/Logic and Bit Operations/Relational Operator', [subPath '/Cmp_G2_Start'], ...
    'Position', [385, 225, 420, 255], 'Operator', '>=');
add_block('simulink/Logic and Bit Operations/Relational Operator', [subPath '/Cmp_G2_End'], ...
    'Position', [385, 280, 420, 310], 'Operator', '<');
add_block('simulink/Logic and Bit Operations/Logical Operator', [subPath '/And_G2'], ...
    'Position', [450, 250, 480, 285], 'Operator', 'AND', 'Inputs', '2');
add_block('simulink/Signal Attributes/Data Type Conversion', [subPath '/Dbl_G2'], ...
    'Position', [505, 253, 555, 283], 'OutDataTypeStr', 'double');
add_block('simulink/Sinks/Out1', [subPath '/g2'], 'Position', [585, 260, 615, 275]);

% 子系统内部连线
connect_ports(subPath, 'alpha_deg', 1, 'Sat_Alpha', 1);
connect_ports(subPath, 'Clock', 1, 'Deg_Per_Sec', 1);
connect_ports(subPath, 'Deg_Per_Sec', 1, 'Rem_360', 1);
connect_ports(subPath, 'Period_360', 1, 'Rem_360', 2);

% 正半周分支
connect_ports(subPath, 'Sat_Alpha', 1, 'Sum_End1', 1);
connect_ports(subPath, 'PW_1', 1, 'Sum_End1', 2);
connect_ports(subPath, 'Sum_End1', 1, 'Min_180', 1);
connect_ports(subPath, 'Lim_180', 1, 'Min_180', 2);
connect_ports(subPath, 'Rem_360', 1, 'Cmp_G1_Start', 1);
connect_ports(subPath, 'Sat_Alpha', 1, 'Cmp_G1_Start', 2);
connect_ports(subPath, 'Rem_360', 1, 'Cmp_G1_End', 1);
connect_ports(subPath, 'Min_180', 1, 'Cmp_G1_End', 2);
connect_ports(subPath, 'Cmp_G1_Start', 1, 'And_G1', 1);
connect_ports(subPath, 'Cmp_G1_End', 1, 'And_G1', 2);
connect_ports(subPath, 'And_G1', 1, 'Dbl_G1', 1);
connect_ports(subPath, 'Dbl_G1', 1, 'g1', 1);

% 负半周分支
connect_ports(subPath, 'Sat_Alpha', 1, 'Alpha_Neg', 1);
connect_ports(subPath, 'Off_180', 1, 'Alpha_Neg', 2);
connect_ports(subPath, 'Alpha_Neg', 1, 'Sum_End2', 1);
connect_ports(subPath, 'PW_1', 1, 'Sum_End2', 2);
connect_ports(subPath, 'Sum_End2', 1, 'Min_360', 1);
connect_ports(subPath, 'Lim_360', 1, 'Min_360', 2);
connect_ports(subPath, 'Rem_360', 1, 'Cmp_G2_Start', 1);
connect_ports(subPath, 'Alpha_Neg', 1, 'Cmp_G2_Start', 2);
connect_ports(subPath, 'Rem_360', 1, 'Cmp_G2_End', 1);
connect_ports(subPath, 'Min_360', 1, 'Cmp_G2_End', 2);
connect_ports(subPath, 'Cmp_G2_Start', 1, 'And_G2', 1);
connect_ports(subPath, 'Cmp_G2_End', 1, 'And_G2', 2);
connect_ports(subPath, 'And_G2', 1, 'Dbl_G2', 1);
connect_ports(subPath, 'Dbl_G2', 1, 'g2', 1);
end

%% ========================================================================
function add_to_ws(mdlName, blkName, varName, pos, srcPortHandle)
add_block('simulink/Sinks/To Workspace', [mdlName '/' blkName], ...
    'Position', pos, 'VariableName', varName, 'SaveFormat', 'Timeseries');
ph = get_param([mdlName '/' blkName], 'PortHandles');
add_line(mdlName, srcPortHandle, ph.Inport(1), 'autorouting', 'on');
end

function connect_ports(sys, srcBlk, srcIdx, dstBlk, dstIdx)
phSrc = get_param([sys '/' srcBlk], 'PortHandles');
phDst = get_param([sys '/' dstBlk], 'PortHandles');
add_line(sys, phSrc.Outport(srcIdx), phDst.Inport(dstIdx), 'autorouting', 'on');
end

function out = ternary(cond, a, b)
if cond, out = a; else, out = b; end
end

function export_compat(mdlName, outFile)
try
    Simulink.exportToVersion(mdlName, outFile, 'R2022b');
    fprintf('已导出 R2022b 兼容模型: %s\n', outFile);
catch ME
    try
        Simulink.exportToVersion(mdlName, outFile, 'R2022B');
        fprintf('已导出 R2022b 兼容模型: %s\n', outFile);
    catch ME2
        warning('导出 R2022b 兼容版失败 (%s): %s', mdlName, ME2.message);
    end
end
end

function create_or_update_project(rootDir)
prjFile = fullfile(rootDir, 'Heater_AC_Regulator.prj');
try
    if exist(prjFile, 'file')
        proj = openProject(rootDir);
    else
        proj = matlab.project.createProject('Name', 'Heater_AC_Regulator', 'Folder', rootDir);
    end
    addList = {
        fullfile(rootDir, 'scripts', 'init_params.m'),
        fullfile(rootDir, 'scripts', 'calc_theoretical.m'),
        fullfile(rootDir, 'scripts', 'solve_alpha_for_power.m'),
        fullfile(rootDir, 'scripts', 'build_models.m'),
        fullfile(rootDir, 'models', 'AC_Regulator_OpenLoop.slx'),
        fullfile(rootDir, 'models', 'AC_Regulator_ClosedLoop.slx')
    };
    for i = 1:numel(addList)
        if exist(addList{i}, 'file') && isempty(findFile(proj, addList{i}))
            addFile(proj, addList{i});
        end
    end
    addPath(proj, fullfile(rootDir, 'scripts'));
    addPath(proj, fullfile(rootDir, 'models'));
    if exist(fullfile(rootDir, 'scripts', 'init_params.m'), 'file')
        try
            addStartupFile(proj, fullfile(rootDir, 'scripts', 'init_params.m'));
        catch
        end
    end
    close(proj);
    fprintf('已创建/更新 MATLAB Project: %s\n', prjFile);
catch ME
    warning('创建 MATLAB Project 时出现提示: %s', ME.message);
end
end
