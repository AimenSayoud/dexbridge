package com.aymen.dexbridge.android.share

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.widget.Toast
import com.aymen.dexbridge.android.GalaxDeckCompanionApp
import com.aymen.dexbridge.shared.protocol.BridgeMessage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class ShareReceiverActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        val action = intent?.action
        val type = intent?.type

        if (action == Intent.ACTION_SEND && type == "text/plain") {
            val sharedText = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim().orEmpty()
            val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)
            if (sharedText.isNotEmpty()) {
                val isUrl = sharedText.startsWith("http://") || sharedText.startsWith("https://")
                val payload = BridgeMessage.SharePayload(
                    kind = if (isUrl) BridgeMessage.SharePayload.Kind.URL else BridgeMessage.SharePayload.Kind.TEXT,
                    content = sharedText,
                    title = subject
                )
                val sent = (application as GalaxDeckCompanionApp).bridgeClient.send(payload)
                Toast.makeText(
                    this,
                    if (sent) "Sent to Mac" else "Pair with Mac first",
                    Toast.LENGTH_SHORT
                ).show()
            }
            finish()
            return
        }

        val uris: List<Uri> = when (action) {
            Intent.ACTION_SEND -> listOfNotNull(extractUri(intent, Intent.EXTRA_STREAM))
            Intent.ACTION_SEND_MULTIPLE -> extractUriList(intent, Intent.EXTRA_STREAM)
            else -> emptyList()
        }

        if (uris.isEmpty()) {
            finish()
            return
        }

        val prefs = getSharedPreferences("galaxdeck_pairing", Context.MODE_PRIVATE)
        val host = prefs.getString("host", null)
        val token = prefs.getString("token", null)
        if (host.isNullOrBlank() || token.isNullOrBlank()) {
            Toast.makeText(this, "Scan Mac QR in GalaxDeck first", Toast.LENGTH_SHORT).show()
            finish()
            return
        }

        Toast.makeText(this, "Sending ${uris.size} file(s) to Mac...", Toast.LENGTH_SHORT).show()
        val app = application as GalaxDeckCompanionApp
        app.appScope.launch(Dispatchers.IO) {
            var successCount = 0
            for (uri in uris) {
                if (BinaryTransferClient.sendFile(applicationContext, uri, host, token) != null) {
                    successCount++
                }
            }
            withContext(Dispatchers.Main) {
                Toast.makeText(
                    applicationContext,
                    if (successCount > 0) "Sent $successCount file(s) to Mac Downloads" else "Transfer failed",
                    Toast.LENGTH_SHORT
                ).show()
            }
        }
        finish()
    }

    @Suppress("DEPRECATION")
    private fun extractUri(intent: Intent, key: String): Uri? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(key, Uri::class.java)
        } else {
            intent.getParcelableExtra(key)
        }

    @Suppress("DEPRECATION")
    private fun extractUriList(intent: Intent, key: String): List<Uri> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableArrayListExtra(key, Uri::class.java).orEmpty()
        } else {
            intent.getParcelableArrayListExtra<Uri>(key).orEmpty()
        }
}
