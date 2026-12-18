package com.telaviva.app

import android.content.ContentValues
import android.content.Intent
import android.database.Cursor
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.media.tv.TvContract
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val installerChannel = "com.telaviva.tv/installer"
    private val watchNextChannel = "com.telaviva.tv/watch_next"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, installerChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstallPackages" -> {
                        result.success(
                            Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                                packageManager.canRequestPackageInstalls()
                        )
                    }
                    "openInstallPermissionSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName")
                            )
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                        } else {
                            result.success(true)
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) result.success(true)
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "Caminho do APK não informado.", null)
                        } else {
                            val apk = File(path)
                            if (!apk.isFile || !apk.canRead()) {
                                result.error("APK_NOT_FOUND", "Arquivo APK não encontrado ou sem permissão de leitura.", null)
                            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                                !packageManager.canRequestPackageInstalls()
                            ) {
                                result.error("INSTALL_PERMISSION_REQUIRED", "Autorize o TelaViva a instalar aplicativos nas configurações do Android TV.", null)
                            } else {
                                try {
                                    val uri = FileProvider.getUriForFile(
                                        this,
                                        "$packageName.fileprovider",
                                        apk
                                    )
                                    val intent = Intent(Intent.ACTION_VIEW).apply {
                                        setDataAndType(uri, "application/vnd.android.package-archive")
                                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                    }
                                    startActivity(intent)
                                    result.success(true)
                                } catch (error: Exception) {
                                    result.error("INSTALLER_UNAVAILABLE", error.message, null)
                                }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, watchNextChannel)
            .setMethodCallHandler { call, result ->
                if (call.method != "upsert") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageName != "com.telaviva.tv") {
                    result.success(false)
                    return@setMethodCallHandler
                }
                try {
                    val contentId = call.argument<String>("contentId").orEmpty()
                    val title = call.argument<String>("title").orEmpty()
                    val poster = call.argument<String>("posterUri").orEmpty()
                    val intentUri = call.argument<String>("intentUri").orEmpty()
                    val position = call.argument<Int>("positionMillis") ?: 0
                    val duration = call.argument<Int>("durationMillis") ?: 0
                    val isEpisode = call.argument<Boolean>("isEpisode") ?: false
                    if (contentId.isBlank() || title.isBlank() || poster.isBlank() ||
                        intentUri.isBlank() || duration <= 0 || position < 30_000 ||
                        position >= duration - 30_000
                    ) {
                        result.success(false)
                        return@setMethodCallHandler
                    }

                    val values = ContentValues().apply {
                        put(TvContract.WatchNextPrograms.COLUMN_TITLE, title)
                        put(TvContract.WatchNextPrograms.COLUMN_DESCRIPTION, "Continue assistindo no TelaViva")
                        put(TvContract.WatchNextPrograms.COLUMN_POSTER_ART_URI, poster)
                        put(TvContract.WatchNextPrograms.COLUMN_INTENT_URI, intentUri)
                        put(TvContract.WatchNextPrograms.COLUMN_INTERNAL_PROVIDER_ID, contentId)
                        put(TvContract.WatchNextPrograms.COLUMN_WATCH_NEXT_TYPE, TvContract.WatchNextPrograms.WATCH_NEXT_TYPE_CONTINUE)
                        put(TvContract.WatchNextPrograms.COLUMN_LAST_ENGAGEMENT_TIME_UTC_MILLIS, System.currentTimeMillis())
                        put(TvContract.WatchNextPrograms.COLUMN_LAST_PLAYBACK_POSITION_MILLIS, position)
                        put(TvContract.WatchNextPrograms.COLUMN_DURATION_MILLIS, duration)
                        put(TvContract.WatchNextPrograms.COLUMN_BROWSABLE, 1)
                        put(TvContract.WatchNextPrograms.COLUMN_TYPE, if (isEpisode) TvContract.WatchNextPrograms.TYPE_TV_EPISODE else TvContract.WatchNextPrograms.TYPE_MOVIE)
                    }
                    var existing: Uri? = null
                    val projection = arrayOf(
                        TvContract.WatchNextPrograms._ID,
                        TvContract.WatchNextPrograms.COLUMN_INTERNAL_PROVIDER_ID
                    )
                    contentResolver.query(
                        TvContract.WatchNextPrograms.CONTENT_URI,
                        projection,
                        null,
                        null,
                        null
                    )?.use { cursor: Cursor ->
                        val idColumn = cursor.getColumnIndexOrThrow(TvContract.WatchNextPrograms._ID)
                        val keyColumn = cursor.getColumnIndexOrThrow(TvContract.WatchNextPrograms.COLUMN_INTERNAL_PROVIDER_ID)
                        while (cursor.moveToNext()) {
                            if (cursor.getString(keyColumn) == contentId) {
                                existing = TvContract.buildWatchNextProgramUri(cursor.getLong(idColumn))
                                break
                            }
                        }
                    }
                    if (existing == null) {
                        contentResolver.insert(TvContract.WatchNextPrograms.CONTENT_URI, values)
                    } else {
                        contentResolver.update(existing!!, values, null, null)
                    }
                    result.success(true)
                } catch (error: SecurityException) {
                    result.error("WATCH_NEXT_PERMISSION", "O sistema da TV não autorizou a publicação no Play Next.", null)
                } catch (error: Exception) {
                    result.error("WATCH_NEXT_FAILED", error.message, null)
                }
            }
    }
}
