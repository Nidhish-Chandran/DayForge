package com.dayforge.dayforge

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * Strictly on-device offline speech-to-text bridge for DayForge's Personal Diary.
 *
 * Privacy guarantees:
 * - Uses ONLY [SpeechRecognizer.createOnDeviceSpeechRecognizer] (Android 12+ / API 31+).
 * - NEVER falls back to [SpeechRecognizer.createSpeechRecognizer] or network recognition.
 * - Does NOT save or upload audio files.
 * - Does NOT log recognized diary text.
 */
class OfflineSpeechBridge(
    private val activity: FlutterFragmentActivity,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        const val METHOD_CHANNEL = "com.dayforge.dayforge/offline_speech"
        const val EVENT_CHANNEL = "com.dayforge.dayforge/offline_speech_events"
        const val REQUEST_RECORD_AUDIO = 4109
    }

    private var methodChannel: MethodChannel? = null
    private var eventChannel: EventChannel? = null
    private var eventSink: EventChannel.EventSink? = null
    private var recognizer: SpeechRecognizer? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var isListening = false

    fun attach(messenger: BinaryMessenger) {
        methodChannel = MethodChannel(messenger, METHOD_CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        eventChannel = EventChannel(messenger, EVENT_CHANNEL).also {
            it.setStreamHandler(this)
        }
    }

    fun detach() {
        stopAndDestroyRecognizer()
        methodChannel?.setMethodCallHandler(null)
        eventChannel?.setStreamHandler(null)
        methodChannel = null
        eventChannel = null
        eventSink = null
        pendingPermissionResult = null
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkAvailability" -> result.success(buildAvailabilityMap())
            "requestPermission" -> handlePermissionRequest(result)
            "startListening" -> {
                val languageTag = call.argument<String>("languageTag")
                handleStartListening(languageTag, result)
            }
            "stopListening" -> {
                stopListeningInternal()
                result.success(null)
            }
            "cancel" -> {
                cancelListeningInternal()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQUEST_RECORD_AUDIO) return false
        val pending = pendingPermissionResult
        pendingPermissionResult = null
        val granted =
            grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        pending?.success(granted)
        return true
    }

    private fun buildAvailabilityMap(): Map<String, Any> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return mapOf(
                "status" to "unsupported_android",
                "sdkInt" to Build.VERSION.SDK_INT,
            )
        }
        val onDeviceAvailable = try {
            SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)
        } catch (_: Exception) {
            false
        }
        if (!onDeviceAvailable) {
            return mapOf(
                "status" to "no_on_device_service",
                "sdkInt" to Build.VERSION.SDK_INT,
            )
        }
        val hasMicPermission = ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED

        if (!hasMicPermission) {
            return mapOf(
                "status" to "permission_required",
                "sdkInt" to Build.VERSION.SDK_INT,
            )
        }
        return mapOf(
            "status" to "available",
            "sdkInt" to Build.VERSION.SDK_INT,
        )
    }

    private fun handlePermissionRequest(result: MethodChannel.Result) {
        val alreadyGranted = ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
        if (alreadyGranted) {
            result.success(true)
            return
        }
        if (pendingPermissionResult != null) {
            result.error("permission_in_progress", "Permission request already active.", null)
            return
        }
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(
            activity,
            arrayOf(Manifest.permission.RECORD_AUDIO),
            REQUEST_RECORD_AUDIO,
        )
    }

    private fun handleStartListening(languageTag: String?, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            result.error(
                "unsupported_android",
                "Guaranteed on-device speech recognition requires Android 12 (API 31) or newer.",
                null,
            )
            return
        }
        val onDeviceAvailable = try {
            SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)
        } catch (_: Exception) {
            false
        }
        if (!onDeviceAvailable) {
            result.error(
                "no_on_device_service",
                "No on-device offline speech recognition engine is available on this device.",
                null,
            )
            return
        }
        val hasMicPermission = ContextCompat.checkSelfPermission(
            activity,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
        if (!hasMicPermission) {
            result.error(
                "permission_denied",
                "Microphone permission is required for voice dictation.",
                null,
            )
            return
        }

        activity.runOnUiThread {
            try {
                stopAndDestroyRecognizer()
                val instance = SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
                instance.setRecognitionListener(object : RecognitionListener {
                    override fun onReadyForSpeech(params: Bundle?) {
                        isListening = true
                        emit(mapOf("type" to "listening"))
                    }

                    override fun onBeginningOfSpeech() {}

                    override fun onRmsChanged(rmsdB: Float) {}

                    override fun onBufferReceived(buffer: ByteArray?) {}

                    override fun onEndOfSpeech() {
                        emit(mapOf("type" to "processing"))
                    }

                    override fun onError(error: Int) {
                        isListening = false
                        emit(
                            mapOf(
                                "type" to "error",
                                "code" to mapErrorCode(error),
                            ),
                        )
                        emit(mapOf("type" to "stopped"))
                    }

                    override fun onResults(results: Bundle?) {
                        isListening = false
                        val matches =
                            results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                        val text = matches?.firstOrNull().orEmpty().trim()
                        if (text.isNotEmpty()) {
                            emit(
                                mapOf(
                                    "type" to "result",
                                    "text" to text,
                                    "isFinal" to true,
                                ),
                            )
                        }
                        emit(mapOf("type" to "stopped"))
                    }

                    override fun onPartialResults(partialResults: Bundle?) {
                        val matches = partialResults?.getStringArrayList(
                            SpeechRecognizer.RESULTS_RECOGNITION,
                        )
                        val text = matches?.firstOrNull().orEmpty().trim()
                        if (text.isNotEmpty()) {
                            emit(
                                mapOf(
                                    "type" to "result",
                                    "text" to text,
                                    "isFinal" to false,
                                ),
                            )
                        }
                    }

                    override fun onEvent(eventType: Int, params: Bundle?) {}
                })

                val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                    putExtra(
                        RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                        RecognizerIntent.LANGUAGE_MODEL_FREE_FORM,
                    )
                    putExtra(
                        RecognizerIntent.EXTRA_LANGUAGE,
                        languageTag ?: Locale.getDefault().toLanguageTag(),
                    )
                    putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                    // Enforce offline recognition preference alongside createOnDeviceSpeechRecognizer.
                    putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
                    putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, activity.packageName)
                }

                recognizer = instance
                instance.startListening(intent)
                result.success(null)
            } catch (_: Exception) {
                isListening = false
                stopAndDestroyRecognizer()
                result.error(
                    "start_failed",
                    "Could not start on-device speech recognition.",
                    null,
                )
            }
        }
    }

    private fun stopListeningInternal() {
        activity.runOnUiThread {
            if (isListening) {
                try {
                    recognizer?.stopListening()
                } catch (_: Exception) {
                    // Ignore teardown races.
                }
            } else {
                stopAndDestroyRecognizer()
                emit(mapOf("type" to "stopped"))
            }
        }
    }

    private fun cancelListeningInternal() {
        activity.runOnUiThread {
            isListening = false
            stopAndDestroyRecognizer()
            emit(mapOf("type" to "stopped"))
        }
    }

    private fun stopAndDestroyRecognizer() {
        try {
            recognizer?.cancel()
            recognizer?.destroy()
        } catch (_: Exception) {
            // Ignore cleanup errors.
        } finally {
            recognizer = null
            isListening = false
        }
    }

    private fun emit(payload: Map<String, Any>) {
        activity.runOnUiThread {
            eventSink?.success(payload)
        }
    }

    private fun mapErrorCode(error: Int): String = when (error) {
        SpeechRecognizer.ERROR_AUDIO -> "audio_error"
        SpeechRecognizer.ERROR_CLIENT -> "client_error"
        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "permission_denied"
        SpeechRecognizer.ERROR_NETWORK,
        SpeechRecognizer.ERROR_NETWORK_TIMEOUT,
        -> "offline_model_missing"
        SpeechRecognizer.ERROR_NO_MATCH -> "no_match"
        SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "busy"
        SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "speech_timeout"
        12 /* ERROR_LANGUAGE_NOT_SUPPORTED */ -> "language_not_supported"
        13 /* ERROR_LANGUAGE_UNAVAILABLE */ -> "offline_model_missing"
        else -> "recognition_failed"
    }
}
