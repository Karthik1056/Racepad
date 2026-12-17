package com.racepad.racepad

import android.app.ActivityManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.view.Surface
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlin.math.atan2
import kotlin.math.hypot
import kotlin.math.sqrt

class MainActivity : FlutterActivity(), SensorEventListener {
    private val sensorChannelName = "racepad/sensors"
    private val nativeChannelName = "racepad/native"

    private lateinit var sensorManager: SensorManager
    private var rotationSensor: Sensor? = null
    private var eventSink: EventChannel.EventSink? = null

    private val rotMat = FloatArray(9)
    private var prevRollDeg: Double? = null
    private var unwrappedDeg: Double = 0.0
    private var zeroOffsetDeg: Double = 0.0
    private var drivingLocked: Boolean = false
    private var prevInterruptionFilter: Int? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        sensorManager = getSystemService(Context.SENSOR_SERVICE) as SensorManager
        rotationSensor = sensorManager.getDefaultSensor(Sensor.TYPE_GAME_ROTATION_VECTOR)
            ?: sensorManager.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, sensorChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    startSensors()
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                    stopSensors()
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, nativeChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "recenter" -> {
                        zeroOffsetDeg = if (prevRollDeg != null) unwrappedDeg else 0.0
                        eventSink?.success(0.0)
                        result.success(null)
                    }
                    "keepScreenOn" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        runOnUiThread {
                            if (enabled) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                        }
                        result.success(null)
                    }
                    "vibrate" -> {
                        val kind = call.argument<String>("kind") ?: "tap"
                        triggerHaptic(kind)
                        result.success(null)
                    }
                    "setDrivingLock" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val status = setDrivingLockState(enabled)
                        result.success(status)
                    }
                    "openDndSettings" -> {
                        openDndPolicySettings()
                        result.success(null)
                    }
                    "getLockStatus" -> {
                        result.success(currentLockStatus())
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun isDndGranted(): Boolean {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return nm.isNotificationPolicyAccessGranted
    }

    private fun isTaskPinned(): Boolean {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        return am.lockTaskModeState != ActivityManager.LOCK_TASK_MODE_NONE
    }

    private fun currentLockStatus(): Map<String, Any> {
        return mapOf(
            "locked" to drivingLocked,
            "pinActive" to isTaskPinned(),
            "dndGranted" to isDndGranted()
        )
    }

    private fun applyDnd(enabled: Boolean): Boolean {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!nm.isNotificationPolicyAccessGranted) {
            return false
        }
        try {
            if (enabled) {
                if (prevInterruptionFilter == null) {
                    prevInterruptionFilter = nm.currentInterruptionFilter
                }
                nm.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_NONE)
            } else {
                val restore = prevInterruptionFilter ?: NotificationManager.INTERRUPTION_FILTER_ALL
                prevInterruptionFilter = null
                nm.setInterruptionFilter(restore)
            }
            return true
        } catch (_: Exception) {
            return false
        }
    }

    private fun applyImmersiveSticky(enabled: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val controller = window.insetsController ?: return
            if (enabled) {
                controller.hide(WindowInsets.Type.statusBars() or WindowInsets.Type.navigationBars())
                controller.systemBarsBehavior =
                    WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
        } else {
            @Suppress("DEPRECATION")
            if (enabled) {
                window.decorView.systemUiVisibility = (
                    View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                        or View.SYSTEM_UI_FLAG_FULLSCREEN
                        or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                        or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                        or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                        or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                )
            }
        }
    }

    private fun setDrivingLockState(enabled: Boolean): Map<String, Any> {
        drivingLocked = enabled
        val dndOk = applyDnd(enabled)
        runOnUiThread {
            if (enabled) {
                applyImmersiveSticky(true)
                try {
                    if (!isTaskPinned()) {
                        startLockTask()
                    }
                } catch (_: Exception) {
                }
            } else {
                try {
                    if (isTaskPinned()) {
                        stopLockTask()
                    }
                } catch (_: Exception) {
                }
            }
        }
        return mapOf(
            "locked" to drivingLocked,
            "pinActive" to isTaskPinned(),
            "dndGranted" to isDndGranted(),
            "dndApplied" to dndOk
        )
    }

    private fun openDndPolicySettings() {
        runOnUiThread {
            try {
                val intent = Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(intent)
            } catch (_: Exception) {
            }
        }
    }

    private fun startSensors() {
        val sensor = rotationSensor ?: return
        prevRollDeg = null
        unwrappedDeg = 0.0
        zeroOffsetDeg = 0.0
        sensorManager.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME)
    }

    private fun stopSensors() {
        sensorManager.unregisterListener(this)
    }

    override fun onPause() {
        super.onPause()
        stopSensors()
    }

    override fun onResume() {
        super.onResume()
        if (eventSink != null) {
            startSensors()
        }
        if (drivingLocked) {
            applyImmersiveSticky(true)
        }
    }

    override fun onDestroy() {
        applyDnd(false)
        super.onDestroy()
    }

    private fun currentDisplayRotation(): Int {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            display?.rotation ?: Surface.ROTATION_90
        } else {
            @Suppress("DEPRECATION")
            windowManager.defaultDisplay.rotation
        }
    }

    override fun onSensorChanged(event: SensorEvent) {
        if (event.sensor.type != Sensor.TYPE_GAME_ROTATION_VECTOR &&
            event.sensor.type != Sensor.TYPE_ROTATION_VECTOR
        ) {
            return
        }

        SensorManager.getRotationMatrixFromVector(rotMat, event.values)

        // World +Up expressed in device coordinates
        val upX = rotMat[6].toDouble()
        val upY = rotMat[7].toDouble()
        val xyMag = hypot(upX, upY)

        if (xyMag >= 0.18) {
            // Gravity-aligned wheel roll: always 0 deg when held straight in landscape.
            // ROTATION_90 (CCW): +X points up (upX=+1), steering right tilts +Y up (upY>0).
            // ROTATION_270 (CW): +X points down (upX=-1), steering right tilts +Y down (upY<0).
            val rawRollDeg = when (currentDisplayRotation()) {
                Surface.ROTATION_270 -> Math.toDegrees(atan2(-upY, -upX))
                else -> Math.toDegrees(atan2(upY, upX))
            }

            val prev = prevRollDeg
            if (prev == null) {
                unwrappedDeg = rawRollDeg
            } else {
                var diff = rawRollDeg - prev
                if (diff > 180.0) diff -= 360.0
                if (diff < -180.0) diff += 360.0
                unwrappedDeg = (unwrappedDeg + diff).coerceIn(-720.0, 720.0)
            }
            prevRollDeg = rawRollDeg
            eventSink?.success(unwrappedDeg - zeroOffsetDeg)
        } else {
            // Phone is lying flat on a desk: hold neutral 0 deg instead of integrating desk yaw
            prevRollDeg = null
            unwrappedDeg = 0.0
            zeroOffsetDeg = 0.0
            eventSink?.success(0.0)
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    private fun normalizeQuat(q: FloatArray) {
        val norm = sqrt((q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3]).toDouble()).toFloat()
        if (norm > 1e-6f) {
            q[0] /= norm
            q[1] /= norm
            q[2] /= norm
            q[3] /= norm
        }
    }

    private fun triggerHaptic(kind: String) {
        val durationMs = when (kind) {
            "center" -> 14L
            "gear" -> 26L
            "limit" -> 30L
            else -> 22L
        }
        val amp = when (kind) {
            "center" -> 140
            "gear" -> 220
            "limit" -> 255
            else -> 190
        }

        val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
            vm.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }

        if (!vibrator.hasVibrator()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && (kind == "tap" || kind == "gear")) {
            val effect = if (kind == "gear") {
                VibrationEffect.EFFECT_HEAVY_CLICK
            } else {
                VibrationEffect.EFFECT_CLICK
            }
            vibrator.vibrate(VibrationEffect.createPredefined(effect))
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createOneShot(durationMs, amp))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(durationMs)
        }
    }
}
