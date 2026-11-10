
clear; clc; close all;

% SERIAL INITIALIZATION
ARDUINO = serialport("COM3",115200); %%Arduino serial port and baud rate
ARDUINO.Timeout = 60;
configureTerminator(ARDUINO,"LF");
pause(2);
flush(ARDUINO);

% WAIT FOR BUTTON PRESS
disp("Waiting for button press...");

while true
    if ARDUINO.NumBytesAvailable > 0
        if strcmp(strtrim(readline(ARDUINO)),"START")
            break;
        end
    else
        pause(0.01);
    end
end

% COLLECT ID VS VGS MEASUREMENTS
disp("Collecting ID vs VGS...");
dataVGS = zeros(0,2); %%Measured VGS and ID
VDS_BIAS = NaN; %%First measured VDS from Arduino

while true
    line = strtrim(readline(ARDUINO));

    if strcmp(line,"END_VGS")
        break;
    end

    values = sscanf(char(line),'%f,%f,%f,%f');

    if numel(values) == 4
        dataVGS(end+1,:) = values([2,3]).';

        % STORE FIRST MEASURED VDS AS BIAS
        if isnan(VDS_BIAS)
            VDS_BIAS = values(4);
        end
    end
end

% WAIT FOR SECOND SWEEP
disp("VGS sweep complete. Waiting for VDS sweep...");

while true
    if strcmp(strtrim(readline(ARDUINO)),"START_VDS")
        break;
    end
end

% COLLECT ID VS VDS MEASUREMENTS
disp("Collecting ID vs VDS...");
dataVDS = zeros(0,2); %%Measured VDS and ID
VGS_BIAS = NaN; %%First measured VGS from Arduino

while true
    line = strtrim(readline(ARDUINO));

    if strcmp(line,"END")
        break;
    end

    values = sscanf(char(line),'%f,%f,%f,%f');

    if numel(values) == 4
        dataVDS(end+1,:) = values([2,3]).';

        % STORE FIRST MEASURED VGS AS BIAS
        if isnan(VGS_BIAS)
            VGS_BIAS = values(4);
        end
    end
end

% STORE BOTH DATA PAIRS
VGS = dataVGS(:,1);
ID_VGS = dataVGS(:,2);

VDS = dataVDS(:,1);
ID_VDS = dataVDS(:,2);

disp("Both measurements completed.");
disp("ID vs VGS measurements: " + length(VGS));
disp("ID vs VDS measurements: " + length(VDS));

% DISPLAY MEASURED BIAS CONDITIONS
fprintf('ID vs VGS @ VDS = %.2f V\n',VDS_BIAS);
fprintf('ID vs VDS @ VGS = %.2f V\n',VGS_BIAS);

% CLOSE SERIAL CONNECTION
clear ARDUINO;
disp("Serial communication closed.");

% SAVE RESULTS
save('MOSFET_Characterization.mat', ...
    'VGS','ID_VGS','VDS','ID_VDS', ...
    'VDS_BIAS','VGS_BIAS');

disp("Saved MOSFET_Characterization.mat in the current MATLAB folder.");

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

% calculating kn using full square law
kn = (2 * p1(1)^2) / (1 + lambda * VDS_BIAS);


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

disp("VG_BIAS: " + VGS_BIAS + " V")
disp("VD_BIAS: " + VDS_BIAS + " V")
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

plot(VDS_sat, ID_model * 1000, 'g-o', 'LineWidth', 1.5);
grid on;
xlabel('V_{DS} (V)');
ylabel('I_D (mA)');
title('Reconstruction of I_D versus V_{DS}, V_{GS} = 5 V using calculated parameters');
xlim([0 10]);
ylim([0 115]);
hold off
