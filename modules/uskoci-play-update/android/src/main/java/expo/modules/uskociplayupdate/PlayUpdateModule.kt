package expo.modules.uskociplayupdate

import android.app.Activity
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import expo.modules.kotlin.Promise
import expo.modules.kotlin.functions.Queues
import expo.modules.kotlin.modules.Module
import expo.modules.kotlin.modules.ModuleDefinition

class PlayUpdateModule : Module() {
  private val main = Handler(Looper.getMainLooper())
  private val options = AppUpdateOptions.defaultOptions(AppUpdateType.FLEXIBLE)
  private var manager: AppUpdateManager? = null
  private var pending: Promise? = null
  private var state = "unavailable"
  private var version = 0
  @Volatile private var closed = false

  override fun definition() = ModuleDefinition {
    Name("UskociPlayUpdate")
    Events("onState")

    AsyncFunction("check") { promise: Promise -> inspect(promise, false) }.runOnQueue(Queues.MAIN)
    AsyncFunction("start") { promise: Promise -> inspect(promise, true) }.runOnQueue(Queues.MAIN)
    AsyncFunction("complete") { promise: Promise -> complete(promise) }.runOnQueue(Queues.MAIN)

    OnDestroy {
      closed = true
      onMain {
        runCatching { manager?.unregisterListener(listener) }
        manager = null
        pending?.let { finish(it, "unavailable") }
      }
    }
  }

  private fun onMain(action: () -> Unit) {
    if (Looper.myLooper() == main.looper) action() else main.post { action() }
  }

  private fun payload() = mapOf("state" to state, "versionCode" to version)

  private fun finish(promise: Promise, result: String) {
    if (pending !== promise) return
    pending = null
    state = result
    if (result == "unavailable") version = 0
    promise.resolve(payload())
  }

  private fun progress(status: Int) = when (status) {
    InstallStatus.PENDING, InstallStatus.DOWNLOADING, InstallStatus.INSTALLING -> "downloading"
    InstallStatus.DOWNLOADED -> "downloaded"
    InstallStatus.CANCELED -> "cancelled"
    InstallStatus.FAILED -> "failed"
    InstallStatus.INSTALLED -> "unavailable"
    else -> null
  }

  private val listener = InstallStateUpdatedListener { update ->
    onMain {
      if (closed || update.packageName() != "rs.uskoci") return@onMain
      val next = progress(update.installStatus()) ?: return@onMain
      if (state == next) return@onMain
      state = next
      if (next == "unavailable") version = 0
      sendEvent("onState", payload())
    }
  }

  @Suppress("DEPRECATION")
  private fun play(): AppUpdateManager? {
    manager?.let { return it }
    val context = appContext.reactContext?.applicationContext ?: return null
    val name = context.packageName
    if (name != "rs.uskoci") return null
    val packages = context.packageManager
    val installer = if (Build.VERSION.SDK_INT >= 30) packages.getInstallSourceInfo(name).installingPackageName
      else packages.getInstallerPackageName(name)
    if (installer != "com.android.vending") return null
    return AppUpdateManagerFactory.create(context).also {
      it.registerListener(listener)
      manager = it
    }
  }

  private fun foreground() = appContext.currentActivity?.takeIf {
    !it.isFinishing && !it.isDestroyed && it.hasWindowFocus()
  }

  // Play tasks complete on the main thread. A foreground check while the
  // Play confirmation is open must not start another flow or consume its result.
  private fun inspect(promise: Promise, start: Boolean) {
    if (closed || pending != null) return promise.resolve(payload())
    pending = promise
    try {
      val play = play() ?: return finish(promise, "unavailable")
      val previous = state
      play.appUpdateInfo.addOnCompleteListener { task ->
        if (closed || pending !== promise) return@addOnCompleteListener
        // A listener can deliver DOWNLOADED after Play took its snapshot.
        if (state != previous) return@addOnCompleteListener finish(promise, state)
        try {
          if (!task.isSuccessful) return@addOnCompleteListener finish(promise, "unavailable")
          val info = task.result
          when (info.updateAvailability()) {
            UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS -> {
              version = info.availableVersionCode()
              finish(promise, progress(info.installStatus()) ?: "unavailable")
            }
            UpdateAvailability.UPDATE_AVAILABLE -> {
              // installStatus is undefined here. Retain a download already
              // confirmed by Play, but never carry it over to another version.
              if (state == "downloaded" && version == info.availableVersionCode()) {
                return@addOnCompleteListener finish(promise, state)
              }
              if (!info.isUpdateTypeAllowed(options)) return@addOnCompleteListener finish(promise, "unavailable")
              version = info.availableVersionCode()
              if (!start) return@addOnCompleteListener finish(promise, "available")
              val activity = foreground() ?: return@addOnCompleteListener finish(promise, "cancelled")
              state = "available"
              play.startUpdateFlow(info, activity, options).addOnCompleteListener { result ->
                // A fast download may already have finished before the dialog returns.
                finish(promise, when {
                  state != "available" -> state
                  !result.isSuccessful -> "failed"
                  result.result == Activity.RESULT_OK -> "downloading"
                  result.result == Activity.RESULT_CANCELED -> "cancelled"
                  else -> "failed"
                })
              }
            }
            else -> finish(promise, "unavailable")
          }
        } catch (_: Exception) {
          finish(promise, "failed")
        }
      }
    } catch (_: Exception) {
      finish(promise, "unavailable")
    }
  }

  private fun complete(promise: Promise) {
    val play = manager
    if (closed || pending != null || state != "downloaded" || play == null) return promise.resolve(payload())
    pending = promise
    try {
      if (foreground() == null) return finish(promise, "downloaded")
      play.completeUpdate().addOnCompleteListener {
        finish(promise, if (it.isSuccessful) "unavailable" else "failed")
      }
    } catch (_: Exception) {
      finish(promise, "failed")
    }
  }
}
