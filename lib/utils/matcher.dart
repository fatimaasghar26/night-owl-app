import '../models/walk_request.dart';
import 'constants.dart';

/// Route-based matching using geo-distance: a candidate must be the same
/// gender (women walk with women, men with men), depart within the time
/// window, start near the user and be heading to a nearby destination.
/// Best matches come first.
List<MatchCandidate> rankMatches(WalkRequest mine, Iterable<WalkRequest> others) {
  final window = AppConfig.timeWindowMinutes;
  final result = <MatchCandidate>[];
  for (final other in others) {
    if (other.uid == mine.uid || !other.isOpen) continue;
    if (mine.gender.isEmpty || other.gender != mine.gender) continue;
    final minutesApart = other.departAt.difference(mine.departAt).inMinutes.abs();
    if (minutesApart > window) continue;
    final startDist = mine.start.distanceTo(other.start);
    if (startDist > AppConfig.startRadiusMeters) continue;
    final destDist = mine.destination.distanceTo(other.destination);
    if (destDist > AppConfig.destinationRadiusMeters) continue;
    result.add(MatchCandidate(
      request: other,
      startDistance: startDist,
      destinationDistance: destDist,
      minutesApart: minutesApart,
    ));
  }
  result.sort((a, b) => b.score.compareTo(a.score));
  return result;
}
