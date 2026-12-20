package com.hotpotato.game

import android.nfc.cardemulation.HostApduService
import android.os.Bundle

/**
 * Host Card Emulation (HCE) service for phone-to-phone NFC tap passing.
 *
 * Security invariant: responds ONLY with the opaque 8-byte match tag
 * (4-byte roomTag + 4-byte playerTag). Bomb ownership is NEVER included.
 */
class HotPotatoHceService : HostApduService() {
    companion object {
        // Custom proprietary AID: F0 + ASCII "HOTPOTA"
        val AID_BYTES = byteArrayOf(
            0xF0.toByte(), 0x48, 0x4F, 0x54, 0x50, 0x4F, 0x54, 0x41,
        )
        private val SW_OK = byteArrayOf(0x90.toByte(), 0x00)
        private val SW_NOT_FOUND = byteArrayOf(0x6A, 0x82.toByte())

        @Volatile
        var activePayload: ByteArray? = null
    }

    override fun processCommandApdu(commandApdu: ByteArray?, extras: Bundle?): ByteArray {
        if (commandApdu == null || commandApdu.size < 4) return SW_NOT_FOUND

        // Check SELECT AID header: 00 A4 04 00
        if (commandApdu[0] == 0x00.toByte() &&
            commandApdu[1] == 0xA4.toByte() &&
            commandApdu[2] == 0x04.toByte() &&
            commandApdu[3] == 0x00.toByte()
        ) {
            val payload = activePayload ?: return SW_NOT_FOUND
            if (payload.size != 8) return SW_NOT_FOUND
            return payload + SW_OK
        }

        return SW_NOT_FOUND
    }

    override fun onDeactivated(reason: Int) {
        // Stateless responder — nothing to reset.
    }
}
