/// App-wide configuration for Night Owl.
class AppConfig {
  AppConfig._();

  /// Matching: maximum distance between two users' starting points.
  static const double startRadiusMeters = 1000;

  /// Matching: maximum distance between two users' destinations.
  static const double destinationRadiusMeters = 1500;

  /// Matching: users must be departing within this many minutes of each other.
  static const int timeWindowMinutes = 30;

  /// Average walking speed used for ETA (metres / second, ~4.7 km/h).
  static const double walkingSpeedMps = 1.3;

  /// Extra time added on top of the estimated walk before the arrival check fires.
  static const Duration arrivalGrace = Duration(minutes: 10);

  /// How long the "Are you safe?" prompt waits before auto-alerting contacts.
  static const Duration safetyPromptTimeout = Duration(seconds: 60);

  /// Registration with email is only allowed for these university domains.
  /// Set [requireUniversityEmail] to false to accept any email (e.g. while testing).
  static const bool requireUniversityEmail = true;
  static const List<String> universityEmailSuffixes = ['.edu.pk', '.edu'];

  /// Public live-tracking page (deployed from /hosting with `firebase deploy`).
  /// Project: night-owl-50d86 (change if you move to another Firebase project).
  static const String trackingBaseUrl =
      'https://night-owl-50d86.web.app/track.html?id=';

  /// Set to true after deploying /functions (requires the Firebase Blaze plan).
  /// While false, the app itself shows notifications even when backgrounded.
  static const bool cloudFunctionsDeployed = false;

  static String trackingLink(String trackId) => '$trackingBaseUrl$trackId';

  static String mapsLink(double lat, double lng) =>
      'https://maps.google.com/?q=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';
}

/// Pakistani emergency helplines shown on the SOS / profile screens.
class Helpline {
  final String name;
  final String number;
  const Helpline(this.name, this.number);

  static const all = [
    Helpline('Police', '15'),
    Helpline('Rescue', '1122'),
    Helpline('Madadgar', '1098'),
  ];
}

/// Canned chat replies for quickly agreeing on a meeting point.
const quickReplies = [
  'On my way',
  "I'm at the main gate",
  'Running 5 min late',
  'I can see you',
  "Let's meet at the bus stop",
];
