
clear; clc; close all;

% SERIAL INITIALIZATION
ARDUINO = serialport("COM6",115200); %%Arduino serial port and baud rate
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

% GENERATE ID VS VGS PLOT
figure;
plot(VGS,ID_VGS,'r.','LineWidth',1);
grid on;
box off;
xlabel('V_{GS} (V)','FontSize',13,'FontWeight','bold');
ylabel('I_D (A)','FontSize',13,'FontWeight','bold');
title(sprintf('I_D vs V_{GS} @ V_{DS} = %.2f V',VDS_BIAS), ...
    'FontSize',14,'FontWeight','bold');
legend('I_D(V_{GS})','FontSize',13,'FontWeight','bold');
xlim([0 5]);
ylim([0 0.11]);

% GENERATE ID VS VDS PLOT
figure;
plot(VDS,ID_VDS,'b.','LineWidth',1);
grid on;
box off;
xlabel('V_{DS} (V)','FontSize',13,'FontWeight','bold');
ylabel('I_D (A)','FontSize',13,'FontWeight','bold');
title(sprintf('I_D vs V_{DS} @ V_{GS} = %.2f V',VGS_BIAS), ...
    'FontSize',14,'FontWeight','bold');
legend('I_D(V_{DS})','FontSize',13,'FontWeight','bold');
xlim([0 10]);
ylim([0 0.11]);


% extracting vth and kn from the ID vs VGS 
% only works in saturation region because sqrt(id) = sqrt(kn/2) * (Vgs - Vth) => y = mx + b
% need a way to filter out pairs that are not in saturation region aka, if id < 0.01, then it is not in saturation region.
for i = 1:length(ID_VGS)
	if ID_VGS(i) < 0.01
		ID_VGS(i) = NaN;
		VGS(i) = NaN;
	end
end

p = polyfit(VGS, sqrt(ID_VGS), 1); 
vth = -p(2)/p(1); % calculate the x-intercept of the fitted line. Which is also the voltage threshold
kn = 2 * p(1)^2; % calculate the transconductance parameter (kn) using the slope of the fitted line.

% extracting lambda from the ID vs VDS
% VGS is fixed at VGS_BIAS, so we can use that to filter out pairs that are not in saturation region. If VDS < VGS_BIAS - vth, then it is not in saturation region.
for i = 1:length(ID_VDS)
	if VDS(i) < VGS_BIAS - vth
		ID_VDS(i) = NaN;
		VDS(i) = NaN;
	end
end
% calculate lambda using the slope of the fitted line
p2 = polyfit(VDS, ID_VDS, 1); 
lambda = p2(1); % lambda is the slope of the fitted line

% gm and ro are dynamic parameters, meaning as the bias conditions change, so do these parameters. we can later prompt the user to enter the bias conditions and then calculate gm and ro based on those conditions. 


%%