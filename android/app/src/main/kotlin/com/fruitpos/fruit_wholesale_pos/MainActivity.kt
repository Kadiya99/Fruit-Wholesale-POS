package com.fruitpos.fruit_wholesale_pos

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import java.security.MessageDigest
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.fruitpos/bluetooth_printer"
        private const val DEVICE_CHANNEL = "com.fruitpos/device_info"
        private const val REQ_BT_CONNECT = 4102
        private val SPP_UUID: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    }

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingPermissionAction: (() -> Unit)? = null
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
                    else -> result.notImplemented()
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
}
