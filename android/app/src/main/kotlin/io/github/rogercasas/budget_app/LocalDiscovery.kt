package io.github.rogercasas.budget_app

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel

// GOAL: two paired phones on the same Wi-Fi find each other without a QR
//       code (Roger, 26 Dec 2026).
// HOW:  Android's own network service discovery (NsdManager, mDNS): no
//       permission and no extra library. The waiting phone announces
//       "Budget-<tag>" with its port; the other looks for that exact name
//       and passes the address it resolves to Dart. The tag comes from
//       the pairing key (lib/sync/partner_finder.dart), so it says
//       nothing about you and only your partner looks for it. Only while
//       the exchange screen is open; [stop] ends both.
//       Whatever is found is only a place to try: Dart accepts only home
//       addresses, and the exchange itself proves who is on the other end
//       (the encrypted update file, T14/T15).
// RESULT: "found" calls to Dart with {host, port}.
class LocalDiscovery(context: Context, private val channel: MethodChannel) {
    private val nsd = context.getSystemService(NsdManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private var registration: NsdManager.RegistrationListener? = null
    private var discovery: NsdManager.DiscoveryListener? = null

    // Older Android resolves one service at a time.
    private val toResolve = ArrayDeque<NsdServiceInfo>()
    private var resolving = false

    fun advertise(name: String, port: Int) {
        stopAdvertising()
        val info = NsdServiceInfo().apply {
            serviceName = name
            serviceType = TYPE
            setPort(port)
        }
        val listener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(info: NsdServiceInfo) {}
            override fun onRegistrationFailed(info: NsdServiceInfo, error: Int) {}
            override fun onServiceUnregistered(info: NsdServiceInfo) {}
            override fun onUnregistrationFailed(info: NsdServiceInfo, error: Int) {}
        }
        registration = listener
        nsd?.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener)
    }

    fun discover(name: String) {
        stopDiscovering()
        val listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(type: String) {}
            override fun onDiscoveryStopped(type: String) {}
            override fun onStartDiscoveryFailed(type: String, error: Int) {}
            override fun onStopDiscoveryFailed(type: String, error: Int) {}
            override fun onServiceLost(info: NsdServiceInfo) {}
            override fun onServiceFound(info: NsdServiceInfo) {
                // Android adds " (2)" when two phones use one name.
                if (info.serviceName.startsWith(name)) {
                    main.post { queue(info) }
                }
            }
        }
        discovery = listener
        nsd?.discoverServices(TYPE, NsdManager.PROTOCOL_DNS_SD, listener)
    }

    private fun queue(info: NsdServiceInfo) {
        if (discovery == null) return
        toResolve.addLast(info)
        resolveNext()
    }

    @Suppress("DEPRECATION") // resolveService works on every version we support
    private fun resolveNext() {
        if (resolving || discovery == null) return
        val next = toResolve.removeFirstOrNull() ?: return
        resolving = true
        nsd?.resolveService(next, object : NsdManager.ResolveListener {
            override fun onResolveFailed(info: NsdServiceInfo, error: Int) {
                main.post { resolving = false; resolveNext() }
            }
            override fun onServiceResolved(info: NsdServiceInfo) {
                val host = info.host?.hostAddress
                main.post {
                    resolving = false
                    if (host != null && discovery != null) {
                        channel.invokeMethod("found", mapOf("host" to host, "port" to info.port))
                    }
                    resolveNext()
                }
            }
        })
    }

    private fun stopAdvertising() {
        registration?.let { try { nsd?.unregisterService(it) } catch (e: IllegalArgumentException) {} }
        registration = null
    }

    private fun stopDiscovering() {
        discovery?.let { try { nsd?.stopServiceDiscovery(it) } catch (e: IllegalArgumentException) {} }
        discovery = null
        toResolve.clear()
    }

    fun stop() {
        stopAdvertising()
        stopDiscovering()
    }

    companion object {
        const val TYPE = "_budgetmeet._tcp."
    }
}
