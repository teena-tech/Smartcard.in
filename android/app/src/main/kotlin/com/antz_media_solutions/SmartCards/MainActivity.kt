package com.antz_media_solutions.SmartCards

import android.content.ContentUris
import android.content.ContentValues
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.ContactsContract
import android.provider.ContactsContract.CommonDataKinds.Photo
import android.provider.ContactsContract.Data
import android.provider.ContactsContract.RawContacts
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.MessageDigest
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val NATIVE_CONTACTS_CHANNEL = "com.smartcard/native_contacts_helper"
        private const val APP_SIGNATURE_CHANNEL = "com.smartcard/app_signature"
        private val THIRD_PARTY_SYNC_ACCOUNTS = setOf(
            "com.whatsapp",
            "org.telegram.messenger",
            "org.telegram.messenger.web",
            "com.facebook.orca",
            "com.viber.voip",
            "com.truecaller",
            "com.skype.raider",
        )
    }

    private val contactPhotoExecutor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NATIVE_CONTACTS_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "writeContactPhoto") {
                    val contactId = call.argument<String>("contactId")
                    val photoBytes = call.argument<ByteArray>("photoBytes")
                    val thumbBytes = call.argument<ByteArray>("thumbnailBytes")
                    if (contactId.isNullOrBlank() || photoBytes == null || photoBytes.isEmpty()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    contactPhotoExecutor.execute {
                        val updated = writePhotoToWritableRawContacts(
                            contactId = contactId,
                            photoBytes = photoBytes,
                            thumbBytes = if (thumbBytes != null && thumbBytes.isNotEmpty()) thumbBytes else photoBytes,
                        )
                        runOnUiThread { result.success(updated) }
                    }
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APP_SIGNATURE_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "getSigningCertSha1") {
                    result.success(readSigningCertSha1())
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun readSigningCertSha1(): String? {
        return try {
            val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val info = packageManager.getPackageInfo(
                    packageName,
                    PackageManager.GET_SIGNING_CERTIFICATES,
                )
                val signingInfo = info.signingInfo ?: return null
                if (signingInfo.hasMultipleSigners()) {
                    signingInfo.apkContentsSigners
                } else {
                    signingInfo.signingCertificateHistory
                }
            } else {
                @Suppress("DEPRECATION")
                val info = packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)
                @Suppress("DEPRECATION")
                info.signatures
            }
            val firstCert = signatures?.firstOrNull() ?: return null
            val digest = MessageDigest.getInstance("SHA-1").digest(firstCert.toByteArray())
            digest.joinToString("") { "%02X".format(it) }
        } catch (_: Exception) {
            null
        }
    }

    override fun onDestroy() {
        contactPhotoExecutor.shutdownNow()
        super.onDestroy()
    }

    private fun writePhotoToWritableRawContacts(
        contactId: String,
        photoBytes: ByteArray,
        thumbBytes: ByteArray,
    ): Boolean {
        val resolver = applicationContext.contentResolver
        val googleRawIds = mutableListOf<Long>()
        val otherWritableRawIds = mutableListOf<Long>()

        val projection = mutableListOf(
            RawContacts._ID,
            RawContacts.ACCOUNT_TYPE,
        ).apply {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                add(RawContacts.RAW_CONTACT_IS_READ_ONLY)
            }
        }.toTypedArray()

        try {
            resolver.query(
                RawContacts.CONTENT_URI,
                projection,
                "${RawContacts.CONTACT_ID} = ? AND ${RawContacts.DELETED} = 0",
                arrayOf(contactId),
                null,
            )?.use { cursor ->
                val idIdx = cursor.getColumnIndex(RawContacts._ID)
                val typeIdx = cursor.getColumnIndex(RawContacts.ACCOUNT_TYPE)
                val readOnlyIdx = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    cursor.getColumnIndex(RawContacts.RAW_CONTACT_IS_READ_ONLY)
                } else {
                    -1
                }
                while (cursor.moveToNext()) {
                    if (idIdx < 0) continue
                    val rawId = cursor.getLong(idIdx)
                    val accountType = if (typeIdx >= 0) cursor.getString(typeIdx) else null
                    val isReadOnly = readOnlyIdx >= 0 && cursor.getInt(readOnlyIdx) == 1
                    if (isReadOnly) continue
                    if (accountType != null && accountType in THIRD_PARTY_SYNC_ACCOUNTS) continue

                    if (accountType == "com.google") {
                        googleRawIds.add(rawId)
                    } else {
                        otherWritableRawIds.add(rawId)
                    }
                }
            }
        } catch (_: Throwable) {
            return false
        }

        val targetRawIds = if (googleRawIds.isNotEmpty()) googleRawIds else otherWritableRawIds
        if (targetRawIds.isEmpty()) return false

        var wroteAny = false
        for (rawId in targetRawIds) {
            try {
                // 1. Write full-size JPEG to RawContacts.DisplayPhoto
                val displayPhotoUri = Uri.withAppendedPath(
                    ContentUris.withAppendedId(RawContacts.CONTENT_URI, rawId),
                    RawContacts.DisplayPhoto.CONTENT_DIRECTORY,
                )
                resolver.openAssetFileDescriptor(displayPhotoUri, "rw")?.use { afd ->
                    afd.createOutputStream().use { out ->
                        out.write(photoBytes)
                        out.flush()
                    }
                }
                wroteAny = true
            } catch (_: Throwable) {
                // Fall back cleanly to Data PHOTO row below
            }

            try {
                // 2. Also ensure Data.Photo row carries thumbnail + IS_SUPER_PRIMARY
                val values = ContentValues().apply {
                    put(Photo.PHOTO, thumbBytes)
                    put(Data.IS_PRIMARY, 1)
                    put(Data.IS_SUPER_PRIMARY, 1)
                }
                var existingDataId: Long? = null
                resolver.query(
                    Data.CONTENT_URI,
                    arrayOf(Data._ID),
                    "${Data.RAW_CONTACT_ID} = ? AND ${Data.MIMETYPE} = ?",
                    arrayOf(rawId.toString(), Photo.CONTENT_ITEM_TYPE),
                    null,
                )?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        existingDataId = cursor.getLong(0)
                    }
                }

                if (existingDataId != null) {
                    resolver.update(
                        ContentUris.withAppendedId(Data.CONTENT_URI, existingDataId!!),
                        values,
                        null,
                        null,
                    )
                } else {
                    values.put(Data.RAW_CONTACT_ID, rawId)
                    values.put(Data.MIMETYPE, Photo.CONTENT_ITEM_TYPE)
                    resolver.insert(Data.CONTENT_URI, values)
                }

                // 3. Mark raw contact dirty so Google Contacts Sync Adapter uploads the photo
                val dirtyValues = ContentValues().apply {
                    put(RawContacts.DIRTY, 1)
                }
                resolver.update(
                    ContentUris.withAppendedId(RawContacts.CONTENT_URI, rawId),
                    dirtyValues,
                    null,
                    null,
                )
                wroteAny = true
            } catch (_: Throwable) {
                // Ignore per-raw-contact failure and continue
            }
        }
        return wroteAny
    }
}
