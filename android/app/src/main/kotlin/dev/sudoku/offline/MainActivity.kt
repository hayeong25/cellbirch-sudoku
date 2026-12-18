package dev.sudoku.offline

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : FlutterActivity() {
    private var storeChannel: MethodChannel? = null
    private var storeScope: CoroutineScope? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { it.remove() }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val store = AndroidGameStore(applicationContext)
        val profile = getSharedPreferences("sudoku_profile", MODE_PRIVATE)
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
        storeScope = scope
        storeChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "dev.sudoku.offline/game_store",
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                scope.launch {
                    try {
                        val response = when (call.method) {
                            "readAppVersion" -> packageManager.getPackageInfo(packageName, 0).versionName
                            "readSnapshot" -> {
                                if (call.arguments != null) {
                                    return@launch result.error("invalid_arguments", null, null)
                                }
                                store.readSnapshot()
                            }
                            "readProfile" -> profile.all.storedProfile()
                            "writeSnapshot", "resetSnapshot", "writeProfile" -> {
                                val value = call.arguments as? String
                                    ?: return@launch result.error("invalid_arguments", null, null)
                                when (call.method) {
                                    "writeSnapshot" -> store.writeSnapshot(value)
                                    "resetSnapshot" -> store.resetSnapshot(value)
                                    else -> {
                                        val saved = withContext(Dispatchers.IO) {
                                            profile.edit().putString("profile", value).commit()
                                        }
                                        if (!saved) throw IOException("Could not save game profile")
                                    }
                                }
                                null
                            }
                            else -> return@launch result.notImplemented()
                        }
                        result.success(response)
                    } catch (_: UnreadableSaveException) {
                        result.error("unreadable_save", null, null)
                    } catch (_: IOException) {
                        result.error("storage_io", null, null)
                    }
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        storeChannel?.setMethodCallHandler(null)
        storeChannel = null
        storeScope?.cancel()
        storeScope = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}

internal fun Map<String, *>.storedProfile(): String? =
    when (val value = this["profile"]) {
        null -> null
        is String -> value
        else -> throw UnreadableSaveException()
    }
