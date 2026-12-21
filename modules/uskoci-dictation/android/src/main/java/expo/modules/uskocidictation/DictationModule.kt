package expo.modules.uskocidictation

import android.Manifest
import android.annotation.TargetApi
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.speech.RecognitionListener
import android.speech.RecognitionSupport
import android.speech.RecognitionSupportCallback
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import expo.modules.kotlin.Promise
import expo.modules.kotlin.functions.Queues
import expo.modules.kotlin.modules.Module
import expo.modules.kotlin.modules.ModuleDefinition
import java.util.Locale

/** Only the Android on-device service is eligible. Never request language
 * downloads, start the generic recognizer, or expose microphone buffers. */
class DictationModule : Module() {
  private val main = Handler(Looper.getMainLooper())
  private var current: Session? = null

  override fun definition() = ModuleDefinition {
    Name("UskociDictation")
    Events("onPreview", "onLevel", "onReady")

    AsyncFunction("available") { id: String, tag: String, promise: Promise ->
      open(id, tag, promise, true)
    }.runOnQueue(Queues.MAIN)

    AsyncFunction("listen") { id: String, tag: String, promise: Promise ->
      open(id, tag, promise, false)
    }.runOnQueue(Queues.MAIN)

    AsyncFunction("stop") { id: String ->
      current?.takeIf { it.id == id }?.stop()
      Unit
    }.runOnQueue(Queues.MAIN)

    AsyncFunction("cancel") { id: String ->
      current?.takeIf { it.id == id }?.finish("CANCELLED")
      Unit
    }.runOnQueue(Queues.MAIN)

    OnActivityEntersBackground { cancelSession() }
    OnDestroy { cancelSession() }
  }

  private fun cancelSession() {
    if (Looper.myLooper() == Looper.getMainLooper()) {
      current?.finish("CANCELLED")
    } else {
      main.post { current?.finish("CANCELLED") }
    }
  }

  private fun open(id: String, tag: String, promise: Promise, probe: Boolean) {
    val context = appContext.reactContext?.applicationContext
    if (context == null || Build.VERSION.SDK_INT < 31 || current != null ||
        tag !in setOf("sr-RS", "bs-BA", "hr-HR", "sl-SI", "mk-MK", "sq-AL", "en-US") || id.isBlank()) {
      promise.resolve(mapOf("state" to "UNAVAILABLE"))
      return
    }
    if (!probe && context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
      promise.resolve(mapOf("state" to "DENIED"))
      return
    }
    try {
      if (!SpeechRecognizer.isOnDeviceRecognitionAvailable(context)) {
        promise.resolve(mapOf("state" to "UNAVAILABLE"))
        return
      }
      val session = Session(id, tag, promise, SpeechRecognizer.createOnDeviceSpeechRecognizer(context), probe)
      current = session
      session.begin(context)
    } catch (_: Exception) {
      val session = current
      if (session != null) session.finish("UNAVAILABLE")
      else promise.resolve(mapOf("state" to "UNAVAILABLE"))
    }
  }

  private inner class Session(
    val id: String,
    val tag: String,
    val promise: Promise,
    val recognizer: SpeechRecognizer,
    val probe: Boolean
  ) : RecognitionListener {
    private var stopping = false
    private var lastLevelAt = -50L
    private val stopTimer = Runnable { stop() }
    private val timeout = Runnable { finish(if (probe) "UNAVAILABLE" else "NO_SPEECH") }

    fun begin(context: Context) {
      val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
        putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
        putExtra(RecognizerIntent.EXTRA_LANGUAGE, tag)
        putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
        putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, !probe)
        putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
      }
      recognizer.setRecognitionListener(this)
      if (probe) {
        if (Build.VERSION.SDK_INT >= 33) checkInstalled(context, intent)
        else finish("AVAILABLE") // API 31–32 report missing language packs at listen time.
      } else {
        main.postDelayed(stopTimer, 30_000)
        recognizer.startListening(intent)
      }
    }

    @TargetApi(33)
    private fun checkInstalled(context: Context, intent: Intent) {
      main.postDelayed(timeout, 3_000)
      recognizer.checkRecognitionSupport(intent, context.mainExecutor, object : RecognitionSupportCallback {
        override fun onSupportResult(support: RecognitionSupport) {
          val locale = Locale.forLanguageTag(tag)
          val installed = support.installedOnDeviceLanguages.any {
            val available = Locale.forLanguageTag(it.replace('_', '-'))
            available.language == locale.language &&
              (available.country.isEmpty() || available.country == locale.country)
          }
          finish(if (installed && support.onlineLanguages.isEmpty()) "AVAILABLE" else "UNAVAILABLE")
        }

        override fun onError(error: Int) = finish("UNAVAILABLE")
      })
    }

    fun stop() {
      if (current !== this || probe || stopping) return
      stopping = true
      main.removeCallbacks(stopTimer)
      main.postDelayed(timeout, 5_000)
      try { recognizer.stopListening() } catch (_: Exception) { finish("NO_SPEECH") }
    }

    fun finish(state: String, text: String = "") {
      if (current !== this) return
      current = null
      main.removeCallbacks(stopTimer)
      main.removeCallbacks(timeout)
      if (!probe && state != "OK") runCatching { recognizer.cancel() }
      runCatching { recognizer.destroy() }
      promise.resolve(mapOf("state" to state, "text" to text))
    }

    override fun onResults(results: Bundle?) {
      if (probe) return
      val text = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()?.trim()
      if (text.isNullOrEmpty()) finish("NO_SPEECH") else finish("OK", text)
    }

    override fun onEndOfSpeech() {
      if (current !== this || probe || stopping) return
      stopping = true
      main.removeCallbacks(stopTimer)
      main.postDelayed(timeout, 5_000)
    }

    override fun onError(error: Int) = finish(when (error) {
      SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "DENIED"
      SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "NO_SPEECH"
      else -> "UNAVAILABLE"
    })
    override fun onBeginningOfSpeech() {}
    override fun onReadyForSpeech(params: Bundle?) {
      if (current === this && !probe && !stopping) sendEvent("onReady", mapOf("id" to id))
    }
    override fun onRmsChanged(rmsdB: Float) {
      if (current !== this || probe || stopping || !rmsdB.isFinite()) return
      val now = SystemClock.elapsedRealtime()
      if (now - lastLevelAt < 50L) return
      lastLevelAt = now
      // Android provides recognizer-relative levels, not PCM dBFS. Keep
      // silence still. The display never opens another microphone stream.
      val level = ((rmsdB - 0.5) / 10.0).coerceIn(0.0, 1.0)
      sendEvent("onLevel", mapOf("id" to id, "level" to level))
    }
    override fun onBufferReceived(buffer: ByteArray?) {}
    override fun onPartialResults(partialResults: Bundle?) {
      if (probe || stopping || current !== this) return
      val text = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
        ?.firstOrNull()?.trim()?.take(1200) ?: return
      if (text.isNotEmpty()) sendEvent("onPreview", mapOf("id" to id, "text" to text))
    }
    override fun onEvent(eventType: Int, params: Bundle?) {}
  }
}
