
clc;
clear;
close all;

%% ========================================
%  1. Load 64-way FFE Golden Data
% =========================================

load(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_64WAY_FFE_GOLDEN.mat'));

LANES = 64;

ym = double(golden_main(:));
yp = double(golden_para(:));

valid = logical(valid(:));

N = length(ym);

assert(length(yp) == N);
assert(length(valid) == N);
assert(mod(N, LANES) == 0);

NBLOCKS = N / LANES;

% Verify current valid-mask assumption

expected_valid = true(N,1);
expected_valid(1:11) = false;

assert(isequal(valid, expected_valid), ...
    'Unexpected FFE valid mask.');

%% ========================================
%  2. Fixed-Point Parameters
% =========================================

Q = 128;

c1 = 25;
c2 = -34;

levels = [-128 -43 43 128];

% Binary decision -> Gray code
% 00 -> 00
% 01 -> 01
% 10 -> 11
% 11 -> 10

gray_table = [0 1 3 2];

% Candidate table
%
% Column 1: Binary LSB = 0
% Column 2: Binary LSB = 1

candidate_table = [
    -128   -43;
      43   -43;
      43   128
];

%% ========================================
%  3. Allocate Memory
% =========================================

region_log = zeros(N,1);

r1_log = zeros(N,1);
r2_log = zeros(N,1);

s1_log = zeros(N,1);
s2_log = zeros(N,1);

decision = zeros(N,1);
gray_out = zeros(N,1);

z_out = zeros(N,1);

% Four DFE candidate values

z00_log = zeros(N,1);
z01_log = zeros(N,1);
z10_log = zeros(N,1);
z11_log = zeros(N,1);

% Four binary candidate decisions

dec00_log = zeros(N,1);
dec01_log = zeros(N,1);
dec10_log = zeros(N,1);
dec11_log = zeros(N,1);

%% ========================================
%  4. Initialize Feedback History
% =========================================

% Previous regions

r1 = 1;
r2 = 1;

% Previous binary decisions

d1 = 0;
d2 = 0;

%% ========================================
%  5. Serial Fixed-Point PU-DFE
% =========================================

for n = 1:N

    % ====================================
    % Partial Decision
    % ====================================

    if yp(n) < -43

        region = 1;

    elseif yp(n) > 43

        region = 3;

    else

        region = 2;

    end

    region_log(n) = region;

    % ====================================
    % Invalid Sample: Do Not Update History
    % ====================================

    if ~valid(n)

        continue;

    end

    % ====================================
    % Record Previous Region History
    % ====================================

    r1_log(n) = r1;
    r2_log(n) = r2;

    % ====================================
    % Candidate Selection
    % ====================================

    set1 = candidate_table(r1,:);
    set2 = candidate_table(r2,:);

    % ====================================
    % Four DFE Candidates
    % ====================================

    z_candidate = zeros(2,2);
    dec_candidate = zeros(2,2);

    for i = 1:2

        for j = 1:2

            % Feedback products

            p1 = c1 * set1(i);
            p2 = c2 * set2(j);

            % Arithmetic right shift
            % Sum before truncation

            feedback = floor((p1+p2)/Q);

            % DFE candidate

            z_candidate(i,j) = ...
                ym(n) - feedback;

            % PAM4 nearest-level slicer
            % MATLAB min selects first index
            % when distances are equal

            [~, k] = min(abs( ...
                z_candidate(i,j)-levels));

            % Binary decision: 0,1,2,3

            dec_candidate(i,j) = k-1;

        end

    end

    % ====================================
    % Record Four Candidates
    % ====================================

    z00_log(n) = z_candidate(1,1);
    z01_log(n) = z_candidate(1,2);
    z10_log(n) = z_candidate(2,1);
    z11_log(n) = z_candidate(2,2);

    dec00_log(n) = dec_candidate(1,1);
    dec01_log(n) = dec_candidate(1,2);
    dec10_log(n) = dec_candidate(2,1);
    dec11_log(n) = dec_candidate(2,2);

    % ====================================
    % Decision MUX Selection
    % ====================================

    s1 = mod(d1,2);
    s2 = mod(d2,2);

    s1_log(n) = s1;
    s2_log(n) = s2;

    decision(n) = ...
        dec_candidate(s1+1,s2+1);

    z_out(n) = ...
        z_candidate(s1+1,s2+1);

    % ====================================
    % Binary-to-Gray Conversion
    % ====================================

    gray_out(n) = ...
        gray_table(decision(n)+1);

    % ====================================
    % Update Decision Feedback
    % ====================================

    d2 = d1;
    d1 = decision(n);

    % ====================================
    % Update Region History
    % ====================================

    r2 = r1;
    r1 = region;

end

%% ========================================
%  6. Reshape to 64-way Architecture
% =========================================

main_block = reshape(ym,LANES,[]).';
para_block = reshape(yp,LANES,[]).';

valid_block = reshape(valid,LANES,[]).';

region_block = ...
    reshape(region_log,LANES,[]).';

r1_block = reshape(r1_log,LANES,[]).';
r2_block = reshape(r2_log,LANES,[]).';

s1_block = reshape(s1_log,LANES,[]).';
s2_block = reshape(s2_log,LANES,[]).';

decision_block = ...
    reshape(decision,LANES,[]).';

gray_block = ...
    reshape(gray_out,LANES,[]).';

z_block = reshape(z_out,LANES,[]).';

dec00_block = ...
    reshape(dec00_log,LANES,[]).';

dec01_block = ...
    reshape(dec01_log,LANES,[]).';

dec10_block = ...
    reshape(dec10_log,LANES,[]).';

dec11_block = ...
    reshape(dec11_log,LANES,[]).';

%% ========================================
%  7. Export Testbench Data
% =========================================

write_block(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','dfe_main_64way_input.txt'), ...
    main_block);

write_block(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','dfe_para_64way_input.txt'), ...
    para_block);

write_block(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','dfe_valid_64way_input.txt'), ...
    valid_block);

write_block(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','golden_dfe_64way.txt'), ...
    gray_block);

% Internal verification data

write_block(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','golden_region_64way.txt'), ...
    region_block);

write_block(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','golden_r1_64way.txt'), ...
    r1_block);

write_block(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','golden_r2_64way.txt'), ...
    r2_block);

write_block(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','golden_binary_64way.txt'), ...
    decision_block);

write_block(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','golden_dec00_64way.txt'), ...
    dec00_block);

write_block(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','golden_dec01_64way.txt'), ...
    dec01_block);

write_block(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','golden_dec10_64way.txt'), ...
    dec10_block);

write_block(fullfile(fileparts(fileparts(mfilename('fullpath'))),'04_RTL_TEST_DATA','golden_dec11_64way.txt'), ...
    dec11_block);

%% ========================================
%  8. Display Verification Information
% =========================================

fprintf('\n');
fprintf('====================================\n');
fprintf('64-way PU-DFE Golden Model\n');
fprintf('====================================\n');

fprintf('Number of lanes    = %d\n', LANES);
fprintf('Number of blocks   = %d\n', NBLOCKS);
fprintf('Total samples      = %d\n', N);
fprintf('Valid samples      = %d\n', nnz(valid));
fprintf('Invalid samples    = %d\n', nnz(~valid));

fprintf('Valid output bits  = %d\n', ...
    2*nnz(valid));

fprintf('\n');

fprintf('DFE coefficient c1 = %d\n', c1);
fprintf('DFE coefficient c2 = %d\n', c2);

fprintf('\n');

first_valid = find(valid,1);

fprintf('First valid sample = %d\n', ...
    first_valid);

fprintf('First valid lane   = %d\n', ...
    mod(first_valid-1,LANES));

fprintf('Initial r1         = %d\n', ...
    r1_log(first_valid));

fprintf('Initial r2         = %d\n', ...
    r2_log(first_valid));

fprintf('Initial s1         = %d\n', ...
    s1_log(first_valid));

fprintf('Initial s2         = %d\n', ...
    s2_log(first_valid));

fprintf('\n');

fprintf('Gray Code Distribution:\n');

for k = 0:3

    fprintf('Gray %s : %d symbols\n', ...
        dec2bin(k,2), ...
        nnz(gray_out(valid)==k));

end

fprintf('\n');
fprintf('Golden data generated successfully.\n');
fprintf('====================================\n');

%% ========================================
%  9. FFE / DFE Waveform
% =========================================

id = find(valid);
id = id(1:min(200,length(id)));

figure('Color','w', ...
       'Position',[100 100 1100 750]);

subplot(3,1,1);

plot(id-1,ym(id)/Q, ...
    'Color',[0.6 0 0], ...
    'LineWidth',1.3);

grid on;

xlabel('Symbol Index');
ylabel('Amplitude');

title('Main FFE Output');

subplot(3,1,2);

plot(id-1,z_out(id)/Q, ...
    'Color',[0.6 0 0], ...
    'LineWidth',1.3);

hold on;

yline(-2/3,'--k');
yline(0,'--k');
yline(2/3,'--k');

grid on;

xlabel('Symbol Index');
ylabel('Amplitude');

title('PU-DFE Output Before Slicer');

subplot(3,1,3);

stairs(id-1,decision(id), ...
    'Color',[0.6 0 0], ...
    'LineWidth',1.5);

grid on;

ylim([-0.3 3.3]);

yticks(0:3);

yticklabels({'00','01','10','11'});

xlabel('Symbol Index');
ylabel('Binary Decision');

title('PAM4 Binary Decision');

%% ========================================
%  10. DFE Output Distribution
% =========================================

figure('Color','w', ...
       'Position',[150 150 1000 450]);

histogram(z_out(valid)/Q,100, ...
    'FaceColor',[0.6 0 0], ...
    'EdgeColor','none');

hold on;

xline(-2/3,'--k','LineWidth',1.5);
xline(0,'--k','LineWidth',1.5);
xline(2/3,'--k','LineWidth',1.5);

grid on;

xlabel('Normalized Amplitude');
ylabel('Count');

title('PU-DFE Output Distribution');

%% ========================================
%  11. Cross-Block Feedback Verification
% =========================================

figure('Color','w', ...
       'Position',[150 150 1100 650]);

idx = 55:80;

subplot(3,1,1);

stairs(idx-1,region_log(idx), ...
    'Color',[0.6 0 0], ...
    'LineWidth',1.5);

hold on;

xline(63.5,'--k','Block Boundary');

ylim([0.5 3.5]);
yticks(1:3);

grid on;

ylabel('Region');

title('Partial Decision Across Block Boundary');

subplot(3,1,2);

stairs(idx-1,s1_log(idx), ...
    'Color',[0.6 0 0], ...
    'LineWidth',1.5);

hold on;

stairs(idx-1,s2_log(idx), ...
    '--k','LineWidth',1.3);

xline(63.5,'--k');

ylim([-0.2 1.2]);
yticks([0 1]);

grid on;

ylabel('Feedback State');

legend('s1','s2','Location','best');

title('Cross-Block Feedback State');

subplot(3,1,3);

stairs(idx-1,decision(idx), ...
    'Color',[0.6 0 0], ...
    'LineWidth',1.5);

hold on;

xline(63.5,'--k');

ylim([-0.3 3.3]);
yticks(0:3);

grid on;

xlabel('Symbol Index');
ylabel('Binary Decision');

title('PAM4 Decision Across Block Boundary');

%% ========================================
%  12. 64-way Gray Output Heatmap
% =========================================

figure('Color','w', ...
       'Position',[150 150 1100 500]);

imagesc(0:63,0:NBLOCKS-1,gray_block);

colormap(parula(4));

caxis([-0.5 3.5]);

cb = colorbar;

cb.Ticks = 0:3;

cb.TickLabels = {'00','01','10','11'};

xlabel('Lane Index');
ylabel('Block Index');

title('64-way PU-DFE Gray Output');

%% ========================================
%  13. Save Golden Model
% =========================================

save(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_64WAY_DFE_GOLDEN.mat'), ...
    'LANES','NBLOCKS','N','Q', ...
    'c1','c2','levels','gray_table', ...
    'candidate_table', ...
    'ym','yp','valid', ...
    'region_log','r1_log','r2_log', ...
    's1_log','s2_log', ...
    'decision','gray_out','z_out', ...
    'z00_log','z01_log', ...
    'z10_log','z11_log', ...
    'dec00_log','dec01_log', ...
    'dec10_log','dec11_log', ...
    'main_block','para_block', ...
    'valid_block','region_block', ...
    'r1_block','r2_block', ...
    's1_block','s2_block', ...
    'decision_block','gray_block', ...
    'z_block', ...
    'dec00_block','dec01_block', ...
    'dec10_block','dec11_block');

%% ========================================
%  Local Function: Write Block Data
% =========================================

function write_block(filename,data)

    fid = fopen(filename,'w');

    assert(fid ~= -1, ...
        'Cannot open output file: %s',filename);

    for b = 1:size(data,1)

        fprintf(fid,'%d ',data(b,1:end-1));

        fprintf(fid,'%d\n',data(b,end));

    end

    fclose(fid);

end
