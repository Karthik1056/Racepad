# Repository Guidelines

## Project Structure

Racepad turns an Android phone into a Windows virtual racing wheel or gamepad over Wi-Fi or USB tethering.

- `mobile/lib/` contains the Flutter app. Put screens in `screens/`, reusable controls in `widgets/`, and networking, sensors, and storage in `services/`. Android platform code and resources live under `mobile/android/app/src/main/`.
- `pc/app.py` launches the Windows companion. `pc/server.py` receives UDP input, `pc/protocol.py` handles packet encoding and decoding, `pc/drivers.py` manages virtual controllers, and `pc/web_ui.py` serves the browser UI.
- Tests live in `mobile/test/` and `pc/tests/`. Keep generated output such as `mobile/build/` and Python `__pycache__/` out of contributions.

## Build, Test, and Development

- From `mobile/`, run `flutter pub get` to install dependencies, `flutter run` to launch on a connected Android device, and `flutter build apk --debug` to build a debug APK.
- From `pc/`, run `python -m pip install -r requirements.txt` to install dependencies. Run `python app.py` for the desktop and browser interfaces or `python app.py --web` for the browser interface alone at `http://localhost:8765`. Windows controller output uses vJoy or ViGEmBus.

## Coding Style

Use two-space indentation in Dart, `snake_case.dart` filenames, `UpperCamelCase` types, and `lowerCamelCase` members. From `mobile/`, run `dart format lib test` and `flutter analyze` using the configured Flutter lints. Use four-space indentation in Python, `snake_case` functions and modules, and `PascalCase` classes.

## Testing

Run `flutter test` from `mobile/` and `python -m pytest -v` from `pc/`. Name Flutter test files `*_test.dart` and pytest files and functions `test_*`. For UDP protocol changes, update both the Dart client and Python companion and test packet compatibility on both sides. For input or driver changes, verify behavior with an Android device and the affected Windows controller backend.

## Commits and Pull Requests

Use short, imperative commit subjects such as `Fix UDP sequence handling`. In pull requests, explain the behavior change, list the checks you ran, and link the related issue when available. Include screenshots for visible UI changes.
