
clc;
clear;
close all;

load(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_Data_AFE.mat'));
load(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_DSP.mat'));

%% 1. Parameters

WL = 10;
FL = 7;
Q  = 2^FL;

levels = [-1 -1/3 1/3 1];

gray = [0 0;
        0 1;
        1 1;
        1 0];

x = tx_sym(:);
r = double(adc_code(:));

M = length(idx);

target = x(idx);

[~,ref] = min(abs(target-levels),[],2);

%% 2. Fixed-point coefficient quantization

wm_q = round(w_main*Q);
wp_q = round(w_para*Q);
cd_q = round(c_dfe*Q);

wm_q = min(max(wm_q,-512),511);
wp_q = min(max(wp_q,-512),511);
cd_q = min(max(cd_q,-512),511);

%% 3. Two-term CSD coefficient approximation

% Integer representation of powers of two
% Q7 coefficient resolution

powers = 2.^(0:8);

terms = [0 powers -powers];

[A,B] = ndgrid(terms,terms);

csd_values = unique(A(:)+B(:));

csd_values = csd_values( ...
    csd_values >= -512 & ...
    csd_values <= 511);

wm_csd = zeros(size(wm_q));
wp_csd = zeros(size(wp_q));

for k = 1:length(wm_q)

    [~,j] = min(abs( ...
        w_main(k)*Q-csd_values));

    wm_csd(k) = csd_values(j);

end

for k = 1:length(wp_q)

    [~,j] = min(abs( ...
        w_para(k)*Q-csd_values));

    wp_csd(k) = csd_values(j);

end

%% 4. Display coefficient comparison

disp('Main FFE coefficients');

disp(table((-3:8)', ...
    w_main,wm_q/Q,wm_csd/Q, ...
    'VariableNames', ...
    {'Tap','Float','Fixed','CSD'}));

disp('Parallel FFE coefficients');

disp(table((-1:2)', ...
    w_para,wp_q/Q,wp_csd/Q, ...
    'VariableNames', ...
    {'Tap','Float','Fixed','CSD'}));

disp('DFE coefficients');

disp(cd_q.'/Q);

%% 5. Construct integer ADC input matrices

Xm = zeros(M,12);
Xp = zeros(M,4);

tap_main = -3:8;
tap_para = -1:2;

for k = 1:12
    Xm(:,k) = r(idx-tap_main(k));
end

for k = 1:4
    Xp(:,k) = r(idx-tap_para(k));
end

%% 6. Integer FFE arithmetic

% ADC: Q5
% Coefficient: Q7
% Product: Q12
% Output: Q7

ym_fixed = floor((Xm*wm_q)/32);
yp_fixed = floor((Xp*wp_q)/32);

ym_csd = floor((Xm*wm_csd)/32);
yp_csd = floor((Xp*wp_csd)/32);

% Count overflow before saturation

fprintf('Main fixed overflow = %d\n', ...
    nnz(ym_fixed > 511 | ym_fixed < -512));

fprintf('Main CSD overflow = %d\n', ...
    nnz(ym_csd > 511 | ym_csd < -512));

fprintf('Parallel fixed overflow = %d\n', ...
    nnz(yp_fixed > 511 | yp_fixed < -512));

fprintf('Parallel CSD overflow = %d\n', ...
    nnz(yp_csd > 511 | yp_csd < -512));

% Signed 10-bit saturation

ym_fixed = min(max(ym_fixed,-512),511);
yp_fixed = min(max(yp_fixed,-512),511);

ym_csd = min(max(ym_csd,-512),511);
yp_csd = min(max(yp_csd,-512),511);

%% 7. Fixed-point PU-DFE

[dec_fixed,z_fixed,region_fixed] = ...
    pu_dfe_integer(ym_fixed,yp_fixed,cd_q,Q);

[dec_csd,z_csd,region_csd] = ...
    pu_dfe_integer(ym_csd,yp_csd,cd_q,Q);

%% 8. Performance comparison

decisions = [dec_pu,dec_fixed,dec_csd];

names = {'Floating-point PU-DFE', ...
         'Fixed-point PU-DFE', ...
         'Fixed-point CSD PU-DFE'};

ref_bits = gray(ref(test),:);

BER = zeros(3,1);
SER = zeros(3,1);

fprintf('\n===== Fixed-point Performance =====\n');

for k = 1:3

    d = decisions(test,k);

    out_bits = gray(d,:);

    BER(k) = nnz(out_bits ~= ref_bits) ...
             /numel(ref_bits);

    SER(k) = mean(d ~= ref(test));

    fprintf('%-26s BER = %.6e, SER = %.6e\n', ...
        names{k},BER(k),SER(k));

end

fprintf('\nFloat / Fixed mismatches = %d\n', ...
    nnz(dec_pu(test) ~= dec_fixed(test)));

fprintf('Float / CSD mismatches = %d\n', ...
    nnz(dec_pu(test) ~= dec_csd(test)));

%% 9. Quantization error

mse_fixed = mean( ...
    (z_pu(test)-z_fixed(test)/Q).^2);

mse_csd = mean( ...
    (z_pu(test)-z_csd(test)/Q).^2);

fprintf('Fixed-point MSE = %.6e\n',mse_fixed);
fprintf('CSD MSE = %.6e\n',mse_csd);

%% 10. Partial decision error rate

pder = zeros(2,1);

regions = [region_fixed,region_csd];

for k = 1:2

    err = false(M,1);

    for n = 1:M

        err(n) = ~ismember(ref(n), ...
            candidate_table(regions(n,k),:));

    end

    pder(k) = mean(err(test));

end

fprintf('Fixed-point PDER = %.6e\n',pder(1));
fprintf('CSD PDER = %.6e\n',pder(2));

%% 11. Coefficient comparison

red = [0.7 0 0];

figure('Color','w');

subplot(2,1,1);

stem(tap_main,w_main,'k','filled');
hold on;

stem(tap_main,wm_csd/Q, ...
    'Color',red,'LineWidth',1.5);

grid on;
title('Main FFE Coefficient Optimization');
xlabel('Tap Index');
ylabel('Coefficient');
legend('Floating-point','CSD');

subplot(2,1,2);

stem(tap_para,w_para,'k','filled');
hold on;

stem(tap_para,wp_csd/Q, ...
    'Color',red,'LineWidth',1.5);

grid on;
title('Parallel FFE Coefficient Optimization');
xlabel('Tap Index');
ylabel('Coefficient');
legend('Floating-point','CSD');

%% 12. Output distribution

figure('Color','w');

edges = -1.5:0.025:1.5;

subplot(3,1,1);

histogram(z_pu(test),edges, ...
    'Normalization','pdf', ...
    'FaceColor',red);

grid on;
title('Floating-point PU-DFE');
ylabel('PDF');

subplot(3,1,2);

histogram(z_fixed(test)/Q,edges, ...
    'Normalization','pdf', ...
    'FaceColor',red);

grid on;
title('10-bit Fixed-point PU-DFE');
ylabel('PDF');

subplot(3,1,3);

histogram(z_csd(test)/Q,edges, ...
    'Normalization','pdf', ...
    'FaceColor',red);

grid on;
title('10-bit Fixed-point + CSD PU-DFE');
xlabel('Normalized Amplitude');
ylabel('PDF');

%% 13. Save RTL design parameters

save(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_FIXED.mat'), ...
    'wm_q','wp_q','cd_q', ...
    'wm_csd','wp_csd', ...
    'WL','FL','Q', ...
    'BER','SER','pder', ...
    'dec_fixed','dec_csd', ...
    'ym_fixed','yp_fixed', ...
    'ym_csd','yp_csd', ...
    'z_fixed','z_csd', ...
    'mse_fixed','mse_csd');

disp('Fixed-point model completed.');

%% Local function: Integer PU-DFE

function [dec,z,region] = ...
    pu_dfe_integer(ym,yp,c,Q)

    M = length(ym);

    levels = [-Q,-round(Q/3), ...
                  round(Q/3),Q];

    threshold = round(Q/3);

    region = 2*ones(M,1);

    region(yp < -threshold) = 1;
    region(yp >  threshold) = 3;

    LUT = [1 2;
           3 2;
           3 4];

    dec = zeros(M,1);
    z   = zeros(M,1);

    % Initialization without reference symbols

    [~,dec(1)] = min(abs(ym(1)-levels));
    [~,dec(2)] = min(abs(ym(2)-levels));

    z(1:2) = ym(1:2);

    for n = 3:M

        set1 = LUT(region(n-1),:);
        set2 = LUT(region(n-2),:);

        candidate = zeros(2,2);
        decision  = zeros(2,2);

        for i = 1:2
            for j = 1:2

                feedback = ...
                    c(1)*levels(set1(i)) + ...
                    c(2)*levels(set2(j));

                feedback = floor(feedback/Q);

                candidate(i,j) = ym(n)-feedback;

                [~,decision(i,j)] = min( ...
                    abs(candidate(i,j)-levels));

            end
        end

        s1 = mod(dec(n-1)-1,2)+1;
        s2 = mod(dec(n-2)-1,2)+1;

        z(n)   = candidate(s1,s2);
        dec(n) = decision(s1,s2);

    end

end
