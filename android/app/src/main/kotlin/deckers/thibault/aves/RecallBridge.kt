// SPDX-License-Identifier: GPL-3.0-only
package deckers.thibault.aves

import android.app.Activity
import android.graphics.Bitmap
import com.google.zxing.BarcodeFormat
import com.google.zxing.qrcode.QRCodeWriter
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.drinkless.tdlib.TdApi
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

class RecallBridge(private val activity: Activity) : MethodChannel.MethodCallHandler {
    val updater = RecallUpdater(activity)
    private val previews = Executors.newFixedThreadPool(2)
    private val revision = java.util.concurrent.atomic.AtomicLong()
    private val worker = Executors.newSingleThreadExecutor()
    private val app = activity.applicationContext
    private val prefs = app.getSharedPreferences("session", Activity.MODE_PRIVATE)
    private val catalog = RecallCatalog(app)
    private var lastLink = ""
    private var image: ByteArray? = null

    fun resume() {
        worker.execute {
            runCatching {
                Telegram.restoreStored(app)
                Telegram.activityResumed()
            }
        }
    }

    fun close() {
        updater.close()
        revision.incrementAndGet()
        previews.shutdownNow()
        worker.shutdownNow()
    }

    private fun status(): Map<String, Any?> {
        val auth = Telegram.auth
        val link = (auth as? TdApi.AuthorizationStateWaitOtherDeviceConfirmation)?.link.orEmpty()
        if (link != lastLink) {
            image = if (link.isEmpty()) null else {
                val n = 480
                val qr = QRCodeWriter().encode(link, BarcodeFormat.QR_CODE, n, n)
                val pixels = IntArray(n*n) { if (qr[it%n,it/n]) -16777216 else -1 }
                val bmp = Bitmap.createBitmap(pixels, n, n, Bitmap.Config.ARGB_8888)
                ByteArrayOutputStream().use {
                    bmp.compress(Bitmap.CompressFormat.PNG, 100, it)
                    bmp.recycle()
                    it.toByteArray()
                }
            }
            lastLink = link
        }
        val state = when(auth) {
            null, is TdApi.AuthorizationStateClosed -> if (Telegram.hasClient()) "wait" else if (BuildConfig.TELEGRAM_API_ID > 0) "offline" else "setup"
            is TdApi.AuthorizationStateWaitPhoneNumber -> "phone"
            is TdApi.AuthorizationStateWaitOtherDeviceConfirmation -> "qr"
            is TdApi.AuthorizationStateWaitCode -> "code"
            is TdApi.AuthorizationStateWaitPassword -> "password"
            is TdApi.AuthorizationStateWaitEmailAddress -> "email"
            is TdApi.AuthorizationStateWaitEmailCode -> "emailCode"
            is TdApi.AuthorizationStateReady -> if (Telegram.accountId != 0L) "ready" else "wait"
            is TdApi.AuthorizationStateWaitRegistration -> "unsupported"
            else -> "wait"
        }
        return mapOf("state" to state, "qr" to image, "error" to Telegram.authError,
            "account" to Telegram.accountId, "online" to Telegram.isConnected())
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "updates") {
            updater.menu()
            result.success(null)
            return
        }
        val executor = if (call.method == "thumbnail") previews else worker
        executor.execute {
            val value = runCatching { execute(call) }
            activity.runOnUiThread {
                value.fold({ result.success(it) }, {
                    result.error("recall", when(it) {
                        is TdException -> "Telegram ${it.code}"
                        is TdRequestTimeout -> "Timeout"
                        is LinkageError -> "TDLib unavailable"
                        else -> "Request failed"
                    }, null)
                })
            }
        }
    }

    private fun execute(call: MethodCall): Any? {
        val text = call.argument<String>("text").orEmpty()
        val account = Telegram.accountId
        val key = "sources-$account"
        when (call.method) {
            "open" -> {
                Telegram.restoreStored(app)
                if (!Telegram.hasClient() && BuildConfig.TELEGRAM_API_ID > 0) {
                    Telegram.start(app, BuildConfig.TELEGRAM_API_ID, BuildConfig.TELEGRAM_API_HASH)
                }
            }
            "status" -> return status()
            "setup" -> Telegram.start(app, text.toInt(), call.argument<String>("hash")!!)
            "phone" -> Telegram.authorize(TdApi.SetAuthenticationPhoneNumber(text,null))
            "qr" -> Telegram.authorize(TdApi.RequestQrCodeAuthentication(longArrayOf()))
            "code" -> Telegram.authorize(TdApi.CheckAuthenticationCode(text))
            "password" -> Telegram.authorize(TdApi.CheckAuthenticationPassword(text))
            "email" -> Telegram.authorize(TdApi.SetAuthenticationEmailAddress(text))
            "emailCode" -> Telegram.authorize(TdApi.CheckAuthenticationEmailCode(TdApi.EmailAddressAuthenticationCode(text)))
            "logout" -> Telegram.authorize(if (Telegram.isReady()) TdApi.LogOut() else TdApi.Close())
            else -> {
                check(account != 0L && Telegram.isReady() && call.argument<Number>("account")?.toLong() == account)
                val generation = revision.get()
                val limitKey = "thumb-limit-$account"
                val limit = prefs.getInt(limitKey,128)
                val sources = prefs.getStringSet(key, emptySet())!!.toSet()
                fun selectedScope(): String {
                    val scope = call.argument<String>("scope")!!
                    require(scope in sources)
                    return scope
                }
                val data = when(call.method) {
                    "inventory" -> catalog.summary(account,sources)
                    "scanPage" -> catalog.page(account,selectedScope(),call.argument<Boolean>("restart")==true,call.argument<Boolean>("incremental")==true)
                    "records" -> catalog.list(account,selectedScope(),call.argument<Int>("offset") ?: 0)
                    "grid" -> catalog.list(account,selectedScope(),call.argument<Int>("offset") ?: 0,true)
                    "thumbnail" -> {
                        val scope = selectedScope()
                        val bytes = catalog.thumbnail(account,scope,call.argument<Number>("msg")!!.toLong(),limit) {
                            generation == revision.get() && Telegram.accountId == account && Telegram.isReady()
                        }
                        check(generation == revision.get())
                        bytes
                    }
                    "storage" -> mapOf("rows" to catalog.storage(account,sources),"limit" to limit)
                    "limit" -> {
                        val mb = call.argument<Int>("mb")!!
                        require(mb in setOf(32,128,256,512))
                        revision.incrementAndGet()
                        catalog.trim(account,mb)
                        prefs.edit().putInt(limitKey,mb).commit()
                    }
                    "clearCache", "clearIndex" -> {
                        revision.incrementAndGet()
                        if (call.method == "clearIndex") catalog.clear(account,sources,null,"index")
                        else catalog.clear(account,sources,call.argument<String>("scope")!!,call.argument<String>("kind")!!)
                        true
                    }
                    "selected" -> prefs.getStringSet(key, emptySet())!!.toList()
                    "save" -> {
                        val selection = call.argument<List<String>>("items")!!.toSet()
                        check(prefs.edit().putStringSet(key, selection).commit())
                        revision.incrementAndGet()
                        true
                    }
                    "topics" -> Telegram.topics(call.argument<Number>("chat")!!.toLong())
                    "chats" -> {
                        val chats = if (text.isBlank()) Telegram.chats(150, call.argument<Boolean>("archive")==true)
                            else Telegram.findChats(text)
                        chats.filter { it.type is TdApi.ChatTypeSupergroup || it.type is TdApi.ChatTypeBasicGroup }
                            .map { mapOf("id" to it.id, "title" to it.title, "group" to
                                ((it.type as? TdApi.ChatTypeSupergroup)?.isChannel == false)) }
                    }
                    else -> error("Unknown operation")
                }
                check(account == Telegram.accountId && Telegram.isReady())
                return data
            }
        }
        return status()
    }
}
