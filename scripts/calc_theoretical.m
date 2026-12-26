function [P_th, Uo_th, Io_th, lambda_th] = calc_theoretical(alpha_deg, R_ohm, U_rms)
% CALC_THEORETICAL 计算单相交流调压纯阻性负载理论电气指标
% 输入:
%   alpha_deg : 触发延迟角 (deg), 支持标量或向量
%   R_ohm     : 炉丝电阻 (Ohm)
%   U_rms     : 电源电压有效值 (V), 默认 220
% 输出:
%   P_th      : 理论输出有功功率 (W)
%   Uo_th     : 理论负载输出电压有效值 (V)
%   Io_th     : 理论负载电流有效值 (A)
%   lambda_th : 理论输入功率因数

if nargin < 3 || isempty(U_rms)
    U_rms = 220;
end

alpha_rad = deg2rad(alpha_deg);
ratio = 1 - alpha_rad ./ pi + sin(2 .* alpha_rad) ./ (2 * pi);
ratio = max(ratio, 0);

Uo_th = U_rms .* sqrt(ratio);
Io_th = Uo_th ./ R_ohm;
P_th  = (U_rms.^2 ./ R_ohm) .* ratio;
lambda_th = sqrt(ratio);
end
