clc;
clear;
close all;

%% ========================================
%  1. Load ADC Data
% =========================================

load(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_Data_AFE.mat'), 'adc_code');

LANES   = 64;
NBLOCKS = 256;
N       = LANES * NBLOCKS;

assert(length(adc_code) >= N, ...
    'Insufficient ADC samples.');

x = double(adc_code(1:N));
x = x(:);

assert(all(x >= -32 & x <= 31), ...
    'ADC data exceeds signed 6-bit range.');

assert(all(x == round(x)), ...
    'ADC data must be integer codes.');

%% ========================================
%  2. Fixed CSD Coefficients
% =========================================

load(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_FIXED.mat'), ...
    'wm_csd', 'wp_csd', 'Q');

% Parallel FFE
% Tap = -1 : 2
a = double(wp_csd(:).');

% Main FFE
% Tap = -3 : 8
b = double(wm_csd(:).');

assert(length(a) == 4, ...
    'Invalid Parallel FFE tap count.');

assert(length(b) == 12, ...
    'Invalid Main FFE tap count.');

assert(Q == 128, ...
    'Invalid coefficient scaling.');

% Verify coefficients against current RTL

assert(isequal(a, ...
    [-56 192 -9 7]), ...
    'Parallel FFE coefficients do not match RTL.');

assert(isequal(b, ...
    [-4 14 -56 192 40 -48 ...
     -8 -3 0 -1 -1 -1]), ...
    'Main FFE coefficients do not match RTL.');

fprintf('\nMain FFE CSD coefficients:\n');
disp(b);

fprintf('Parallel FFE CSD coefficients:\n');
disp(a);

%% ========================================
%  3. Serial Golden Reference
% =========================================

% FIR calculation
acc_main = filter(b, 1, x);
acc_para = filter(a, 1, x);

% Fractional bits: 12 -> 7
% Equivalent to arithmetic right shift by 5
main_unclip = floor(acc_main / 32);
para_unclip = floor(acc_para / 32);

% Overflow detection before saturation
main_overflow = ...
    main_unclip > 511 | main_unclip < -512;

para_overflow = ...
    para_unclip > 511 | para_unclip < -512;

% Signed 10-bit saturation
main_raw = min(max(main_unclip, -512), 511);
para_raw = min(max(para_unclip, -512), 511);

%% ========================================
%  4. Symbol Alignment
% =========================================

golden_main = main_raw;

% Delay Parallel FFE by two SYMBOLS
% NOT two 64-way clock cycles
golden_para = [0; 0; para_raw(1:end-2)];

% Align overflow flags
para_overflow_aligned = ...
    [false; false; para_overflow(1:end-2)];

%% ========================================
%  5. Valid Mask
% =========================================

valid = true(N, 1);

% First 11 samples have incomplete
% Main FFE history
valid(1:11) = false;

%% ========================================
%  6. Convert to 64-way Blocks
% =========================================

% Each row represents one clock cycle
% Column 1  = Lane 0
% Column 64 = Lane 63

adc_block = reshape(x, LANES, []).';

main_block = reshape( ...
    golden_main, LANES, []).';

para_block = reshape( ...
    golden_para, LANES, []).';

valid_block = reshape( ...
    valid, LANES, []).';

% Check block dimensions

assert(isequal(size(adc_block), ...
    [NBLOCKS LANES]));

assert(isequal(size(main_block), ...
    [NBLOCKS LANES]));

assert(isequal(size(para_block), ...
    [NBLOCKS LANES]));

assert(isequal(size(valid_block), ...
    [NBLOCKS LANES]));

%% ========================================
%  7. Export ADC Input
% =========================================

fid = fopen(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','adc_64way_input.txt'), 'w');

assert(fid ~= -1, ...
    'Cannot open ADC file.');

for k = 1:NBLOCKS

    fprintf(fid, '%d ', ...
        adc_block(k, 1:63));

    fprintf(fid, '%d\n', ...
        adc_block(k, 64));

end

fclose(fid);

%% ========================================
%  8. Export Main FFE Golden Data
% =========================================

fid = fopen(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','golden_main_64way.txt'), 'w');

assert(fid ~= -1, ...
    'Cannot open Main file.');

for k = 1:NBLOCKS

    fprintf(fid, '%d ', ...
        main_block(k, 1:63));

    fprintf(fid, '%d\n', ...
        main_block(k, 64));

end

fclose(fid);

%% ========================================
%  9. Export Parallel FFE Golden Data
% =========================================

fid = fopen(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','golden_para_64way.txt'), 'w');

assert(fid ~= -1, ...
    'Cannot open Para file.');

for k = 1:NBLOCKS

    fprintf(fid, '%d ', ...
        para_block(k, 1:63));

    fprintf(fid, '%d\n', ...
        para_block(k, 64));

end

fclose(fid);

%% ========================================
%  10. Export Valid Mask
% =========================================

fid = fopen(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','golden_valid_64way.txt'), 'w');

assert(fid ~= -1, ...
    'Cannot open Valid file.');

for k = 1:NBLOCKS

    fprintf(fid, '%d ', ...
        valid_block(k, 1:63));

    fprintf(fid, '%d\n', ...
        valid_block(k, 64));

end

fclose(fid);

%% ========================================
%  11. Display Results
% =========================================

fprintf('\n');
fprintf('====================================\n');
fprintf('64-way FFE Golden Model\n');
fprintf('====================================\n');

fprintf('Parallelism       = %d\n', LANES);
fprintf('Number of blocks  = %d\n', NBLOCKS);
fprintf('ADC samples       = %d\n', N);
fprintf('Valid samples     = %d\n', nnz(valid));
fprintf('Invalid samples   = %d\n', nnz(~valid));

fprintf('\nADC input range:\n');

fprintf('Min = %d\n', min(x));
fprintf('Max = %d\n', max(x));

fprintf('\nMain FFE output range:\n');

fprintf('Min = %d\n', ...
    min(golden_main(valid)));

fprintf('Max = %d\n', ...
    max(golden_main(valid)));

fprintf('\nParallel FFE output range:\n');

fprintf('Min = %d\n', ...
    min(golden_para(valid)));

fprintf('Max = %d\n', ...
    max(golden_para(valid)));

fprintf('\nMain FFE saturation = %d\n', ...
    nnz(main_overflow(valid)));

fprintf('Parallel FFE saturation = %d\n', ...
    nnz(para_overflow_aligned(valid)));

fprintf('\nFirst block valid mask:\n');
fprintf('%d', valid_block(1,:));
fprintf('\n');

fprintf('\nGolden data exported successfully.\n');
fprintf('====================================\n');

%% ========================================
%  12. Plot Waveforms
% =========================================

Nplot = 256;
n = 0:Nplot-1;

figure('Color', 'w', ...
       'Position', [100 100 1100 800]);

% ----------------------------------------
% ADC Input
% ----------------------------------------

subplot(3,1,1);

stairs(n, x(1:Nplot)/32, ...
    'Color', [0.6 0 0], ...
    'LineWidth', 1.2);

grid on;
hold on;

for k = 64:64:Nplot-1

    xline(k-0.5, '--k');

end

xlabel('Sample Index');
ylabel('Amplitude');
title('6-bit ADC Input');

xlim([0 Nplot-1]);

% ----------------------------------------
% Main FFE
% ----------------------------------------

subplot(3,1,2);

stairs(n, golden_main(1:Nplot)/Q, ...
    'Color', [0.6 0 0], ...
    'LineWidth', 1.2);

grid on;
hold on;

for k = 64:64:Nplot-1

    xline(k-0.5, '--k');

end

xline(10.5, '--b', 'Valid Start');

xlabel('Sample Index');
ylabel('Amplitude');
title('12-tap Main FFE');

xlim([0 Nplot-1]);

% ----------------------------------------
% Parallel FFE
% ----------------------------------------

subplot(3,1,3);

stairs(n, golden_para(1:Nplot)/Q, ...
    'Color', [0.6 0 0], ...
    'LineWidth', 1.2);

grid on;
hold on;

for k = 64:64:Nplot-1

    xline(k-0.5, '--k');

end

xline(10.5, '--b', 'Valid Start');

xlabel('Sample Index');
ylabel('Amplitude');
title('4-tap Parallel FFE (Aligned)');

xlim([0 Nplot-1]);

sgtitle('64-way FFE Golden Reference');

%% ========================================
%  13. Lane / Block Visualization
% =========================================

figure('Color', 'w', ...
       'Position', [150 150 1100 600]);

subplot(2,1,1);

imagesc(0:63, 0:NBLOCKS-1, ...
    main_block/Q);

colorbar;

xlabel('Lane Index');
ylabel('Block Index');
title('64-way Main FFE');

subplot(2,1,2);

imagesc(0:63, 0:NBLOCKS-1, ...
    para_block/Q);

colorbar;

xlabel('Lane Index');
ylabel('Block Index');
title('64-way Parallel FFE');

%% ========================================
%  14. Save Golden Model
% =========================================

save(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_64WAY_FFE_GOLDEN.mat'), ...
    'x', 'a', 'b', 'Q', ...
    'LANES', 'NBLOCKS', 'N', ...
    'golden_main', 'golden_para', ...
    'adc_block', 'main_block', ...
    'para_block', 'valid_block', 'valid', ...
    'acc_main', 'acc_para', ...
    'main_unclip', 'para_unclip', ...
    'main_overflow', 'para_overflow', ...
    'para_overflow_aligned');

fprintf('\n');
fprintf('PAM4_RX_64WAY_FFE_GOLDEN.mat saved.\n');
fprintf('64-way FFE golden model completed.\n');