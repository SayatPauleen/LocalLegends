# LocalLegends: Hidden Gems Discovery

A community app for discovering, supporting and telling the stories of the hidden gems of Batangas City: street food, small businesses and cultural spots. Built for CS 413 (Advanced Software Engineering), Batangas State University, by Causapin, Ebreo and Sayat.

## Features

| ID | Feature |
|---|---|
| F-01 | Sign up and log in with a username or email (Firebase Authentication) |
| F-02 | Home: hidden gems near you, search and category filters |
| F-03 | Explore map, nearby places and directions |
| F-04 | Place page and Support (favorite) |
| F-05 | Write a story (text, up to 5 photos, tags; draft or discard) |
| F-06 | Daily, weekly and Mystery Missions with points and badges |
| F-07 | Support tracker |
| F-08 | Neighborhood Transformation collections (then and now) |
| F-09 | Profile: points, badges, stories, supported places |
| F-10 | Settings: theme, notifications, privacy, Terms and Privacy policy |
| F-11 | Suggest a place that isn't in the app yet |
| F-12 | Admin interface: review new photos and suggested places, delete stories, see users |

## Tech

Flutter (Android, iOS, web) with Provider for state, Firebase Authentication and Cloud Firestore as the backend, flutter_map with MapTiler or OpenStreetMap tiles, geolocator for GPS, and flutter_local_notifications for reminders. Photos are saved as compressed bytes in Firestore, so the project runs on the free Spark plan.

## Setup

1. Install Flutter (stable) and the Firebase CLI, then log in: `firebase login`.
2. Get the code:
   ```
   git clone https://github.com/SayatPauleen/LocalLegends.git
   cd LocalLegends
   flutter pub get
   ```
3. Connect Firebase (creates `android/app/google-services.json`, which is not in Git):
   ```
   dart pub global activate flutterfire_cli
   flutterfire configure --project=locallegends-405ea
   ```
4. In the Firebase console, turn on **Authentication > Sign-in method > Email/Password**.
5. Publish the security rules:
   ```
   firebase deploy --only firestore:rules --project locallegends-405ea
   ```

## Run

```
flutter run
```

Optional: use MapTiler map tiles instead of the public OpenStreetMap tiles:

```
flutter run --dart-define=MAPTILER_KEY=<your MapTiler key>
```

The first debug run uploads the 19 places in `lib/data/sample_content_repository.dart` to Firestore if they differ.

## Test

```
flutter test
```

## Project structure

```
lib/
  config/      map tile settings (MAPTILER_KEY)
  data/        ActivityStore and AdminStore (Firestore and in-memory), places, missions, built-in collections
  models/      Place, Story, Mission, badges, collections
  providers/   Auth, Content, Settings, Location, Notification, Admin (Provider)
  screens/     one file per screen
  services/    Firebase Auth, photos, GPS, notifications, visit and mystery checks
  theme/       colors and fonts (light and dark)
  utils/       validators, tags
  widgets/     shared widgets
assets/        bundled collection photos and the Poppins font
test/          unit and widget tests (they use MemoryActivityStore, no Firebase)
firestore.rules  Firestore security rules
```

## Admin interface

New photos and suggested places stay hidden from other users until an admin approves them. The person who posted them still sees them, marked "in review". The security rules enforce this, so a changed app can't get around it. Admins can also delete any story and see every account.

To make someone an admin (only in the Firebase console, never from the app):

1. Authentication > Users: copy the person's **User UID**.
2. Firestore Database > Start collection `admins` (first time) > Add document. Use the UID as the **Document ID** and add any field, for example `name: "Paula"`.
3. The person logs out and in again. **Profile > Admin** appears.

To remove an admin, delete their `admins/{uid}` document.

Photos and suggested places from before the admin interface count as approved. Old suggestions still show in **Admin > Places**; approve them once so they show for everyone again.

## Test account

A normal account for teammates and the panel. Its username and password are given in the project documentation, not here.

## Credits

Collection photos: Ortigas Foundation Library; Eric Jam (CC BY-SA 3.0, Wikimedia Commons); Bureau of Public Works reports 1914 and 1926 and the US National Archives (1935), via Batangas History, Culture and Folklore; Philippine Ship Spotters' Society. Map data © OpenStreetMap contributors, © MapTiler. Font: Poppins (SIL Open Font License).
