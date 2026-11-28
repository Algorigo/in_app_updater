package com.algorigo.in_app_updater

import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.install.InstallStateUpdatedListener

/** Forwards every install state update, including download progress, while Dart listens. */
internal class InstallStateStream(
    private val appUpdateManager: AppUpdateManager,
) : InstallStatesStreamHandler() {
    private var listener: InstallStateUpdatedListener? = null

    override fun onListen(p0: Any?, sink: PigeonEventSink<InstallStateMessage>) {
        listener?.let(appUpdateManager::unregisterListener)
        val newListener = InstallStateUpdatedListener { state -> sink.success(state.toMessage()) }
        listener = newListener
        appUpdateManager.registerListener(newListener)
    }

    override fun onCancel(p0: Any?) {
        listener?.let(appUpdateManager::unregisterListener)
        listener = null
    }
}
