# Health Monitor - Patient App

The patient side of a small health monitoring system. This Flutter app connects over Bluetooth LE to an Arduino Nano 33 BLE with a heart rate / SpO2 sensor and a temperature sensor, shows the live readings, and uploads them to Cloud Firestore.

A separate doctor app reads the same Firestore data to follow patients remotely:
[health_monitor---Doctor-APP](https://github.com/Sherifelshryf/health_monitor---Doctor-APP).

This is a student project, not a medical device. Do not use it for medical decisions.

## How the system fits together

```
Arduino Nano 33 BLE + sensors  --BLE-->  Patient app (this repo)  --writes-->  Cloud Firestore  --reads-->  Doctor app
```

## Features

- Scans for nearby Bluetooth LE devices (15 seconds) and lists them with a Connect button.
- On Android, asks for the Bluetooth and location permissions that scanning needs, and prompts you to turn on Bluetooth or location services if they are off.
- After connecting, subscribes to the Arduino's data characteristic and parses heart rate, SpO2 and temperature from each message.
- Shows the live values on cards: heart rate (bpm), temperature (°C), SpO2 (%) and a status card.
- Sends every reading to Cloud Firestore: the latest values go to `patients/patient_1`, and each reading is also added to `patients/patient_1/readings` as history.
- Analytics screen with line charts of the last 20 readings for heart rate, temperature and SpO2.
- Light and dark theme.

## Tech stack

- Flutter (Dart SDK ^3.7.0)
- flutter_blue_plus (Bluetooth LE)
- permission_handler and geolocator (Android permissions and location checks)
- firebase_core and cloud_firestore
- fl_chart (charts)
- Arduino sketch: ArduinoBLE, OneWire, DallasTemperature, DFRobot_BloodOxygen_S

## Hardware

- Arduino Nano 33 BLE
- MAX30102 heart rate and SpO2 sensor module that works with DFRobot's `DFRobot_BloodOxygen_S` library (I2C address 0x57)
- DS18B20 temperature sensor
- 4.7 kΩ resistor (pull-up for the DS18B20), jumper wires, breadboard

### Wiring (matches `arduino_code_guide.ino`)

MAX30102 module (I2C):
- VIN to 3.3V
- GND to GND
- SDA to SDA (A4)
- SCL to SCL (A5)

DS18B20:
- VCC to 3.3V
- GND to GND
- DATA to digital pin 3
- 4.7 kΩ resistor between VCC and DATA

## Arduino sketch

The sketch is `arduino_code_guide.ino`. The same file is in the doctor app repo.

1. In the Arduino Library Manager, install ArduinoBLE, OneWire, DallasTemperature and DFRobot_BloodOxygen_S.
2. Upload `arduino_code_guide.ino` to the Nano 33 BLE.
3. Open the Serial Monitor at 115200 baud. You should see "BLE device is now advertising".

What the sketch does:

- Advertises as `HealthMonitor` with service `180D` and one characteristic `2A37` (read and notify).
- While a phone is connected, it reads the sensors once per second and writes one text message to that characteristic, for example:

  ```
  HR:72 bpm | SpO2:98 % | T1:33.5C | T2:36.4C
  ```

  `T1` is the temperature from the MAX30102 module. `T2` is the DS18B20 reading.

The UUIDs are the standard Heart Rate ones, but the payload is plain text, not the standard binary Heart Rate format. Generic Bluetooth heart rate apps will not decode it.

## Getting started

You need Flutter (with Dart 3.7 or newer), an Android phone with Bluetooth LE, and your own Firebase project.

1. Create a Firebase project and turn on Cloud Firestore.
2. Add an Android app with the package name `com.example.bluetoothle`.
3. Download its `google-services.json` and put it in `android/app/`. This file is not in the repo. Do not commit it.
4. Install packages and run:

   ```bash
   flutter pub get
   flutter run
   ```

5. Power the Arduino, tap **Start Scan**, then **Connect** next to `HealthMonitor`.

The Android build is set up for Firebase through the Google Services Gradle plugin. The iOS, web and desktop folders are the standard Flutter ones and have no Firebase setup.

## Project structure

```
lib/main.dart              # the app: scanning, connection, live readings, Firestore upload, analytics
lib/create_icon.dart       # small helper app used to draw the app icon
lib/generate_icons.dart    # another helper app for the heart icon
arduino_code_guide.ino     # Arduino Nano 33 BLE sketch
assets/icons/              # app icon files
```

## Status and known limits

- The patient ID is fixed to `patient_1`, so every phone writes to the same patient record.
- The app shows and uploads `T1` (the MAX30102 module temperature). The DS18B20 reading (`T2`) is sent by the Arduino but not used by the app.
- The status card always shows "Normal" while connected. There is no check for abnormal readings yet.
- There is no sign-in. Anyone with access to the Firestore database can read the data, so lock down your Firestore rules for anything beyond a demo.
- `test/widget_test.dart` is still the Flutter template test and does not match this app.

## Troubleshooting

- **No devices found:** turn on Bluetooth and location services, grant the permissions, and check that the Arduino is powered and advertising (Serial Monitor).
- **Cannot connect:** reset the Arduino and scan again.
- **Connected but no values:** check the sensor wiring and the Serial Monitor output. The sketch stops at startup if the MAX30102 is not found ("MAX30102 init failed!").
- **No temperature from the DS18B20:** check the 4.7 kΩ pull-up and that DATA is on pin 3.

## License

MIT, Sherif Mohamed Samir. See [LICENSE](LICENSE).
