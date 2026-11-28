package com.algorigo.in_app_updater

import com.google.android.play.core.install.InstallException
import com.google.android.play.core.install.model.InstallErrorCode

/** Error codes shared with the Dart side (`lib/src/errors.dart`). */
internal object UpdateErrors {
    const val UPDATE_CANCELED = "UPDATE_CANCELED"
    const val UPDATE_FAILED = "UPDATE_FAILED"
    const val UPDATE_NOT_AVAILABLE = "UPDATE_NOT_AVAILABLE"
    const val UPDATE_NOT_ALLOWED = "UPDATE_NOT_ALLOWED"
    const val UPDATE_ALREADY_RUNNING = "UPDATE_ALREADY_RUNNING"
    const val STORE_UNAVAILABLE = "STORE_UNAVAILABLE"
    const val CHECK_FAILED = "CHECK_FAILED"
    const val NO_ACTIVITY = "NO_ACTIVITY"

    fun canceled() = FlutterError(UPDATE_CANCELED, "The user canceled the update.", null)

    fun failed(details: Any? = null) =
        FlutterError(UPDATE_FAILED, "The update flow failed.", details)

    fun notAvailable() =
        FlutterError(UPDATE_NOT_AVAILABLE, "Google Play does not offer an update.", null)

    fun notAllowed(flow: UpdateFlowMessage) =
        FlutterError(UPDATE_NOT_ALLOWED, "Google Play does not allow a ${flow.name} update now.", null)

    fun alreadyRunning() =
        FlutterError(UPDATE_ALREADY_RUNNING, "Another update flow is still waiting for its result.", null)

    fun noActivity() =
        FlutterError(NO_ACTIVITY, "The plugin is not attached to an Activity.", null)

    /** Maps an exception from the Play In-App Update API to a [FlutterError]. */
    fun fromPlay(error: Throwable): FlutterError {
        if (error is FlutterError) return error
        if (error is InstallException) {
            return when (error.errorCode) {
                InstallErrorCode.ERROR_API_NOT_AVAILABLE,
                InstallErrorCode.ERROR_PLAY_STORE_NOT_FOUND,
                InstallErrorCode.ERROR_APP_NOT_OWNED,
                InstallErrorCode.ERROR_INSTALL_NOT_ALLOWED,
                -> FlutterError(STORE_UNAVAILABLE, error.message, error.errorCode)

                else -> FlutterError(CHECK_FAILED, error.message, error.errorCode)
            }
        }
        return FlutterError(CHECK_FAILED, error.message ?: error.toString(), null)
    }
}
