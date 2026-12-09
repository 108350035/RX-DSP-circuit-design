clc;
clear;
close all;

rng(1,'twister');

%% 1. System parameters

Rb = 56e9;
Rs = Rb/2;

UI  = 1/Rs;
SPS = 16;
Fs  = Rs*SPS;

Fnyq = Rs/2;

Nsym   = 2^15;
Ntrain = 4096;
Nbit   = 6;

TX_Vppd  = 0.8;
ADC_Vppd = 0.8;

Target_IL  = 30;
CTLE_Boost = 15;

Noise_rms = 3e-3;

ADC_FS = ADC_Vppd/2;
LSB = ADC_Vppd/2^Nbit;

%% 2. Generate PAM4 symbols

bits = randi([0 1],Nsym,2);

index = 2*bits(:,1)+bits(:,2)+1;

map = [-3 -1 3 1]/3;

tx_sym = reshape(map(index),[],1);

% Physical differential voltage
tx_voltage = tx_sym*(TX_Vppd/2);

% Rectangular pulse shaping
tx = repelem(tx_voltage,SPS);

%% 3. Read Touchstone S4P

filename = fullfile(fileparts(fileparts(mfilename('fullpath'))),'02_CHANNEL','Case_000006_thru.s4p');

fid = fopen(filename,'r');

assert(fid > 0,'Cannot open S4P file');

data = textscan(fid,'%f','HeaderLines',2);

fclose(fid);

A = reshape(data{1},33,[]).';

f = A(:,1);

S = complex(A(:,2:2:end), ...
            A(:,3:2:end));

%% 4. Differential channel response

S21 = S(:,5);
S23 = S(:,7);
S41 = S(:,13);
S43 = S(:,15);

Hdd_original = ...
    (S21-S23-S41+S43)/2;

assert(Fnyq >= min(f) && Fnyq <= max(f), ...
    'Nyquist frequency outside S4P range');

Hnyq_original = interp1( ...
    f,Hdd_original,Fnyq,'linear');

IL_original = -20*log10(abs(Hnyq_original));

%% 5. Construct 30-dB channel

Extra_IL = Target_IL-IL_original;

assert(Extra_IL >= 0, ...
    'Original channel loss exceeds target');

Order = 4;

if Extra_IL > 0

    fc = Fnyq/sqrt( ...
        10^(Extra_IL/(10*Order))-1);

    Hextra = (1+1j*f/fc).^(-Order);

else

    Hextra = ones(size(f));

end

Hdd = Hdd_original.*Hextra;

%% 6. Two-stage CTLE

CTLE_Stages = 2;

fp1 = 16e9;
fp2 = 40e9;

Gstage = 10^(CTLE_Boost/ ...
    (20*CTLE_Stages));

fz = Fnyq/sqrt( ...
    Gstage^2 * ...
    (1+(Fnyq/fp1)^2) * ...
    (1+(Fnyq/fp2)^2)-1);

Hctle_stage = ...
    (1+1j*f/fz)./ ...
    ((1+1j*f/fp1).* ...
     (1+1j*f/fp2));

Hctle = Hctle_stage.^CTLE_Stages;

Htotal = Hdd.*Hctle;

%% 7. Frequency response

figure('Color','w');

plot(f/1e9,20*log10(abs(Hdd_original)), ...
    '--','Color',[0.5 0.5 0.5], ...
    'LineWidth',1.5);

hold on;

plot(f/1e9,20*log10(abs(Hdd)), ...
    'k','LineWidth',1.8);

plot(f/1e9,20*log10(abs(Hctle)), ...
    'Color',[0 0.3 0.7], ...
    'LineWidth',1.8);

plot(f/1e9,20*log10(abs(Htotal)), ...
    'Color',[0.7 0 0], ...
    'LineWidth',2);

xline(Fnyq/1e9,'--k','Nyquist');

grid on;
xlabel('Frequency (GHz)');
ylabel('Magnitude (dB)');
title('Channel and CTLE Response');

legend('Original Channel', ...
       '30-dB Channel', ...
       'CTLE', ...
       'Channel + CTLE', ...
       'Location','southwest');

xlim([0 40]);

%% 8. Apply channel and CTLE

Nfft = 2^nextpow2(length(tx)+65536);

ff = (0:Nfft-1)'*Fs/Nfft;

ff(ff >= Fs/2) = ...
    ff(ff >= Fs/2)-Fs;

Hch = interp1(f,Hdd,abs(ff),'linear',0);

Hafe = interp1(f,Htotal,abs(ff),'linear',0);

% Hermitian symmetry
Hch(ff < 0) = conj(Hch(ff < 0));
Hafe(ff < 0) = conj(Hafe(ff < 0));

Hch(1) = real(Hch(1));
Hafe(1) = real(Hafe(1));

Hch(Nfft/2+1) = real(Hch(Nfft/2+1));
Hafe(Nfft/2+1) = real(Hafe(Nfft/2+1));

TX_FFT = fft(tx,Nfft);

rx_channel = real(ifft(TX_FFT.*Hch));

rx_ctle = real(ifft(TX_FFT.*Hafe));

%% 9. Find sampling phase

pulse = zeros(Nfft,1);
pulse(1:SPS) = 1;

pulse_channel = real(ifft( ...
    fft(pulse).*Hch));

pulse_ctle = real(ifft( ...
    fft(pulse).*Hafe));

[~,peak_channel] = max(abs(pulse_channel));

[~,peak_idx] = max(abs(pulse_ctle));

sample_idx = peak_idx+(0:Nsym-1)'*SPS;

assert(sample_idx(end) <= Nfft, ...
    'Insufficient FFT length');

%% 10. Track and hold reference samples

% Ideal baud-rate sampling
rx_sample = rx_ctle(sample_idx);

%% 11. Train 3-tap analog FFE

% Causal three-tap FFE:
% y[n] = a0*x[n]+a1*x[n-1]+a2*x[n-2]

Xa = zeros(Nsym,3);

Xa(:,1) = rx_sample;

Xa(2:end,2) = rx_sample(1:end-1);

Xa(3:end,3) = rx_sample(1:end-2);

train_idx = (3:Ntrain)';

Xtrain = Xa(train_idx,:);

target = tx_voltage(train_idx);

% Regularized least-squares training
lambda = 1e-3*trace(Xtrain'*Xtrain)/3;

a_ffe = (Xtrain'*Xtrain + ...
    lambda*eye(3)) \ ...
    (Xtrain'*target);

% Normalize main tap
assert(abs(a_ffe(1)) > 1e-12, ...
    'Invalid analog FFE main tap');

a_ffe = a_ffe/abs(a_ffe(1));

%% 12. VGA gain setting

% Predict analog FFE output
afe_predict = Xa*a_ffe;

% Set gain using training data only
gain = 0.9*ADC_FS / ...
    max(abs(afe_predict(train_idx)));

% Physical signal order:
% CTLE -> VGA -> T/H -> Analog FFE

rx_vga = rx_ctle*gain;

th_sample = rx_vga(sample_idx);

%% 13. Embedded analog FFE

rx_analog_ffe = filter( ...
    a_ffe,1,th_sample);

%% 14. ADC input noise

adc_noise = Noise_rms*randn(Nsym,1);

adc_in = rx_analog_ffe+adc_noise;

SNR_actual = 10*log10( ...
    mean(rx_analog_ffe(Ntrain+1:end).^2) / ...
    mean(adc_noise(Ntrain+1:end).^2));

%% 15. 6-bit ADC quantization

adc_raw = round(adc_in/LSB);

clip_rate = mean( ...
    adc_raw < -32 | adc_raw > 31);

adc_code = min(max(adc_raw,-32),31);

adc_voltage = adc_code*LSB;

% Normalized output for existing DSP
adc_out = adc_code/32;

assert(all(adc_code >= -32 & ...
           adc_code <= 31));

assert(all(adc_code == round(adc_code)));

assert(length(adc_code) == Nsym);

%% 16. ADC output histogram

figure('Color','w');

histogram(adc_code, ...
    -32.5:1:31.5, ...
    'FaceColor',[0.7 0 0]);

grid on;
xlabel('ADC Code');
ylabel('Count');
title('6-bit ADC Output Distribution');

%% 17. Eye diagram comparison

figure('Color','w');

t_eye = (0:2*SPS-1)/SPS;

subplot(1,2,1);
hold on;

for k = 100:1000

    idx = peak_channel+(k-1)*SPS-SPS;

    segment = rx_channel( ...
        idx:idx+2*SPS-1);

    plot(t_eye,segment*1e3, ...
        'Color',[0.7 0 0]);

end

grid on;
xlabel('Time (UI)');
ylabel('Differential Voltage (mV)');
title('After Channel');
xlim([0 2]);

subplot(1,2,2);
hold on;

for k = 100:1000

    idx = peak_idx+(k-1)*SPS-SPS;

    segment = rx_vga( ...
        idx:idx+2*SPS-1);

    plot(t_eye,segment*1e3, ...
        'Color',[0.7 0 0]);

end

grid on;
xlabel('Time (UI)');
ylabel('Differential Voltage (mV)');
title('After CTLE and VGA');
xlim([0 2]);

%% 18. Sample distribution comparison

figure('Color','w');

K = (Ntrain+1:Ntrain+2000)';

subplot(3,1,1);

plot(K,th_sample(K)*1e3,'.', ...
    'Color',[0.7 0 0]);

grid on;
ylabel('mV');
title('T/H Output');

subplot(3,1,2);

plot(K,rx_analog_ffe(K)*1e3,'.', ...
    'Color',[0.7 0 0]);

grid on;
ylabel('mV');
title('Embedded Analog FFE Output');

subplot(3,1,3);

plot(K,adc_code(K),'.', ...
    'Color',[0.7 0 0]);

grid on;
xlabel('Symbol Index');
ylabel('ADC Code');
title('6-bit ADC Output');

%% 19. Print simulation results

IL_final = -20*log10(abs( ...
    interp1(f,Hdd,Fnyq,'linear')));

CTLE_gain = 20*log10(abs( ...
    interp1(f,Hctle,Fnyq,'linear')));

fprintf('\n===== System Information =====\n');

fprintf('Data rate = %.2f Gb/s\n',Rb/1e9);
fprintf('Symbol rate = %.2f Gbaud\n',Rs/1e9);
fprintf('Nyquist = %.2f GHz\n',Fnyq/1e9);

fprintf('\n===== Channel =====\n');

fprintf('Original loss = %.2f dB\n',IL_original);
fprintf('Final loss = %.2f dB\n',IL_final);

fprintf('\n===== CTLE =====\n');

fprintf('CTLE boost = %.2f dB\n',CTLE_gain);
fprintf('Zero = %.3f GHz\n',fz/1e9);
fprintf('Pole 1 = %.3f GHz\n',fp1/1e9);
fprintf('Pole 2 = %.3f GHz\n',fp2/1e9);

fprintf('\n===== VGA =====\n');

fprintf('VGA gain = %.4f V/V\n',gain);
fprintf('VGA gain = %.2f dB\n',20*log10(gain));

fprintf('\n===== Analog FFE =====\n');

disp(a_ffe.');

fprintf('\n===== ADC =====\n');

fprintf('ADC resolution = %d bits\n',Nbit);
fprintf('ADC FSR = %.2f mVppd\n',ADC_Vppd*1e3);
fprintf('ADC LSB = %.4f mV\n',LSB*1e3);
fprintf('ADC noise = %.2f mVrms\n',Noise_rms*1e3);
fprintf('ADC input SNR = %.2f dB\n',SNR_actual);

fprintf('ADC code range = %d to %d\n', ...
    min(adc_code),max(adc_code));

fprintf('Clipping rate = %.6f %%\n', ...
    clip_rate*100);

%% 20. Save DSP input data

save(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_Data_AFE.mat'), ...
    'tx_sym','bits','adc_code','adc_out', ...
    'rx_sample','Rs','UI','Nsym','Ntrain', ...
    'Rb','Fnyq','IL_final','CTLE_gain', ...
    'a_ffe','gain','SNR_actual','clip_rate', ...
    'adc_in','adc_voltage','Noise_rms', ...
    'th_sample','rx_analog_ffe');

disp('PAM4 RX AFE input model completed.');