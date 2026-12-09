
clc;
clear;
close all;

load(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_Data_AFE.mat'));

%% 1. Parameters

x = tx_sym(:);
r = adc_out(:);

N = length(x);

levels = [-1 -1/3 1/3 1];

% Gray code mapping
gray = [0 0;
        0 1;
        1 1;
        1 0];

red = [0.7 0 0];

%% 2. Construct FFE input matrices

% Main FFE:
% 3 pre-cursors + main + 8 post-cursors

tap_main = -3:8;

% Parallel FFE:
% 1 pre-cursor + main + 2 post-cursors

tap_para = -1:2;

idx = (9:N-3)';

Xm = zeros(length(idx),12);
Xp = zeros(length(idx),4);

for k = 1:12
    Xm(:,k) = r(idx-tap_main(k));
end

for k = 1:4
    Xp(:,k) = r(idx-tap_para(k));
end

target = x(idx);

%% 3. Training and testing sets

train = idx <= Ntrain;
test  = idx > Ntrain+16;

% Known symbols during training
D = [x(idx-1), x(idx-2)];

%% 4. Joint Main FFE + DFE optimization

% Minimize:
% E[(x - FFE_output + DFE_feedback)^2]

A = [Xm(train,:), -D(train,:)];

coef = A \ target(train);

w_main = coef(1:12);
c_dfe  = coef(13:14);

y_main = Xm*w_main;

%% 5. Independent Parallel FFE

w_para = Xp(train,:) \ target(train);

y_para = Xp*w_para;

%% 6. FFE-only baseline

w_ffe = Xm(train,:) \ target(train);

y_ffe = Xm*w_ffe;

[~,dec_ffe] = min( ...
    abs(y_ffe-levels),[],2);

%% 7. Direct DFE

M = length(idx);

dec_direct = zeros(M,1);
z_direct   = zeros(M,1);

a1 = x(idx(1)-1);
a2 = x(idx(1)-2);

for n = 1:M

    z = y_main(n) ...
        -c_dfe(1)*a1 ...
        -c_dfe(2)*a2;

    [~,d] = min(abs(z-levels));

    z_direct(n)   = z;
    dec_direct(n) = d;

    a2 = a1;
    a1 = levels(d);

end

%% 8. Fully Unrolled DFE

% 4 x 4 = 16 candidates

dec_full = zeros(M,1);
z_full   = zeros(M,1);

[~,d1] = min(abs(x(idx(1)-1)-levels));
[~,d2] = min(abs(x(idx(1)-2)-levels));

for n = 1:M

    candidate = zeros(4,4);
    decision  = zeros(4,4);

    for i = 1:4
        for j = 1:4

            candidate(i,j) = y_main(n) ...
                -c_dfe(1)*levels(i) ...
                -c_dfe(2)*levels(j);

            [~,decision(i,j)] = min( ...
                abs(candidate(i,j)-levels));

        end
    end

    z_full(n) = candidate(d1,d2);

    d = decision(d1,d2);

    dec_full(n) = d;

    d2 = d1;
    d1 = d;

end

%% 9. Parallel FFE partial decision

% Region 1: [-1, -1/3]
% Region 2: [-1/3, +1/3]
% Region 3: [+1/3, +1]

region = 2*ones(M,1);

region(y_para < -1/3) = 1;
region(y_para >  1/3) = 3;

% Candidate order:
% First column : binary LSB = 0
% Second column: binary LSB = 1
%
% Region 2 is swapped to simplify
% the feedback MUX selection logic.

candidate_table = [1 2;
                   3 2;
                   3 4];

%% 10. Partially Unrolled DFE

% 2 x 2 = 4 candidates

dec_pu = zeros(M,1);
z_pu   = zeros(M,1);

% Initialize first two symbols

dec_pu(1:2) = dec_full(1:2);
z_pu(1:2)   = z_full(1:2);

for n = 3:M

    set1 = candidate_table(region(n-1),:);
    set2 = candidate_table(region(n-2),:);

    candidate = zeros(2,2);
    decision  = zeros(2,2);

    for i = 1:2
        for j = 1:2

            candidate(i,j) = y_main(n) ...
                -c_dfe(1)*levels(set1(i)) ...
                -c_dfe(2)*levels(set2(j));

            [~,decision(i,j)] = min( ...
                abs(candidate(i,j)-levels));

        end
    end

    % Binary LSB selects one of two candidates

    s1 = mod(dec_pu(n-1)-1,2)+1;
    s2 = mod(dec_pu(n-2)-1,2)+1;

    z_pu(n) = candidate(s1,s2);

    dec_pu(n) = decision(s1,s2);

end

%% 11. Calculate BER and SER

[~,ref] = min(abs(target-levels),[],2);

ref_bits = gray(ref(test),:);

decisions = [dec_ffe, ...
             dec_direct, ...
             dec_full, ...
             dec_pu];

names = {'FFE Only', ...
         'Direct DFE', ...
         'Fully Unrolled DFE', ...
         'Partially Unrolled DFE'};

BER = zeros(4,1);
SER = zeros(4,1);

fprintf('\n===== Performance =====\n');

for k = 1:4

    d = decisions(test,k);

    out_bits = gray(d,:);

    BER(k) = nnz(out_bits ~= ref_bits) ...
             /numel(ref_bits);

    SER(k) = mean(d ~= ref(test));

    fprintf('%-24s BER = %.6e, SER = %.6e\n', ...
        names{k},BER(k),SER(k));

end

%% 12. Partial decision error rate

partial_error = false(M,1);

for n = 1:M

    partial_error(n) = ...
        ~ismember(ref(n), ...
        candidate_table(region(n),:));

end

PDER = mean(partial_error(test));

fprintf('\nPartial Decision Error Rate = %.6e\n', ...
    PDER);

fprintf('Direct / Full mismatches = %d\n', ...
    nnz(dec_direct(test) ~= dec_full(test)));

fprintf('Full / PU mismatches = %d\n', ...
    nnz(dec_full(test) ~= dec_pu(test)));

fprintf('Test bits = %d\n',numel(ref_bits));

%% 13. Display coefficients

disp('12-tap Main FFE coefficients:');
disp(w_main.');

disp('4-tap Parallel FFE coefficients:');
disp(w_para.');

disp('2-tap DFE coefficients:');
disp(c_dfe.');

%% 14. Equalizer coefficients

figure('Color','w');

subplot(3,1,1);
stem(tap_main,w_main,'filled', ...
    'Color',red,'LineWidth',1.5);
grid on;
title('12-tap Main FFE');
xlabel('Tap Index');
ylabel('Coefficient');

subplot(3,1,2);
stem(tap_para,w_para,'filled', ...
    'Color',red,'LineWidth',1.5);
grid on;
title('4-tap Parallel FFE');
xlabel('Tap Index');
ylabel('Coefficient');

subplot(3,1,3);
stem(1:2,c_dfe,'filled', ...
    'Color',red,'LineWidth',1.5);
grid on;
title('2-tap DFE');
xlabel('Tap Index');
ylabel('Coefficient');

%% 15. Symbol distributions

figure('Color','w');

signals = {r(idx), ...
           y_ffe, ...
           y_para, ...
           z_pu};

titles = {'ADC Output', ...
          '12-tap FFE Only', ...
          '4-tap Parallel FFE', ...
          'Main FFE + PU-DFE'};

for k = 1:4

    subplot(2,2,k);

    histogram(signals{k}(test),100, ...
        'Normalization','pdf', ...
        'FaceColor',red, ...
        'EdgeColor','none');

    grid on;
    title(titles{k});
    xlabel('Normalized Amplitude');
    ylabel('PDF');

    if k == 3
        xline(-1/3,'--k','LineWidth',1.5);
        xline( 1/3,'--k','LineWidth',1.5);
    end

end

%% 16. Conditional PDF of Parallel FFE

figure('Color','w');
hold on;

edges = -2:0.025:2;

for k = 1:4

    mask = test & (ref == k);

    [p,e] = histcounts(y_para(mask), ...
        edges,'Normalization','pdf');

    centers = (e(1:end-1)+e(2:end))/2;

    semilogy(centers,max(p,1e-6), ...
        'LineWidth',1.5);

end

xline(-1/3,'--k','LineWidth',1.5);
xline( 1/3,'--k','LineWidth',1.5);

grid on;
xlabel('Normalized Amplitude');
ylabel('Probability Density');
title('Parallel FFE Conditional PDF');

legend('-1','-1/3','+1/3','+1', ...
    'Location','best');

ylim([1e-4 100]);

%% 17. Symbol recovery comparison

figure('Color','w');

ii = find(test,50,'first');

subplot(3,1,1);
stairs(target(ii),'Color',red, ...
    'LineWidth',1.5);
grid on;
title('Transmitted Symbols');
ylim([-1.5 1.5]);

subplot(3,1,2);
stairs(y_ffe(ii),'Color',red, ...
    'LineWidth',1.5);
grid on;
title('FFE Only');
ylim([-1.5 1.5]);

subplot(3,1,3);
stairs(z_pu(ii),'Color',red, ...
    'LineWidth',1.5);
grid on;
title('FFE + PU-DFE');
xlabel('Symbol Index');
ylim([-1.5 1.5]);

%% 18. Save DSP model

save(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_DSP.mat'), ...
    'w_main','w_para','c_dfe','w_ffe', ...
    'BER','SER','PDER', ...
    'dec_full','dec_pu','dec_direct', ...
    'y_main','y_para','z_full','z_pu', ...
    'idx','test','region','candidate_table');

disp('DSP floating-point model completed.');
