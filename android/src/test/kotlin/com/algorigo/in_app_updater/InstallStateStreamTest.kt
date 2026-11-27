package com.algorigo.in_app_updater

import android.app.Activity
import android.os.Looper
import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.appupdate.testing.FakeAppUpdateManager
import com.google.android.play.core.install.InstallState
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.AppUpdateType
import io.flutter.plugin.common.EventChannel
import java.lang.reflect.Proxy
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
// SDK 36 sandboxes need Java 21; 34 runs on the Java 17 toolchain this project uses.
@Config(sdk = [34])
class InstallStateStreamTest {
    private lateinit var fake: FakeAppUpdateManager
    private lateinit var stream: InstallStateStream
    private lateinit var controller: UpdateController

    @Before
    fun setUp() {
        val activity = Robolectric.buildActivity(Activity::class.java).setup().get()
        fake = FakeAppUpdateManager(activity)
        stream = InstallStateStream(fake)
        controller = UpdateController(activity, fake).also { it.activity = activity }
        fake.setUpdateAvailable(7, AppUpdateType.FLEXIBLE)
        CoroutineScope(Dispatchers.Unconfined).async {
            controller.startUpdate(UpdateFlowMessage.FLEXIBLE)
        }
        idle()
        fake.userAcceptsUpdate()
        controller.onActivityResult(UpdateController.REQUEST_CODE_FLEXIBLE, Activity.RESULT_OK)
        idle()
    }

    @Test
    fun forwardsEveryCallbackIncludingProgressOnly() {
        // FakeAppUpdateManager only calls listeners on status changes, so drive the listener
        // directly to check that progress-only updates are not dropped.
        var registered: InstallStateUpdatedListener? = null
        val manager = Proxy.newProxyInstance(
            AppUpdateManager::class.java.classLoader,
            arrayOf(AppUpdateManager::class.java),
        ) { _, method, args ->
            when (method.name) {
                "registerListener" -> registered = args[0] as InstallStateUpdatedListener
                "unregisterListener" -> registered = null
            }
            null
        } as AppUpdateManager
        val sink = RecordingSink()
        InstallStateStream(manager).onListen(null, PigeonEventSink(sink))

        registered!!.onStateUpdate(state(InstallStatus.DOWNLOADING, 10))
        registered!!.onStateUpdate(state(InstallStatus.DOWNLOADING, 60))
        registered!!.onStateUpdate(state(InstallStatus.DOWNLOADED, 100))

        assertEquals(listOf(10L, 60L, 100L), sink.states.map { it.bytesDownloaded })
        assertEquals(InstallStatusMessage.DOWNLOADED, sink.states.last().status)
        assertEquals(100L, sink.states.last().totalBytesToDownload)
    }

    @Test
    fun forwardsFakeStatusChanges() {
        val sink = RecordingSink()
        stream.onListen(null, PigeonEventSink(sink))

        fake.downloadStarts()
        fake.downloadCompletes()
        idle()

        assertEquals(
            listOf(InstallStatusMessage.DOWNLOADING, InstallStatusMessage.DOWNLOADED),
            sink.states.map { it.status },
        )
    }

    @Test
    fun listensAgainAfterCancel() {
        val first = RecordingSink()
        stream.onListen(null, PigeonEventSink(first))
        stream.onCancel(null)

        val second = RecordingSink()
        stream.onListen(null, PigeonEventSink(second))
        fake.downloadStarts()
        idle()

        assertTrue(first.states.isEmpty())
        assertTrue(second.states.isNotEmpty())
    }

    @Test
    fun sendsNothingAfterCancel() {
        val sink = RecordingSink()
        stream.onListen(null, PigeonEventSink(sink))
        stream.onCancel(null)

        fake.downloadStarts()
        idle()

        assertTrue(sink.states.isEmpty())
    }

    private fun state(status: Int, bytes: Long) = object : InstallState() {
        override fun installStatus() = status
        override fun bytesDownloaded() = bytes
        override fun totalBytesToDownload() = 100L
        override fun installErrorCode() = 0
        override fun packageName() = "test"
    }

    private fun idle() {
        shadowOf(Looper.getMainLooper()).idle()
    }

    private class RecordingSink : EventChannel.EventSink {
        val states = mutableListOf<InstallStateMessage>()

        override fun success(event: Any?) {
            states += event as InstallStateMessage
        }

        override fun error(errorCode: String?, errorMessage: String?, errorDetails: Any?) {}

        override fun endOfStream() {}
    }
}
