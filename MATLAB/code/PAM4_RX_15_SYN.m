clear; clc; close all;
T=readtable(fullfile(fileparts(fileparts(mfilename('fullpath'))),'05_RESULT','sdf_dsp_visual.csv'));
assert(height(T)==16373 && all(T.index==(11:16383)'));
assert(all(T.valid==1) && all(T.lane==mod(T.index,64)));
assert(all(all(isfinite(T{:, :}))));
Y=[T.adc/32,T.para/128,T.main/128,T.dfe/128];
names={'ADC Input','4-tap Parallel FFE','12-tap Main FFE','FFE + PU-DFE'};
red=[0.65 0.05 0.12];
% CSV index is zero-based causal FFE index; target symbol is index-3.
D=load(fullfile(fileparts(fileparts(mfilename('fullpath'))),'03_DATA','PAM4_RX_Data_AFE.mat'),'tx_sym','Ntrain');
ix=T.index+1-3;
ref=D.tx_sym(ix); ref=ref(:);
test=ix>D.Ntrain+16;
assert(any(test));
levels=[-1 -1/3 1/3 1];
figure('Color','w','Position',[100 100 1100 650]);
for k=1:4
 subplot(2,2,k);
 n=find(test); n=n(1:min(2000,numel(n)));
 plot(ix(n),Y(n,k),'.','Color',red,'MarkerSize',5);
 hold on; for l=levels, yline(l,':k'); end
 ylim([-2 2]); grid on; title(names{k});
 xlabel('Symbol index'); ylabel('Normalized amplitude');
end
exportgraphics(gcf,fullfile(fileparts(fileparts(mfilename('fullpath'))),'06_FIGURE','SDF_scatter.png'),'Resolution',300);
figure('Color','w','Position',[100 100 1100 650]);
edges=-2:0.025:2;
for k=1:4
 subplot(2,2,k); histogram(Y(test,k),edges,'Normalization','pdf','FaceColor',red,'EdgeColor','none');
 grid on; xlim([-2 2]); title(names{k}); xlabel('Normalized amplitude'); ylabel('PDF');
end
exportgraphics(gcf,fullfile(fileparts(fileparts(mfilename('fullpath'))),'06_FIGURE','SDF_histogram.png'),'Resolution',300);
figure('Color','w'); hold on;
for k=1:4
 histogram(Y(test & abs(ref-levels(k))<1e-6,2),edges,'Normalization','pdf','DisplayStyle','stairs','LineWidth',1.5);
end
xline(-43/128,'--k'); xline(43/128,'--k');
legend('-1','-1/3','+1/3','+1','Location','best'); grid on;
xlabel('Parallel FFE amplitude'); ylabel('Conditional PDF');
exportgraphics(gcf,fullfile(fileparts(fileparts(mfilename('fullpath'))),'06_FIGURE','SDF_partial_pdf.png'),'Resolution',300);
[~,ri]=min(abs(ref-levels),[],2);
allowed=[1 2;3 2;3 4];
ok=any(allowed(T.region,:)==ri,2);
fprintf('Held-out symbols: %d; PDER: %.8g\n',sum(test),mean(~ok(test)));
gray=[0 1 3 2]; truth=gray(ri); truth=truth(:);
e=bitxor(uint8(T.gray(test)),uint8(truth(test)));
fprintf('SDF vs transmitted bits BER: %.8g\n',sum(double(bitget(e,1))+double(bitget(e,2)))/(2*sum(test)));
for k=1:4
 fprintf('%s: RMS error = %.6f\n',names{k},sqrt(mean((Y(test,k)-ref(test)).^2)));
end
