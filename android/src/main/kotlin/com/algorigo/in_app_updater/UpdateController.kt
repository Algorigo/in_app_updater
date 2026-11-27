package com.algorigo.in_app_updater

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import com.google.android.gms.tasks.Task
import com.google.android.play.core.appupdate.AppUpdateInfo
import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallState
import com.google.android.play.core.install.model.ActivityResult
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlinx.coroutines.CancellableContinuation
import kotlinx.coroutines.suspendCancellableCoroutine

/**
 * Drives the Google Play In-App Update API for one Flutter engine.
 *
 * The plugin owns the Flutter bindings; this class owns the update state so it can be tested
 * with `FakeAppUpdateManager`.
 */
internal class UpdateController(
    private val context: Context,
    private val appUpdateManager: AppUpdateManager,
) {
    var activity: Activity? = null

    private var pending: PendingFlow? = null

    private val prefs by lazy {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }

    fun installedVersion(): String? {
        val packageManager = context.packageManager
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(context.packageName, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(context.packageName, 0)
        }
        return info.versionName
    }

    suspend fun checkForUpdate(): UpdateInfoMessage {
        val info = requestUpdateInfo()
        return info.toMessage(installedVersion(), lastStartedFlowFor(info.availableVersionCode()))
    }

    /**
     * Starts the Play update flow. Completes when the user accepts a flexible update, or when an
     * immediate update returns to the app. Fails with `UPDATE_CANCELED` when the user declines.
     */
    suspend fun startUpdate(flow: UpdateFlowMessage) {
        val activity = activity ?: throw UpdateErrors.noActivity()
        if (pending != null) throw UpdateErrors.alreadyRunning()

        val info = requestUpdateInfo()
        val availability = info.updateAvailability()
        val resumable = availability == UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS &&
            flow == UpdateFlowMessage.IMMEDIATE
        if (availability != UpdateAvailability.UPDATE_AVAILABLE && !resumable) {
            throw UpdateErrors.notAvailable()
        }

        val options = AppUpdateOptions.newBuilder(flow.toPlayType()).build()
        // Play reports a stalled immediate update as not allowed; Google resumes it regardless.
        if (!resumable && !info.isUpdateTypeAllowed(options)) throw UpdateErrors.notAllowed(flow)

        val requestCode = flow.requestCode()
        suspendCancellableCoroutine { continuation ->
            pending = PendingFlow(requestCode, continuation)
            continuation.invokeOnCancellation {
                if (pending?.continuation === continuation) pending = null
            }

            val started = try {
                appUpdateManager.startUpdateFlowForResult(info, activity, options, requestCode)
            } catch (error: Throwable) {
                pending = null
                continuation.resumeWithException(UpdateErrors.fromPlay(error))
                return@suspendCancellableCoroutine
            }

            if (started) {
                saveStartedFlow(info.availableVersionCode(), flow)
            } else {
                pending = null
                continuation.resumeWithException(UpdateErrors.notAllowed(flow))
            }
        }
    }

    suspend fun completeFlexibleUpdate() {
        try {
            appUpdateManager.completeUpdate().await()
        } catch (error: Throwable) {
            throw UpdateErrors.fromPlay(error)
        }
    }

    fun openStore() {
        val packageName = context.packageName
        val launcher: Context = activity ?: context
        val flags = if (activity == null) Intent.FLAG_ACTIVITY_NEW_TASK else 0
        val playIntent = Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$packageName"))
            .setPackage(PLAY_STORE_PACKAGE)
            .addFlags(flags)
        try {
            launcher.startActivity(playIntent)
        } catch (_: ActivityNotFoundException) {
            val webIntent = Intent(
                Intent.ACTION_VIEW,
                Uri.parse("https://play.google.com/store/apps/details?id=$packageName"),
            ).addFlags(flags)
            try {
                launcher.startActivity(webIntent)
            } catch (_: ActivityNotFoundException) {
                throw FlutterError(UpdateErrors.STORE_UNAVAILABLE, "No app can open the store page.", null)
            }
        }
    }

    /** Returns true only for results of flows this controller started. */
    fun onActivityResult(requestCode: Int, resultCode: Int): Boolean {
        if (requestCode != REQUEST_CODE_IMMEDIATE && requestCode != REQUEST_CODE_FLEXIBLE) return false
        val flow = pending ?: return true
        if (flow.requestCode != requestCode) return true
        pending = null

        when (resultCode) {
            Activity.RESULT_OK -> flow.continuation.resume(Unit)
            Activity.RESULT_CANCELED -> flow.continuation.resumeWithException(UpdateErrors.canceled())
            ActivityResult.RESULT_IN_APP_UPDATE_FAILED ->
                flow.continuation.resumeWithException(UpdateErrors.failed())
            else -> flow.continuation.resumeWithException(UpdateErrors.failed(resultCode))
        }
        return true
    }

    /** Called when the engine loses its Activity for good, not for configuration changes. */
    fun onActivityGone() {
        activity = null
        val flow = pending ?: return
        pending = null
        flow.continuation.resumeWithException(UpdateErrors.noActivity())
    }

    private suspend fun requestUpdateInfo(): AppUpdateInfo =
        try {
            appUpdateManager.appUpdateInfo.await()
        } catch (error: Throwable) {
            throw UpdateErrors.fromPlay(error)
        }

    private fun saveStartedFlow(versionCode: Int, flow: UpdateFlowMessage) {
        prefs.edit()
            .putInt(KEY_FLOW_VERSION_CODE, versionCode)
            .putString(KEY_FLOW, flow.name)
            .apply()
    }

    private fun lastStartedFlowFor(versionCode: Int): UpdateFlowMessage? {
        if (prefs.getInt(KEY_FLOW_VERSION_CODE, -1) != versionCode) return null
        val name = prefs.getString(KEY_FLOW, null) ?: return null
        return UpdateFlowMessage.entries.firstOrNull { it.name == name }
    }

    private class PendingFlow(
        val requestCode: Int,
        val continuation: CancellableContinuation<Unit>,
    )

    companion object {
        const val REQUEST_CODE_IMMEDIATE = 0x5A01
        const val REQUEST_CODE_FLEXIBLE = 0x5A02

        private const val PREFS_NAME = "com.algorigo.in_app_updater"
        private const val KEY_FLOW_VERSION_CODE = "last_flow_version_code"
        private const val KEY_FLOW = "last_flow"
        private const val PLAY_STORE_PACKAGE = "com.android.vending"
    }
}

internal fun UpdateFlowMessage.toPlayType(): Int = when (this) {
    UpdateFlowMessage.IMMEDIATE -> AppUpdateType.IMMEDIATE
    UpdateFlowMessage.FLEXIBLE -> AppUpdateType.FLEXIBLE
}

internal fun UpdateFlowMessage.requestCode(): Int = when (this) {
    UpdateFlowMessage.IMMEDIATE -> UpdateController.REQUEST_CODE_IMMEDIATE
    UpdateFlowMessage.FLEXIBLE -> UpdateController.REQUEST_CODE_FLEXIBLE
}

internal fun AppUpdateInfo.toMessage(
    installedVersion: String?,
    lastStartedFlow: UpdateFlowMessage?,
): UpdateInfoMessage = UpdateInfoMessage(
    availability = availabilityMessage(updateAvailability()),
    installStatus = installStatusMessage(installStatus()),
    immediateAllowed = isUpdateTypeAllowed(AppUpdateType.IMMEDIATE),
    flexibleAllowed = isUpdateTypeAllowed(AppUpdateType.FLEXIBLE),
    bytesDownloaded = bytesDownloaded(),
    totalBytesToDownload = totalBytesToDownload(),
    installedVersion = installedVersion,
    availableVersionCode = availableVersionCode().toLong(),
    updatePriority = updatePriority().toLong(),
    clientVersionStalenessDays = clientVersionStalenessDays()?.toLong(),
    lastStartedFlow = lastStartedFlow,
)

internal fun InstallState.toMessage(): InstallStateMessage = InstallStateMessage(
    status = installStatusMessage(installStatus()),
    bytesDownloaded = bytesDownloaded(),
    totalBytesToDownload = totalBytesToDownload(),
    errorCode = installErrorCode().toLong(),
)

internal fun availabilityMessage(value: Int): UpdateAvailabilityMessage = when (value) {
    UpdateAvailability.UPDATE_NOT_AVAILABLE -> UpdateAvailabilityMessage.NOT_AVAILABLE
    UpdateAvailability.UPDATE_AVAILABLE -> UpdateAvailabilityMessage.AVAILABLE
    UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS -> UpdateAvailabilityMessage.IN_PROGRESS
    else -> UpdateAvailabilityMessage.UNKNOWN
}

internal fun installStatusMessage(value: Int): InstallStatusMessage = when (value) {
    InstallStatus.PENDING -> InstallStatusMessage.PENDING
    InstallStatus.DOWNLOADING -> InstallStatusMessage.DOWNLOADING
    InstallStatus.DOWNLOADED -> InstallStatusMessage.DOWNLOADED
    InstallStatus.INSTALLING -> InstallStatusMessage.INSTALLING
    InstallStatus.INSTALLED -> InstallStatusMessage.INSTALLED
    InstallStatus.FAILED -> InstallStatusMessage.FAILED
    InstallStatus.CANCELED -> InstallStatusMessage.CANCELED
    else -> InstallStatusMessage.UNKNOWN
}

internal suspend fun <T> Task<T>.await(): T = suspendCancellableCoroutine { continuation ->
    addOnSuccessListener { continuation.resume(it) }
    addOnFailureListener { continuation.resumeWithException(it) }
}
