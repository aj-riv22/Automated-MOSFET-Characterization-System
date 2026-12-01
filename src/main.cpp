
#include <Arduino.h>
#include <Wire.h>
#include <Adafruit_MCP4725.h>

// Analog measurement pins
const uint16_t INA213_ADC = A1;
const uint16_t VD_ADC_DIVIDER = A2;
const uint16_t VG_ADC = A3;

// MCP4725 external DAC
Adafruit_MCP4725 VD_DAC;

// Calibration constants
const float VCC = 5.05f;
const float INA213_GAIN = 50.02f;
const float DRAIN_GAIN = 2.01133f;

// ID vs VGS sweep (Limited by Drain Current Limit)
const float GATE_STEP_SIZE = 0.0125f;
const uint16_t GATE_NUMBER_STEPS = round(5.0f / GATE_STEP_SIZE);
const float VD_TARGET = 5;
const uint16_t VD_TARGET_DAC_CODE = constrain(round(4096.0f * (VD_TARGET / 2.0f) / VCC), 0, 4095);

// ID vs VDS sweep (Limited by Drain Current Limit as well as VD Limit)
const float DRAIN_STEP_SIZE = 0.0125f;
const uint16_t DRAIN_NUMBER_STEPS = round(5.0f / DRAIN_STEP_SIZE);
const float VG_TARGET = 3.8;
const uint16_t VG_TARGET_DAC_CODE = constrain(round(4096.0f * VG_TARGET / VCC), 0, 4095);
const float VD_LIMIT = 5.0f; //Set numerical value for VD limit during ID vs VDS sweep. [0-10]V.
const uint16_t VD_LIMIT_DAC_CODE = round(2048*VD_LIMIT/VCC);

// Number of samples averaged for ID vs VGS and ID vs VDS
const uint8_t VGS_AVG_SAMPLES = 16;
const uint8_t VDS_AVG_SAMPLES = 16;


// Safety and timing
const float ID_CUTOFF = 0.035f; //Bias point plus a bit more
const unsigned long BETWEEN_SWEEPS_MS = 500;

// Button logic
bool completed = false;
const uint8_t BUTTON = 2;

void setup()
{
  Serial.begin(115200);
  for (auto startNow = millis() + 2500; !Serial && millis() < startNow; delay(500));

  pinMode(BUTTON, INPUT);
  pinMode(INA213_ADC, INPUT);
  pinMode(VD_ADC_DIVIDER, INPUT);
  pinMode(VG_ADC, INPUT);
  pinMode(A0, OUTPUT);

  analogWriteResolution(12);
  analogReadResolution(14);

  Wire.begin();
  VD_DAC.begin(0x62, &Wire);

  VD_DAC.setVoltage(0, false);
  analogWrite(DAC, 0);
}

void loop()
{
  if (digitalRead(BUTTON) && !completed)
  {
    completed = true;

    // ===== SWEEP 1: ID vs VGS =====

    Serial.println("START");

    analogWrite(DAC, 0);
    VD_DAC.setVoltage(VD_TARGET_DAC_CODE, false);
    delay(100);

    for (uint16_t i = 0; i <= GATE_NUMBER_STEPS; i++)
    {
      float VG_SET = GATE_STEP_SIZE * i;
      uint16_t VG_SET_DAC = constrain(round(VG_SET * 4096.0f / VCC), 0, 4095);

      analogWrite(DAC, VG_SET_DAC);
      delay(10);

      // Accumulate 16 raw ADC samples for VG and ID
      uint32_t VG_ADC_SUM = 0;
      uint32_t ID_ADC_SUM = 0;

      for (uint8_t sample = 0; sample < VGS_AVG_SAMPLES; sample++)
      {
        // Gate voltage ADC
        analogRead(VG_ADC);
        VG_ADC_SUM += analogRead(VG_ADC);

        // Drain current ADC
        analogRead(INA213_ADC);
        ID_ADC_SUM += analogRead(INA213_ADC);
      }

      // Average the raw ADC readings
      float VG_ADC_AVG = (float)VG_ADC_SUM / VGS_AVG_SAMPLES;
      float ID_ADC_AVG = (float)ID_ADC_SUM / VGS_AVG_SAMPLES;

      analogRead(VD_ADC_DIVIDER);
      float VD_HALF = analogRead(VD_ADC_DIVIDER) * (VCC / 16383.0f);

      // Convert averaged gate reading to voltage
      float VG_MEASURED = VG_ADC_AVG * VCC / 16383.0f;

      // Convert averaged current reading to amperes
      float ID_MEASURED = ID_ADC_AVG * (VCC / 16383.0f) / INA213_GAIN - VD_HALF / 98920.0f;//98920 comes for the lower resistor divider for VD

      float VD_MEASURED = VD_HALF * DRAIN_GAIN;

      // VGS SET, VGS ACTUAL, ID, VD
      Serial.print(VG_SET, 3);
      Serial.print(",");
      Serial.print(VG_MEASURED, 4);
      Serial.print(",");
      Serial.print(ID_MEASURED, 4);
      Serial.print(",");
      Serial.println(VD_MEASURED, 3);

      if (ID_MEASURED >= ID_CUTOFF)
      {
        break;
      }
    }

    // Turn off both DACs
    analogWrite(DAC, 0);
    VD_DAC.setVoltage(0, false);

    Serial.println("END_VGS");

    delay(BETWEEN_SWEEPS_MS);

    // ===== SWEEP 2: ID vs VDS =====
    // 16-sample averaging for VD and ID

    Serial.println("START_VDS");

    VD_DAC.setVoltage(0, false);
    analogWrite(DAC, VG_TARGET_DAC_CODE);
    delay(100);

    for (uint16_t i = 0; i <= DRAIN_NUMBER_STEPS; i++)
    {
      float VD_SET_VOLTAGE = DRAIN_STEP_SIZE * i;
      uint16_t VD_SET_DAC = constrain(round(VD_SET_VOLTAGE * 4096.0f / VCC), 0, 4095);

      if(VD_SET_DAC > VD_LIMIT_DAC_CODE) //If our requested DAC output greater than our VD limit, BREAK.
      {
        break;
      }

      VD_DAC.setVoltage(VD_SET_DAC, false);
      delayMicroseconds(10); //<----------Is this delay too short? 

      // Measure VGS once
      analogRead(VG_ADC);
      float VG_MEASURED = analogRead(VG_ADC) * VCC / 16383.0f;

      // Accumulate 16 raw ADC samples for VD and ID
      uint32_t VD_ADC_SUM = 0;
      uint32_t ID_ADC_SUM = 0;

      for (uint8_t sample = 0; sample < VDS_AVG_SAMPLES; sample++)
      {
        // Drain voltage ADC
        analogRead(VD_ADC_DIVIDER);
        VD_ADC_SUM += analogRead(VD_ADC_DIVIDER);

        // Drain current ADC
        analogRead(INA213_ADC);
        ID_ADC_SUM += analogRead(INA213_ADC);
      }

      // Average the raw ADC readings
      float VD_ADC_AVG = (float)VD_ADC_SUM / VDS_AVG_SAMPLES;

      float ID_ADC_AVG = (float)ID_ADC_SUM / VDS_AVG_SAMPLES;

      // Convert averaged drain reading to voltage
      float VD_HALF = VD_ADC_AVG * (VCC / 16383.0f);

      float VD_MEASURED = VD_HALF * DRAIN_GAIN;

      // Convert averaged current reading to amperes
      float ID_MEASURED = ID_ADC_AVG * (VCC / 16383.0f) / INA213_GAIN - VD_HALF / 98920.0f;

      // Send one averaged data point to MATLAB
      // VDS SET, VDS AVERAGED, ID AVERAGED, VG MEASURED
      Serial.print(VD_SET_VOLTAGE * 2.0f, 3);
      Serial.print(",");
      Serial.print(VD_MEASURED, 4);
      Serial.print(",");
      Serial.print(ID_MEASURED, 4);
      Serial.print(",");
      Serial.println(VG_MEASURED, 3);

      if (ID_MEASURED >= ID_CUTOFF)
      {
        break;
      }
    }

    // Shut down both DACs
    analogWrite(DAC, 0);
    VD_DAC.setVoltage(0, false);

    Serial.println("END");
  }

  // Reset when button is released
  if (!digitalRead(BUTTON))
  {
    completed = false;
  }
}

