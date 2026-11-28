/// Checks Google Play and the App Store for a newer app version and starts
/// the update.
///
/// - [InAppUpdater]: check the store and start Google Play in-app updates or
///   open the store page.
/// - [UpdatePolicy] and [AppUpdateMonitor]: decide whether an update is
///   required, on start and on every return to the foreground.
/// - [AppUpdateController] and [AppUpdatePromptHost]: show one prompt at a
///   time, with postponing and a blocking required update, using your own
///   dialog widgets.
library;

export 'src/errors.dart';
export 'src/in_app_updater.dart';
export 'src/models.dart';
export 'src/update_monitor.dart';
export 'src/update_policy.dart';
export 'src/update_prompt.dart';
export 'src/update_prompt_host.dart';
