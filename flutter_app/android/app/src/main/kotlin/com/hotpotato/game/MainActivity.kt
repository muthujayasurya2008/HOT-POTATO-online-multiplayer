package com.hotpotato.game

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.BluetoothLeAdvertiser
import android.bluetooth.le.BluetoothLeScanner
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.SoundPool
import android.net.Uri
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.nfc.tech.IsoDep
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Zero-dependency Android bridge for HOT POTATO:
 * - Tap-to-pass via NFC HCE + ReaderMode (silent — NO_PLATFORM_SOUNDS so Invisible Bomb never leaks).
 * - Ultra-tight BLE fallback (TX_POWER_LOW + -45 dBm server threshold + 3 consecutive hits).
 * - Low-latency SoundPool cues strictly for PUBLIC game audio (last 5s beep & bomb blast).
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val METHOD_CHANNEL = "com.hotpotato.game/ble_proximity"
        private const val EVENT_CHANNEL = "com.hotpotato.game/ble_proximity_events"
        private const val MANUFACTURER_ID = 0xFFFF
        private const val REQ_BLE_PERMISSIONS = 4101
        private const val REQ_ENABLE_BT = 4102
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingEnableBtResult: MethodChannel.Result? = null

    private var advertiser: BluetoothLeAdvertiser? = null
    private var scanner: BluetoothLeScanner? = null
    private var nfcAdapter: NfcAdapter? = null
    private var activeRoomTagBytes: ByteArray? = null
    private var isAdvertising = false
    private var isScanning = false
    private var isNfcReaderActive = false
    private var btReceiverRegistered = false

    private var soundPool: SoundPool? = null
    private var beepSoundId = 0
    private var beepFinalSoundId = 0
    private var blastSoundId = 0
    private var transferSuccessSoundId = 0

    private val bluetoothStateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == BluetoothAdapter.ACTION_STATE_CHANGED) {
                val state = intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR)
                if (state == BluetoothAdapter.STATE_OFF || state == BluetoothAdapter.STATE_TURNING_OFF) {
                    stopBleInternal()
                    emitStatus(evaluateStatus())
                } else if (state == BluetoothAdapter.STATE_ON) {
                    emitStatus(evaluateStatus())
                }
            }
        }
    }

    private val advertiseCallback = object : AdvertiseCallback() {
        override fun onStartSuccess(settingsInEffect: AdvertiseSettings?) {
            isAdvertising = true
            if (isScanning) {
                emitStatus(evaluateStatus())
            }
        }

        override fun onStartFailure(errorCode: Int) {
            isAdvertising = false
            emitStatus(
                mapOf(
                    "status" to "error",
                    "message" to "Bluetooth advertising failed (code $errorCode). Try toggling Bluetooth off and on.",
                    "nfc" to nfcStateString(),
                ),
            )
        }
    }

    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult?) {
            handleScanResult(result)
        }

        override fun onBatchScanResults(results: MutableList<ScanResult>?) {
            results?.forEach { handleScanResult(it) }
        }

        override fun onScanFailed(errorCode: Int) {
            isScanning = false
            emitStatus(
                mapOf(
                    "status" to "error",
                    "message" to "Bluetooth scanning failed (code $errorCode). Check nearby-devices permission.",
                    "nfc" to nfcStateString(),
                ),
            )
        }
    }

    private val nfcReaderCallback = NfcAdapter.ReaderCallback { tag: Tag? ->
        if (tag == null) return@ReaderCallback
        val roomBytes = activeRoomTagBytes ?: return@ReaderCallback
        val isoDep = IsoDep.get(tag) ?: return@ReaderCallback
        try {
            isoDep.timeout = 1500
            isoDep.connect()
            val aid = HotPotatoHceService.AID_BYTES
            val selectCmd = ByteArray(5 + aid.size)
            selectCmd[0] = 0x00
            selectCmd[1] = 0xA4.toByte()
            selectCmd[2] = 0x04
            selectCmd[3] = 0x00
            selectCmd[4] = aid.size.toByte()
            System.arraycopy(aid, 0, selectCmd, 5, aid.size)

            val response = isoDep.transceive(selectCmd)
            // Expected: 8-byte payload + 90 00
            if (response != null &&
                response.size == 10 &&
                response[8] == 0x90.toByte() &&
                response[9] == 0x00.toByte()
            ) {
                var match = true
                for (i in 0 until 4) {
                    if (response[i] != roomBytes[i]) {
                        match = false
                        break
                    }
                }
                if (match) {
                    val peerTagHex = bytesToHex(response, 4, 4)
                    emitEvent(
                        mapOf(
                            "type" to "nfc",
                            "tag" to peerTagHex,
                        ),
                    )
                }
            }
        } catch (_: Exception) {
            // Normal when phones separate mid-tap.
        } finally {
            try {
                isoDep.close()
            } catch (_: Exception) {}
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        nfcAdapter = NfcAdapter.getDefaultAdapter(this)
        initSoundPool()

        if (!btReceiverRegistered) {
            registerReceiver(bluetoothStateReceiver, IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED))
            btReceiverRegistered = true
        }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler(::onMethodCall)
    }

    private fun initSoundPool() {
        if (soundPool != null) return
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_GAME)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val sp = SoundPool.Builder()
            .setMaxStreams(4)
            .setAudioAttributes(attrs)
            .build()
        beepSoundId = sp.load(this, R.raw.countdown_beep, 1)
        beepFinalSoundId = sp.load(this, R.raw.countdown_beep_final, 1)
        blastSoundId = sp.load(this, R.raw.bomb_blast, 1)
        transferSuccessSoundId = sp.load(this, R.raw.bomb_transfer_success, 1)
        soundPool = sp
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkStatus" -> result.success(evaluateStatus())
            "requestPermissions" -> requestBlePermissions(result)
            "requestEnableBluetooth" -> requestEnableBluetooth(result)
            "openNfcSettings" -> {
                try {
                    startActivity(Intent(Settings.ACTION_NFC_SETTINGS))
                } catch (_: Exception) {
                    try {
                        startActivity(Intent(Settings.ACTION_WIRELESS_SETTINGS))
                    } catch (_: Exception) {}
                }
                result.success(true)
            }
            "openAppSettings" -> {
                val intent = Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", packageName, null),
                )
                startActivity(intent)
                result.success(true)
            }
            "start" -> {
                val roomTag = call.argument<String>("roomTag") ?: ""
                val myTag = call.argument<String>("myTag") ?: ""
                result.success(startProximity(roomTag, myTag))
            }
            "stop" -> {
                stopAllProximity()
                result.success(evaluateStatus())
            }
            "playBeep" -> {
                val isFinal = call.argument<Boolean>("final") ?: false
                val id = if (isFinal) beepFinalSoundId else beepSoundId
                if (id != 0) {
                    soundPool?.play(id, 1f, 1f, 1, 0, 1f)
                }
                result.success(true)
            }
            "playBlast" -> {
                if (blastSoundId != 0) {
                    soundPool?.play(blastSoundId, 1f, 1f, 2, 0, 1f)
                }
                result.success(true)
            }
            "playTransferSuccess" -> {
                if (transferSuccessSoundId != 0) {
                    soundPool?.play(transferSuccessSoundId, 1f, 1f, 2, 0, 1f)
                }
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun nfcStateString(): String {
        val adapter = nfcAdapter ?: return "unsupported"
        return if (adapter.isEnabled) "enabled" else "disabled"
    }

    private fun requiredPermissions(): Array<String> {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(
                Manifest.permission.BLUETOOTH_SCAN,
                Manifest.permission.BLUETOOTH_ADVERTISE,
                Manifest.permission.BLUETOOTH_CONNECT,
            )
        } else {
            arrayOf(
                Manifest.permission.ACCESS_FINE_LOCATION,
            )
        }
    }

    private fun hasAllPermissions(): Boolean {
        return requiredPermissions().all {
            ContextCompat.checkSelfPermission(this, it) == PackageManager.PERMISSION_GRANTED
        }
    }

    private fun bluetoothAdapter(): BluetoothAdapter? {
        val manager = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        return manager?.adapter
    }

    private fun evaluateStatus(): Map<String, String> {
        val nfc = nfcStateString()
        val hasNfc = nfc == "enabled"

        if (!packageManager.hasSystemFeature(PackageManager.FEATURE_BLUETOOTH_LE)) {
            return if (hasNfc) {
                mapOf(
                    "status" to (if (isNfcReaderActive) "active" else "ready"),
                    "message" to "NFC tap-to-pass ready (tap phone backs together).",
                    "nfc" to nfc,
                )
            } else {
                mapOf(
                    "status" to "unsupported",
                    "message" to "This Android device does not support Bluetooth LE or NFC.",
                    "nfc" to nfc,
                )
            }
        }
        val adapter = bluetoothAdapter()
            ?: return mapOf(
                "status" to if (hasNfc) "ready" else "unsupported",
                "message" to if (hasNfc) "NFC tap-to-pass ready." else "Bluetooth hardware is unavailable.",
                "nfc" to nfc,
            )
        if (!hasAllPermissions()) {
            return mapOf(
                "status" to "permission_needed",
                "message" to "Allow Nearby Devices permission for ultra-close tap detection.",
                "nfc" to nfc,
            )
        }
        if (!adapter.isEnabled) {
            return mapOf(
                "status" to "bluetooth_off",
                "message" to if (hasNfc) "NFC ready — turn on Bluetooth for backup tap range." else "Enable Bluetooth to pass by tapping phones together.",
                "nfc" to nfc,
            )
        }
        if (!adapter.isMultipleAdvertisementSupported && adapter.bluetoothLeAdvertiser == null) {
            return mapOf(
                "status" to if (hasNfc) "ready" else "unsupported_advertise",
                "message" to if (hasNfc) "NFC tap-to-pass ready." else "This device cannot broadcast BLE tap beacons.",
                "nfc" to nfc,
            )
        }
        if ((isAdvertising && isScanning) || isNfcReaderActive) {
            val modeMsg = if (hasNfc) {
                "NFC tap + ultra-close Bluetooth active. Touch phones back-to-back to pass."
            } else {
                "Ultra-close Bluetooth tap radar active. Hold phones touching to pass."
            }
            return mapOf(
                "status" to "active",
                "message" to modeMsg,
                "nfc" to nfc,
            )
        }
        return mapOf(
            "status" to "ready",
            "message" to if (hasNfc) "NFC tap + Bluetooth ready." else "Bluetooth tap radar ready.",
            "nfc" to nfc,
        )
    }

    private fun requestBlePermissions(result: MethodChannel.Result) {
        if (hasAllPermissions()) {
            result.success(evaluateStatus())
            return
        }
        pendingPermissionResult?.success(evaluateStatus())
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(this, requiredPermissions(), REQ_BLE_PERMISSIONS)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_BLE_PERMISSIONS) {
            val cb = pendingPermissionResult
            pendingPermissionResult = null
            if (hasAllPermissions()) {
                val status = evaluateStatus()
                emitStatus(status)
                cb?.success(status)
            } else {
                val status = mapOf(
                    "status" to "permission_denied",
                    "message" to "Nearby Devices permission was denied. Grant it in App Settings to play.",
                    "nfc" to nfcStateString(),
                )
                emitStatus(status)
                cb?.success(status)
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun requestEnableBluetooth(result: MethodChannel.Result) {
        val adapter = bluetoothAdapter()
        if (adapter == null) {
            result.success(evaluateStatus())
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !hasAllPermissions()) {
            requestBlePermissions(result)
            return
        }
        if (adapter.isEnabled) {
            result.success(evaluateStatus())
            return
        }
        pendingEnableBtResult?.success(evaluateStatus())
        pendingEnableBtResult = result
        try {
            val intent = Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE)
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQ_ENABLE_BT)
        } catch (_: Exception) {
            pendingEnableBtResult = null
            result.success(evaluateStatus())
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_ENABLE_BT) {
            val cb = pendingEnableBtResult
            pendingEnableBtResult = null
            val status = evaluateStatus()
            emitStatus(status)
            cb?.success(status)
        }
    }

    @SuppressLint("MissingPermission")
    private fun startProximity(roomTagHex: String, myTagHex: String): Map<String, String> {
        val roomBytes = hexToBytes(roomTagHex)
        val myBytes = hexToBytes(myTagHex)
        if (roomBytes.size != 4 || myBytes.size != 4) {
            return mapOf(
                "status" to "error",
                "message" to "Invalid proximity beacon tags.",
                "nfc" to nfcStateString(),
            )
        }

        stopAllProximity()
        activeRoomTagBytes = roomBytes

        val payload = ByteArray(8)
        System.arraycopy(roomBytes, 0, payload, 0, 4)
        System.arraycopy(myBytes, 0, payload, 4, 4)

        // 1. Start silent NFC HCE + ReaderMode if available & enabled.
        val nfc = nfcAdapter
        if (nfc != null && nfc.isEnabled) {
            HotPotatoHceService.activePayload = payload
            try {
                val flags = NfcAdapter.FLAG_READER_NFC_A or
                    NfcAdapter.FLAG_READER_SKIP_NDEF_CHECK or
                    NfcAdapter.FLAG_READER_NO_PLATFORM_SOUNDS
                nfc.enableReaderMode(this, nfcReaderCallback, flags, null)
                isNfcReaderActive = true
            } catch (_: Exception) {
                isNfcReaderActive = false
            }
        }

        // 2. Start ultra-tight BLE fallback (TX_POWER_LOW so nearby phones don't false-trigger).
        val adapter = bluetoothAdapter()
        if (adapter != null && adapter.isEnabled && hasAllPermissions()) {
            val adv = adapter.bluetoothLeAdvertiser
            if (adv != null) {
                advertiser = adv
                val advSettings = AdvertiseSettings.Builder()
                    .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
                    .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_LOW)
                    .setConnectable(false)
                    .setTimeout(0)
                    .build()
                val advData = AdvertiseData.Builder()
                    .setIncludeDeviceName(false)
                    .setIncludeTxPowerLevel(false)
                    .addManufacturerData(MANUFACTURER_ID, payload)
                    .build()
                try {
                    adv.startAdvertising(advSettings, advData, advertiseCallback)
                    isAdvertising = true
                } catch (_: Exception) {
                    isAdvertising = false
                }
            }

            val sc = adapter.bluetoothLeScanner
            if (sc != null) {
                scanner = sc
                val mask = byteArrayOf(0xFF.toByte(), 0xFF.toByte(), 0xFF.toByte(), 0xFF.toByte())
                val filter = ScanFilter.Builder()
                    .setManufacturerData(MANUFACTURER_ID, roomBytes, mask)
                    .build()
                val scanSettings = ScanSettings.Builder()
                    .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
                    .setReportDelay(0)
                    .build()
                try {
                    sc.startScan(listOf(filter), scanSettings, scanCallback)
                    isScanning = true
                } catch (_: Exception) {
                    isScanning = false
                }
            }
        }

        val status = evaluateStatus()
        emitStatus(status)
        return status
    }

    @SuppressLint("MissingPermission")
    private fun stopBleInternal() {
        try {
            if (isAdvertising) advertiser?.stopAdvertising(advertiseCallback)
        } catch (_: Exception) {}
        try {
            if (isScanning) scanner?.stopScan(scanCallback)
        } catch (_: Exception) {}
        isAdvertising = false
        isScanning = false
    }

    private fun stopNfcInternal() {
        HotPotatoHceService.activePayload = null
        if (isNfcReaderActive) {
            try {
                nfcAdapter?.disableReaderMode(this)
            } catch (_: Exception) {}
            isNfcReaderActive = false
        }
    }

    private fun stopAllProximity() {
        stopBleInternal()
        stopNfcInternal()
        activeRoomTagBytes = null
    }

    private fun handleScanResult(result: ScanResult?) {
        val roomBytes = activeRoomTagBytes ?: return
        val record = result?.scanRecord ?: return
        val data = record.getManufacturerSpecificData(MANUFACTURER_ID) ?: return
        if (data.size != 8) return
        for (i in 0 until 4) {
            if (data[i] != roomBytes[i]) return
        }
        val tagHex = bytesToHex(data, 4, 4)
        emitEvent(
            mapOf(
                "type" to "scan",
                "tag" to tagHex,
                "rssi" to result.rssi,
            ),
        )
    }

    private fun emitStatus(statusMap: Map<String, String>) {
        val payload = HashMap<String, Any>(statusMap)
        payload["type"] = "status"
        emitEvent(payload)
    }

    private fun emitEvent(event: Map<String, Any>) {
        mainHandler.post {
            eventSink?.success(event)
        }
    }

    private fun hexToBytes(hex: String): ByteArray {
        val clean = hex.trim().lowercase()
        if (clean.length % 2 != 0) return ByteArray(0)
        return try {
            ByteArray(clean.length / 2) { i ->
                clean.substring(i * 2, i * 2 + 2).toInt(16).toByte()
            }
        } catch (_: Exception) {
            ByteArray(0)
        }
    }

    private fun bytesToHex(bytes: ByteArray, offset: Int, length: Int): String {
        val hexChars = CharArray(length * 2)
        val alphabet = "0123456789abcdef"
        for (i in 0 until length) {
            val v = bytes[offset + i].toInt() and 0xFF
            hexChars[i * 2] = alphabet[v ushr 4]
            hexChars[i * 2 + 1] = alphabet[v and 0x0F]
        }
        return String(hexChars)
    }

    override fun onDestroy() {
        stopAllProximity()
        soundPool?.release()
        soundPool = null
        if (btReceiverRegistered) {
            try {
                unregisterReceiver(bluetoothStateReceiver)
            } catch (_: Exception) {}
            btReceiverRegistered = false
        }
        super.onDestroy()
    }
}
