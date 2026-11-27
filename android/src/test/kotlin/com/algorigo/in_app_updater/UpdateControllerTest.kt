package com.algorigo.in_app_updater

import android.app.Activity
import android.os.Looper
import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.appupdate.testing.FakeAppUpdateManager
import com.google.android.play.core.install.model.ActivityResult
import com.google.android.play.core.install.model.AppUpdateType
import java.lang.reflect.Proxy
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertIs
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.async
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(RobolectricTestRunner::class)
// SDK 36 sandboxes need Java 21; 34 runs on the Java 17 toolchain this project uses.
@Config(sdk = [34])
class UpdateControllerTest {
    private lateinit var activity: Activity
    private lateinit var fake: FakeAppUpdateManager
    private lateinit var controller: UpdateController

    @Before
    fun setUp() {
        activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        fake = FakeAppUpdateManager(activity)
        controller = UpdateController(activity, fake).also { it.activity = activity }
    }

    @Test
    fun checkForUpdate_reportsOfferedFlexibleUpdate() {
        fake.setUpdateAvailable(7, AppUpdateType.FLEXIBLE)
        fake.setUpdatePriority(3)
        fake.setClientVersionStalenessDays(2)

        val info = run { controller.checkForUpdate() }

        assertEquals(UpdateAvailabilityMessage.AVAILABLE, info.availability)
        assertEquals(7L, info.availableVersionCode)
        assertTrue(info.flexibleAllowed)
        assertFalse(info.immediateAllowed)
        assertEquals(3L, info.updatePriority)
        assertEquals(2L, info.clientVersionStalenessDays)
        assertNull(info.lastStartedFlow)
    }

    @Test
    fun checkForUpdate_reportsNoUpdate() {
        fake.setUpdateNotAvailable()

        val info = run { controller.checkForUpdate() }

        assertEquals(UpdateAvailabilityMessage.NOT_AVAILABLE, info.availability)
    }

    @Test
    fun startFlexible_completesWhenUserAccepts_andRemembersFlow() {
        fake.setUpdateAvailable(7, AppUpdateType.FLEXIBLE)

        val start = launch { controller.startUpdate(UpdateFlowMessage.FLEXIBLE) }
        assertTrue(fake.isConfirmationDialogVisible)
        assertFalse(start.isCompleted)

        fake.userAcceptsUpdate()
        assertTrue(controller.onActivityResult(UpdateController.REQUEST_CODE_FLEXIBLE, Activity.RESULT_OK))
        idle()

        assertTrue(start.isCompleted)
        assertNull(start.getCompletionExceptionOrNull())
        assertEquals(UpdateFlowMessage.FLEXIBLE, run { controller.checkForUpdate() }.lastStartedFlow)
    }

    @Test
    fun startFlexible_failsWithCanceledWhenUserDeclines() {
        fake.setUpdateAvailable(7, AppUpdateType.FLEXIBLE)

        val start = launch { controller.startUpdate(UpdateFlowMessage.FLEXIBLE) }
        fake.userRejectsUpdate()
        controller.onActivityResult(UpdateController.REQUEST_CODE_FLEXIBLE, Activity.RESULT_CANCELED)
        idle()

        assertErrorCode(UpdateErrors.UPDATE_CANCELED, start)
    }

    @Test
    fun startImmediate_failsWithFailedResult() {
        fake.setUpdateAvailable(7, AppUpdateType.IMMEDIATE)

        val start = launch { controller.startUpdate(UpdateFlowMessage.IMMEDIATE) }
        assertTrue(fake.isImmediateFlowVisible)
        controller.onActivityResult(
            UpdateController.REQUEST_CODE_IMMEDIATE,
            ActivityResult.RESULT_IN_APP_UPDATE_FAILED,
        )
        idle()

        assertErrorCode(UpdateErrors.UPDATE_FAILED, start)
    }

    @Test
    fun startUpdate_failsWhenNoUpdate() {
        fake.setUpdateNotAvailable()

        val start = launch { controller.startUpdate(UpdateFlowMessage.FLEXIBLE) }

        assertErrorCode(UpdateErrors.UPDATE_NOT_AVAILABLE, start)
    }

    @Test
    fun startImmediate_failsWhenOnlyFlexibleIsAllowed() {
        fake.setUpdateAvailable(7, AppUpdateType.FLEXIBLE)

        val start = launch { controller.startUpdate(UpdateFlowMessage.IMMEDIATE) }

        assertErrorCode(UpdateErrors.UPDATE_NOT_ALLOWED, start)
    }

    @Test
    fun secondStart_failsWhileFirstWaitsForResult() {
        fake.setUpdateAvailable(7, AppUpdateType.FLEXIBLE)

        launch { controller.startUpdate(UpdateFlowMessage.FLEXIBLE) }
        val second = launch { controller.startUpdate(UpdateFlowMessage.FLEXIBLE) }

        assertErrorCode(UpdateErrors.UPDATE_ALREADY_RUNNING, second)
    }

    @Test
    fun activityGone_failsPendingFlow() {
        fake.setUpdateAvailable(7, AppUpdateType.FLEXIBLE)

        val start = launch { controller.startUpdate(UpdateFlowMessage.FLEXIBLE) }
        controller.onActivityGone()
        idle()

        assertErrorCode(UpdateErrors.NO_ACTIVITY, start)
    }

    @Test
    fun onActivityResult_ignoresOtherRequestCodes() {
        assertFalse(controller.onActivityResult(1234, Activity.RESULT_OK))
    }

    @Test
    fun observe_availabilityWhileFlexibleDownloads() {
        fake.setUpdateAvailable(7, AppUpdateType.FLEXIBLE)
        launch { controller.startUpdate(UpdateFlowMessage.FLEXIBLE) }
        fake.userAcceptsUpdate()
        controller.onActivityResult(UpdateController.REQUEST_CODE_FLEXIBLE, Activity.RESULT_OK)
        fake.downloadStarts()

        val downloading = run { controller.checkForUpdate() }
        fake.downloadCompletes()
        val downloaded = run { controller.checkForUpdate() }

        println("flexible downloading: ${downloading.availability} ${downloading.installStatus}")
        println("flexible downloaded: ${downloaded.availability} ${downloaded.installStatus}")
        assertEquals(InstallStatusMessage.DOWNLOADING, downloading.installStatus)
        assertEquals(InstallStatusMessage.DOWNLOADED, downloaded.installStatus)
        assertEquals(UpdateFlowMessage.FLEXIBLE, downloaded.lastStartedFlow)
    }

    @Test
    fun observe_availabilityWhileImmediateDownloads() {
        fake.setUpdateAvailable(7, AppUpdateType.IMMEDIATE)
        launch { controller.startUpdate(UpdateFlowMessage.IMMEDIATE) }
        fake.userAcceptsUpdate()
        fake.downloadStarts()

        val downloading = run { controller.checkForUpdate() }

        println("immediate downloading: ${downloading.availability} ${downloading.installStatus}")
        assertEquals(UpdateFlowMessage.IMMEDIATE, downloading.lastStartedFlow)
    }

    @Test
    fun interruptedImmediate_isResumedAfterRestart() {
        fake.setUpdateAvailable(7, AppUpdateType.IMMEDIATE)
        launch { controller.startUpdate(UpdateFlowMessage.IMMEDIATE) }
        fake.userAcceptsUpdate()
        fake.downloadStarts()
        // The user leaves the full-screen flow; the app process restarts later.
        controller.onActivityResult(UpdateController.REQUEST_CODE_IMMEDIATE, Activity.RESULT_CANCELED)
        idle()

        val restarted = UpdateController(activity, fake).also { it.activity = activity }
        val info = run { restarted.checkForUpdate() }
        println("stalled immediate: ${info.availability} ${info.installStatus} immediateAllowed=${info.immediateAllowed}")
        assertEquals(UpdateAvailabilityMessage.IN_PROGRESS, info.availability)
        assertEquals(UpdateFlowMessage.IMMEDIATE, info.lastStartedFlow)

        // FakeAppUpdateManager refuses to start a flow it reports as not allowed, so record the
        // call instead: the controller must still ask Play to resume, as Google's sample does.
        var resumedType: Int? = null
        val recording = Proxy.newProxyInstance(
            AppUpdateManager::class.java.classLoader,
            arrayOf(AppUpdateManager::class.java),
        ) { _, method, args ->
            if (method.name == "startUpdateFlowForResult" && args.size == 4 && args[1] is Activity) {
                resumedType = (args[2] as AppUpdateOptions).appUpdateType()
                true
            } else {
                method.invoke(fake, *(args ?: emptyArray()))
            }
        } as AppUpdateManager
        val resuming = UpdateController(activity, recording).also { it.activity = activity }

        val resume = launch { resuming.startUpdate(UpdateFlowMessage.IMMEDIATE) }
        assertEquals(AppUpdateType.IMMEDIATE, resumedType)
        assertFalse(resume.isCompleted, "resume should wait for the flow result")

        assertTrue(resuming.onActivityResult(UpdateController.REQUEST_CODE_IMMEDIATE, Activity.RESULT_OK))
        idle()
        assertTrue(resume.isCompleted)
        assertNull(resume.getCompletionExceptionOrNull())
    }

    private fun <T> launch(block: suspend () -> T): Deferred<T> {
        val deferred = CoroutineScope(Dispatchers.Unconfined).async { block() }
        idle()
        return deferred
    }

    private fun <T> run(block: suspend () -> T): T {
        val deferred = launch(block)
        assertTrue(deferred.isCompleted, "call did not complete")
        return deferred.getCompleted()
    }

    private fun idle() {
        shadowOf(Looper.getMainLooper()).idle()
    }

    private fun assertErrorCode(code: String, deferred: Deferred<*>) {
        assertTrue(deferred.isCompleted, "call did not complete")
        val error = assertIs<FlutterError>(deferred.getCompletionExceptionOrNull())
        assertEquals(code, error.code)
    }
}
