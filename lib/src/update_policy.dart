import 'package:flutter/foundation.dart';

import 'models.dart';

/// How strongly the app should ask for an update.
enum UpdateRequirement {
  /// No update is needed or offered.
  none,

  /// An update is offered; the user may postpone it.
  optional,

  /// The installed version must not be used any more.
  required,
}

/// Decides whether an update is required.
///
/// The rules apply in this order:
/// 1. When [minimumVersion] is set, the update is required exactly when the
///    installed version is lower. This does not depend on the store check, so
///    it still holds when the store lookup fails or lags behind.
/// 2. Otherwise, on Android, the update is required when Google Play reports
///    an update priority of at least [requiredPriority].
/// 3. Otherwise any offered update is optional.
@immutable
class UpdatePolicy {
  /// Creates a policy. Without arguments, only a Play update priority of 4
  /// or more makes an update required.
  const UpdatePolicy({this.minimumVersion, this.requiredPriority = 4});

  /// The lowest allowed version name, usually from your server or Remote
  /// Config. Compared numerically per dot-separated part.
  final String? minimumVersion;

  /// Android only. Play update priority (0-5) from which an update is
  /// required. Null disables the rule. The priority is set per release
  /// through the Google Play Developer API; releases without it report 0.
  final int? requiredPriority;

  /// Applies the rules to the [installedVersion] and the store result
  /// [info], which is null when the store check failed.
  UpdateRequirement evaluate({
    required String? installedVersion,
    AppUpdateInfo? info,
  }) {
    final offered =
        info != null && (info.isUpdateAvailable || info.isUpdateInProgress);

    final minimum = minimumVersion;
    if (minimum != null && minimum.trim().isNotEmpty) {
      if (installedVersion != null &&
          compareVersions(installedVersion, minimum) < 0) {
        return UpdateRequirement.required;
      }
      return offered ? UpdateRequirement.optional : UpdateRequirement.none;
    }

    if (!offered) return UpdateRequirement.none;
    final threshold = requiredPriority;
    if (threshold != null && (info.updatePriority ?? 0) >= threshold) {
      return UpdateRequirement.required;
    }
    return UpdateRequirement.optional;
  }
}

/// Compares version names such as `2.13.3` numerically per dot-separated
/// part. Build metadata (`+136`) and pre-release tags (`-beta`) are ignored,
/// missing parts count as 0, and a part's leading digits are its value.
int compareVersions(String a, String b) {
  final left = _parts(a);
  final right = _parts(b);
  final length = left.length > right.length ? left.length : right.length;
  for (var i = 0; i < length; i++) {
    final l = i < left.length ? left[i] : 0;
    final r = i < right.length ? right[i] : 0;
    if (l != r) return l < r ? -1 : 1;
  }
  return 0;
}

List<int> _parts(String version) {
  final core = version.trim().split(RegExp(r'[+\-\s]')).first;
  return core.split('.').map((part) {
    final digits = RegExp(r'^\d+').stringMatch(part);
    return digits == null ? 0 : int.parse(digits);
  }).toList();
}
