function run_all_simulations()
% RUN_ALL_SIMULATIONS 执行单相交流调压加热炉全套仿真、思考题定量验证与高清绘图
% 输出数据: results/data/*.csv
% 输出图片: results/figures/fig3~fig8.png (300 DPI)

rootDir = fileparts(fileparts(mfilename('fullpath')));
cd(rootDir);
addpath(fullfile(rootDir, 'scripts'));
addpath(fullfile(rootDir, 'models'));

dataDir = fullfile(rootDir, 'results', 'data');
figDir  = fullfile(rootDir, 'results', 'figures');
if ~exist(dataDir, 'dir'), mkdir(dataDir); end
if ~exist(figDir, 'dir'), mkdir(figDir); end

mdlOpen   = 'AC_Regulator_OpenLoop';
mdlClosed = 'AC_Regulator_ClosedLoop';
load_system(fullfile(rootDir, 'models', [mdlOpen '.slx']));
load_system(fullfile(rootDir, 'models', [mdlClosed '.slx']));

set(0, 'DefaultAxesFontName', 'Microsoft YaHei');
set(0, 'DefaultTextFontName', 'Microsoft YaHei');

%% ========================================================================
% 实验 A：24.2 Ohm 额定负载开环四典型工况仿真 (2000, 1500, 1000, 500 W)
%% ========================================================================
fprintf('\n=== 实验 A: 24.2 Ohm 开环四工况仿真 ===\n');
init_params();
P_targets = [2000, 1500, 1000, 500];
nPts = numel(P_targets);

tblA = table();
waveA = cell(nPts, 1);

for k = 1:nPts
    P_tgt = P_targets(k);
    alpha_k = solve_alpha_for_power(P_tgt, 24.2, 220);
    assignin('base', 'R_load', 24.2);
    assignin('base', 'alpha_deg', alpha_k);
    simOut = sim(mdlOpen, 'StopTime', '0.16');

    m = analyze_steady_cycle(simOut, 0.12, 0.16, 50);
    [P_th, Uo_th, Io_th, lam_th] = calc_theoretical(alpha_k, 24.2, 220);

    tblA.P_target_W(k,1)  = P_tgt;
    tblA.alpha_deg(k,1)   = round(alpha_k, 2);
    tblA.Uo_th_V(k,1)     = round(Uo_th, 2);
    tblA.Uo_sim_V(k,1)    = round(m.Uo_rms, 2);
    tblA.Io_th_A(k,1)     = round(Io_th, 3);
    tblA.Io_sim_A(k,1)    = round(m.Io_rms, 3);
    tblA.Po_th_W(k,1)     = round(P_th, 2);
    tblA.Po_sim_W(k,1)    = round(m.Po, 2);
    tblA.RelErr_pct(k,1)  = round((m.Po - P_th) / P_th * 100, 2);
    tblA.PF_th(k,1)       = round(lam_th, 4);
    tblA.PF_sim(k,1)      = round(m.PF, 4);
    tblA.THD_i_pct(k,1)   = round(m.THD_i_pct, 2);

    waveA{k} = m;
    fprintf('  P_tgt=%4d W | alpha=%6.2f deg | Uo=%.2f V | Io=%.3f A | Po=%.2f W (err=%.2f%%) | PF=%.4f | THD=%.2f%%\n', ...
        P_tgt, alpha_k, m.Uo_rms, m.Io_rms, m.Po, tblA.RelErr_pct(k), m.PF, m.THD_i_pct);
end
writetable(tblA, fullfile(dataDir, 'openloop_operating_points.csv'));

% 绘制 fig3: 四工况电压电流与触发脉冲波形 (截取 0.12~0.16 s 两周期)
fig3 = figure('Visible', 'off', 'Position', [100, 100, 1200, 760], 'Color', 'w');
for k = 1:nPts
    subplot(2, 2, k);
    w = waveA{k};
    t_ms = (w.t - 0.12) * 1000;
    yyaxis left
    plot(t_ms, w.us, '--', 'Color', [0.6 0.6 0.6], 'LineWidth', 1.0, 'DisplayName', '电源电压 u_s (V)'); hold on;
    plot(t_ms, w.uo, '-',  'Color', [0.0 0.45 0.74], 'LineWidth', 1.6, 'DisplayName', '负载电压 u_o (V)');
    ylabel('电压 (V)', 'FontSize', 10);
    ylim([-360, 360]);

    yyaxis right
    plot(t_ms, w.io, '-', 'Color', [0.85 0.33 0.10], 'LineWidth', 1.4, 'DisplayName', '负载电流 i_o (A)'); hold on;
    plot(t_ms, w.g1 * 12, '-', 'Color', [0.2 0.65 0.2], 'LineWidth', 1.0, 'DisplayName', '脉冲 g_1 (\times12)');
    plot(t_ms, -w.g2 * 12, ':', 'Color', [0.49 0.18 0.56], 'LineWidth', 1.1, 'DisplayName', '脉冲 g_2 (\times-12)');
    ylabel('电流 (A) / 脉冲', 'FontSize', 10);
    ylim([-16, 16]);

    grid on;
    xlim([0, 40]);
    xlabel('时间 (ms, 稳态两周期)', 'FontSize', 10);
    title(sprintf('工况 %d: P_{ref}=%d W, \\alpha=%.2f^{\\circ} (实测 P_o=%.1f W)', ...
        k, tblA.P_target_W(k), tblA.alpha_deg(k), tblA.Po_sim_W(k)), 'FontSize', 11, 'FontWeight', 'bold');
    if k == 1
        legend('Location', 'northeast', 'FontSize', 8);
    end
end
sgtitle('单相交流调压加热炉（R=24.2\Omega）四典型工况稳态波形', 'FontSize', 14, 'FontWeight', 'bold');
exportgraphics(fig3, fullfile(figDir, 'fig3_waveforms_4points.png'), 'Resolution', 300);
close(fig3);

%% ========================================================================
% 实验 B：24.2 Ohm 全范围 P-alpha 扫描与 alpha=90 deg 谐波频谱
%% ========================================================================
fprintf('\n=== 实验 B: 24.2 Ohm 全范围特性扫描 ===\n');
init_params();
alphas_4pts = arrayfun(@(p) solve_alpha_for_power(p, 24.2, 220), [2000, 1500, 1000, 500]);
alphas_sweep = unique([0:10:180, round(alphas_4pts, 2)]);
nS = numel(alphas_sweep);
tblB = table();
fft90 = [];

for k = 1:nS
    a_deg = alphas_sweep(k);
    assignin('base', 'R_load', 24.2);
    assignin('base', 'alpha_deg', a_deg);
    simOut = sim(mdlOpen, 'StopTime', '0.16');
    m = analyze_steady_cycle(simOut, 0.12, 0.16, 50);
    [P_th, Uo_th, ~, lam_th] = calc_theoretical(a_deg, 24.2, 220);

    tblB.alpha_deg(k,1) = round(a_deg, 2);
    tblB.Uo_th_V(k,1)   = round(Uo_th, 2);
    tblB.Uo_sim_V(k,1)  = round(m.Uo_rms, 2);
    tblB.Po_th_W(k,1)   = round(P_th, 2);
    tblB.Po_sim_W(k,1)  = round(m.Po, 2);
    tblB.PF_th(k,1)     = round(lam_th, 4);
    tblB.PF_sim(k,1)    = round(m.PF, 4);
    tblB.THD_i_pct(k,1) = round(m.THD_i_pct, 2);

    if abs(a_deg - 90) < 1e-6
        fft90 = m;
    end
end
writetable(tblB, fullfile(dataDir, 'openloop_sweep_24p2ohm.csv'));

% 绘制 fig4: P-alpha, Uo-alpha, PF-alpha, THD-alpha
fig4 = figure('Visible', 'off', 'Position', [100, 100, 1180, 740], 'Color', 'w');
subplot(2, 2, 1);
plot(tblB.alpha_deg, tblB.Po_th_W, '--k', 'LineWidth', 1.4, 'DisplayName', '理论功率 P_{th}'); hold on;
plot(tblB.alpha_deg, tblB.Po_sim_W, 'o-', 'Color', [0.0 0.45 0.74], 'MarkerSize', 4.5, 'LineWidth', 1.6, 'DisplayName', '仿真功率 P_{sim}');
yline(2000, ':r', '2000 W 上限', 'LineWidth', 1.1, 'LabelHorizontalAlignment', 'left', 'HandleVisibility', 'off');
yline(500,  ':r', '500 W 下限',  'LineWidth', 1.1, 'LabelHorizontalAlignment', 'right', 'HandleVisibility', 'off');
patch([0 alphas_4pts(4) alphas_4pts(4) 0], [500 500 2000 2000], [0.85 0.94 1.0], 'FaceAlpha', 0.35, 'EdgeColor', 'none', 'DisplayName', '0.5~2.0 kW 工作区');
grid on; xlabel('触发延迟角 \alpha (^\circ)'); ylabel('输出有功功率 P_o (W)');
title('(a) 输出功率随触发角变化特性', 'FontWeight', 'bold'); legend('Location', 'northeast', 'FontSize', 8);

subplot(2, 2, 2);
plot(tblB.alpha_deg, tblB.Uo_th_V, '--k', 'LineWidth', 1.4, 'DisplayName', '理论有效值 U_{th}'); hold on;
plot(tblB.alpha_deg, tblB.Uo_sim_V, 's-', 'Color', [0.85 0.33 0.10], 'MarkerSize', 4.5, 'LineWidth', 1.6, 'DisplayName', '仿真有效值 U_{sim}');
grid on; xlabel('触发延迟角 \alpha (^\circ)'); ylabel('负载电压有效值 U_o (V)');
title('(b) 负载输出电压有效值特性', 'FontWeight', 'bold'); legend('Location', 'northeast', 'FontSize', 8);

subplot(2, 2, 3);
plot(tblB.alpha_deg(1:end-1), tblB.PF_th(1:end-1), '--k', 'LineWidth', 1.4, 'DisplayName', '理论功率因数 \lambda_{th}'); hold on;
plot(tblB.alpha_deg(1:end-1), tblB.PF_sim(1:end-1), '^-', 'Color', [0.2 0.65 0.2], 'MarkerSize', 4.5, 'LineWidth', 1.6, 'DisplayName', '仿真功率因数 \lambda_{sim}');
grid on; xlabel('触发延迟角 \alpha (^\circ)'); ylabel('网侧功率因数 \lambda');
title('(c) 输入功率因数随触发角变化特性', 'FontWeight', 'bold'); legend('Location', 'southwest', 'FontSize', 8);

subplot(2, 2, 4);
validIdx = tblB.alpha_deg <= 160;
plot(tblB.alpha_deg(validIdx), tblB.THD_i_pct(validIdx), 'd-', 'Color', [0.49 0.18 0.56], 'MarkerSize', 4.5, 'LineWidth', 1.6);
grid on; xlabel('触发延迟角 \alpha (^\circ)'); ylabel('电流总谐波畸变率 THD_i (%)');
title('(d) 负载电流 THD_i 随触发角变化特性 (\alpha \leq 160^{\circ})', 'FontWeight', 'bold');

sgtitle('单相交流调压加热炉（R=24.2\Omega）全范围移相调功特性曲线', 'FontSize', 14, 'FontWeight', 'bold');
exportgraphics(fig4, fullfile(figDir, 'fig4_power_alpha_curve.png'), 'Resolution', 300);
close(fig4);

% 绘制 fig5: alpha=90 deg 谐波频谱图
fig5 = figure('Visible', 'off', 'Position', [100, 100, 960, 460], 'Color', 'w');
hOrders = 1:25;
hPct = fft90.harmonics_pct(hOrders);
bar(hOrders, hPct, 0.65, 'FaceColor', [0.0 0.45 0.74]);
grid on;
xticks(1:25);
xlabel('谐波次数 h (基波频率 f_0 = 50 Hz)', 'FontSize', 11);
ylabel('各次谐波占基波幅值百分比 (%)', 'FontSize', 11);
title(sprintf('典型工况 \\alpha=90^{\\circ} (P_o \\approx 1.0 kW) 负载电流谐波频谱 (THD_i = %.2f%%)', fft90.THD_i_pct), ...
    'FontSize', 12, 'FontWeight', 'bold');
for hh = [1, 3, 5, 7, 9, 11]
    text(hh, hPct(hh) + 2.5, sprintf('%.1f%%', hPct(hh)), 'HorizontalAlignment', 'center', 'FontSize', 8.5, 'Color', [0.1 0.1 0.1]);
end
ylim([0, max(hPct)*1.15]);
exportgraphics(fig5, fullfile(figDir, 'fig5_fft_spectrum.png'), 'Resolution', 300);
close(fig5);

%% ========================================================================
% 实验 C：PI 功率闭环阶跃跟踪验证 (24.2 Ohm: 500 -> 1200 -> 2000 W)
%% ========================================================================
fprintf('\n=== 实验 C: 24.2 Ohm PI 功率闭环动态跟踪 ===\n');
init_params();
assignin('base', 'R_load', 24.2);
assignin('base', 'alpha_min_deg', 0);
assignin('base', 'alpha_init_deg', 128);
assignin('base', 'P_ref_0', 500);
assignin('base', 'P_step1_time', 0.30); assignin('base', 'P_step1_delta', 700);
assignin('base', 'P_step2_time', 0.60); assignin('base', 'P_step2_delta', 800);
assignin('base', 'P_step3_time', 10.0); assignin('base', 'P_step3_delta', 0);

simC = sim(mdlClosed, 'StopTime', '0.95');
cMetrics24 = extract_closedloop_metrics(simC, [0.20, 0.29; 0.50, 0.59; 0.85, 0.94], [500, 1200, 2000], [0.02, 0.30, 0.60]);

fig6 = figure('Visible', 'off', 'Position', [100, 100, 1080, 740], 'Color', 'w');
subplot(3, 1, 1);
plot(simC.Pref_ts.Time, simC.Pref_ts.Data, '--k', 'LineWidth', 1.5, 'DisplayName', '功率给定 P_{ref}'); hold on;
plot(simC.Po_ts.Time, simC.Po_ts.Data, '-', 'Color', [0.0 0.45 0.74], 'LineWidth', 1.7, 'DisplayName', '实测平均功率 P_o');
grid on; ylabel('功率 (W)'); ylim([0, 2300]);
title('PI 功率闭环阶跃动态响应 (R=24.2\Omega: 500 \rightarrow 1200 \rightarrow 2000 W)', 'FontSize', 12, 'FontWeight', 'bold');
legend('Location', 'southeast');

subplot(3, 1, 2);
plot(simC.Alpha_ts.Time, simC.Alpha_ts.Data, '-', 'Color', [0.85 0.33 0.10], 'LineWidth', 1.6);
grid on; ylabel('触发角 \alpha (^\circ)'); ylim([-5, 135]);
title('PI 控制器自动调节触发角 \alpha(t) 轨迹', 'FontWeight', 'bold');

subplot(3, 1, 3);
plot(simC.Io_ts.Time, simC.Io_ts.Data, '-', 'Color', [0.2 0.6 0.3], 'LineWidth', 1.0);
grid on; xlabel('时间 t (s)'); ylabel('负载电流 i_o (A)');
title('闭环调节过程负载电流包络变化', 'FontWeight', 'bold');
exportgraphics(fig6, fullfile(figDir, 'fig6_closedloop_tracking.png'), 'Resolution', 300);
close(fig6);

%% ========================================================================
% 实验 D：思考题一 — 20 Ohm 电阻丝改造方案定量验证 (限最小触发角 alpha_min)
%% ========================================================================
fprintf('\n=== 实验 D: 20 Ohm 电阻丝改造开环与闭环验证 ===\n');
init_params();
alpha_min_20 = solve_alpha_for_power(2000, 20.0, 220);
alpha_max_20 = solve_alpha_for_power(500,  20.0, 220);
fprintf('20 Ohm 安全触发角窗口: [%.2f, %.2f] deg (全导通功率 %.1f W)\n', alpha_min_20, alpha_max_20, 220^2/20);

tblD = table();
for k = 1:nPts
    P_tgt = P_targets(k);
    a20 = solve_alpha_for_power(P_tgt, 20.0, 220);
    assignin('base', 'R_load', 20.0);
    assignin('base', 'alpha_deg', a20);
    simOut = sim(mdlOpen, 'StopTime', '0.16');
    m = analyze_steady_cycle(simOut, 0.12, 0.16, 50);
    [P_th, Uo_th, Io_th, lam_th] = calc_theoretical(a20, 20.0, 220);

    tblD.P_target_W(k,1) = P_tgt;
    tblD.alpha_deg(k,1)  = round(a20, 2);
    tblD.Uo_sim_V(k,1)   = round(m.Uo_rms, 2);
    tblD.Io_sim_A(k,1)   = round(m.Io_rms, 3);
    tblD.Po_th_W(k,1)    = round(P_th, 2);
    tblD.Po_sim_W(k,1)   = round(m.Po, 2);
    tblD.RelErr_pct(k,1) = round((m.Po - P_th) / P_th * 100, 2);
    tblD.PF_sim(k,1)     = round(m.PF, 4);
    tblD.THD_i_pct(k,1)  = round(m.THD_i_pct, 2);
    fprintf('  [20 Ohm] P_tgt=%4d W | alpha=%6.2f deg | Io=%.3f A | Po=%.2f W | THD=%.2f%%\n', ...
        P_tgt, a20, m.Io_rms, m.Po, m.THD_i_pct);
end
writetable(tblD, fullfile(dataDir, 'openloop_20ohm_points.csv'));

% 20 Ohm 闭环跟踪 + 2300W 过载限幅保护验证
init_params();
assignin('base', 'R_load', 20.0);
assignin('base', 'alpha_min_deg', alpha_min_20);
assignin('base', 'alpha_init_deg', 132);
assignin('base', 'P_ref_0', 500);
assignin('base', 'P_step1_time', 0.25); assignin('base', 'P_step1_delta', 700);  % -> 1200 W
assignin('base', 'P_step2_time', 0.50); assignin('base', 'P_step2_delta', 800);  % -> 2000 W
assignin('base', 'P_step3_time', 0.75); assignin('base', 'P_step3_delta', 300);  % -> 2300 W (越限测试)

simD = sim(mdlClosed, 'StopTime', '1.05');
cMetrics20 = extract_closedloop_metrics(simD, [0.18, 0.24; 0.43, 0.49; 0.68, 0.74; 0.96, 1.04], ...
    [500, 1200, 2000, 2300], [0.02, 0.25, 0.50, 0.75]);

% 汇总闭环指标表
tblCL = [cMetrics24; cMetrics20];
tblCL.Scenario = [repmat("24.2 Ohm 正常闭环", height(cMetrics24), 1); repmat("20.0 Ohm 限角闭环", height(cMetrics20), 1)];
tblCL = movevars(tblCL, 'Scenario', 'Before', 1);
writetable(tblCL, fullfile(dataDir, 'closedloop_metrics.csv'));

% 绘制 fig7: 24.2 vs 20 Ohm 特性对比 & 20 Ohm 限角保护动态响应
fig7 = figure('Visible', 'off', 'Position', [100, 100, 1200, 500], 'Color', 'w');
subplot(1, 2, 1);
aGrid = 0:2:180;
[P24_g, ~] = calc_theoretical(aGrid, 24.2, 220);
[P20_g, ~] = calc_theoretical(aGrid, 20.0, 220);
plot(aGrid, P24_g, '--', 'Color', [0.0 0.45 0.74], 'LineWidth', 1.6, 'DisplayName', '24.2 \Omega 理论曲线'); hold on;
plot(aGrid, P20_g, '-',  'Color', [0.85 0.33 0.10], 'LineWidth', 1.8, 'DisplayName', '20.0 \Omega 理论曲线');
plot(tblD.alpha_deg, tblD.Po_sim_W, 'ko', 'MarkerFaceColor', 'y', 'MarkerSize', 6, 'DisplayName', '20.0 \Omega 仿真验证点');
patch([0 alpha_min_20 alpha_min_20 0], [2000 2000 2500 2500], [1 0.8 0.8], 'FaceAlpha', 0.45, 'EdgeColor', 'r', 'LineStyle', ':', 'DisplayName', sprintf('20\\Omega 过载禁区 (\\alpha < %.2f^{\\circ})', alpha_min_20));
xline(alpha_min_20, '-.r', sprintf('\\alpha_{min}=%.2f^{\\circ}', alpha_min_20), 'LabelVerticalAlignment', 'bottom', 'FontSize', 9, 'HandleVisibility', 'off');
yline(2000, ':k', '2000 W 额定上限', 'LabelHorizontalAlignment', 'left', 'HandleVisibility', 'off');
grid on; xlabel('触发角 \alpha (^\circ)'); ylabel('输出功率 P_o (W)'); ylim([0, 2550]);
title('(a) 20\Omega 与 24.2\Omega P-\alpha 特性及安全限角禁区', 'FontWeight', 'bold');
legend('Location', 'northeast', 'FontSize', 8);

subplot(1, 2, 2);
yyaxis left
plot(simD.Pref_ts.Time, simD.Pref_ts.Data, '--k', 'LineWidth', 1.4, 'DisplayName', '功率指令 P_{ref}'); hold on;
plot(simD.Po_ts.Time, simD.Po_ts.Data, '-', 'Color', [0.0 0.45 0.74], 'LineWidth', 1.7, 'DisplayName', '实测功率 P_o');
ylabel('功率 (W)'); ylim([0, 2500]);
yyaxis right
plot(simD.Alpha_ts.Time, simD.Alpha_ts.Data, '-', 'Color', [0.85 0.33 0.10], 'LineWidth', 1.3, 'DisplayName', '触发角 \alpha(t)');
yline(alpha_min_20, ':r', '\alpha_{min} 钳位', 'FontSize', 8.5, 'HandleVisibility', 'off');
ylabel('触发角 \alpha (^\circ)'); ylim([40, 140]);
grid on; xlabel('时间 t (s)');
title('(b) 20\Omega 闭环跟踪与越限指令(2300W)自动钳位保护', 'FontWeight', 'bold');
legend('Location', 'northwest', 'FontSize', 8);

sgtitle('思考题一：20\Omega 炉丝采用软件限最小触发角方案的定量对比与闭环保护验证', 'FontSize', 13, 'FontWeight', 'bold');
exportgraphics(fig7, fullfile(figDir, 'fig7_20ohm_comparison.png'), 'Resolution', 300);
close(fig7);

%% ========================================================================
% 实验 E：思考题二 — 理论-仿真输出功率差值四因素对照拆解实验
%% ========================================================================
fprintf('\n=== 实验 E: 理论-仿真功率差值对照拆解 ===\n');
testAlphas = round(alphas_4pts, 2);
cases = {
    'C0_基准物理模型(Ts=50us,Vf=0.8V,Ron=0.01,RC=500/250nF)', 50e-6, 0.8, 0.01, 500, 250e-9;
    'C1_细化步长(Ts=5us,其余同基准)',                           5e-6,  0.8, 0.01, 500, 250e-9;
    'C2_理想通态(Ts=5us,Vf=0,Ron=1e-4,保留RC)',               5e-6,  0.0, 1e-4, 500, 250e-9;
    'C3_消除缓冲漏电(Ts=5us,Vf=0,Ron=1e-4,Rs=1e6,Cs=inf)',     5e-6,  0.0, 1e-4, 1e6, inf
};

tblE = table();
rowIdx = 0;
errMatrix = zeros(numel(testAlphas), size(cases, 1));

for ia = 1:numel(testAlphas)
    a_deg = testAlphas(ia);
    [P_th, ~, ~, ~] = calc_theoretical(a_deg, 24.2, 220);
    for ic = 1:size(cases, 1)
        rowIdx = rowIdx + 1;
        init_params();
        assignin('base', 'R_load', 24.2);
        assignin('base', 'alpha_deg', a_deg);
        assignin('base', 'Ts_sim',  cases{ic, 2});
        assignin('base', 'Thy_Vf',  cases{ic, 3});
        assignin('base', 'Thy_Ron', cases{ic, 4});
        assignin('base', 'Thy_Rs',  cases{ic, 5});
        assignin('base', 'Thy_Cs',  cases{ic, 6});

        simOut = sim(mdlOpen, 'StopTime', '0.16');
        m = analyze_steady_cycle(simOut, 0.12, 0.16, 50);
        relErr = (m.Po - P_th) / P_th * 100;
        errMatrix(ia, ic) = relErr;

        tblE.alpha_deg(rowIdx, 1)  = round(a_deg, 2);
        tblE.CaseName(rowIdx, 1)   = string(cases{ic, 1});
        tblE.Po_th_W(rowIdx, 1)    = round(P_th, 2);
        tblE.Po_sim_W(rowIdx, 1)   = round(m.Po, 2);
        tblE.Delta_P_W(rowIdx, 1)  = round(m.Po - P_th, 2);
        tblE.RelErr_pct(rowIdx, 1) = round(relErr, 3);
    end
end
writetable(tblE, fullfile(dataDir, 'error_breakdown.csv'));
disp(tblE);

fig8 = figure('Visible', 'off', 'Position', [100, 100, 1080, 500], 'Color', 'w');
b = bar(errMatrix, 'grouped');
colors = [0.85 0.33 0.10; 0.93 0.69 0.13; 0.0 0.45 0.74; 0.2 0.65 0.2];
for c = 1:4
    b(c).FaceColor = colors(c, :);
end
yline(0, '-k', 'LineWidth', 1.0);
grid on;
xticklabels({sprintf('\\alpha=0^{\\circ} (2000W)'), sprintf('\\alpha=%.2f^{\\circ} (1500W)', testAlphas(2)), sprintf('\\alpha=90^{\\circ} (1000W)'), sprintf('\\alpha=%.2f^{\\circ} (500W)', testAlphas(4))});
ylabel('相对误差 (P_{sim} - P_{th}) / P_{th} (%)', 'FontSize', 11);
title('思考题二：理论与仿真功率差值的逐因素控制变量拆解验证', 'FontSize', 12, 'FontWeight', 'bold');
legend({'C0 基准物理模型 (T_s=50\mus)', 'C1 细化步长 (T_s=5\mus)', 'C2 消除 V_f 与 R_{on}', 'C3 消除 RC 缓冲漏电流 (残差 \approx 0)'}, ...
    'Location', 'southwest', 'FontSize', 9);
exportgraphics(fig8, fullfile(figDir, 'fig8_error_breakdown.png'), 'Resolution', 300);
close(fig8);

close_system(mdlOpen, 0);
close_system(mdlClosed, 0);
fprintf('\n=== run_all_simulations 全部执行完成 ===\n');
end

%% ========================================================================
function m = analyze_steady_cycle(simOut, tStart, tEnd, f0)
t  = simOut.tout;
us = simOut.Us_ts.Data;
uo = simOut.Uo_ts.Data;
io = simOut.Io_ts.Data;
g1 = simOut.G1_ts.Data;
g2 = simOut.G2_ts.Data;

mask = (t >= tStart) & (t <= tEnd);
tw = t(mask);
usw = us(mask);
uow = uo(mask);
iow = io(mask);
g1w = g1(mask);
g2w = g2(mask);
dt_span = tw(end) - tw(1);

m.t  = tw;
m.us = usw;
m.uo = uow;
m.io = iow;
m.g1 = g1w;
m.g2 = g2w;

m.Us_rms = sqrt(trapz(tw, usw.^2) / dt_span);
m.Uo_rms = sqrt(trapz(tw, uow.^2) / dt_span);
m.Io_rms = sqrt(trapz(tw, iow.^2) / dt_span);
m.Po     = trapz(tw, uow .* iow) / dt_span;
S        = m.Us_rms * m.Io_rms;
if S > 1e-6
    m.PF = min(max(m.Po / S, 0), 1);
else
    m.PF = 0;
end

% FFT 计算（均匀重采样到整周期采样点数，避免非整周期栅栏泄漏）
dt_nom = tw(2) - tw(1);
N_cyc = round((tEnd - tStart) * f0);
N_fft = round((tEnd - tStart) / dt_nom);
t_uni = linspace(tStart, tEnd, N_fft + 1);
t_uni(end) = [];
i_uni = interp1(tw, iow, t_uni, 'linear', 'extrap');

Y = fft(i_uni);
L = numel(i_uni);
P2 = abs(Y / L);
P1 = P2(1:floor(L/2)+1);
P1(2:end-1) = 2 * P1(2:end-1);

idx_fund = N_cyc + 1;
I1 = P1(idx_fund);
maxH = 40;
hMag = zeros(1, maxH);
for h = 1:maxH
    idx_h = h * N_cyc + 1;
    if idx_h <= numel(P1)
        hMag(h) = P1(idx_h);
    end
end
if I1 > 1e-6
    m.THD_i_pct = sqrt(sum(hMag(2:end).^2)) / I1 * 100;
    m.harmonics_pct = hMag / I1 * 100;
else
    m.THD_i_pct = 0;
    m.harmonics_pct = zeros(1, maxH);
end
end

%% ========================================================================
function tbl = extract_closedloop_metrics(simRes, steadyWin, targets, stepTimes)
t = simRes.Po_ts.Time;
p = simRes.Po_ts.Data;
a = interp1(simRes.Alpha_ts.Time, simRes.Alpha_ts.Data, t, 'previous', 'extrap');

n = numel(targets);
tbl = table();
for i = 1:n
    mask = (t >= steadyWin(i, 1)) & (t <= steadyWin(i, 2));
    p_ss = mean(p(mask));
    a_ss = mean(a(mask));
    t0 = stepTimes(i);
    if i < n
        t_end = stepTimes(i+1) - 0.005;
    else
        t_end = t(end);
    end
    segMask = (t >= t0) & (t <= t_end);
    tSeg = t(segMask) - t0;
    pSeg = p(segMask);
    pMax = max(pSeg);
    overshoot = max(0, (pMax - p_ss) / max(p_ss, 1) * 100);

    % 2% 稳态带调节时间
    outBand = find(abs(pSeg - p_ss) > 0.02 * max(p_ss, 100), 1, 'last');
    if isempty(outBand)
        ts_val = 0;
    else
        ts_val = tSeg(outBand);
    end

    tbl.Stage(i, 1)           = i;
    tbl.P_ref_W(i, 1)         = targets(i);
    tbl.Po_steady_W(i, 1)     = round(p_ss, 2);
    tbl.SteadyErr_pct(i, 1)   = round((p_ss - targets(i)) / targets(i) * 100, 2);
    tbl.Alpha_steady_deg(i,1) = round(a_ss, 2);
    tbl.SettlingTime_s(i, 1)  = round(ts_val, 3);
    tbl.Overshoot_pct(i, 1)   = round(overshoot, 2);
end
end
