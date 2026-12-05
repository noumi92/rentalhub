package pk.rentalhub.rentalhub

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Bitmap
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Base64
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import SecuGen.FDxSDKPro.JSGFPLib
import SecuGen.FDxSDKPro.SGDeviceInfoParam
import SecuGen.FDxSDKPro.SGFDxConstant
import SecuGen.FDxSDKPro.SGFDxDeviceName
import SecuGen.FDxSDKPro.SGFDxErrorCode
import SecuGen.FDxSDKPro.SGFDxSecurityLevel
import SecuGen.FDxSDKPro.SGFDxTemplateFormat
import SecuGen.FDxSDKPro.SGFingerInfo
import SecuGen.FDxSDKPro.SGImpressionType
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.util.concurrent.Executors

/**
 * Android MethodChannel bridge for SecuGen USB fingerprint scanners (HU20,
 * HU20-A, HU20-AP, Hamster Plus/IV/Pro 10) using SecuGen FDx SDK Pro v4.22.
 *
 * Channel: `pk.rentalhub/secugen`
 * Methods:
 *  - `isDeviceConnected` -> {connected, deviceName, productId, hasPermission}
 *  - `initDevice`        -> requests USB permission if needed & opens scanner
 *  - `captureFingerprint`-> captures PNG + ISO 19794-2 base64 template + quality
 *  - `matchTemplates`    -> on-device 1:1 ISO 19794-2 verification + score
 *  - `closeDevice`       -> releases USB handle cleanly
 */
class SecuGenBridge(private val context: Context) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "pk.rentalhub/secugen"
        private const val SECUGEN_VENDOR_ID = 0x1162 // 4450
        private const val ACTION_USB_PERMISSION = "pk.rentalhub.rentalhub.SECUGEN_USB_PERMISSION"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    private val usbManager: UsbManager
        get() = context.getSystemService(Context.USB_SERVICE) as UsbManager

    private var sgfplib: JSGFPLib? = null
    private var deviceOpened = false
    private var imageWidth = 300
    private var imageHeight = 400
    private var imageDpi = 500
    private var serialNumber = ""
    private var maxTemplateSize = 1024
    private var pendingInitResult: MethodChannel.Result? = null
    private var receiverRegistered = false

    private val usbPermissionReceiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context?, intent: Intent?) {
            if (intent?.action != ACTION_USB_PERMISSION) return
            val granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
            val result = pendingInitResult ?: return
            pendingInitResult = null
            if (!granted) {
                mainHandler.post {
                    result.error("PERMISSION_DENIED", "USB permission was denied for the SecuGen scanner.", null)
                }
                return
            }
            executor.execute { openInitializedDevice(result) }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isDeviceConnected" -> handleIsDeviceConnected(result)
            "initDevice" -> handleInitDevice(result)
            "captureFingerprint" -> {
                val timeoutMs = call.argument<Int>("timeoutMs") ?: 10000
                val minQuality = call.argument<Int>("minQuality") ?: 50
                handleCaptureFingerprint(timeoutMs, minQuality, result)
            }
            "matchTemplates" -> {
                val t1 = call.argument<String>("template1") ?: ""
                val t2 = call.argument<String>("template2") ?: ""
                handleMatchTemplates(t1, t2, result)
            }
            "closeDevice" -> {
                closeInternal()
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun findSecuGenUsbDevice(): UsbDevice? {
        return usbManager.deviceList.values.firstOrNull { it.vendorId == SECUGEN_VENDOR_ID }
    }

    private fun handleIsDeviceConnected(result: MethodChannel.Result) {
        try {
            val device = findSecuGenUsbDevice()
            if (device == null) {
                result.success(
                    mapOf(
                        "connected" to false,
                        "deviceName" to null,
                        "productId" to null,
                        "hasPermission" to false
                    )
                )
            } else {
                result.success(
                    mapOf(
                        "connected" to true,
                        "deviceName" to (device.productName ?: "SecuGen HU20"),
                        "productId" to device.productId,
                        "hasPermission" to usbManager.hasPermission(device)
                    )
                )
            }
        } catch (e: Exception) {
            result.success(mapOf("connected" to false, "hasPermission" to false))
        }
    }

    private fun ensureReceiverRegistered() {
        if (receiverRegistered) return
        val filter = IntentFilter(ACTION_USB_PERMISSION)
        ContextCompat.registerReceiver(
            context,
            usbPermissionReceiver,
            filter,
            ContextCompat.RECEIVER_NOT_EXPORTED
        )
        receiverRegistered = true
    }

    private fun handleInitDevice(result: MethodChannel.Result) {
        executor.execute {
            try {
                val usbDevice = findSecuGenUsbDevice()
                if (usbDevice == null) {
                    mainHandler.post {
                        result.error(
                            "NO_DEVICE",
                            "No SecuGen scanner detected. Connect HU20 via USB OTG and enable OTG in phone settings.",
                            null
                        )
                    }
                    return@execute
                }

                if (sgfplib == null) {
                    sgfplib = JSGFPLib(context, usbManager)
                }
                val lib = sgfplib!!
                val initErr = lib.Init(SGFDxDeviceName.SG_DEV_AUTO)
                if (initErr != SGFDxErrorCode.SGFDX_ERROR_NONE) {
                    mainHandler.post {
                        result.error("INIT_FAILED", "SecuGen Init failed (code $initErr).", null)
                    }
                    return@execute
                }

                if (!usbManager.hasPermission(usbDevice)) {
                    ensureReceiverRegistered()
                    pendingInitResult = result
                    val intent = Intent(ACTION_USB_PERMISSION).apply {
                        setPackage(context.packageName)
                    }
                    val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                    } else {
                        PendingIntent.FLAG_UPDATE_CURRENT
                    }
                    val pi = PendingIntent.getBroadcast(context, 0, intent, flags)
                    usbManager.requestPermission(usbDevice, pi)
                    return@execute
                }

                openInitializedDevice(result)
            } catch (e: Throwable) {
                mainHandler.post {
                    result.error("INIT_EXCEPTION", e.message ?: "SecuGen initialization failed.", null)
                }
            }
        }
    }

    private fun openInitializedDevice(result: MethodChannel.Result) {
        try {
            val lib = sgfplib ?: JSGFPLib(context, usbManager).also { sgfplib = it }
            if (deviceOpened) {
                lib.CloseDevice()
                deviceOpened = false
            }
            val openErr = lib.OpenDevice(0)
            if (openErr != SGFDxErrorCode.SGFDX_ERROR_NONE) {
                mainHandler.post {
                    result.error("OPEN_FAILED", "Could not open SecuGen scanner (code $openErr).", null)
                }
                return
            }
            deviceOpened = true
            val info = SGDeviceInfoParam()
            if (lib.GetDeviceInfo(info) == SGFDxErrorCode.SGFDX_ERROR_NONE) {
                imageWidth = info.imageWidth
                imageHeight = info.imageHeight
                imageDpi = info.imageDPI
                serialNumber = String(info.deviceSN()).trim { it <= ' ' || it == '\u0000' }
            }
            lib.SetTemplateFormat(SGFDxTemplateFormat.TEMPLATE_FORMAT_ISO19794)
            val maxSizeArr = IntArray(1)
            if (lib.GetMaxTemplateSize(maxSizeArr) == SGFDxErrorCode.SGFDX_ERROR_NONE && maxSizeArr[0] > 0) {
                maxTemplateSize = maxSizeArr[0]
            }
            // Enable Smart Capture for dry/wet/worn fingers
            lib.WriteData(SGFDxConstant.WRITEDATA_COMMAND_ENABLE_SMART_CAPTURE, 1.toByte())

            mainHandler.post {
                result.success(
                    mapOf(
                        "opened" to true,
                        "width" to imageWidth,
                        "height" to imageHeight,
                        "dpi" to imageDpi,
                        "serialNumber" to serialNumber
                    )
                )
            }
        } catch (e: Throwable) {
            mainHandler.post {
                result.error("OPEN_EXCEPTION", e.message ?: "Failed to open scanner.", null)
            }
        }
    }

    private fun handleCaptureFingerprint(timeoutMs: Int, minQuality: Int, result: MethodChannel.Result) {
        executor.execute {
            try {
                val lib = sgfplib
                if (lib == null || !deviceOpened) {
                    mainHandler.post {
                        result.error("NOT_OPEN", "SecuGen scanner is not initialized.", null)
                    }
                    return@execute
                }
                val rawBuffer = ByteArray(imageWidth * imageHeight)
                val capErr = lib.GetImageEx(rawBuffer, timeoutMs.toLong(), minQuality.toLong())
                if (capErr != SGFDxErrorCode.SGFDX_ERROR_NONE) {
                    mainHandler.post {
                        val msg = if (capErr == SGFDxErrorCode.SGFDX_ERROR_TIME_OUT) {
                            "Scan timed out. Place thumb firmly on the sensor and try again."
                        } else {
                            "Fingerprint capture failed (code $capErr)."
                        }
                        result.error("CAPTURE_FAILED", msg, null)
                    }
                    return@execute
                }

                val qualityArr = IntArray(1)
                lib.GetImageQuality(imageWidth.toLong(), imageHeight.toLong(), rawBuffer, qualityArr)
                val quality = qualityArr[0]

                lib.SetTemplateFormat(SGFDxTemplateFormat.TEMPLATE_FORMAT_ISO19794)
                val fpInfo = SGFingerInfo().apply {
                    FingerNumber = 1
                    ImageQuality = quality
                    ImpressionType = SGImpressionType.SG_IMPTYPE_LP
                    ViewNumber = 1
                }
                val templateBuf = ByteArray(maxTemplateSize)
                val tplErr = lib.CreateTemplate(fpInfo, rawBuffer, templateBuf)
                if (tplErr != SGFDxErrorCode.SGFDX_ERROR_NONE) {
                    mainHandler.post {
                        result.error("TEMPLATE_FAILED", "Could not extract fingerprint template (code $tplErr).", null)
                    }
                    return@execute
                }

                val sizeArr = IntArray(1)
                val actualSize = if (lib.GetTemplateSize(templateBuf, sizeArr) == SGFDxErrorCode.SGFDX_ERROR_NONE && sizeArr[0] > 0) {
                    sizeArr[0].coerceAtMost(templateBuf.size)
                } else {
                    templateBuf.size
                }
                val trimmedTemplate = templateBuf.copyOf(actualSize)
                val templateBase64 = Base64.encodeToString(trimmedTemplate, Base64.NO_WRAP)
                val pngBytes = grayscaleToPng(rawBuffer, imageWidth, imageHeight)

                mainHandler.post {
                    result.success(
                        mapOf(
                            "imageBytes" to pngBytes,
                            "templateBase64" to templateBase64,
                            "quality" to quality,
                            "width" to imageWidth,
                            "height" to imageHeight,
                            "dpi" to imageDpi,
                            "serialNumber" to serialNumber
                        )
                    )
                }
            } catch (e: Throwable) {
                mainHandler.post {
                    result.error("CAPTURE_EXCEPTION", e.message ?: "Capture failed.", null)
                }
            }
        }
    }

    private fun handleMatchTemplates(t1Base64: String, t2Base64: String, result: MethodChannel.Result) {
        executor.execute {
            try {
                if (t1Base64.isBlank() || t2Base64.isBlank()) {
                    mainHandler.post { result.success(mapOf("matched" to false, "score" to 0)) }
                    return@execute
                }
                val lib = sgfplib ?: JSGFPLib(context, usbManager).also {
                    sgfplib = it
                    it.InitEx(imageWidth.toLong(), imageHeight.toLong(), imageDpi.toLong())
                }
                lib.SetTemplateFormat(SGFDxTemplateFormat.TEMPLATE_FORMAT_ISO19794)
                val b1 = Base64.decode(t1Base64, Base64.DEFAULT)
                val b2 = Base64.decode(t2Base64, Base64.DEFAULT)
                val matched = BooleanArray(1)
                val score = IntArray(1)
                lib.MatchTemplate(b1, b2, SGFDxSecurityLevel.SL_NORMAL, matched)
                lib.GetMatchingScore(b1, b2, score)
                mainHandler.post {
                    result.success(mapOf("matched" to matched[0], "score" to score[0]))
                }
            } catch (e: Throwable) {
                mainHandler.post {
                    result.error("MATCH_EXCEPTION", e.message ?: "Template match failed.", null)
                }
            }
        }
    }

    private fun grayscaleToPng(raw: ByteArray, width: Int, height: Int): ByteArray {
        val argb = ByteArray(raw.size * 4)
        for (i in raw.indices) {
            val v = raw[i]
            val idx = i * 4
            argb[idx] = v
            argb[idx + 1] = v
            argb[idx + 2] = v
            argb[idx + 3] = (-1).toByte()
        }
        val bmp = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        bmp.copyPixelsFromBuffer(ByteBuffer.wrap(argb))
        val out = ByteArrayOutputStream()
        bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
        bmp.recycle()
        return out.toByteArray()
    }

    fun closeInternal() {
        try {
            if (receiverRegistered) {
                context.unregisterReceiver(usbPermissionReceiver)
                receiverRegistered = false
            }
        } catch (_: Exception) {}
        try {
            if (deviceOpened) {
                sgfplib?.CloseDevice()
                deviceOpened = false
            }
            sgfplib?.Close()
            sgfplib = null
        } catch (_: Exception) {}
    }
}
