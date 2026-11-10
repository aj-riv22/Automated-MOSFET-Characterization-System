clear figure; clc; close all;
% sample data for code
% transfer curve, VDS held high enough for saturation
VDS_BIAS = 10;
VGS = 0:0.5:5;
ID_VGS = [1e-6 1e-6 1e-6 1e-6 1e-6 ...
          0.0025 0.0100 0.0225 0.0400 0.0625 0.0900];

% output curve: VGS held at 5 V
VGS_BIAS = 5;
VDS = 0:0.5:10;
ID_VDS = [0 0.027775 0.051000 0.069525 0.083200 ...
          0.091875 0.095400 0.096300 0.097200 0.098100 ...
          0.099000 0.099900 0.100800 0.101700 0.102600 ...
          0.103500 0.104400 0.105300 0.106200 0.107100 ...
          0.108000];

% plot ID vs VGS
figure;
plot(VGS, ID_VGS * 1000, 'r-o', 'LineWidth', 1.5);
grid on;
xlabel('V_{GS} (V)');
ylabel('I_D (mA)');
title('I_D versus V_{GS}, V_{DS} = 10 V');
xlim([0 5]);
ylim([0 100]);

% plot ID vs VDS
figure;
plot(VDS, ID_VDS * 1000, 'b-o', 'LineWidth', 1.5);
grid on;
xlabel('V_{DS} (V)');
ylabel('I_D (mA)');
title('I_D versus V_{DS}, V_{GS} = 5 V');
xlim([0 10]);
ylim([0 115]);

% only works in saturation region because sqrt(id) = sqrt(kn/2) * (VGS - Vth) => y = mx + b
% need a way to filter out pairs that are not in saturation region aka, if ID < 0.01, then it is not in saturation region.
for i = 1:length(ID_VGS)
	if ID_VGS(i) < 0.001
		ID_VGS(i) = NaN;
		VGS(i) = NaN;
	end
end

VGS_sat = VGS(isfinite(VGS));
ID_VGS_sat = ID_VGS(isfinite(ID_VGS));

% to extract gm, we use ID vs VGS data
p = polyfit(VGS_sat, ID_VGS_sat, 1);
gm = p(1); 

% to extract vth and kn, we use sqrt(ID) vs VGS data
p1 = polyfit(VGS_sat, sqrt(ID_VGS_sat), 1);
vth = -p1(2)/p1(1);
kn = 2 * p1(1)^2; 


% extracting ro, lambda from the ID vs VDS
% VGS is fixed at VGS_BIAS, so we can use that to filter out pairs that are not in saturation region. If VDS < VGS_BIAS - vth, then it is not in saturation region.
for i = 1:length(ID_VDS)
	if VDS(i) < VGS_BIAS - vth
		ID_VDS(i) = NaN;
		VDS(i) = NaN;
	end
end

VDS_sat = VDS(isfinite(VDS));
ID_VDS_sat = ID_VDS(isfinite(ID_VDS));

p2 = polyfit(VDS_sat, ID_VDS_sat, 1); 
ro = 1 / p2(1); 
lambda = p2(1) / p2(2); 

% filtered plot of ID vs VGS
figure;
plot(VGS, ID_VGS * 1000, 'r-o', 'LineWidth', 1.5);
grid on;
xlabel('V_{GS} (V)');
ylabel('I_D (mA)');
title('Extracted Saturation Region for I_D versus V_{GS}, V_{DS} = 10 V');
xlim([0 5]);
ylim([0 100]);

% filtered plot ID vs VDS
figure;
plot(VDS, ID_VDS * 1000, 'b-o', 'LineWidth', 1.5);
grid on;
xlabel('V_{DS} (V)');
ylabel('I_D (mA)');
title('Extracted Saturation Region for I_D versus V_{DS}, V_{GS} = 5 V');
xlim([0 10]);
ylim([0 115]);
hold on

disp("Vth: " + vth + " V")
disp("kn:  " + kn + " A/V^2")
disp("gm: " + gm + " S")
disp("lambda: " + lambda + " V^-1")
disp("ro: " + ro + " ohm")

% checking the accuracy of our extraction method using the parameters
ID_model = zeros(size(VDS_sat));

for i = 1:length(VDS_sat)
    ID_model(i) = (kn / 2) * (VGS_BIAS - vth)^2 * (1 + lambda * VDS_sat(i));
end

% overlay ID_model vs VDS_sat with ID_VDS graph
figure;
plot(VDS_sat, ID_model * 1000, 'g-o', 'LineWidth', 1.5);
grid on;
xlabel('V_{DS} (V)');
ylabel('I_D (mA)');
title('Reconstruction of I_D versus V_{DS}, V_{GS} = 5 V using calculated parameters');
xlim([0 10]);
ylim([0 115]);
