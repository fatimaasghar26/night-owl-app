// Firebase settings for the night-owl-50d86 project (Android + iOS).
// Generated from android/app/google-services.json and
// ios/Runner/GoogleService-Info.plist. These keys identify the app to
// Firebase; access is protected by Authentication and firestore.rules.
// (To regenerate: flutterfire configure --project=night-owl-50d86)

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('Night Owl is configured for Android and iOS only.');
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        throw UnsupportedError('Night Owl is configured for Android and iOS only.');
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyAK7KKZWxJOvco3wqSxhLoHXdOXqQ0xnDA',
    appId: '1:684462747401:android:2a1e8c0a3a6f533258add8',
    messagingSenderId: '684462747401',
    projectId: 'night-owl-50d86',
    storageBucket: 'night-owl-50d86.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBHB6nzGIfO3soMHYmRgu6pI6pys7cL0e8',
    appId: '1:684462747401:ios:4a8c1b51b0cb6f4c58add8',
    messagingSenderId: '684462747401',
    projectId: 'night-owl-50d86',
    storageBucket: 'night-owl-50d86.firebasestorage.app',
    iosBundleId: 'com.comsats.nightowl.nightOwl',
  );
}
