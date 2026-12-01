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

%% GENERATE ID VS VGS PLOT
figure;
plot(VGS,ID_VGS,'r.','LineWidth',1,'MarkerSize',8);
grid on;
box off;
xlabel('V_{GS} (V)','FontSize',13,'FontWeight','bold');
ylabel('I_D (A)','FontSize',13,'FontWeight','bold');
title(sprintf('I_D vs V_{GS} @ V_{DS} = %.2f V Experimental Data',VDS_BIAS), ...
    'FontSize',14,'FontWeight','bold');
legend('I_D(V_{GS})','FontSize',13,'FontWeight','bold','Location','best');
xlim([min(VGS) max(VGS)]);
ylim([min(ID_VGS) max(ID_VGS)]);

%% GENERATE ID VS VDS PLOT
figure;
plot(VDS,ID_VDS,'b.','LineWidth',1,'MarkerSize',8);
grid on;
box off;
xlabel('V_{DS} (V)','FontSize',13,'FontWeight','bold');
ylabel('I_D (A)','FontSize',13,'FontWeight','bold');
title(sprintf('I_D vs V_{DS} @ V_{GS} = %.2f V Experimental Data',VGS_BIAS),'FontSize',14,'FontWeight','bold');
legend('I_D(V_{DS})','FontSize',13,'FontWeight','bold','Location','best');
xlim([min(VDS) max(VDS)]);
ylim([min(ID_VDS) max(ID_VDS)]);

%% PARAMETER EXTRACTION %%
%% VT Extraction %%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
ID_VGS_MIN = 5E-3; % Beginning of square law model. Will determine VT accuracy
VALID_INDEX = (ID_VGS > ID_VGS_MIN); % Logical array is returned
VGS_SATURATION = VGS(VALID_INDEX); % Only logical values of 1 are used
ID_VGS_SATURATION = ID_VGS(VALID_INDEX);

% 1st degree polynomial y=mx+b fit applied to sqrt(ID(VGS)) equation
SQRT_ID_VGS_SATURATION_COEFFICIENTS = polyfit(VGS_SATURATION,sqrt(ID_VGS_SATURATION),1);
mGS = SQRT_ID_VGS_SATURATION_COEFFICIENTS(1); % Slope
bGS = SQRT_ID_VGS_SATURATION_COEFFICIENTS(2); % Y-intercept
Vthreshold = -bGS/mGS;
figure;
plot(VGS_SATURATION,sqrt(ID_VGS_SATURATION),'r.','MarkerSize',10);
hold on;

VGS_FIT = linspace(Vthreshold,max(VGS_SATURATION),1000);
SQRT_ID_FIT = polyval(SQRT_ID_VGS_SATURATION_COEFFICIENTS,VGS_FIT);
plot(VGS_FIT,SQRT_ID_FIT,'b-','LineWidth',1);
xline(Vthreshold,'--k','V_T');
grid on;
box off;
xlabel('V_{GS} (V)','FontSize',13,'FontWeight','bold');
ylabel('\surd{I_D}','FontSize',13,'FontWeight','bold');
title('\surd{I_D} vs V_{GS}', 'FontSize', 14, 'FontWeight', 'bold');
legend('Experimental Data','Linear Fit','V_T','Location','best','FontSize',13,'FontWeight','bold');
fprintf('Vt = %.4f V\n',Vthreshold);
xlim([min(VGS),max(VGS_SATURATION)]);
ylim([0,max(sqrt(ID_VGS_SATURATION))]);


%%LAMBDA Extraction%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
VDS_MIN = VGS_BIAS - Vthreshold+0.5; % 0.5V margin
VALID_INDEX_2 = (VDS > VDS_MIN); %Logical array is returned
VDS_SATURATION = VDS(VALID_INDEX_2); %Only logical values of 1 are used
ID_VDS_SATURATION = ID_VDS(VALID_INDEX_2);
ID_VDS_LINE_COEFFICIENTS = polyfit(VDS_SATURATION,ID_VDS_SATURATION,1);
mDS = ID_VDS_LINE_COEFFICIENTS(1);
bDS = ID_VDS_LINE_COEFFICIENTS(2);
Lambda = mDS/bDS;
ro=1/mDS; %General ro

figure;
plot(VDS,ID_VDS,'r.','LineWidth',1);
hold on;
VDS_FIT = linspace(VDS_MIN,max(VDS),1000);
ID_VDS_FIT = polyval(ID_VDS_LINE_COEFFICIENTS,VDS_FIT);
plot(VDS_FIT,ID_VDS_FIT,'b-','LineWidth',1);
xlabel('V_{DS} (V)','FontSize',13,'FontWeight','bold');
ylabel('I_D (A)','FontSize',13,'FontWeight','bold');
legend('Experimental Data','Linear Fit','Location','best','FontSize',13,'FontWeight','bold');
grid on;
box off;
ylim([0,max(ID_VDS_SATURATION)]);
title('I_{D} vs V_{DS} Linear Fit', 'FontSize', 14, 'FontWeight', 'bold');
fprintf('Lambda = %.6f 1/V\n',Lambda);
fprintf('ro = %.2f Ohms\n', ro);
%fprintf('ro = %.6f Ohms\n',ro);

%%KN %%EXTRACTION%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
Kn = 2*mGS^2/(1+Lambda*VDS_BIAS);
fprintf('Kn = %.6f A/V^2\n', Kn);

%%gm EXTRACTION%%%%
Gm = 2*mGS*(VGS_BIAS*mGS+bGS); %Using definition 
fprintf('gm (Definition) = %.6f S\n',Gm);

gm = gradient(ID_VGS_SATURATION, VGS_SATURATION);% Calculate experimental Transconductance
gm_BIAS = interp1(VGS_SATURATION, gm, VGS_BIAS, 'linear');% Extract gm at VGS_BIAS
figure;
plot(VGS_SATURATION, gm, 'r-', 'LineWidth', 1);
hold on;
plot(VGS_BIAS, gm_BIAS, 'bo', 'MarkerSize', 4, 'MarkerFaceColor', 'b');% Mark the operating point
grid on;
box off;
xlabel('V_{GS} (V)','FontSize',13,'FontWeight','bold');
ylabel('g_m (S)','FontSize',13,'FontWeight','bold');
title('MOSFET gm Gradient Extraction');
legend('Experimental g_m', 'Operating Point','Location','best','FontSize',13,'FontWeight','bold');
fprintf('gm (Gradient) = %.6f S\n',gm_BIAS);





%% RECONSTRUCT SQUARE LAW MODEL VS EXPERIMENTAL DATA %%%%%%%%%%%%%%%%%%%%%
%% ID VS VGS @ CONSTANT VDS %%%%%%%%%%%%%%%%%%%%%%%

VGS_MODEL = linspace(min(VGS), max(VGS), 1000);

% Select saturation region
VALID_VGS = (VGS_MODEL > Vthreshold) & (VDS_BIAS >= VGS_MODEL - Vthreshold);
VGS_MODEL_SAT = VGS_MODEL(VALID_VGS);

% Square law model in saturation
ID_VGS_MODEL = (Kn/2)*(VGS_MODEL_SAT - Vthreshold).^2*(1 + Lambda*VDS_BIAS);

% Create NEW figure
figure;
plot(VGS, ID_VGS, 'r.', 'LineWidth', 1,'MarkerSize',8);
hold on;
plot(VGS_MODEL_SAT, ID_VGS_MODEL, 'b-', 'LineWidth', 1.5);
grid on;
box off;
xlabel('V_{GS} (V)','FontSize',13,'FontWeight','bold');
ylabel('I_D (A)','FontSize',13,'FontWeight','bold');
title(sprintf('I_D vs V_{GS} @ V_{DS} = %.2f V Square Law Reconstruction',VDS_BIAS),'FontSize',14,'FontWeight','bold');
legend('Experimental Data','Square Law Model','FontSize',13,'FontWeight','bold','Location','best');
xlim([Vthreshold-0.5 max(VGS_MODEL_SAT)]);
ylim([0 max(ID_VGS_MODEL)]);


%% ID VS VDS @ CONSTANT VGS %%%%%%%%%%%%%%%%%%%%%%%
VDS_MODEL = linspace(min(VDS), max(VDS), 1000);

% Select saturation region
VALID_VDS = (VDS_MODEL >= VGS_BIAS - Vthreshold) & (VGS_BIAS > Vthreshold);
VDS_MODEL_SAT = VDS_MODEL(VALID_VDS);

% Square law model in saturation
ID_VDS_MODEL = (Kn/2)*(VGS_BIAS - Vthreshold)^2*(1 + Lambda*VDS_MODEL_SAT);

% Create NEW figure
figure;
plot(VDS, ID_VDS, 'b.', 'LineWidth', 1);
hold on;
plot(VDS_MODEL_SAT, ID_VDS_MODEL, 'r.', 'LineWidth', 1.5);
grid on;
box off;
xlabel('V_{DS} (V)','FontSize',13,'FontWeight','bold');
ylabel('I_D (A)','FontSize',13,'FontWeight','bold');
title(sprintf('I_D vs V_{DS} @ V_{GS} = %.2f V Square Law Reconstruction',VGS_BIAS),'FontSize',14,'FontWeight','bold');
legend('Experimental Data','Square Law Model','FontSize',13,'FontWeight','bold','Location','best');
%xlim([0 max(VDS_MODEL_SAT)]);
%ylim([0 max(ID_VDS_MODEL)]);

%% GM EXTRACTION USING LOCAL 2ND ORDER POLYNOMIAL FIT %%%%%%%%%%%%%%%%
% Compare gradient method with quadratic polynomial derivative
% Local fitting window: +/- 300 mV around VGS_BIAS

VGS_OP = VGS_BIAS;
VGS_WINDOW = 0.5;  % Volts

% Select experimental data within +/- 300 mV of operating point
VALID_LOCAL = (VGS_SATURATION >= VGS_OP - VGS_WINDOW) & ...
              (VGS_SATURATION <= VGS_OP + VGS_WINDOW);

VGS_LOCAL = VGS_SATURATION(VALID_LOCAL);
ID_LOCAL = ID_VGS_SATURATION(VALID_LOCAL);

% Verify sufficient data points
if numel(unique(VGS_LOCAL)) < 3
    error('Not enough unique VGS points within +/- 300 mV for quadratic fit.');
end

% Fit second-degree polynomial: ID = a*VGS^2 + b*VGS + c
P2 = polyfit(VGS_LOCAL, ID_LOCAL, 2);

% Differentiate polynomial: gm = 2*a*VGS + b
P2_DERIVATIVE = polyder(P2);

% Evaluate derivative at operating point
gm_POLYFIT = polyval(P2_DERIVATIVE, VGS_OP);

% Existing gradient-based gm from Code 1
gm_GRADIENT = gm_BIAS;
fprintf('gm (Polynomial Fit):%.6f S\n', gm_POLYFIT);

%% FIGURE 1: LOCAL QUADRATIC FIT AND TANGENT AT OPERATING POINT %%%%%%%%
VGS_FIT_LOCAL = linspace(min(VGS_LOCAL), max(VGS_LOCAL), 500);

% Evaluate fitted ID curve
ID_FIT_LOCAL = polyval(P2, VGS_FIT_LOCAL);

% Calculate fitted ID at operating point
ID_OP = polyval(P2, VGS_OP);

% Tangent line using extracted gm
ID_TANGENT = ID_OP + gm_POLYFIT * (VGS_FIT_LOCAL - VGS_OP);

figure;
plot(VGS_LOCAL, ID_LOCAL*1000, 'ro');
hold on;

plot(VGS_FIT_LOCAL, ID_FIT_LOCAL*1000, 'b-','LineWidth', 1);
plot(VGS_FIT_LOCAL, ID_TANGENT*1000, 'g--','LineWidth', 1);
plot(VGS_OP, ID_OP*1000, 'ko','MarkerSize', 4, 'MarkerFaceColor', 'k');
xline(VGS_OP, 'k:', 'VGS Operating Point');
grid on;
box off;
xlabel('V_{GS} (V)', 'FontSize', 13, 'FontWeight', 'bold');
ylabel('I_D (mA)', 'FontSize', 13, 'FontWeight', 'bold');
title('Local Quadratic Fit and Tangent at Operating Point for g_m Extraction', ...
    'FontSize', 14, 'FontWeight', 'bold');
legend('Experimental Data','2nd Order Polynomial Fit','Tangent at Operating Point', ...
       'Operating Point', ...
       'Location', 'best','FontSize',13,'FontWeight','bold');
fprintf('gm = %.6f*VGS + %.6f\n', P2_DERIVATIVE(1), P2_DERIVATIVE(2));

%% FIGURE 2: GRADIENT VS POLYNOMIAL GM COMPARISON %%%%%%%%%%%%%%%%%%%%%%
% Evaluate polynomial derivative across local VGS range
gm_POLYFIT_CURVE = polyval(P2_DERIVATIVE, VGS_FIT_LOCAL);

% Extract gradient gm values within local window
gm_LOCAL_GRADIENT = gm(VALID_LOCAL);

figure;

plot(VGS_LOCAL, gm_LOCAL_GRADIENT*1000, 'r.-','LineWidth', 1, 'MarkerSize', 4);
hold on;
plot(VGS_FIT_LOCAL, gm_POLYFIT_CURVE*1000, 'b-','LineWidth', 1);

% Mark both gm values at operating point
plot(VGS_OP, gm_GRADIENT*1000, 'ro','MarkerSize', 4, 'MarkerFaceColor', 'r');
plot(VGS_OP, gm_POLYFIT*1000, 'bo','MarkerSize', 4, 'MarkerFaceColor', 'b');
xline(VGS_OP, 'k--', 'VGS Operating Point');
grid on;
box off;
xlabel('V_{GS} (V)', 'FontSize', 13, 'FontWeight', 'bold');
ylabel('g_m (mS)', 'FontSize', 13, 'FontWeight', 'bold');
title('Transconductance: Gradient vs 2nd Order Polynomial', ...
    'FontSize', 14, 'FontWeight', 'bold');
legend('Experimental Gradient','Quadratic Polynomial Derivative', 'Gradient gm at OP', ...
       'Polyfit gm at OP','Location', 'best','FontSize',13,'FontWeight','bold');

%% PRINT GENERAL LTSPICE MODEL (NO LIBRARY FILE NEEDED)
% Use only GLOBAL extractions: Vthreshold, Kn, Lambda, ro, Gm, gm_BIAS.
% The local quadratic polynomial fit is NOT used for this model.
%
% LEVEL=1, with W/L=1, matches the saturation equation:
% ID = (Kn/2)*(VGS-Vthreshold)^2*(1+Lambda*VDS).
% ro and gm are bias-dependent reference results, not LEVEL=1 coefficients.
% Do not add a separate ro resistor: LAMBDA models channel-length modulation.

LTSPICE_MODEL_NAME = 'LAB_NMOS';
if any(~isfinite([Vthreshold, Kn, Lambda])) || Kn <= 0
    error('Invalid general VT, Kn, or Lambda; cannot print the LTspice model.');
end
if Lambda < 0
    warning('Extracted Lambda is negative. Check the VDS fit and sign conventions.');
end
if isfinite(ro) && ro <= 0
    warning('Extracted general ro is non-positive. Check the VDS fit.');
end

fprintf('\n==============================================================\n');
fprintf('COPY THE FOLLOWING LINES INTO AN LTSPICE SPICE DIRECTIVE:\n');
fprintf('==============================================================\n');
fprintf('.model %s NMOS (LEVEL=1 VTO=%.15g KP=%.15g LAMBDA=%.15g GAMMA=0)\n', ...
    LTSPICE_MODEL_NAME, Vthreshold, Kn, Lambda);
