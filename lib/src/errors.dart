import 'package:flutter/services.dart';

/// Error codes the native side reports. Keep in sync with
/// `UpdateErrors.kt` and `UpdateErrors` in `AppStoreLookup.swift`.
abstract final class InAppUpdateErrorCode {
  /// The code of [UpdateCanceledException].
  static const updateCanceled = 'UPDATE_CANCELED';

  /// The code of [UpdateFailedException].
  static const updateFailed = 'UPDATE_FAILED';

  /// The code of [UpdateNotAvailableException].
  static const updateNotAvailable = 'UPDATE_NOT_AVAILABLE';

  /// The code of [UpdateNotAllowedException].
  static const updateNotAllowed = 'UPDATE_NOT_ALLOWED';

  /// The code of [UpdateAlreadyRunningException].
  static const updateAlreadyRunning = 'UPDATE_ALREADY_RUNNING';

  /// The code of [StoreUnavailableException].
  static const storeUnavailable = 'STORE_UNAVAILABLE';

  /// The code of [AppNotFoundInStoreException].
  static const appNotFoundInStore = 'APP_NOT_FOUND_IN_STORE';

  /// The code of [UpdateCheckFailedException].
  static const checkFailed = 'CHECK_FAILED';

  /// The code of [NoActivityException].
  static const noActivity = 'NO_ACTIVITY';

  /// The code of [UnsupportedUpdateOperationException].
  static const unsupported = 'UNSUPPORTED';
}

/// An update operation failed. Switch on the subtype to handle each case.
sealed class InAppUpdateException implements Exception {
  /// Creates an exception with an [InAppUpdateErrorCode] value.
  const InAppUpdateException(this.code, [this.message, this.details]);

  /// One of the [InAppUpdateErrorCode] values.
  final String code;

  /// A description from the native side, for logs.
  final String? message;

  /// Extra native data, such as a Google Play error code.
  final Object? details;

  /// Converts a [PlatformException] from the native side. Unknown codes
  /// become [UpdateCheckFailedException].
  factory InAppUpdateException.fromPlatform(PlatformException error) {
    final message = error.message;
    final details = error.details;
    return switch (error.code) {
      InAppUpdateErrorCode.updateCanceled => UpdateCanceledException(
        message,
        details,
      ),
      InAppUpdateErrorCode.updateFailed => UpdateFailedException(
        message,
        details,
      ),
      InAppUpdateErrorCode.updateNotAvailable => UpdateNotAvailableException(
        message,
        details,
      ),
      InAppUpdateErrorCode.updateNotAllowed => UpdateNotAllowedException(
        message,
        details,
      ),
      InAppUpdateErrorCode.updateAlreadyRunning =>
        UpdateAlreadyRunningException(message, details),
      InAppUpdateErrorCode.storeUnavailable => StoreUnavailableException(
        message,
        details,
      ),
      InAppUpdateErrorCode.appNotFoundInStore => AppNotFoundInStoreException(
        message,
        details,
      ),
      InAppUpdateErrorCode.noActivity => NoActivityException(message, details),
      InAppUpdateErrorCode.unsupported => UnsupportedUpdateOperationException(
        message,
        details,
      ),
      _ => UpdateCheckFailedException(
        message ?? error.code,
        details ?? error.code,
      ),
    };
  }

  @override
  String toString() => '$runtimeType($code, $message, $details)';
}

/// The user declined or left the update flow.
final class UpdateCanceledException extends InAppUpdateException {
  /// Creates the exception with an optional [message] and [details].
  const UpdateCanceledException([String? message, Object? details])
    : super(InAppUpdateErrorCode.updateCanceled, message, details);
}

/// Google Play reported that the update flow failed.
final class UpdateFailedException extends InAppUpdateException {
  /// Creates the exception with an optional [message] and [details].
  const UpdateFailedException([String? message, Object? details])
    : super(InAppUpdateErrorCode.updateFailed, message, details);
}

/// The store offers no newer version.
final class UpdateNotAvailableException extends InAppUpdateException {
  /// Creates the exception with an optional [message] and [details].
  const UpdateNotAvailableException([String? message, Object? details])
    : super(InAppUpdateErrorCode.updateNotAvailable, message, details);
}

/// Google Play does not allow the requested flow for this update.
final class UpdateNotAllowedException extends InAppUpdateException {
  /// Creates the exception with an optional [message] and [details].
  const UpdateNotAllowedException([String? message, Object? details])
    : super(InAppUpdateErrorCode.updateNotAllowed, message, details);
}

/// Another update flow is still waiting for its result.
final class UpdateAlreadyRunningException extends InAppUpdateException {
  /// Creates the exception with an optional [message] and [details].
  const UpdateAlreadyRunningException([String? message, Object? details])
    : super(InAppUpdateErrorCode.updateAlreadyRunning, message, details);
}

/// The store cannot serve this app: Google Play is missing, or the app was
/// not installed from Google Play (debug and sideloaded builds).
final class StoreUnavailableException extends InAppUpdateException {
  /// Creates the exception with an optional [message] and [details].
  const StoreUnavailableException([String? message, Object? details])
    : super(InAppUpdateErrorCode.storeUnavailable, message, details);
}

/// iOS: the App Store lookup returned no app for this bundle id in the
/// storefront country. The app may not be released there, or the country is
/// wrong. This does not mean the app is up to date.
final class AppNotFoundInStoreException extends InAppUpdateException {
  /// Creates the exception with an optional [message] and [details].
  const AppNotFoundInStoreException([String? message, Object? details])
    : super(InAppUpdateErrorCode.appNotFoundInStore, message, details);
}

/// The store could not be asked, for example because of the network.
final class UpdateCheckFailedException extends InAppUpdateException {
  /// Creates the exception with an optional [message] and [details].
  const UpdateCheckFailedException([String? message, Object? details])
    : super(InAppUpdateErrorCode.checkFailed, message, details);
}

/// Android: the plugin has no Activity to start the flow from.
final class NoActivityException extends InAppUpdateException {
  /// Creates the exception with an optional [message] and [details].
  const NoActivityException([String? message, Object? details])
    : super(InAppUpdateErrorCode.noActivity, message, details);
}

/// The platform cannot do this, for example an in-app update flow on iOS.
final class UnsupportedUpdateOperationException extends InAppUpdateException {
  /// Creates the exception with an optional [message] and [details].
  const UnsupportedUpdateOperationException([String? message, Object? details])
    : super(InAppUpdateErrorCode.unsupported, message, details);
}
