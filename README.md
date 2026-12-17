# Night Owl 🦉

**A real-time, location-based mobile app for safe nighttime walking.**
CSC303 Mobile Application Development project, COMSATS University Islamabad, Wah Campus.
By Saher Irfan (FA24-BCS-189) and Fatima Asgher (FA24-BCS-091).

Night Owl matches people walking similar routes at similar times, so no one walks home alone.
Users verify their identity, get matched, and share live location during the walk. An SOS button
and automatic arrival alerts keep their trusted contacts informed.

**Flow:** verify identity → post walk request → get matched → chat → walk together with live tracking → mark arrival (or an alert fires)

---

## Features (proposal §6)

| # | Requirement | Where it lives |
|---|-------------|----------------|
| 1 | **Registration, login & verification** via university email (verification link) or phone OTP | `lib/screens/auth/*`, `lib/services/auth_service.dart` |
| 2 | **Route-based matching**: **same gender only** (women with women, men with men; gender comes from the CNIC entered at sign-up, where an odd last digit means male and an even one female, and only the last 4 digits are stored), same 30-min window, start within 1 km, destination within 1.5 km (haversine geo-distance). Ranked and updated in real time | `lib/utils/matcher.dart`, `lib/utils/cnic.dart`, `lib/services/walk_service.dart`, `lib/screens/matches_screen.dart` |
| 3 | **In-app chat** with quick replies to agree on a meeting point | `lib/screens/chat_screen.dart`, `lib/services/chat_service.dart` |
| 4 | **Live location sharing & map tracking**: both walkers on a live OpenStreetMap map. Trusted contacts can follow in the app or through a web link | `lib/screens/walk_screen.dart`, `lib/services/walk_tracker.dart`, `lib/screens/track_screen.dart`, `hosting/public/track.html` |
| 5 | **SOS button** (press and hold): alerts the trusted circle and partner with live location, opens an SMS to all contacts, shows helplines (15, 1122, 1098) | `lib/widgets/sos_button.dart`, `lib/screens/sos_screen.dart`, `lib/services/safety_service.dart` |
| 6 | **Automatic arrival check**: if "Arrived safely" isn't pressed by the deadline, the app asks *"Are you safe?"* and alerts contacts after 60 s. A server function also covers dead phones or killed apps | `lib/screens/walk_watcher.dart`, `functions/index.js` (`arrivalCheck`) |
| 7 | **Trusted circle management**: add, edit and delete contacts. Contacts who also use Night Owl are linked automatically and get push alerts | `lib/screens/contacts_screen.dart`, `lib/services/user_service.dart` |
| 8 | **Push notifications** for matches, messages and safety events | `lib/services/notification_service.dart`, `functions/index.js` (`pushNotification`) |

### Safety & privacy additions
| Feature | What it does | Where it lives |
|---|---|---|
| **Block** | From a walk, chat or match card. Works both ways: no matching, requests, messages or notifications between the two users; planned walks are cancelled. Enforced in `firestore.rules`. | `lib/services/moderation_service.dart`, `lib/widgets/safety_actions.dart`, `lib/screens/blocked_users_screen.dart` |
| **Report** | Reason + details sent to `reports/` for review in the Firebase console; option to block at the same time. | same as above |
| **Private details** | Other users only see the public profile (name, verified badge, gender, walks). Email, phone, CNIC digits and push tokens are in owner-only `users/{uid}/private/profile`. | `lib/services/user_service.dart`, `firestore.rules` |
| **Contact linking by fingerprint** | Trusted contacts who use the app are found via a SHA-256 fingerprint of their verified phone/email (`user_lookup/`), so nobody can browse others' contact details. | `lib/utils/privacy.dart`, `firestore.rules` |

### Screens (proposal §8)
Login/Register, OTP, Verify Email, Profile Setup, **Home/Dashboard**, **Start Walk/Matching** (with map preview, time picker and location picker), Matches, **Active Walk/Live Map** (ETA, chat, SOS, Arrived Safely), **Chat**, **Emergency Contacts**, Notifications, History, Profile (with helplines), SOS, and Live Track (for contacts).

### Tech stack (proposal §7)
Flutter/Dart · Firebase Auth (email + phone) · Cloud Firestore (real-time sync) · Firebase Cloud Messaging · Cloud Functions · OpenStreetMap maps (flutter_map) · Geolocator/Geocoding · Provider.

---

## Project structure

```
lib/
  main.dart, app.dart          entry point, theme, auth gate
  firebase_options.dart        PLACEHOLDER: regenerate with `flutterfire configure`
  models/                      AppUser, WalkRequest, WalkSession, ChatMessage, TrustedContact, ...
  services/                    auth, users/contacts/notifications, walks & matching,
                               location, live tracker, safety (SOS), chat, push
  screens/                     all UI screens
  widgets/                     SOS button, avatars, badges, map helpers
  utils/                       constants (tunable thresholds), geo maths, matcher, theme
test/matcher_test.dart         unit tests for geo-distance and matching
firestore.rules                security rules
firestore.indexes.json         composite indexes needed by the queries
functions/                     Cloud Functions (push + scheduled arrival check)
hosting/public/track.html      public live-location page for contacts without the app
```

### Firestore data model
| Collection | Purpose |
|---|---|
| `users/{uid}` | profile, verification, FCM tokens |
| `users/{uid}/contacts/{id}` | trusted circle (`linkedUid` if they use the app) |
| `users/{uid}/notifications/{id}` | in-app inbox, mirrored to push by Cloud Functions |
| `walk_requests/{id}` | start, destination, departure time, status, arrival deadline |
| `walk_sessions/{id}` | two matched walkers, per-member live location / arrival state |
| `walk_sessions/{id}/messages/{id}` | chat |
| `live_tracks/{id}` | live location readable by an unguessable link (for contacts) |
| `alerts/{id}` | log of SOS and overdue alerts |

---

## Setup

### 1. Prerequisites
Flutter SDK 3.47+ (Dart 3.13+), Android Studio with an Android SDK, a Google account, and the Firebase CLI (`npm i -g firebase-tools`) if you want to deploy rules and functions.

### 2. Create the Firebase project
1. Create a project at <https://console.firebase.google.com>.
2. **Authentication → Sign-in method**: enable **Email/Password** and **Phone**.
   * For phone auth on Android, add your debug **SHA-1** and **SHA-256** in Project settings → your Android app. Get them by running `cd android && ./gradlew signingReport`.
   * While testing you can add *test phone numbers* (Authentication → Sign-in method → Phone) to avoid SMS costs.
3. **Firestore Database**: create a database (production mode).

### 3. Connect the app
```bash
dart pub global activate flutterfire_cli
flutterfire configure        # pick your project; select android + ios
```
This replaces `lib/firebase_options.dart` and adds `google-services.json`. Until you run it, the app opens on a "Firebase setup required" screen.

### 4. Maps (nothing to set up)
Maps use **OpenStreetMap** data and standard OSM tiles through the `flutter_map` package, so there is **no API key, no billing account and no card** needed. The device's position still comes from `geolocator`, as taught in the course (service check → permission → `getCurrentPosition` / `getPositionStream`). The required credit ("© OpenStreetMap contributors") is shown on every map.

### 5. Deploy rules and indexes
```bash
firebase login
firebase use --add            # select your project (updates .firebaserc)
firebase deploy --only firestore
```
If you skip this, Firestore will log a link to create each missing index the first time a query runs.

### 6. (Optional) Cloud Functions and the live-tracking page
Cloud Functions need the **Blaze** (pay-as-you-go) plan. The free quota covers a class project.
```bash
cd functions && npm install && cd ..
firebase deploy --only functions
```
Then set `cloudFunctionsDeployed = true` in `lib/utils/constants.dart`.
Without functions the app still works: notifications appear while the app is running, and the arrival check runs on the device.

For the web live-tracking link, paste your **Web app** config into `hosting/public/track.html`, replace `YOUR_PROJECT_ID` in `AppConfig.trackingBaseUrl` (`lib/utils/constants.dart`), then:
```bash
firebase deploy --only hosting
```

### 7. Run
```bash
flutter pub get
flutter run
flutter test
```

### Configuration (`lib/utils/constants.dart`)
* `requireUniversityEmail`: only `.edu.pk` / `.edu` emails may register with email. Set it to `false` to test with Gmail.
* `startRadiusMeters`, `destinationRadiusMeters`, `timeWindowMinutes`: matching thresholds.
* `arrivalGrace`, `safetyPromptTimeout`: arrival-check timing.

---

## Testing a full walk (two devices or emulators)
1. Sign up two verified users (use Firebase test phone numbers for speed).
2. User A adds User B's phone number under **Circle** to see linked-contact alerts.
3. Both tap **Start Walk** with nearby start and end points and the same time.
4. User A sees User B in **Walking companions** and taps **Request to walk together**. User B accepts from Home.
5. Chat, then **Start walk**: both phones share live location and the trusted contact gets "started a walk".
6. Try **SOS** (hold for 1 s), or wait for the arrival deadline to see the *Are you safe?* check. Finish with **Arrived safely**.

> Tip: on an emulator, use *Extended controls → Location* to simulate walking.

## Future scope (proposal §9)
Helpline integration (shortcuts for 15, 1122 and 1098 are already included), a crowdsourced route-safety heatmap, recurring "walk buddies", and offline/SMS fallback alerts through an SMS gateway.
