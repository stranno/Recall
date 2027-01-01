// SPDX-License-Identifier: GPL-3.0-only
// Adapted from stranno/Replay 55d93109b8889782f23892fd8f8cbc15751f9747.
package deckers.thibault.aves

import android.app.Activity
import android.app.AlertDialog
import android.app.ProgressDialog
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors

/** Public release updater adapted from Relay. Never uses Telegram credentials or GitHub tokens. */
class RecallUpdater(private val activity: Activity) {
    private val worker = Executors.newSingleThreadExecutor()
    private val prefs = activity.getSharedPreferences("updates", Activity.MODE_PRIVATE)
    private var busy = false
    private var pending: File? = null
    private var progress: ProgressDialog? = null
    private val repo = "stranno/Recall"
    private data class Update(val code:Int, val version:String, val commit:String, val url:String, val sha:String, val size:Long)
    private fun alive() = !activity.isFinishing && !activity.isDestroyed
    fun autoCheck() { if (prefs.getBoolean("automatic", false)) check(false) }
    private fun tr(en: String, es: String) =
        if (activity.resources.configuration.locales[0].language == "es") es else en
    fun menu() {
        val stable = prefs.getBoolean("stable", false)
        val automatic = prefs.getBoolean("automatic", false)
        val channel = if(stable) tr("stable","estable") else tr("preview","pruebas")
        val enabled = if(automatic) tr("on","sí") else tr("off","no")
        AlertDialog.Builder(activity).setTitle("Recall ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})")
            .setItems(arrayOf(tr("Check now", "Comprobar ahora"), tr("Change channel", "Cambiar canal")+" · "+channel,
                tr("Check on launch", "Comprobar al iniciar")+" · "+enabled)) { _, which ->
                when(which) {
                    0 -> check(true)
                    1 -> { prefs.edit().putBoolean("stable", !stable).apply(); menu() }
                    2 -> { prefs.edit().putBoolean("automatic", !automatic).apply(); menu() }
                }
            }.setNegativeButton(tr("Close","Cerrar"), null).show()
    }
    private fun message(title:String, text:String) { if(alive()) AlertDialog.Builder(activity).setTitle(title).setMessage(text).setPositiveButton("OK",null).show() }
    private fun connect(url:String):HttpURLConnection = (URL(url).openConnection() as HttpURLConnection).apply {
        connectTimeout=15000; readTimeout=20000; instanceFollowRedirects=true
        setRequestProperty("User-Agent", "Recall-Android/${BuildConfig.VERSION_NAME}")
    }
    private class HttpStatus(val code:Int):IOException("GitHub HTTP $code")
    private fun json(url:String):JSONObject {
        val c=connect(url)
        try {
            if(c.responseCode!=200) throw HttpStatus(c.responseCode)
            return c.inputStream.use { input ->
                val bytes=java.io.ByteArrayOutputStream(); val buf=ByteArray(8192)
                while(true) { val n=input.read(buf); if(n<0)break; if(bytes.size()+n>1024*1024)throw IOException("Metadata too large"); bytes.write(buf,0,n) }
                if (url.endsWith("?per_page=1")) org.json.JSONArray(bytes.toString("UTF-8")).getJSONObject(0) else JSONObject(bytes.toString("UTF-8"))
            }
        } finally { c.disconnect() }
    }
    @Suppress("DEPRECATION")
    private fun installedCertificate():String {
        val flags=if(Build.VERSION.SDK_INT>=28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
        val info=activity.packageManager.getPackageInfo(activity.packageName, flags)
        val signatures=if(Build.VERSION.SDK_INT>=28)info.signingInfo?.apkContentsSigners else info.signatures
        require(signatures?.size==1) { "Expected one installed signer" }
        return hex(MessageDigest.getInstance("SHA-256").digest(signatures!![0].toByteArray()))
    }
    private fun hex(bytes:ByteArray)=bytes.joinToString(""){"%02x".format(it.toInt() and 255)}
    private fun findUpdate(stable:Boolean):Update? {
        val api="https://api.github.com/repos/$repo"
        val endpoint=if(stable) "releases/latest" else "releases?per_page=1"
        val release=try {json("$api/$endpoint")} catch(e:HttpStatus) {
            if(e.code==404) return null
            throw e

        }
        require(!release.optBoolean("draft") && (!stable || !release.optBoolean("prerelease")))
        val tag=release.getString("tag_name")
        require(tag=="preview" || tag.matches(Regex("v[0-9]+[.][0-9]+[.][0-9]+")))
        val base="https://github.com/$repo/releases/download/$tag"
        val meta=json("$base/recall-update.json")
        require(meta.getInt("schema")==1 && meta.getString("package")==activity.packageName){"Invalid update manifest"}
        val code=meta.getInt("versionCode"); if(code<=BuildConfig.VERSION_CODE)return null
        require(meta.getString("signingCertSha256").lowercase()==installedCertificate()){ "Update signer differs from installed APK. Install the first persistently signed build manually." }
        val assets=meta.getJSONObject("assets")
        val abi=(Build.SUPPORTED_ABIS.toList()+"universal").firstOrNull{assets.has(it)}?:throw IOException("No compatible APK")
        val asset=assets.getJSONObject(abi); val name=asset.getString("name")
        require(name=="recall-$abi.apk"){"Invalid APK name"}
        val sha=asset.getString("sha256").lowercase(); val size=asset.getLong("size")
        require(sha.matches(Regex("[0-9a-f]{64}")) && size in 1L..500_000_000L){"Invalid APK metadata"}
        return Update(code,meta.getString("versionName"),meta.optString("commit").take(8),"$base/$name",sha,size)
    }
    fun check(manual:Boolean) {
        if(busy){if(manual)message(tr("Updates","Actualizaciones"),"Already working…");return}
        busy=true;val stable=prefs.getBoolean("stable",false)
        worker.execute {
            val result=runCatching{findUpdate(stable)}
            activity.runOnUiThread {
                busy=false;if(!alive())return@runOnUiThread
                result.onSuccess{update->
                    if(update==null){if(manual)message(tr("Updates","Actualizaciones"),tr("No newer build available.","No hay versiones nuevas."))}
                    else AlertDialog.Builder(activity).setTitle(tr("New Recall build","Nueva versión de Recall")).setMessage("Installed: ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})\nAvailable: ${update.version} (${update.code})\nCommit: ${update.commit}\nDownload: ${update.size/1_000_000} MB").setNegativeButton(tr("Later","Más tarde"),null).setPositiveButton(tr("Download & install","Descargar e instalar")){_,_->download(update)}.show()
                }.onFailure{if(manual)message(tr("Update check failed","No se pudo consultar la versión"),it.message?:"Unknown error")}
            }
        }
    }
    private fun download(update:Update) {
        if(busy||!alive())return;busy=true
        val dir=File(activity.cacheDir,"updates").apply{mkdirs()};val target=File(dir,"recall-update.apk");val part=File(dir,"recall-pending.apk")
        progress=ProgressDialog(activity).apply{setTitle(tr("Recall update","Actualización de Recall"));setMessage(tr("Downloading and verifying…","Descargando y verificando…"));setProgressStyle(ProgressDialog.STYLE_HORIZONTAL);max=100;setCancelable(false);show()}
        worker.execute {
            val result=runCatching {
                target.delete();part.delete();require(dir.usableSpace>update.size+10_000_000L){"Not enough free storage"}
                val c=connect(update.url)
                try {
                    if(c.responseCode!=200)throw HttpStatus(c.responseCode)
                    val digest=MessageDigest.getInstance("SHA-256");var total=0L;var last=-1
                    c.inputStream.use{input->part.outputStream().use{out->
                        val buf=ByteArray(65536)
                        while(true){if(Thread.currentThread().isInterrupted)throw IOException("Cancelled");val n=input.read(buf);if(n<0)break;total+=n;require(total<=update.size){"APK exceeds expected size"};out.write(buf,0,n);digest.update(buf,0,n);val pct=(total*100/update.size).toInt();if(pct!=last){last=pct;activity.runOnUiThread{progress?.progress=pct}}}
                    }}
                    require(total==update.size && hex(digest.digest())==update.sha){"APK checksum mismatch"}
                } finally{c.disconnect()}
                verifyApk(part,update.code);check(part.renameTo(target)){"Could not finalize APK"};target
            }
            part.delete();activity.runOnUiThread{busy=false;progress?.dismiss();progress=null;if(!alive())return@runOnUiThread;result.onSuccess{install(it)}.onFailure{message(tr("Update failed","Error de actualización"),it.message?:"Unknown error")}}
        }
    }
    @Suppress("DEPRECATION")
    private fun verifyApk(file:File,code:Int){
        val pm=activity.packageManager;val flags=if(Build.VERSION.SDK_INT>=28)PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
        val apk=pm.getPackageArchiveInfo(file.absolutePath,flags)?:throw IOException("Invalid APK")
        val current=pm.getPackageInfo(activity.packageName,flags)
        val version=if(Build.VERSION.SDK_INT>=28)apk.longVersionCode else apk.versionCode.toLong()
        require((apk.applicationInfo?.flags ?: error("No application info")) and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE == 0)
        require(apk.packageName==activity.packageName && version==code.toLong() && version>BuildConfig.VERSION_CODE){"APK package/version mismatch"}
        val a=if(Build.VERSION.SDK_INT>=28)apk.signingInfo?.apkContentsSigners else apk.signatures
        val b=if(Build.VERSION.SDK_INT>=28)current.signingInfo?.apkContentsSigners else current.signatures
        require(!a.isNullOrEmpty()&&!b.isNullOrEmpty()&&a.toSet()==b.toSet()){"APK signing certificate differs"}
    }
    @Suppress("DEPRECATION")
    private fun install(file:File){
        if(!alive())return
        try{
            if(!activity.packageManager.canRequestPackageInstalls()){pending=file;activity.startActivityForResult(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,Uri.parse("package:${activity.packageName}")),718);return}
            pending=null;val uri=FileProvider.getUriForFile(activity,"${activity.packageName}.file_provider",file)
            activity.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri,"application/vnd.android.package-archive").addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
        }catch(e:Exception){message("Installation unavailable",e.message?:"Use the Android package installer")}
    }
    fun permissionResult(){val file=pending?:return;pending=null;if(activity.packageManager.canRequestPackageInstalls())install(file) else message(tr("Updates","Actualizaciones"),"Installation permission denied; try again from Updates.")}
    fun close(){worker.shutdownNow();progress?.dismiss();progress=null}
}
