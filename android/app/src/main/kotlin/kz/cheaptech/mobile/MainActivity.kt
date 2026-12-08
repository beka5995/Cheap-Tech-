package kz.cheaptech.mobile

import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

class MainActivity : FlutterActivity() {
    private var connectionChannel: EventChannel? = null
    private var connectionHandler: ConnectionHandler? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val manager = getSystemService(CONNECTIVITY_SERVICE) as ConnectivityManager
        val handler = ConnectionHandler(manager)
        connectionHandler = handler
        connectionChannel = EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "kz.cheaptech.mobile/connection"
        ).also { it.setStreamHandler(handler) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        connectionHandler?.onCancel(null)
        connectionChannel?.setStreamHandler(null)
        connectionHandler = null
        connectionChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}

private class ConnectionHandler(
    private val manager: ConnectivityManager
) : EventChannel.StreamHandler {
    private val mainThread = Handler(Looper.getMainLooper())
    private var callback: ConnectivityManager.NetworkCallback? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        onCancel(null)
        var previous: Boolean? = null
        val listener = object : ConnectivityManager.NetworkCallback() {
            fun publish(lostNetwork: Network? = null) {
                mainThread.post {
                    if (callback === this) {
                        val active = manager.activeNetwork
                        val online = active != null && active != lostNetwork &&
                            manager.getNetworkCapabilities(active)?.hasCapability(
                                NetworkCapabilities.NET_CAPABILITY_VALIDATED
                            ) == true
                        if (online != previous) {
                            previous = online
                            events.success(online)
                        }
                    }
                }
            }

            override fun onLost(network: Network) = publish(lostNetwork = network)

            override fun onCapabilitiesChanged(
                network: Network,
                networkCapabilities: NetworkCapabilities
            ) = publish()
        }
        manager.registerDefaultNetworkCallback(listener)
        callback = listener
        listener.publish()
    }

    override fun onCancel(arguments: Any?) {
        val listener = callback ?: return
        callback = null
        manager.unregisterNetworkCallback(listener)
    }
}
