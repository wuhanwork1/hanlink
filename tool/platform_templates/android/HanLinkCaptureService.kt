package io.hanlink.hanlink

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.view.WindowManager
import java.io.ByteArrayOutputStream

class HanLinkCaptureService : Service() {

    companion object {
        @Volatile
        var instance: HanLinkCaptureService? = null

        @Volatile
        var lastResultCode: Int = Activity.RESULT_CANCELED

        @Volatile
        var lastResultData: Intent? = null

        @Volatile
        var isReady: Boolean = false

        const val ACTION_START_CAPTURE = "io.hanlink.hanlink.ACTION_START_CAPTURE"
        const val ACTION_STOP_CAPTURE = "io.hanlink.hanlink.ACTION_STOP_CAPTURE"

        private const val NOTIFICATION_ID = 45901
        private const val CHANNEL_ID = "hanlink_capture_channel"

        fun startService(context: Context) {
            val intent = Intent(context, HanLinkCaptureService::class.java).apply {
                action = ACTION_START_CAPTURE
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stopService(context: Context) {
            val intent = Intent(context, HanLinkCaptureService::class.java).apply {
                action = ACTION_STOP_CAPTURE
            }
            context.stopService(intent)
        }
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val readerLock = Any()

    private var mediaProjection: MediaProjection? = null
    private var virtualDisplay: VirtualDisplay? = null
    private var imageReader: ImageReader? = null

    @Volatile
    private var width: Int = 0

    @Volatile
    private var height: Int = 0

    @Volatile
    private var densityDpi: Int = 160

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP_CAPTURE) {
            stopCapture()
            return START_NOT_STICKY
        }

        val resultData = lastResultData
        if (resultData == null) {
            stopCapture()
            stopSelf()
            return START_NOT_STICKY
        }

        if (isReady && virtualDisplay != null) {
            return START_STICKY
        }

        return try {
            createNotificationChannelIfNeeded()
            startForegroundWithNotification()

            val manager =
                getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
            val projection = manager.getMediaProjection(lastResultCode, resultData)
            if (projection == null) {
                stopCapture()
                stopSelf()
                return START_NOT_STICKY
            }
            mediaProjection = projection

            // Android 14+ requires a registered callback before createVirtualDisplay.
            try {
                projection.registerCallback(
                    object : MediaProjection.Callback() {
                        override fun onStop() {
                            mainHandler.post {
                                stopCapture()
                            }
                        }
                    },
                    mainHandler
                )
            } catch (e: Exception) {
                // Ignore callback registration errors on legacy versions.
            }

            updateScreenMetrics()

            val reader = ImageReader.newInstance(width, height, PixelFormat.RGBA_8888, 3)
            synchronized(readerLock) {
                imageReader = reader
            }
            virtualDisplay = projection.createVirtualDisplay(
                "HanLinkVD",
                width,
                height,
                densityDpi,
                DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
                reader.surface,
                null,
                mainHandler
            )

            instance = this
            isReady = true
            START_STICKY
        } catch (e: Exception) {
            stopCapture()
            START_NOT_STICKY
        }
    }

    private fun createNotificationChannelIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "HanLink Screen Capture",
                NotificationManager.IMPORTANCE_LOW
            )
            val notificationManager =
                getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notificationManager.createNotificationChannel(channel)
        }
    }

    @Suppress("DEPRECATION")
    private fun buildNotification(): Notification {
        val launchIntent = Intent(this, MainActivity::class.java)
        val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val contentIntent = PendingIntent.getActivity(this, 0, launchIntent, pendingFlags)

        val iconRes = if (applicationInfo.icon != 0) {
            applicationInfo.icon
        } else {
            android.R.drawable.ic_dialog_info
        }

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            Notification.Builder(this)
        }

        return builder
            .setContentTitle("HanLink Remote Host")
            .setContentText("HanLink screen sharing is active")
            .setSmallIcon(iconRes)
            .setContentIntent(contentIntent)
            .setOngoing(true)
            .build()
    }

    private fun startForegroundWithNotification() {
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun updateScreenMetrics() {
        val dm = resources.displayMetrics
        var dpi = resources.configuration.densityDpi
        if (dpi <= 0) {
            dpi = dm.densityDpi
        }
        densityDpi = dpi

        var w: Int
        var h: Int
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
            val bounds = wm.currentWindowMetrics.bounds
            w = bounds.width()
            h = bounds.height()
        } else {
            w = dm.widthPixels
            h = dm.heightPixels
        }
        if (w <= 0) {
            w = dm.widthPixels
        }
        if (h <= 0) {
            h = dm.heightPixels
        }
        width = w.coerceAtLeast(1)
        height = h.coerceAtLeast(1)
    }

    fun captureJpeg(quality: Int): Map<String, Any>? {
        synchronized(readerLock) {
            val reader = imageReader ?: return null
            val image = try {
                reader.acquireLatestImage()
            } catch (e: Exception) {
                null
            } ?: return null

            try {
                val plane = image.planes[0]
                val pixelStride = plane.pixelStride
                val rowStride = plane.rowStride
                if (pixelStride <= 0) {
                    return null
                }
                val paddedWidth = (rowStride / pixelStride).coerceAtLeast(width)
                val buffer = plane.buffer.duplicate()
                val paddedBitmap =
                    Bitmap.createBitmap(paddedWidth, height, Bitmap.Config.ARGB_8888)
                paddedBitmap.copyPixelsFromBuffer(buffer)

                val bitmap = if (paddedWidth != width) {
                    val cropped = Bitmap.createBitmap(paddedBitmap, 0, 0, width, height)
                    paddedBitmap.recycle()
                    cropped
                } else {
                    paddedBitmap
                }

                val baos = ByteArrayOutputStream()
                try {
                    bitmap.compress(Bitmap.CompressFormat.JPEG, quality.coerceIn(10, 98), baos)
                    return hashMapOf<String, Any>(
                        "width" to width,
                        "height" to height,
                        "jpeg" to baos.toByteArray()
                    )
                } finally {
                    bitmap.recycle()
                }
            } catch (e: Exception) {
                return null
            } finally {
                image.close()
            }
        }
    }

    @Synchronized
    @Suppress("DEPRECATION")
    fun stopCapture() {
        isReady = false

        val vd = virtualDisplay
        virtualDisplay = null
        try {
            vd?.release()
        } catch (e: Exception) {
            // Ignore release errors.
        }

        synchronized(readerLock) {
            val reader = imageReader
            imageReader = null
            try {
                reader?.close()
            } catch (e: Exception) {
                // Ignore close errors.
            }
        }

        val projection = mediaProjection
        mediaProjection = null
        try {
            projection?.stop()
        } catch (e: Exception) {
            // Ignore projection stop errors.
        }

        if (instance === this) {
            instance = null
        }

        try {
            stopForeground(true)
        } catch (e: Exception) {
            // Ignore foreground cleanup errors.
        }
        stopSelf()
    }

    override fun onDestroy() {
        stopCapture()
        super.onDestroy()
    }
}
