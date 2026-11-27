package com.algorigo.in_app_updater

import android.content.Intent
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.PluginRegistry

/** Bridges [UpdateController] to Flutter. */
class InAppUpdaterPlugin :
    FlutterPlugin,
    ActivityAware,
    PluginRegistry.ActivityResultListener,
    InAppUpdaterHostApi {

    private var controller: UpdateController? = null
    private var installStates: InstallStatesEventChannel? = null
    private var activityBinding: ActivityPluginBinding? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val context = binding.applicationContext
        val appUpdateManager = AppUpdateManagerFactory.create(context)
        controller = UpdateController(context, appUpdateManager)
        InAppUpdaterHostApi.setUp(binding.binaryMessenger, this)
        installStates = InstallStatesStreamHandler.register(
            binding.binaryMessenger,
            InstallStateStream(appUpdateManager),
        )
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        InAppUpdaterHostApi.setUp(binding.binaryMessenger, null)
        installStates?.setStreamHandler(null)
        installStates = null
        controller = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addActivityResultListener(this)
        controller?.activity = binding.activity
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        onAttachedToActivity(binding)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        // Keep a pending flow alive: its result reaches the recreated Activity.
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
        controller?.activity = null
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
        controller?.onActivityGone()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean =
        controller?.onActivityResult(requestCode, resultCode) ?: false

    override fun getInstalledVersion(): String? = requireController().installedVersion()

    override suspend fun checkForUpdate(country: String?): UpdateInfoMessage =
        requireController().checkForUpdate()

    override suspend fun startUpdate(flow: UpdateFlowMessage) {
        requireController().startUpdate(flow)
    }

    override suspend fun completeFlexibleUpdate() {
        requireController().completeFlexibleUpdate()
    }

    override suspend fun openStore(appStoreId: String?, country: String?, inAppSheet: Boolean) {
        requireController().openStore()
    }

    private fun requireController(): UpdateController =
        controller ?: throw FlutterError(UpdateErrors.NO_ACTIVITY, "The plugin is detached from the engine.", null)
}
