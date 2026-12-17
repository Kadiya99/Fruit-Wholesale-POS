package com.fruitpos.fruit_wholesale_pos

import android.Manifest
import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.security.MessageDigest
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.fruitpos/bluetooth_printer"
        private const val USB_CHANNEL = "com.fruitpos/usb_printer"
        private const val DEVICE_CHANNEL = "com.fruitpos/device_info"
        private const val UPDATER_CHANNEL = "com.fruitpos/app_updater"
        private const val ACTION_USB_PERMISSION = "com.fruitpos.fruit_wholesale_pos.USB_PERMISSION"
        private const val REQ_BT_CONNECT = 4102
        private const val REQ_NOTIF_PERM = 4109
        private const val BILL_CHANNEL_ID = "pos_bills"
        private const val LICENSE_CHANNEL_ID = "pos_license_alerts"
        private val SPP_UUID: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    }

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingPermissionAction: (() -> Unit)? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var activeUsbReceiver: BroadcastReceiver? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        createPosNotificationChannels()
        requestPostNotificationsIfNeeded()
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPairedDevices" -> {
                        ensureBluetoothPermission(result) {
                            listPairedDevices(result)
                        }
                    }
                    "printBytes" -> {
                        val address = call.argument<String>("address") ?: ""
                        val bytes = call.argument<ByteArray>("bytes")
                        if (address.isBlank() || bytes == null || bytes.isEmpty()) {
                            result.error("INVALID_ARGS", "Bluetooth printer address or print data is empty.", null)
                            return@setMethodCallHandler
                        }
                        ensureBluetoothPermission(result) {
                            printOverBluetooth(address, bytes, result)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, USB_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getUsbDevices" -> listUsbPrinters(result)
                    "printUsbBytes" -> {
                        val vendorId = call.argument<Int>("vendorId") ?: 0
                        val productId = call.argument<Int>("productId") ?: 0
                        val deviceName = call.argument<String>("deviceName") ?: ""
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null || bytes.isEmpty()) {
                            result.error("INVALID_ARGS", "USB print data is empty.", null)
                            return@setMethodCallHandler
                        }
                        printOverUsb(vendorId, productId, deviceName, bytes, result)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DEVICE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAndroidId" -> {
                        try {
                            val androidId = Settings.Secure.getString(
                                contentResolver,
                                Settings.Secure.ANDROID_ID
                            ) ?: ""
                            result.success(androidId)
                        } catch (e: Exception) {
                            result.error("ANDROID_ID_ERROR", e.message, null)
                        }
                    }
                    "openSms" -> {
                        val phone = call.argument<String>("phone") ?: ""
                        val body = call.argument<String>("body") ?: ""
                        try {
                            val intent = Intent(Intent.ACTION_SENDTO).apply {
                                data = Uri.parse("smsto:$phone")
                                putExtra("sms_body", body)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SMS_ERROR", e.message, null)
                        }
                    }
                    "getAppSignatureSha1" -> {
                        try {
                            result.success(computeAppSha1())
                        } catch (e: Exception) {
                            result.error("SHA1_ERROR", e.message, null)
                        }
                    }
                    "showNotification" -> {
                        val title = call.argument<String>("title") ?: "Fruit Wholesale POS"
                        val body = call.argument<String>("body") ?: ""
                        val id = call.argument<Int>("id") ?: 2001
                        val channel = call.argument<String>("channel") ?: "bills"
                        try {
                            showPosNotification(title, body, id, channel)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installApk" -> {
                        val apkPath = call.argument<String>("path") ?: ""
                        if (apkPath.isBlank()) {
                            result.error("INVALID_PATH", "APK path is empty.", null)
                            return@setMethodCallHandler
                        }
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                                !packageManager.canRequestPackageInstalls()
                            ) {
                                val permIntent = Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName")
                                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(permIntent)
                                result.success("PERMISSION_REQUIRED")
                                return@setMethodCallHandler
                            }
                            val file = File(apkPath)
                            if (!file.exists()) {
                                result.error("NOT_FOUND", "Downloaded APK not found.", null)
                                return@setMethodCallHandler
                            }
                            val uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.fileprovider",
                                file
                            )
                            val installIntent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(uri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(installIntent)
                            result.success("STARTED")
                        } catch (e: Exception) {
                            result.error("INSTALL_ERROR", e.message, null)
                        }
                    }
                    "openUrl" -> {
                        val url = call.argument<String>("url") ?: ""
                        try {
                            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("OPEN_URL_ERROR", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        unregisterActiveUsbReceiver()
        executor.shutdownNow()
        super.onDestroy()
    }

    private fun unregisterActiveUsbReceiver() {
        activeUsbReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: Exception) {
            }
            activeUsbReceiver = null
        }
    }

    private fun getUsbManager(): UsbManager? {
        return getSystemService(Context.USB_SERVICE) as? UsbManager
    }

    private fun findBulkOutInterfaceAndEndpoint(device: UsbDevice): Pair<UsbInterface, UsbEndpoint>? {
        // First pass: standard USB Printer Class (7)
        for (i in 0 until device.interfaceCount) {
            val iface = device.getInterface(i)
            if (iface.interfaceClass == UsbConstants.USB_CLASS_PRINTER) {
                for (e in 0 until iface.endpointCount) {
                    val ep = iface.getEndpoint(e)
                    if (ep.type == UsbConstants.USB_ENDPOINT_XFER_BULK &&
                        ep.direction == UsbConstants.USB_DIR_OUT
                    ) {
                        return Pair(iface, ep)
                    }
                }
            }
        }
        // Fallback pass: vendor-specific / CDC / raw thermal printers with Bulk OUT endpoint
        for (i in 0 until device.interfaceCount) {
            val iface = device.getInterface(i)
            for (e in 0 until iface.endpointCount) {
                val ep = iface.getEndpoint(e)
                if (ep.type == UsbConstants.USB_ENDPOINT_XFER_BULK &&
                    ep.direction == UsbConstants.USB_DIR_OUT
                ) {
                    return Pair(iface, ep)
                }
            }
        }
        return null
    }

    private fun isPrinterClassDevice(device: UsbDevice): Boolean {
        if (device.deviceClass == UsbConstants.USB_CLASS_PRINTER) return true
        for (i in 0 until device.interfaceCount) {
            if (device.getInterface(i).interfaceClass == UsbConstants.USB_CLASS_PRINTER) {
                return true
            }
        }
        return false
    }

    private fun friendlyUsbName(device: UsbDevice): String {
        val prod = try { device.productName?.trim().orEmpty() } catch (_: SecurityException) { "" }
        val mfg = try { device.manufacturerName?.trim().orEmpty() } catch (_: SecurityException) { "" }
        if (prod.isNotEmpty()) return prod
        if (mfg.isNotEmpty()) return "$mfg USB Printer"
        return "USB Printer (%04X:%04X)".format(device.vendorId, device.productId)
    }

    private fun listUsbPrinters(result: MethodChannel.Result) {
        val usbManager = getUsbManager()
        if (usbManager == null) {
            result.error("NO_USB", "USB Host is not supported on this device.", null)
            return
        }
        val devices = usbManager.deviceList.values
            .filter { findBulkOutInterfaceAndEndpoint(it) != null }
            .sortedWith(
                compareByDescending<UsbDevice> { isPrinterClassDevice(it) }
                    .thenBy { friendlyUsbName(it).lowercase() }
            )
            .map { device ->
                mapOf(
                    "name" to friendlyUsbName(device),
                    "vendorId" to device.vendorId,
                    "productId" to device.productId,
                    "deviceName" to device.deviceName,
                    "isPrinterClass" to isPrinterClassDevice(device)
                )
            }
        result.success(devices)
    }

    private fun printOverUsb(
        vendorId: Int,
        productId: Int,
        deviceName: String,
        bytes: ByteArray,
        result: MethodChannel.Result
    ) {
        val usbManager = getUsbManager()
        if (usbManager == null) {
            result.error("NO_USB", "USB Host is not supported on this device.", null)
            return
        }

        val allDevices = usbManager.deviceList.values.toList()
        var target: UsbDevice? = null
        if (vendorId > 0 && productId > 0) {
            target = allDevices.firstOrNull {
                it.vendorId == vendorId && it.productId == productId
            }
        }
        if (target == null && deviceName.isNotBlank()) {
            target = allDevices.firstOrNull { it.deviceName == deviceName }
        }
        if (target == null && vendorId == 0 && productId == 0) {
            // Auto-pick if exactly one printer-class USB device is attached
            val printerClassDevices = allDevices.filter {
                isPrinterClassDevice(it) && findBulkOutInterfaceAndEndpoint(it) != null
            }
            if (printerClassDevices.size == 1) {
                target = printerClassDevices.first()
            }
        }

        if (target == null) {
            result.error(
                "USB_NOT_FOUND",
                "Selected USB printer is not connected. Plug in the USB OTG cable and select the printer in Settings.",
                null
            )
            return
        }

        val device = target
        if (usbManager.hasPermission(device)) {
            transferUsbBytes(usbManager, device, bytes, result)
            return
        }

        unregisterActiveUsbReceiver()
        var replied = false
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action != ACTION_USB_PERMISSION || replied) return
                replied = true
                unregisterActiveUsbReceiver()
                val granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
                @Suppress("DEPRECATION")
                val grantedDevice: UsbDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
                } else {
                    intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
                }
                val targetDevice = grantedDevice ?: device
                if (granted) {
                    transferUsbBytes(usbManager, targetDevice, bytes, result)
                } else {
                    result.error(
                        "USB_PERMISSION_DENIED",
                        "USB permission was denied. Please tap Allow when prompted to print over USB.",
                        null
                    )
                }
            }
        }
        activeUsbReceiver = receiver
        val filter = IntentFilter(ACTION_USB_PERMISSION)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("DEPRECATION")
            registerReceiver(receiver, filter)
        }

        val permIntent = Intent(ACTION_USB_PERMISSION).setPackage(packageName)
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pendingIntent = PendingIntent.getBroadcast(this, 0, permIntent, flags)
        usbManager.requestPermission(device, pendingIntent)
    }

    private fun transferUsbBytes(
        usbManager: UsbManager,
        device: UsbDevice,
        bytes: ByteArray,
        result: MethodChannel.Result
    ) {
        executor.execute {
            var connection: UsbDeviceConnection? = null
            var claimedInterface: UsbInterface? = null
            try {
                val pair = findBulkOutInterfaceAndEndpoint(device)
                    ?: throw IOException("No Bulk OUT USB endpoint found on ${friendlyUsbName(device)}.")
                val (iface, outEndpoint) = pair
                connection = usbManager.openDevice(device)
                    ?: throw IOException("Unable to open USB connection to ${friendlyUsbName(device)}.")
                if (!connection.claimInterface(iface, true)) {
                    throw IOException("Failed to claim USB printer interface.")
                }
                claimedInterface = iface

                val chunkSize = 4096
                var offset = 0
                while (offset < bytes.size) {
                    val len = minOf(chunkSize, bytes.size - offset)
                    val chunk = bytes.copyOfRange(offset, offset + len)
                    val written = connection.bulkTransfer(outEndpoint, chunk, len, 5000)
                    if (written < 0) {
                        throw IOException("USB bulk transfer failed at byte $offset.")
                    }
                    offset += len
                }
                Thread.sleep(150)
                mainHandler.post { result.success(true) }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error(
                        "USB_PRINT_FAILED",
                        e.message ?: "Failed to print to USB printer.",
                        null
                    )
                }
            } finally {
                try {
                    if (claimedInterface != null) {
                        connection?.releaseInterface(claimedInterface)
                    }
                } catch (_: Exception) {
                }
                try {
                    connection?.close()
                } catch (_: Exception) {
                }
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun computeAppSha1(): String {
        val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val info = packageManager.getPackageInfo(
                packageName,
                PackageManager.GET_SIGNING_CERTIFICATES
            )
            info.signingInfo?.apkContentsSigners
                ?: info.signingInfo?.signingCertificateHistory
        } else {
            val info = packageManager.getPackageInfo(
                packageName,
                PackageManager.GET_SIGNATURES
            )
            info.signatures
        }
        val certBytes = signatures?.firstOrNull()?.toByteArray() ?: return ""
        val digest = MessageDigest.getInstance("SHA-1").digest(certBytes)
        return digest.joinToString(":") { "%02X".format(it) }
    }

    private fun ensureBluetoothPermission(
        result: MethodChannel.Result,
        onGranted: () -> Unit
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val granted = checkSelfPermission(
                Manifest.permission.BLUETOOTH_CONNECT
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) {
                pendingPermissionAction = onGranted
                pendingPermissionResult = result
                requestPermissions(
                    arrayOf(
                        Manifest.permission.BLUETOOTH_CONNECT,
                        Manifest.permission.BLUETOOTH_SCAN
                    ),
                    REQ_BT_CONNECT
                )
                return
            }
        }
        onGranted()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_BT_CONNECT) {
            val action = pendingPermissionAction
            val res = pendingPermissionResult
            pendingPermissionAction = null
            pendingPermissionResult = null
            if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
                action?.invoke()
            } else {
                res?.error(
                    "PERMISSION_DENIED",
                    "Bluetooth permission is required to connect to a Bluetooth printer.",
                    null
                )
            }
        }
    }

    private fun getBluetoothAdapter(): BluetoothAdapter? {
        val manager = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        return manager?.adapter
    }

    @SuppressLint("MissingPermission")
    private fun listPairedDevices(result: MethodChannel.Result) {
        val adapter = getBluetoothAdapter()
        if (adapter == null) {
            result.error("NO_BLUETOOTH", "Bluetooth is not supported on this device.", null)
            return
        }
        if (!adapter.isEnabled) {
            result.error("BT_DISABLED", "Please turn on Bluetooth first.", null)
            return
        }
        val list = adapter.bondedDevices
            ?.map { device ->
                mapOf(
                    "name" to (device.name ?: "Bluetooth Printer"),
                    "address" to device.address
                )
            }
            ?.sortedBy { it["name"] }
            ?: emptyList()
        result.success(list)
    }

    @SuppressLint("MissingPermission")
    private fun printOverBluetooth(
        address: String,
        bytes: ByteArray,
        result: MethodChannel.Result
    ) {
        val adapter = getBluetoothAdapter()
        if (adapter == null) {
            result.error("NO_BLUETOOTH", "Bluetooth is not supported on this device.", null)
            return
        }
        if (!adapter.isEnabled) {
            result.error("BT_DISABLED", "Please turn on Bluetooth first.", null)
            return
        }

        executor.execute {
            var socket: BluetoothSocket? = null
            try {
                val device = adapter.getRemoteDevice(address)
                adapter.cancelDiscovery()
                socket = device.createRfcommSocketToServiceRecord(SPP_UUID)
                socket.connect()
                val out = socket.outputStream
                val chunkSize = 2048
                var offset = 0
                while (offset < bytes.size) {
                    val len = minOf(chunkSize, bytes.size - offset)
                    out.write(bytes, offset, len)
                    out.flush()
                    offset += len
                    Thread.sleep(20)
                }
                Thread.sleep(250)
                mainHandler.post { result.success(true) }
            } catch (e: Exception) {
                mainHandler.post {
                    result.error(
                        "BT_PRINT_FAILED",
                        e.message ?: "Failed to print to Bluetooth printer.",
                        null
                    )
                }
            } finally {
                try {
                    socket?.close()
                } catch (_: Exception) {
                }
            }
        }
    }

    private fun createPosNotificationChannels() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val billChannel = NotificationChannel(
                BILL_CHANNEL_ID,
                "Bill Releases",
                NotificationManager.IMPORTANCE_DEFAULT
            ).apply {
                description = "Notifications when a new POS bill is released."
            }
            val licenseChannel = NotificationChannel(
                LICENSE_CHANNEL_ID,
                "License Expiry Reminders",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "Reminders when your Full Access license is expiring within 3 days."
            }
            nm.createNotificationChannel(billChannel)
            nm.createNotificationChannel(licenseChannel)
        }
    }

    private fun requestPostNotificationsIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (ContextCompat.checkSelfPermission(
                    this,
                    Manifest.permission.POST_NOTIFICATIONS
                ) != PackageManager.PERMISSION_GRANTED
            ) {
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    REQ_NOTIF_PERM
                )
            }
        }
    }

    private fun showPosNotification(title: String, body: String, id: Int, channelKey: String) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        val channelId = if (channelKey == "license") LICENSE_CHANNEL_ID else BILL_CHANNEL_ID
        val priority = if (channelKey == "license") {
            NotificationCompat.PRIORITY_HIGH
        } else {
            NotificationCompat.PRIORITY_DEFAULT
        }
        val smallIcon = if (channelKey == "license") {
            android.R.drawable.ic_dialog_alert
        } else {
            android.R.drawable.ic_dialog_info
        }
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pendingIntent = PendingIntent.getActivity(this, id, launchIntent, piFlags)
        val notification = NotificationCompat.Builder(this, channelId)
            .setSmallIcon(smallIcon)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(priority)
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .build()
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(id, notification)
    }
}
