package com.example.billing_pos_app

import android.Manifest
import android.app.PendingIntent
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothSocket
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbManager
import android.os.Build
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.OutputStream
import java.util.UUID
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.litepos.printer"
    private val PRINTER_UUID: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "scanBluetooth" -> {
                    Thread {
                        try {
                            val devices = scanBluetoothDevices()
                            runOnUiThread { result.success(devices) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("BT_SCAN_ERROR", e.message, null) }
                        }
                    }.start()
                }
                "printBluetooth" -> {
                    val address = call.argument<String>("address")
                    val bytes = call.argument<ByteArray>("bytes")
                    if (address.isNullOrEmpty() || bytes == null) {
                        result.error("INVALID_ARGS", "Address and bytes are required", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val success = printBluetoothBytes(address, bytes)
                            runOnUiThread { result.success(success) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("BT_PRINT_ERROR", e.message, null) }
                        }
                    }.start()
                }
                "scanUsb" -> {
                    try {
                        val devices = scanUsbDevices()
                        result.success(devices)
                    } catch (e: Exception) {
                        result.error("USB_SCAN_ERROR", e.message, null)
                    }
                }
                "printUsb" -> {
                    val deviceId = call.argument<String>("deviceId")
                    val bytes = call.argument<ByteArray>("bytes")
                    if (bytes == null) {
                        result.error("INVALID_ARGS", "Bytes are required", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val success = printUsbBytes(deviceId, bytes)
                            runOnUiThread { result.success(success) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("USB_PRINT_ERROR", e.message, null) }
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun scanBluetoothDevices(): List<Map<String, String>> {
        val list = mutableListOf<Map<String, String>>()
        val adapter = BluetoothAdapter.getDefaultAdapter() ?: return list

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED) {
                runOnUiThread {
                    requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN), 101)
                }
                return list
            }
        }

        val bondedDevices = adapter.bondedDevices ?: return list
        for (device in bondedDevices) {
            val name = try { device.name ?: "Unknown Bluetooth" } catch (_: Exception) { "Unknown Bluetooth" }
            val address = device.address ?: ""
            list.add(mapOf("name" to name, "address" to address))
        }
        return list
    }

    private fun createConnectedSocket(device: BluetoothDevice): BluetoothSocket {
        var lastEx: Exception? = null

        // Determine target UUID (DantSu approach: check device.uuids or default SPP)
        val targetUuid = try {
            val uuids = device.uuids
            if (uuids != null && uuids.isNotEmpty()) {
                uuids.firstOrNull { it.uuid == PRINTER_UUID }?.uuid ?: uuids[0].uuid
            } else {
                PRINTER_UUID
            }
        } catch (_: Exception) {
            PRINTER_UUID
        }

        // Strategy 1: Standard Secure RFCOMM (used in DantSu & BluetoothPrinter.java)
        var s1: BluetoothSocket? = null
        try {
            s1 = device.createRfcommSocketToServiceRecord(targetUuid)
            s1.connect()
            return s1
        } catch (e: Exception) {
            lastEx = e
            try { s1?.close() } catch (_: Exception) {}
            Thread.sleep(150)
        }

        // Strategy 2: Insecure RFCOMM (most compatible with Chinese thermal printers)
        var s2: BluetoothSocket? = null
        try {
            s2 = device.createInsecureRfcommSocketToServiceRecord(targetUuid)
            s2.connect()
            return s2
        } catch (e: Exception) {
            lastEx = e
            try { s2?.close() } catch (_: Exception) {}
            Thread.sleep(150)
        }

        // Strategy 3: Reflection Insecure RFCOMM channel 1
        var s3: BluetoothSocket? = null
        try {
            val m = device.javaClass.getMethod("createInsecureRfcommSocket", Int::class.javaPrimitiveType)
            s3 = m.invoke(device, 1) as BluetoothSocket
            s3.connect()
            return s3
        } catch (e: Exception) {
            lastEx = e
            try { s3?.close() } catch (_: Exception) {}
            Thread.sleep(150)
        }

        // Strategy 4: Reflection Secure RFCOMM channel 1
        var s4: BluetoothSocket? = null
        try {
            val m = device.javaClass.getMethod("createRfcommSocket", Int::class.javaPrimitiveType)
            s4 = m.invoke(device, 1) as BluetoothSocket
            s4.connect()
            return s4
        } catch (e: Exception) {
            lastEx = e
            try { s4?.close() } catch (_: Exception) {}
        }

        throw lastEx ?: Exception("Unable to connect to Bluetooth printer.")
    }

    private fun printBluetoothBytes(address: String, data: ByteArray): Boolean {
        val adapter = BluetoothAdapter.getDefaultAdapter() ?: throw Exception("Bluetooth not supported on this device")
        if (!adapter.isEnabled) {
            throw Exception("Bluetooth is turned OFF. Please enable Bluetooth on your phone.")
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED) {
                runOnUiThread {
                    requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN), 101)
                }
                throw Exception("BLUETOOTH_CONNECT permission required. Please allow Bluetooth permission.")
            }
        }

        var cleanAddress = address.trim().uppercase()
        // Auto-fix typo from 66:32:35:57:B0:0D to 66:32:35:57:B0:8D
        if (cleanAddress == "66:32:35:57:B0:0D") {
            cleanAddress = "66:32:35:57:B0:8D"
        }

        val bonded = adapter.bondedDevices ?: emptySet()
        var targetDevice: BluetoothDevice? = null

        // 1. Search paired devices by exact MAC address
        targetDevice = bonded.firstOrNull { it.address.equals(cleanAddress, ignoreCase = true) }

        // 2. If not matched, search paired devices by name keywords
        if (targetDevice == null) {
            val keywords = listOf("LS", "PMN", "POS", "PRINT", "THERMAL", "RECEIPT", "MTP", "MPT", "RP", "BT")
            targetDevice = bonded.firstOrNull { d ->
                val dName = d.name ?: ""
                keywords.any { k -> dName.contains(k, ignoreCase = true) }
            }
        }

        // 3. If still null and there is only 1 bonded device, use it!
        if (targetDevice == null && bonded.size == 1) {
            targetDevice = bonded.first()
        }

        // 4. Fallback to getRemoteDevice if MAC is valid
        if (targetDevice == null && cleanAddress.isNotEmpty() && BluetoothAdapter.checkBluetoothAddress(cleanAddress)) {
            targetDevice = adapter.getRemoteDevice(cleanAddress)
        }

        if (targetDevice == null) {
            throw Exception("Printer 'LS' not found in paired devices. Please open phone Settings -> Bluetooth, pair 'LS' (PIN: 0000), then retry.")
        }

        if (targetDevice.bondState != BluetoothDevice.BOND_BONDED) {
            try { targetDevice.createBond() } catch (_: Exception) {}
            throw Exception("Printer '${targetDevice.name ?: "LS"}' is not paired. Please pair it in phone Settings -> Bluetooth (PIN: 0000).")
        }

        try {
            adapter.cancelDiscovery()
            Thread.sleep(200)
        } catch (_: Exception) {}

        var lastError: Exception? = null
        val maxRetries = 3

        for (attempt in 1..maxRetries) {
            var socket: BluetoothSocket? = null
            try {
                socket = createConnectedSocket(targetDevice)

                val out: OutputStream = socket.outputStream
                val chunkSize = 512
                var offset = 0
                while (offset < data.size) {
                    val size = Math.min(chunkSize, data.size - offset)
                    out.write(data, offset, size)
                    out.flush()
                    offset += size
                    Thread.sleep(15)
                }
                out.flush()
                Thread.sleep(400)
                try { socket.close() } catch (_: Exception) {}
                return true
            } catch (e: Exception) {
                lastError = e
                try { socket?.close() } catch (_: Exception) {}
                if (attempt < maxRetries) {
                    Thread.sleep(1000)
                }
            }
        }
        throw Exception("Could not connect to ${targetDevice.name} (${targetDevice.address}): ${lastError?.message}. Please turn printer power switch OFF & ON, and verify pairing in phone Settings.")
    }

    private fun scanUsbDevices(): List<Map<String, String>> {
        val list = mutableListOf<Map<String, String>>()
        val usbManager = getSystemService(Context.USB_SERVICE) as? UsbManager ?: return list
        val sortedDevices = usbManager.deviceList.values.sortedByDescending { dev ->
            (0 until dev.interfaceCount).any { dev.getInterface(it).interfaceClass == UsbConstants.USB_CLASS_PRINTER }
        }
        for (device in sortedDevices) {
            val name = try { device.productName ?: "USB Thermal Printer" } catch (_: Exception) { "USB Thermal Printer" }
            val isPrinterClass = (0 until device.interfaceCount).any {
                device.getInterface(it).interfaceClass == UsbConstants.USB_CLASS_PRINTER
            }
            val label = if (isPrinterClass) "$name (Printer)" else name
            list.add(mapOf(
                "name" to "$label (VID:${device.vendorId} PID:${device.productId})",
                "address" to device.deviceId.toString()
            ))
        }
        return list
    }

    private fun ensureUsbPermission(usbManager: UsbManager, device: UsbDevice): Boolean {
        if (usbManager.hasPermission(device)) return true
        val action = "com.example.billing_pos_app.USB_PERMISSION"
        val latch = CountDownLatch(1)
        var granted = false
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action == action) {
                    granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
                    latch.countDown()
                }
            }
        }
        val filter = IntentFilter(action)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(receiver, filter)
        }
        try {
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
            val pendingIntent = PendingIntent.getBroadcast(this, 0, Intent(action), flags)
            usbManager.requestPermission(device, pendingIntent)
            latch.await(15, TimeUnit.SECONDS)
        } finally {
            try { unregisterReceiver(receiver) } catch (_: Exception) {}
        }
        return granted || usbManager.hasPermission(device)
    }

    private fun printUsbBytes(deviceIdStr: String?, data: ByteArray): Boolean {
        val usbManager = getSystemService(Context.USB_SERVICE) as? UsbManager ?: throw Exception("USB not available")
        val deviceList = usbManager.deviceList
        if (deviceList.isEmpty()) throw Exception("No USB devices connected")

        val targetDevice: UsbDevice = if (!deviceIdStr.isNullOrEmpty()) {
            deviceList.values.firstOrNull { it.deviceId.toString() == deviceIdStr }
                ?: deviceList.values.firstOrNull { dev ->
                    (0 until dev.interfaceCount).any { dev.getInterface(it).interfaceClass == UsbConstants.USB_CLASS_PRINTER }
                }
                ?: deviceList.values.first()
        } else {
            deviceList.values.firstOrNull { dev ->
                (0 until dev.interfaceCount).any { dev.getInterface(it).interfaceClass == UsbConstants.USB_CLASS_PRINTER }
            } ?: deviceList.values.first()
        }

        if (!ensureUsbPermission(usbManager, targetDevice)) {
            throw Exception("USB permission denied. Please allow USB access in the Android popup and retry.")
        }

        val connection = usbManager.openDevice(targetDevice) ?: throw Exception("Could not open USB device. Ensure USB permission is granted.")
        try {
            for (i in 0 until targetDevice.interfaceCount) {
                val usbInterface = targetDevice.getInterface(i)
                connection.claimInterface(usbInterface, true)
                for (j in 0 until usbInterface.endpointCount) {
                    val endpoint = usbInterface.getEndpoint(j)
                    if (endpoint.direction == UsbConstants.USB_DIR_OUT &&
                        endpoint.type == UsbConstants.USB_ENDPOINT_XFER_BULK) {
                        val chunkSize = 1024
                        var offset = 0
                        while (offset < data.size) {
                            val size = Math.min(chunkSize, data.size - offset)
                            val chunk = ByteArray(size)
                            System.arraycopy(data, offset, chunk, 0, size)
                            val transferred = connection.bulkTransfer(endpoint, chunk, size, 5000)
                            if (transferred < 0) {
                                throw Exception("USB bulk transfer failed with status: $transferred")
                            }
                            offset += size
                        }
                        return true
                    }
                }
            }
            throw Exception("No bulk output endpoint found on USB device")
        } finally {
            connection.close()
        }
    }
}
