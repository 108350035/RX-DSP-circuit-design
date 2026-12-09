
clc;
clear;
close all;

%% ============================================================
%  PAM4 RX Code 16
%  BER / PDER vs. ADC Input Noise
%
%  56 Gb/s PAM4 ADC-Based Receiver
%  Channel Loss : 30 dB @ 14 GHz
%  CTLE Peaking  : 15 dB
%  ADC           : 6-bit
%  Main FFE      : 12-tap CSD
%  Parallel FFE  : 4-tap CSD
%  DFE           : 2-tap
%
%  Fixed coefficients, no retraining during noise sweep
%% ============================================================

%% 1. Load existing data

AFE = load(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_Data_AFE.mat'));
DSP = load(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_DSP.mat'));
FIX = load(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_FIXED.mat'));

x = double(AFE.tx_sym(:));

% Analog signal before ADC noise and quantization
rx_clean = double(AFE.rx_analog_ffe(:));

N = length(x);
Ntrain = AFE.Ntrain;

assert(length(rx_clean) == N, ...
    'TX and analog signal lengths do not match.');

assert(all(isfinite(rx_clean)), ...
    'Invalid analog input data.');

%% 2. System parameters

Rb = 56e9;
Rs = Rb/2;

Nbit = 6;

ADC_FSR = 0.8;
ADC_LSB = ADC_FSR/(2^Nbit);

ADC_MIN = -32;
ADC_MAX = 31;

WL = 10;
FL = 7;
Q = 2^FL;

DSP_MIN = -512;
DSP_MAX = 511;

% PAM4 levels
levels = [-128 -43 43 128];

% Gray code mapping
gray = [
    0 0;
    0 1;
    1 1;
    1 0
];

% FFE tap positions
tap_main = -3:8;
tap_para = -1:2;

% Partial decision candidate table
% Column 1: binary LSB = 0
% Column 2: binary LSB = 1
candidate_table = [
    1 2;
    3 2;
    3 4
];

%% 3. Load fixed-point coefficients

wm = double(FIX.wm_csd(:));
wp = double(FIX.wp_csd(:));
cd = double(FIX.cd_q(:));

assert(numel(wm) == 12);
assert(numel(wp) == 4);
assert(numel(cd) == 2);

% Verify current RTL coefficients

wm_expected = [
    -4 14 -56 192 40 -48 ...
    -8 -3 0 -1 -1 -1
]';

wp_expected = [-56 192 -9 7]';

cd_expected = [25 -34]';

assert(isequal(wm, wm_expected), ...
    'Main FFE coefficients are not the latest version.');

assert(isequal(wp, wp_expected), ...
    'Parallel FFE coefficients are not the latest version.');

assert(isequal(cd, cd_expected), ...
    'DFE coefficients are not the latest version.');

%% 4. Independent FFE-only baseline

% Use independently trained FFE coefficients.
% Do not use the jointly optimized Main FFE alone.

w_ffe_float = double(DSP.w_ffe(:));

assert(numel(w_ffe_float) == 12, ...
    'FFE-only coefficient length error.');

% Quantize to two-term CSD, same as hardware FFE

powers = 2.^(0:8);

terms = [0 powers -powers];

[A,B] = ndgrid(terms,terms);

csd_values = unique(A(:)+B(:));

csd_values = csd_values( ...
    csd_values >= DSP_MIN & ...
    csd_values <= DSP_MAX);

wf = zeros(12,1);

for k = 1:12

    target = w_ffe_float(k)*Q;

    [~,p] = min(abs(csd_values-target));

    wf(k) = csd_values(p);

end

%% 5. Symbol alignment

idx = (9:N-3)';

Nvalid = length(idx);

target = x(idx);

% Reference symbol index: 1, 2, 3, 4

[~,ref] = min( ...
    abs(bsxfun(@minus, ...
    target,[-1 -1/3 1/3 1])), ...
    [],2);

% Exclude training and initial transient

test = idx > Ntrain+16;

Ntest = sum(test);

assert(Ntest > 0, ...
    'No valid test symbols.');

%% 6. Noise sweep settings

Noise_mVrms = [
    1 3 5 7.5 10 15 20 25 30 40 50
];

Noise_rms = Noise_mVrms*1e-3;

Nnoise = length(Noise_rms);

% Independent Gaussian noise realizations
% Increase this number for better statistics.

Ntrial = 10;

Nsymbols_total = Ntest*Ntrial;
Nbits_total = 2*Nsymbols_total;

rng(2026,'twister');

% Reuse identical noise realizations at each noise level.
% All equalizer architectures see the same ADC samples.

noise_bank = randn(N,Ntrial);

%% 7. Allocate result arrays

BER_FFE  = zeros(Nnoise,1);
BER_FULL = zeros(Nnoise,1);
BER_PU   = zeros(Nnoise,1);

SER_FFE  = zeros(Nnoise,1);
SER_FULL = zeros(Nnoise,1);
SER_PU   = zeros(Nnoise,1);

PDER = zeros(Nnoise,1);

Mismatch_FULL_PU = zeros(Nnoise,1);

ClipRate = zeros(Nnoise,1);

MSE_FFE  = zeros(Nnoise,1);
MSE_FULL = zeros(Nnoise,1);
MSE_PU   = zeros(Nnoise,1);

BitErr_FFE  = zeros(Nnoise,1);
BitErr_FULL = zeros(Nnoise,1);
BitErr_PU   = zeros(Nnoise,1);

SymErr_FFE  = zeros(Nnoise,1);
SymErr_FULL = zeros(Nnoise,1);
SymErr_PU   = zeros(Nnoise,1);

PartialErr = zeros(Nnoise,1);

%% 8. Display system information

fprintf('\n');
fprintf('============================================\n');
fprintf(' PAM4 RX ADC Input Noise Sweep\n');
fprintf('============================================\n');

fprintf('Data rate       = %.2f Gb/s\n',Rb/1e9);
fprintf('Symbol rate     = %.2f Gbaud\n',Rs/1e9);
fprintf('ADC resolution  = %d bit\n',Nbit);
fprintf('ADC FSR         = %.1f mVppd\n',ADC_FSR*1e3);
fprintf('ADC LSB         = %.2f mV\n',ADC_LSB*1e3);
fprintf('DSP word length = %d bit\n',WL);
fprintf('Fraction length = %d bit\n',FL);

fprintf('Test symbols/trial = %d\n',Ntest);
fprintf('Number of trials   = %d\n',Ntrial);
fprintf('Total test symbols = %d\n',Nsymbols_total);
fprintf('Total test bits    = %d\n',Nbits_total);

fprintf('\nMain FFE CSD:\n');
disp(wm.');

fprintf('Parallel FFE CSD:\n');
disp(wp.');

fprintf('DFE coefficients:\n');
disp(cd.');

fprintf('FFE-only CSD:\n');
disp(wf.');

fprintf('============================================\n');

%% 9. Noise sweep

for m = 1:Nnoise

    sigma = Noise_rms(m);

    biterr_ffe  = 0;
    biterr_full = 0;
    biterr_pu   = 0;

    symerr_ffe  = 0;
    symerr_full = 0;
    symerr_pu   = 0;

    partial_error = 0;
    mismatch = 0;

    clip_count = 0;

    mse_ffe_sum  = 0;
    mse_full_sum = 0;
    mse_pu_sum   = 0;

    for trial = 1:Ntrial

        %% 9.1 Add ADC input noise

        adc_noise = sigma*noise_bank(:,trial);

        adc_in = rx_clean + adc_noise;

        %% 9.2 ADC quantization

        adc_raw = round(adc_in/ADC_LSB);

        clip_count = clip_count + ...
            sum(adc_raw < ADC_MIN | ...
                adc_raw > ADC_MAX);

        adc_code = min( ...
            max(adc_raw,ADC_MIN),ADC_MAX);

        r = double(adc_code(:));

        %% 9.3 Construct FFE input matrices

        Xm = zeros(Nvalid,12);
        Xp = zeros(Nvalid,4);

        for k = 1:12

            Xm(:,k) = r(idx-tap_main(k));

        end

        for k = 1:4

            Xp(:,k) = r(idx-tap_para(k));

        end

        %% 9.4 Fixed-point FFE

        % ADC: Q5
        % Coefficients: Q7
        % Product: Q12
        % FFE output: Q7
        %
        % floor(.../32) matches arithmetic right shift.

        ym = floor((Xm*wm)/32);

        yp = floor((Xp*wp)/32);

        yf = floor((Xm*wf)/32);

        % 10-bit saturation

        ym = min(max(ym,DSP_MIN),DSP_MAX);

        yp = min(max(yp,DSP_MIN),DSP_MAX);

        yf = min(max(yf,DSP_MIN),DSP_MAX);

        %% 9.5 FFE-only decision

        dec_ffe = pam4_slicer(yf);

        %% 9.6 Partial decision regions

        region = 2*ones(Nvalid,1);

        region(yp < -43) = 1;

        region(yp > 43) = 3;

        %% 9.7 Calculate PDER

        allowed1 = candidate_table(region,1);

        allowed2 = candidate_table(region,2);

        excluded = ...
            ref ~= allowed1 & ...
            ref ~= allowed2;

        partial_error = partial_error + ...
            sum(excluded(test));

        %% 9.8 Fully Unrolled DFE

        [dec_full,z_full] = ...
            full_dfe_integer(ym,cd,levels,Q);

        %% 9.9 Partially Unrolled DFE

        [dec_pu,z_pu] = ...
            pu_dfe_integer( ...
                ym,region,cd,levels,Q, ...
                candidate_table);

        %% 9.10 Symbol Error Rate

        symerr_ffe = symerr_ffe + ...
            sum(dec_ffe(test) ~= ref(test));

        symerr_full = symerr_full + ...
            sum(dec_full(test) ~= ref(test));

        symerr_pu = symerr_pu + ...
            sum(dec_pu(test) ~= ref(test));

        %% 9.11 Bit Error Rate

        ref_bits = gray(ref(test),:);

        bits_ffe = gray(dec_ffe(test),:);

        bits_full = gray(dec_full(test),:);

        bits_pu = gray(dec_pu(test),:);

        biterr_ffe = biterr_ffe + ...
            nnz(bits_ffe ~= ref_bits);

        biterr_full = biterr_full + ...
            nnz(bits_full ~= ref_bits);

        biterr_pu = biterr_pu + ...
            nnz(bits_pu ~= ref_bits);

        %% 9.12 Full DFE / PU-DFE mismatch

        mismatch = mismatch + ...
            sum(dec_full(test) ~= dec_pu(test));

        %% 9.13 Equalization MSE

        mse_ffe_sum = mse_ffe_sum + ...
            sum((yf(test)/Q-target(test)).^2);

        mse_full_sum = mse_full_sum + ...
            sum((z_full(test)/Q-target(test)).^2);

        mse_pu_sum = mse_pu_sum + ...
            sum((z_pu(test)/Q-target(test)).^2);

    end

    %% 9.14 Store results

    BitErr_FFE(m)  = biterr_ffe;
    BitErr_FULL(m) = biterr_full;
    BitErr_PU(m)   = biterr_pu;

    SymErr_FFE(m)  = symerr_ffe;
    SymErr_FULL(m) = symerr_full;
    SymErr_PU(m)   = symerr_pu;

    PartialErr(m) = partial_error;

    BER_FFE(m)  = biterr_ffe/Nbits_total;
    BER_FULL(m) = biterr_full/Nbits_total;
    BER_PU(m)   = biterr_pu/Nbits_total;

    SER_FFE(m)  = symerr_ffe/Nsymbols_total;
    SER_FULL(m) = symerr_full/Nsymbols_total;
    SER_PU(m)   = symerr_pu/Nsymbols_total;

    PDER(m) = partial_error/Nsymbols_total;

    Mismatch_FULL_PU(m) = ...
        mismatch/Nsymbols_total;

    ClipRate(m) = clip_count/(N*Ntrial);

    MSE_FFE(m)  = mse_ffe_sum/Nsymbols_total;
    MSE_FULL(m) = mse_full_sum/Nsymbols_total;
    MSE_PU(m)   = mse_pu_sum/Nsymbols_total;

    %% 9.15 Display current result

    fprintf('\nNoise = %6.2f mVrms\n', ...
        Noise_mVrms(m));

    fprintf('FFE BER      = %.8e\n',BER_FFE(m));
    fprintf('Full DFE BER = %.8e\n',BER_FULL(m));
    fprintf('PU-DFE BER   = %.8e\n',BER_PU(m));

    fprintf('PDER         = %.8e\n',PDER(m));

    fprintf('Full/PU diff = %.8e\n', ...
        Mismatch_FULL_PU(m));

    fprintf('ADC clipping = %.6f %%\n', ...
        100*ClipRate(m));

end

%% 10. Zero-error plotting treatment

% A logarithmic axis cannot display zero.
%
% Zero observed errors are plotted using the
% approximate one-sided 95% upper bound.
%
% This is an IID-based reference, not a proven
% BER bound for correlated DFE error sequences.

BER_floor = 1-0.05^(1/Nbits_total);

PDER_floor = 1-0.05^(1/Nsymbols_total);

BER_FFE_plot  = BER_FFE;
BER_FULL_plot = BER_FULL;
BER_PU_plot   = BER_PU;

PDER_plot = PDER;

BER_FFE_plot(BER_FFE == 0) = BER_floor;

BER_FULL_plot(BER_FULL == 0) = BER_floor;

BER_PU_plot(BER_PU == 0) = BER_floor;

PDER_plot(PDER == 0) = PDER_floor;

%% 11. Plot settings

red = [0.65 0.05 0.12];

blue = [0.05 0.30 0.65];

gray_color = [0.35 0.35 0.35];

LW = 2.2;
MS = 7;
FS = 13;

%% 12. BER vs. ADC Input Noise

figure('Color','w', ...
    'Position',[100 100 900 650]);

semilogy(Noise_mVrms,BER_FFE_plot, ...
    '-s', ...
    'Color',gray_color, ...
    'LineWidth',LW, ...
    'MarkerSize',MS);

hold on;

semilogy(Noise_mVrms,BER_FULL_plot, ...
    '--^', ...
    'Color',blue, ...
    'LineWidth',LW, ...
    'MarkerSize',MS);

semilogy(Noise_mVrms,BER_PU_plot, ...
    '-o', ...
    'Color',red, ...
    'LineWidth',LW, ...
    'MarkerSize',MS);

% Mark zero observed errors with downward triangles

semilogy( ...
    Noise_mVrms(BER_FFE == 0), ...
    BER_FFE_plot(BER_FFE == 0), ...
    'v','Color',gray_color, ...
    'MarkerSize',9, ...
    'LineWidth',1.5, ...
    'HandleVisibility','off');

semilogy( ...
    Noise_mVrms(BER_FULL == 0), ...
    BER_FULL_plot(BER_FULL == 0), ...
    'v','Color',blue, ...
    'MarkerSize',9, ...
    'LineWidth',1.5, ...
    'HandleVisibility','off');

semilogy( ...
    Noise_mVrms(BER_PU == 0), ...
    BER_PU_plot(BER_PU == 0), ...
    'v','Color',red, ...
    'MarkerSize',9, ...
    'LineWidth',1.5, ...
    'HandleVisibility','off');

yline(BER_floor,':k', ...
    'Zero-error reference', ...
    'HandleVisibility','off');

grid on;
grid minor;
box on;

xlabel('ADC Input Noise (mVrms)');
ylabel('Bit Error Rate (BER)');

title('BER vs. ADC Input Noise');

legend( ...
    '12-tap FFE Only', ...
    'FFE + Fully Unrolled DFE', ...
    'FFE + Partially Unrolled DFE', ...
    'Location','northwest');

xlim([0 max(Noise_mVrms)+2]);

ylim([10^floor(log10(BER_floor/2)) 1]);

set(gca, ...
    'FontName','Arial', ...
    'FontSize',FS, ...
    'LineWidth',1.1);

print(gcf, ...
    fullfile(fileparts(fileparts(mfilename('fullpath'))),'06_FIGURE','BER_vs_ADC_Input_Noise.png'), ...
    '-dpng','-r300');

%% 13. PDER vs. ADC Input Noise

figure('Color','w', ...
    'Position',[150 150 900 650]);

semilogy(Noise_mVrms,PDER_plot, ...
    '-o', ...
    'Color',red, ...
    'LineWidth',LW, ...
    'MarkerSize',MS);

hold on;

semilogy( ...
    Noise_mVrms(PDER == 0), ...
    PDER_plot(PDER == 0), ...
    'v','Color',red, ...
    'MarkerSize',9, ...
    'LineWidth',1.5, ...
    'HandleVisibility','off');

yline(PDER_floor,':k', ...
    'Zero-error reference', ...
    'HandleVisibility','off');

grid on;
grid minor;
box on;

xlabel('ADC Input Noise (mVrms)');

ylabel('Partial Decision Error Rate');

title('PDER vs. ADC Input Noise');

xlim([0 max(Noise_mVrms)+2]);

ylim([10^floor(log10(PDER_floor/2)) 1]);

set(gca, ...
    'FontName','Arial', ...
    'FontSize',FS, ...
    'LineWidth',1.1);

print(gcf, ...
    fullfile(fileparts(fileparts(mfilename('fullpath'))),'06_FIGURE','PDER_vs_ADC_Input_Noise.png'), ...
    '-dpng','-r300');

%% 14. RMS equalization error

figure('Color','w', ...
    'Position',[200 200 900 650]);

plot(Noise_mVrms,sqrt(MSE_FFE), ...
    '-s', ...
    'Color',gray_color, ...
    'LineWidth',LW, ...
    'MarkerSize',MS);

hold on;

plot(Noise_mVrms,sqrt(MSE_FULL), ...
    '--^', ...
    'Color',blue, ...
    'LineWidth',LW, ...
    'MarkerSize',MS);

plot(Noise_mVrms,sqrt(MSE_PU), ...
    '-o', ...
    'Color',red, ...
    'LineWidth',LW, ...
    'MarkerSize',MS);

grid on;
box on;

xlabel('ADC Input Noise (mVrms)');

ylabel('Normalized RMS Error');

title('Equalization RMS Error vs. ADC Input Noise');

legend( ...
    '12-tap FFE Only', ...
    'FFE + Fully Unrolled DFE', ...
    'FFE + Partially Unrolled DFE', ...
    'Location','northwest');

xlim([0 max(Noise_mVrms)+2]);

set(gca, ...
    'FontName','Arial', ...
    'FontSize',FS, ...
    'LineWidth',1.1);

print(gcf, ...
    fullfile(fileparts(fileparts(mfilename('fullpath'))),'06_FIGURE','RMS_Error_vs_ADC_Input_Noise.png'), ...
    '-dpng','-r300');

%% 15. ADC clipping rate

figure('Color','w', ...
    'Position',[250 250 900 650]);

plot(Noise_mVrms,100*ClipRate, ...
    '-o', ...
    'Color',red, ...
    'LineWidth',LW, ...
    'MarkerSize',MS);

grid on;
box on;

xlabel('ADC Input Noise (mVrms)');

ylabel('ADC Clipping Rate (%)');

title('ADC Clipping Rate vs. ADC Input Noise');

xlim([0 max(Noise_mVrms)+2]);

set(gca, ...
    'FontName','Arial', ...
    'FontSize',FS, ...
    'LineWidth',1.1);

print(gcf, ...
    fullfile(fileparts(fileparts(mfilename('fullpath'))),'06_FIGURE','ADC_Clipping_vs_Input_Noise.png'), ...
    '-dpng','-r300');

%% 16. Result table

Result = table( ...
    Noise_mVrms(:), ...
    BER_FFE, ...
    BER_FULL, ...
    BER_PU, ...
    SER_FFE, ...
    SER_FULL, ...
    SER_PU, ...
    PDER, ...
    Mismatch_FULL_PU, ...
    BitErr_FFE, ...
    BitErr_FULL, ...
    BitErr_PU, ...
    PartialErr, ...
    sqrt(MSE_FFE), ...
    sqrt(MSE_FULL), ...
    sqrt(MSE_PU), ...
    100*ClipRate, ...
    'VariableNames',{ ...
    'Noise_mVrms', ...
    'BER_FFE', ...
    'BER_FULL_DFE', ...
    'BER_PU_DFE', ...
    'SER_FFE', ...
    'SER_FULL_DFE', ...
    'SER_PU_DFE', ...
    'PDER', ...
    'Full_PU_Mismatch', ...
    'BitErrors_FFE', ...
    'BitErrors_FULL', ...
    'BitErrors_PU', ...
    'PartialDecisionErrors', ...
    'RMS_FFE', ...
    'RMS_FULL', ...
    'RMS_PU', ...
    'ADC_Clipping_Percent'});

fprintf('\n');
fprintf('============================================\n');
fprintf(' Noise Sweep Results\n');
fprintf('============================================\n');

disp(Result);

fprintf('Total test bits/noise point = %d\n', ...
    Nbits_total);

fprintf('Total test symbols/noise point = %d\n', ...
    Nsymbols_total);

fprintf('Zero-error BER reference  = %.8e\n', ...
    BER_floor);

fprintf('Zero-error PDER reference = %.8e\n', ...
    PDER_floor);

%% 17. Save results

writetable(Result, ...
    fullfile(fileparts(fileparts(mfilename('fullpath'))),'05_RESULT','PAM4_RX_Noise_Sweep_Result.csv'));

save(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_NOISE_SWEEP.mat'), ...
    'Noise_mVrms', ...
    'Noise_rms', ...
    'BER_FFE', ...
    'BER_FULL', ...
    'BER_PU', ...
    'SER_FFE', ...
    'SER_FULL', ...
    'SER_PU', ...
    'PDER', ...
    'Mismatch_FULL_PU', ...
    'ClipRate', ...
    'MSE_FFE', ...
    'MSE_FULL', ...
    'MSE_PU', ...
    'BitErr_FFE', ...
    'BitErr_FULL', ...
    'BitErr_PU', ...
    'SymErr_FFE', ...
    'SymErr_FULL', ...
    'SymErr_PU', ...
    'PartialErr', ...
    'BER_floor', ...
    'PDER_floor', ...
    'Ntrial', ...
    'Ntest', ...
    'Nbits_total', ...
    'Nsymbols_total', ...
    'wm','wp','wf','cd', ...
    'Result');

fprintf('\nAll noise sweep results saved.\n');

%% ============================================================
% Local Function 1
% Integer PAM4 Slicer
%% ============================================================

function dec = pam4_slicer(z)

    dec = ones(size(z));

    dec(z > -86) = 2;

    dec(z > 0) = 3;

    dec(z > 85) = 4;

end

%% ============================================================
% Local Function 2
% Fully Unrolled 2-tap DFE
%
% 4 x 4 = 16 possible feedback combinations
%% ============================================================

function [dec,z] = full_dfe_integer( ...
    ym,c,levels,Q)

    N = length(ym);

    dec = ones(N,1);

    z = zeros(N,1);

    % Precompute all 16 feedback values

    fb_table = zeros(4,4);

    for i = 1:4

        for j = 1:4

            fb_table(i,j) = floor( ...
                (c(1)*levels(i) + ...
                 c(2)*levels(j))/Q);

        end

    end

    % Initial feedback state

    prev1 = 1;
    prev2 = 1;

    for n = 1:N

        % All 16 candidate values

        candidate_z = ym(n)-fb_table;

        % All 16 candidate decisions

        candidate_dec = ...
            pam4_slicer(candidate_z);

        % Select using previous decisions

        z(n) = candidate_z(prev1,prev2);

        dec(n) = ...
            candidate_dec(prev1,prev2);

        prev2 = prev1;

        prev1 = dec(n);

    end

end

%% ============================================================
% Local Function 3
% Partially Unrolled 2-tap DFE
%
% 2 x 2 = 4 possible feedback combinations
%% ============================================================

function [dec,z] = pu_dfe_integer( ...
    ym,region,c,levels,Q,candidate_table)

    N = length(ym);

    dec = ones(N,1);

    z = zeros(N,1);

    % Precompute feedback LUT

    fb_table = zeros(4,4);

    for i = 1:4

        for j = 1:4

            fb_table(i,j) = floor( ...
                (c(1)*levels(i) + ...
                 c(2)*levels(j))/Q);

        end

    end

    % Initial region history
    % Region 1 corresponds to RTL reset 2'b01.

    prev_r1 = 1;
    prev_r2 = 1;

    % Initial binary LSB history

    prev_s1 = 0;
    prev_s2 = 0;

    for n = 1:N

        % Two candidate levels for previous symbol

        set1 = candidate_table(prev_r1,:);

        % Two candidate levels for second previous symbol

        set2 = candidate_table(prev_r2,:);

        % Four feedback candidates

        candidate_z = ...
            ym(n)-fb_table(set1,set2);

        % Four candidate decisions

        candidate_dec = ...
            pam4_slicer(candidate_z);

        % Select using previous binary LSB

        s1 = prev_s1+1;
        s2 = prev_s2+1;

        z(n) = candidate_z(s1,s2);

        dec(n) = candidate_dec(s1,s2);

        % Update region history

        prev_r2 = prev_r1;

        prev_r1 = region(n);

        % Update binary decision LSB history

        prev_s2 = prev_s1;

        prev_s1 = mod(dec(n)-1,2);

    end

end
