function alpha_deg = solve_alpha_for_power(P_target, R_ohm, U_rms)
% SOLVE_ALPHA_FOR_POWER 根据目标有功功率反解单相交流调压触发角 (deg)

if nargin < 3 || isempty(U_rms)
    U_rms = 220;
end

P_max = U_rms^2 / R_ohm;
if P_target >= P_max - 1e-6
    alpha_deg = 0;
    return;
end
if P_target <= 1e-6
    alpha_deg = 180;
    return;
end

target_ratio = P_target / P_max;
obj = @(a) (1 - a / pi + sin(2 * a) / (2 * pi)) - target_ratio;
alpha_rad = fzero(obj, [0, pi]);
alpha_deg = rad2deg(alpha_rad);
end
