# GeauxPark
[![Android CI](https://github.com/tylerlallande/GeauxPark/actions/workflows/main.yml/badge.svg)](https://github.com/tylerlallande/GeauxPark/actions/workflows/main.yml)

**Task Board:** https://github.com/users/BrandonAvila76/projects/1 (milestones: MVP Nov 6, Final Nov 20)

Help students and football fans find parking before arriving at busy locations.


#  Geaux Park

**Geaux Park** is an Android app built with Flutter that helps users discover nearby parking locations quickly and conveniently. The goal is to make parking easier by providing a simple, user-friendly interface where users can explore parking options and find locations that fit their needs.

## Features

- **Parking Search:** Find parking locations in your desired area.
- **Interactive Map:** Explore parking locations visually.
- **Directions:** Open a lot and tap Get directions to see a road route and turn-by-turn driving steps in the built-in map. GeauxPark asks for your location and confirms before sending your start and destination coordinates to the public OSRM routing server. The Map tab can also calculate a route for its selected lot.
- **Location Details:** View information about available parking options.
- **Saved Parking:** Tap a lot's bookmark to save it, then open the Saved tab to find or remove it. Saved lots stay on the current device or browser after restarting the app.
- **Campus Lots:** Browse 18 parking locations, including 15 additional lots verified against LSU's campus map. Newly imported lots show unknown availability rather than simulated space counts. See [location sources](docs/parking_locations.md).
- **Server-backed Catalog:** Lot names, prices, permit access, availability, and coordinates load from the GeauxPark Dart API. If the live service is unavailable, the app clearly labels its bundled 18-lot campus reference and does not invent availability.
- **Lot Tags & Filters:** Filter Home results by Visitor, Commuter, Residential, Greek housing, Law, Park & Geaux, Garage, or Event. Select any matching lot types and combine quick filters (such as Available now and Accessible). Search matches tag names, and Clear resets search and filters. Tags also appear in Saved, details, and the map's selected-lot card.
- **Permit Eligibility:** Select LSU parking permits in the Profile tab to highlight eligible lots and dim restricted lots across the app.
- **Best Match:** After permits are selected, Home ranks eligible lots using current availability, report freshness, and distance, then surfaces the strongest option for quick review and directions.
- **Visitor Support:** Visitor lots show the current metered rate and enforcement hours supplied for LSU parking, while the Welcome Center entry explains temporary permits, guest arrangements, maps, and parking assistance.
- **User-Friendly Interface:** Navigate the app with a clean, modern design.
- **Responsive Design:** Designed with usability across different screen sizes in mind.

##  Project Goals

The goal of Geaux Park is to simplify the parking experience by making it easier for users to locate parking options in one convenient place. This project also provides an opportunity to apply software development, web design, and database management concepts to a real-world problem.

## Technologies

- App: Flutter (Dart), Android
- Builds: GitHub Actions

### Team

- Frontend: Tyler Lallande
- Backend: Abdul Muttal 
- Database: David Zhong 
- Version Control: Brandon Avila
- UI/UX Designer: Genesis Revelation

## Download

Install the latest Android build from [Releases](https://github.com/tylerlallande/GeauxPark/releases): download the `.apk` on your phone and open it (allow "Install unknown apps" if Android asks).

### Making a release (Version Control)

Releases are automated. Tag a commit on `main` with a version and push the tag:

```bash
git switch main
git pull --ff-only origin main
git tag v1.0.0
git push origin v1.0.0
```

GitHub Actions analyzes, tests, and builds the APK (version name set from the tag), then publishes a GitHub Release named after the tag with the APK attached and release notes generated from the merged pull requests.

##  Getting Started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (stable channel)
- Android Studio or the Android SDK, plus an Android phone or emulator

### Installation

1. Clone the repository:

   ```bash
   git clone https://github.com/tylerlallande/GeauxPark.git
   ```

2. Navigate to the project directory:

   ```bash
   cd GeauxPark
   ```

3. Install dependencies and run the app:

   ```bash
   flutter pub get
   flutter run
   ```

4. Before opening a pull request, run `flutter analyze` and `flutter test`. See [CONTRIBUTING.md](CONTRIBUTING.md) for the branch and review workflow.

5. Run the critical user-flow integration test on a connected target:

   ```bash
   flutter test integration_test/parking_discovery_flow_test.dart -d macos
   ```

   Replace `macos` with an Android device identifier when validating the
   production target.

### Run the parking API

The repository includes a dependency-free Dart API for the lot list and lot
details screens. From the repository root, run:

```bash
dart run server/bin/server.dart
```

The server listens on `http://localhost:8080` by default. Set `PORT` or
`GEAUXPARK_HOST` to change the bind settings. Available endpoints:

```text
GET /lots
GET /lots?gameDay=true&permitType=commuter
GET /lots/{id}
GET /health
GET /availability
POST /availability
```

`/parking-lots/{id}` is also supported for compatibility with the original
details API contract. The source data is in [`server/data/lots.json`](server/data/lots.json).

Availability reports are shared when clients use the same API. Each browser
or installation gets one active vote per lot. A status must receive more than
half the votes from the last five minutes. Ties and missing reports are treated
as unknown. Open clients check every 10 seconds.

The server stores recent votes in `server/data/.occupancy-reports.json` by
default. For hosting, set `GEAUXPARK_REPORT_FILE` to a writable path on a
persistent volume and run one server instance per file. Public hosting needs
HTTPS and abuse controls. Browser IDs are anonymous and can be reset, so they
do not verify student identity.

### Run on macOS

```bash
flutter run -d macos -t lib/main.dart
```

### Preview on a phone over local Wi-Fi

Connect the Mac and phone to the same Wi-Fi network, then run:

```bash
./tool/run_lan_demo.sh
```

The local-preview launcher prints the exact URL to open on the phone and serves an optimized
release build on port `8081` by default. It also starts the GeauxPark API on
port `8080` and configures the Flutter app to use the Mac's LAN address. Keep
the terminal open while using the preview, and press Ctrl+C to stop both services.
To choose another app port, pass it as the first argument:

```bash
./tool/run_lan_demo.sh 9000
```

For development with hot reload, use debug mode. Debug builds are expected to
feel slower and should not be used to judge phone performance:

```bash
./tool/run_lan_demo.sh --debug
```

If macOS asks whether to allow incoming connections, allow them for
Flutter/Dart. A VPN, guest Wi-Fi client isolation, or the macOS firewall can
prevent the phone from reaching the Mac even when both devices show the same
network name.

To launch the local preview manually instead, run:

```bash
GEAUXPARK_HOST=0.0.0.0 PORT=8080 dart run server/bin/server.dart

flutter run -d web-server \
  --release \
  --web-hostname 0.0.0.0 \
  --web-port 8081 \
  --dart-define=GEAUXPARK_API_URL=http://<mac-ip-address>:8080 \
  --dart-define=GEAUXPARK_ALLOW_INSECURE_DEVELOPMENT_API=true \
  --dart-define=GEAUXPARK_ALLOW_PUBLIC_OSM_DEMO_TILES=true \
  -t lib/main.dart
```

Production API configuration accepts HTTPS only. The insecure-development flag
is reserved for local development and permits HTTP only for loopback or
private local-network addresses; it does not allow public HTTP API hosts.

Production releases must provide an approved HTTPS map-tile template:

```bash
flutter build web --release \
  --dart-define=GEAUXPARK_MAP_TILE_URL=https://your-provider.example/{z}/{x}/{y}.png
```

The public OpenStreetMap tile endpoint is available only in debug builds or
when the explicit local-development flag is set. It is not silently used by an
unconfigured production build.

For tagged GitHub releases, configure both `GEAUXPARK_MAP_TILE_URL` and the
HTTPS `GEAUXPARK_API_URL` as repository secrets. The release workflow
intentionally stops instead of publishing an APK with an unconfigured map or API.

Find the Mac's Wi-Fi address:

```bash
ipconfig getifaddr en0
```

With the phone connected to the same Wi-Fi network, open
`http://<mac-ip-address>:8081` in its browser. The app, bundled campus reference,
map, filters, permit preferences, saved lots, and details are available in the
preview. Mobile browsers can restrict precise location on plain HTTP LAN
addresses; if that happens, location-dependent directions show the app's retry
state while the remaining workflow stays available.

See the [MVP demo runbook](docs/mvp_demo_runbook.md) for the final preflight,
recording flow, fallback plan, and release checklist.
See the [student parking readiness plan](docs/student_parking_readiness_plan.md)
for the production journey, completed safeguards, and remaining external
launch requirements.

## Future Improvements

- Integrate live parking availability.
- Add parking filters and search preferences.
- Add walking directions and offline route support.
- Keep LSU parking prices and operating hours synchronized with their official sources.
- Add user accounts and saved parking locations.

## Project Status

Geaux Park is currently in development. Features and technologies may change as the project evolves.

## License

A license will be added as the project develops.

---

**Geaux Park — Making parking easier, one spot at a time.** 💗
