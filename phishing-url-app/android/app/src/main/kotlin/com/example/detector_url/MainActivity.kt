package com.example.detector_url

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.app.UiModeManager
import android.net.Uri
import android.os.Build
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.io.File
import java.io.IOException
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val riskChannelId = "phishing_risk"
    private val channelName = "detector_url/shared_text"
    private var channel: MethodChannel? = null
    private var pendingSharedText: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        applyStoredTheme()
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "detector_url/ocr").setMethodCallHandler { call, result ->
            if (call.method != "recognize") {
                result.notImplemented()
            } else {
                recognizeText(call.arguments as? String, result)
            }
        }

        MethodChannel(messenger, "detector_url/risk_notifications").setMethodCallHandler { call, result ->
            val manager = getSystemService(NotificationManager::class.java)
            when (call.method) {
                "isAllowed" -> result.success(riskNotificationsAllowed(manager))
                "showAlert" -> {
                    if (riskNotificationsAllowed(manager)) {
                        try {
                            showRiskNotification(manager)
                        } catch (_: SecurityException) {
                            // The system permission can change between the check and delivery.
                        }
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        pendingSharedText = extractSharedText(intent) ?: pendingSharedText
        channel = MethodChannel(messenger, channelName)
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialSharedText" -> {
                    val text = pendingSharedText
                    pendingSharedText = null
                    result.success(text)
                }
                "setThemeMode" -> {
                    val isDark = call.argument<Boolean>("isDark") ?: true
                    applyThemeMode(isDark)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)

        val sharedText = extractSharedText(intent) ?: return
        pendingSharedText = sharedText
        channel?.invokeMethod("onSharedText", sharedText, object : MethodChannel.Result {
            override fun success(result: Any?) {
                pendingSharedText = null
            }

            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) = Unit

            override fun notImplemented() = Unit
        })
    }

    private fun riskNotificationsAllowed(manager: NotificationManager): Boolean {
        if (!manager.areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            manager.getNotificationChannel(riskChannelId)?.importance !=
            NotificationManager.IMPORTANCE_NONE
    }

    private fun showRiskNotification(manager: NotificationManager) {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    riskChannelId,
                    "Notificaciones de riesgo",
                    NotificationManager.IMPORTANCE_HIGH
                ).apply {
                    setSound(null, null)
                    enableVibration(false)
                }
            )
            Notification.Builder(this, riskChannelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this).setPriority(Notification.PRIORITY_HIGH)
        }

        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        if (launchIntent != null) {
            builder.setContentIntent(
                PendingIntent.getActivity(
                    this, 0, launchIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
            )
        }
        manager.notify(
            1,
            builder.setSmallIcon(android.R.drawable.ic_dialog_alert)
                .setContentTitle("Posible phishing")
                .setContentText("Revisa el resultado del análisis en LinkShield.")
                .setVisibility(Notification.VISIBILITY_PRIVATE)
                .setAutoCancel(true)
                .build()
        )
    }

    private fun recognizeText(path: String?, result: MethodChannel.Result) {
        if (path.isNullOrBlank()) {
            result.error("image_invalid", "La imagen no está disponible.", null)
            return
        }

        val image = try {
            InputImage.fromFilePath(this, Uri.fromFile(File(path)))
        } catch (_: IOException) {
            result.error("image_invalid", "No se pudo abrir la imagen.", null)
            return
        }

        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        recognizer.process(image).addOnCompleteListener { task ->
            recognizer.close()
            if (task.isSuccessful) {
                result.success(task.result.text)
            } else {
                result.error("ocr_failed", "No se pudo leer la imagen.", null)
            }
        }
    }

    private fun extractSharedText(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_SEND || intent.type != "text/plain") {
            return null
        }

        return intent.getStringExtra(Intent.EXTRA_TEXT)
            ?.trim()
            ?.takeIf { it.isNotEmpty() }
    }

    private fun applyStoredTheme() {
        val preferences = getSharedPreferences("FlutterSharedPreferences", MODE_PRIVATE)
        val isDark = preferences.getBoolean("flutter.isDarkMode", true)
        applyThemeMode(isDark)
    }

    private fun applyThemeMode(isDark: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val uiModeManager = getSystemService(UiModeManager::class.java)
            uiModeManager.setApplicationNightMode(
                if (isDark) UiModeManager.MODE_NIGHT_YES else UiModeManager.MODE_NIGHT_NO
            )
        }
    }
}
