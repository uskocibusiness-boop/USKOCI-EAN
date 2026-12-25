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
  private val flexible = AppUpdateOptions.defaultOptions(AppUpdateType.FLEXIBLE)
  private val immediate = AppUpdateOptions.defaultOptions(AppUpdateType.IMMEDIATE)
  @Volatile private var freshHome = true
  private var homeOnly = false
  private var manager: AppUpdateManager? = null
  private var pending: Promise? = null
  private var dialog: Promise? = null
  private var entry = 0
  private var state = "unavailable"
  private var version = 0
  @Volatile private var closed = false

  override fun definition() = ModuleDefinition {
    Name("UskociPlayUpdate")
    Events("onState")

    AsyncFunction("check") { promise: Promise -> inspect(promise, false) }.runOnQueue(Queues.MAIN)
    AsyncFunction("start") { promise: Promise -> inspect(promise, true) }.runOnQueue(Queues.MAIN)
    AsyncFunction("startHome") { promise: Promise -> inspect(promise, true, true) }.runOnQueue(Queues.MAIN)
    Function("leaveHome") { freshHome = false }
    // Invalidate only an outstanding appUpdateInfo lookup, never an open Play flow.
    Function("leaveScreen") { onMain { entry++ } }
    AsyncFunction("complete") { promise: Promise -> complete(promise) }.runOnQueue(Queues.MAIN)

    // A launch requested before another activity took over is no longer valid.
    OnActivityEntersBackground { onMain { entry++ } }
    OnActivityDestroys {
      onMain {
        entry++
        pending?.let { finish(it, if (it === dialog) "downloading" else "unavailable") }
      }
    }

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

  private fun payload() = mapOf("state" to state, "versionCode" to version,
    "homeOnly" to (homeOnly || (state == "downloading" && immediateVersion() == version)))

  // Play exposes progress for both modes. Never convert an existing flexible
  // download into a restart. Retain only the last requested immediate version.
  private fun prefs() = appContext.reactContext?.applicationContext?.getSharedPreferences("play-update", 0)
  private fun immediateVersion() = runCatching { prefs()?.getInt("immediate", 0) }.getOrNull()
  private fun rememberImmediate(code: Int) {
    runCatching { prefs()?.edit()?.putInt("immediate", code)?.apply() }
  }

  private fun finish(promise: Promise, result: String) {
    if (pending !== promise) return
    dialog = null
    pending = null
    state = result
    if (result == "unavailable") {
      version = 0
      homeOnly = false
    }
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
      if (closed || version == 0 || update.packageName() != "rs.uskoci") return@onMain
      val status = progress(update.installStatus()) ?: return@onMain
      // Only FLEXIBLE downloads are completed by the app. Play owns the
      // restart for IMMEDIATE, even when it emits a DOWNLOADED event.
      val next = if (status == "downloaded" && immediateVersion() == version) "downloading" else status
      if (state == next) return@onMain
      state = next
      if (next == "cancelled" || next == "failed" || next == "unavailable") rememberImmediate(0)
      if (next == "unavailable") {
        version = 0
        homeOnly = false
      }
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
  private fun inspect(promise: Promise, start: Boolean, home: Boolean = false) {
    if (closed || pending != null) return promise.resolve(payload())
    pending = promise
    try {
      val play = play() ?: return finish(promise, "unavailable")
      val previous = state
      val atEntry = entry
      play.appUpdateInfo.addOnCompleteListener { task ->
        if (closed || pending !== promise) return@addOnCompleteListener
        // A listener can deliver DOWNLOADED after Play took its snapshot.
        if (state != previous) return@addOnCompleteListener finish(promise, state)
        try {
          if (!task.isSuccessful)
            return@addOnCompleteListener finish(promise, if (start) "failed" else previous)
          val info = task.result
          val availability = info.updateAvailability()
          val ongoing = availability == UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS
          if (!ongoing && availability != UpdateAvailability.UPDATE_AVAILABLE)
            return@addOnCompleteListener finish(promise, "unavailable")
          val offered = info.availableVersionCode()
          if (offered <= 0) return@addOnCompleteListener finish(promise, "unavailable")
          if (start && version != offered) return@addOnCompleteListener finish(promise, "unavailable")
          val allowImmediate = freshHome && info.isUpdateTypeAllowed(immediate)
          val allowFlexible = !ongoing && info.isUpdateTypeAllowed(flexible)
          homeOnly = !allowFlexible
          if (ongoing) {
            version = offered
            val status = info.installStatus()
            val next = progress(status)
            val managed = immediateVersion() == offered
            homeOnly = managed
            if (!managed || next == "failed" || next == "cancelled" || next == "unavailable") {
              if (managed) rememberImmediate(0)
              return@addOnCompleteListener finish(promise, next ?: "unavailable")
            }
            if (!allowImmediate || status == InstallStatus.INSTALLING)
              return@addOnCompleteListener finish(promise, "downloading")
          } else if (state == "downloaded" && version == offered) {
            // installStatus is undefined for UPDATE_AVAILABLE. Keep a confirmed
            // flexible download, but never retain stale, interrupted progress.
            return@addOnCompleteListener finish(promise, state)
          }
          if (!allowImmediate && !allowFlexible) return@addOnCompleteListener finish(promise, "unavailable")
          version = offered
          if (!start) return@addOnCompleteListener finish(promise, "available")
          if (atEntry != entry) return@addOnCompleteListener finish(promise, "cancelled")
          if (home && !freshHome) return@addOnCompleteListener finish(promise, "cancelled")
          if (!home && !allowFlexible) return@addOnCompleteListener finish(promise, "unavailable")
          val activity = foreground() ?: return@addOnCompleteListener finish(promise, "failed")
          val options = if (home && allowImmediate) immediate else flexible
          state = "available"
          rememberImmediate(if (options === immediate) version else 0)
          dialog = promise
          play.startUpdateFlow(info, activity, options).addOnCompleteListener flow@{ result ->
            // A fast download may already have finished before the dialog returns.
            if (closed || pending !== promise) return@flow
            val outcome = when {
              state == "downloading" && result.isSuccessful && result.result == Activity.RESULT_CANCELED -> "cancelled"
              state != "available" -> state
              !result.isSuccessful -> "failed"
              result.result == Activity.RESULT_OK -> "downloading"
              result.result == Activity.RESULT_CANCELED -> "cancelled"
              else -> "failed"
            }
            if (!ongoing && (outcome == "cancelled" || outcome == "failed")) rememberImmediate(0)
            finish(promise, outcome)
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
    if (closed || pending != null || state != "downloaded" || play == null || immediateVersion() == version)
      return promise.resolve(payload())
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
