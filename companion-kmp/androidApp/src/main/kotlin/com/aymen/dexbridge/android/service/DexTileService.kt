package com.aymen.dexbridge.android.service

import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import com.aymen.dexbridge.android.GalaxDeckCompanionApp
import com.aymen.dexbridge.shared.domain.ConnectionState

class DexTileService : TileService() {

    override fun onStartListening() {
        super.onStartListening()
        updateTileState()
    }

    override fun onClick() {
        super.onClick()
        val app = application as GalaxDeckCompanionApp
        when (app.bridgeClient.connectionState.value) {
            is ConnectionState.Connected, is ConnectionState.Connecting -> {
                app.bridgeClient.disconnect()
                BridgeForegroundService.stop(this)
            }
            else -> {
                val prefs = getSharedPreferences("galaxdeck_pairing", MODE_PRIVATE)
                val token = prefs.getString("token", null)
                val remoteUrl = prefs.getString("remote_url", null)
                val discovered = app.bonjourDiscovery.discoveredHosts.value.firstOrNull()
                val host = discovered?.host ?: prefs.getString("host", null).orEmpty()
                val port = discovered?.port ?: prefs.getInt("port", 47892)
                if (host.isNotEmpty() || !remoteUrl.isNullOrBlank()) {
                    BridgeForegroundService.start(this, host, port, token, remoteUrl)
                }
            }
        }
        updateTileState()
    }

    private fun updateTileState() {
        val tile = qsTile ?: return
        val state = (application as GalaxDeckCompanionApp).bridgeClient.connectionState.value
        tile.state = when (state) {
            is ConnectionState.Connected, is ConnectionState.Connecting -> Tile.STATE_ACTIVE
            else -> Tile.STATE_INACTIVE
        }
        tile.updateTile()
    }
}
