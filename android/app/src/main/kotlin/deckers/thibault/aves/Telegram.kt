// SPDX-License-Identifier: GPL-3.0-only
// Adapted from stranno/Replay 55d93109b8889782f23892fd8f8cbc15751f9747.
package deckers.thibault.aves

import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.util.Base64
import org.drinkless.tdlib.Client
import org.drinkless.tdlib.TdApi
import java.io.IOException
import java.io.File
import java.security.SecureRandom
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

/** Adapted from stranno/Relay f4c01051cb7d1b2ecb43da2fdaeaf1d9bb583a73. Recall owns a separate app-private TDLib instance. */
object Telegram {
    @Volatile private var native: Client? = null
    fun hasClient() = native != null
    fun isReady() = native != null && auth is TdApi.AuthorizationStateReady
    @Volatile var accountId:Long=0; private set
    @Volatile var auth:TdApi.AuthorizationState?=null; private set
    @Volatile var authError:String?=null; private set
    @Volatile private var connectionState:TdApi.ConnectionState?=null
    fun isConnected()=isReady()&&connectionState is TdApi.ConnectionStateReady
    fun isWifi()=lastNetwork?.transport=="wifi"
    fun isMobile()=lastNetwork?.transport=="mobile"
    fun debugConnectionState()="${connectionState?.javaClass?.simpleName?:"unknown"} / ${lastNetwork?.transport?:"unknown"}"
    private val networkHandler by lazy{Handler(Looper.getMainLooper())}
    private var connectivity:ConnectivityManager?=null
    private var networkCallback:ConnectivityManager.NetworkCallback?=null
    private data class NetworkSnapshot(val network:Network?,val transport:String,val validated:Boolean)
    @Volatile private var lastNetwork:NetworkSnapshot?=null
    private var lastNetworkClient:Client?=null
    private var lastPausedAt=-1L
    private val networkChanged=Runnable{refreshNetwork(false)}
    private fun scheduleNetworkRefresh(){networkHandler.removeCallbacks(networkChanged);networkHandler.postDelayed(networkChanged,250)}
    @Synchronized private fun watchNetwork(context:Context){
        if(networkCallback!=null)return
        val cm=context.getSystemService(ConnectivityManager::class.java)?:return;connectivity=cm
        try{
            val cb=object:ConnectivityManager.NetworkCallback(){
                override fun onAvailable(network:Network)=scheduleNetworkRefresh()
                override fun onLost(network:Network)=scheduleNetworkRefresh()
                override fun onCapabilitiesChanged(network:Network,caps:NetworkCapabilities)=scheduleNetworkRefresh()
            }
            cm.registerDefaultNetworkCallback(cb,networkHandler);networkCallback=cb
        }catch(_:Exception){}
    }
    @Synchronized private fun refreshNetwork(force:Boolean):Boolean{
        val client=native?:return false;if(!isReady())return false
        val cm=connectivity?:return false
        return try{
            val network=cm.activeNetwork;val caps=network?.let{cm.getNetworkCapabilities(it)}
            val transport=when{
                network==null->"none"
                caps?.hasTransport(NetworkCapabilities.TRANSPORT_VPN)==true->"other"
                caps?.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)==true->"wifi"
                caps?.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR)==true->"mobile"
                else->"other"
            }
            val snapshot=NetworkSnapshot(network,transport,caps?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)==true)
            if(force||client!==lastNetworkClient||snapshot!=lastNetwork){
                val type:TdApi.NetworkType=when(transport){"none"->TdApi.NetworkTypeNone();"wifi"->TdApi.NetworkTypeWiFi();"mobile"->TdApi.NetworkTypeMobile();else->TdApi.NetworkTypeOther()}
                client.send(TdApi.SetNetworkType(type)){r->if(r is TdApi.Error)android.util.Log.w("RecallNetwork","SetNetworkType failed: ${r.code}")}
                lastNetwork=snapshot;lastNetworkClient=client
            };network!=null
        }catch(_:Exception){false}
    }
    @Synchronized fun activityPaused(){lastPausedAt=SystemClock.elapsedRealtime()}
    @Synchronized fun activityResumed(){val now=SystemClock.elapsedRealtime();val slept=lastPausedAt>=0&&now-lastPausedAt>=1500;lastPausedAt=-1;refreshNetwork(slept||connectionState !is TdApi.ConnectionStateReady)}
    fun restoreStored(context:Context) {
        if (native != null) return
        val prefs=context.getSharedPreferences("session",Context.MODE_PRIVATE)
        if (prefs.getBoolean("bundled", false) && BuildConfig.TELEGRAM_API_ID > 0) {
            start(context, BuildConfig.TELEGRAM_API_ID, BuildConfig.TELEGRAM_API_HASH)
            return
        }
        val id=prefs.getInt("apiId",0)
        val hash=prefs.getString("apiHash","").orEmpty()
        if(id>0 && hash.matches(Regex("[0-9a-fA-F]{32}"))) start(context,id,hash)
    }
    @Synchronized fun start(context:Context,id:Int,hash:String){
        if(native!=null)return
        require(id>0&&hash.matches(Regex("[0-9a-fA-F]{32}"))){"Valid Telegram API ID and hash required"}
        val app=context.applicationContext;val prefs=app.getSharedPreferences("session",Context.MODE_PRIVATE)
        if (id == BuildConfig.TELEGRAM_API_ID && hash == BuildConfig.TELEGRAM_API_HASH) {
            prefs.edit().remove("apiId").remove("apiHash").putBoolean("bundled",true).apply()
        } else {
            prefs.edit().remove("bundled").putInt("apiId",id).putString("apiHash",hash).apply()
        }
        val key=prefs.getString("dbKey",null)?.let{Base64.decode(it,Base64.NO_WRAP)}?:ByteArray(32).also{SecureRandom().nextBytes(it);check(prefs.edit().putString("dbKey",Base64.encodeToString(it,Base64.NO_WRAP)).commit())}
        val dir=File(app.noBackupFilesDir,"tdlib").apply{mkdirs()};val files=File(dir,"files").apply{mkdirs()}
        Client.execute(TdApi.SetLogVerbosityLevel(0));auth=null;authError=null;connectionState=null;watchNetwork(app)
        val client=Client.create({obj->
            if(obj is TdApi.UpdateConnectionState) connectionState=obj.state
            if(obj is TdApi.UpdateAuthorizationState){
                auth=obj.authorizationState;authError=null
                if(auth !is TdApi.AuthorizationStateReady)accountId=0
                else{networkHandler.post{refreshNetwork(false)};send(TdApi.GetMe()){me->if(me is TdApi.User&&isReady()){accountId=me.id}}}
                if(auth is TdApi.AuthorizationStateClosed) {
                    prefs.edit().remove("bundled").remove("apiId").remove("apiHash").apply()
                    connectivity?.let { cm -> networkCallback?.let { cb -> runCatching { cm.unregisterNetworkCallback(cb) } } }
                    networkCallback=null
                    lastNetworkClient=null
                    native=null
                }

            }
        },null,null)
        native=client
        // Same initial-state handshake as Relay; never log API credentials or login codes.
        send(TdApi.GetAuthorizationState()){result->
            if(result is TdApi.AuthorizationStateWaitTdlibParameters&&(auth is TdApi.AuthorizationStateWaitTdlibParameters||auth==null)){
                send(TdApi.SetTdlibParameters().apply{
                    databaseDirectory=dir.absolutePath;filesDirectory=files.absolutePath;databaseEncryptionKey=key
                    useFileDatabase=true;useChatInfoDatabase=true;useMessageDatabase=true;useSecretChats=false
                    apiId=id;apiHash=hash;systemLanguageCode="en";deviceModel=Build.MODEL;systemVersion=Build.VERSION.RELEASE;applicationVersion=BuildConfig.VERSION_NAME
                }){r->if(r is TdApi.Error){authError="${r.code}: ${r.message}"}}
            }else if(auth==null&&result is TdApi.AuthorizationState){auth=result}
        }
    }
    fun send(query:TdApi.Function<*>,callback:(TdApi.Object)->Unit={}){val c=native?:throw IllegalStateException("TDLib not started");c.send(query){callback(it)}}
    fun authorize(query:TdApi.Function<*>){authError=null;send(query){if(it is TdApi.Error){authError="${it.code}: ${it.message}"}}}
    fun call(query:TdApi.Function<*>,cancelled:()->Boolean={false}):TdApi.Object{
        val result=AtomicReference<TdApi.Object>();val done=CountDownLatch(1);send(query){result.set(it);done.countDown()}
        try{val deadline=System.nanoTime()+12_000_000_000L;while(!done.await(100,TimeUnit.MILLISECONDS)){if(cancelled())throw IOException("Request cancelled");if(System.nanoTime()>=deadline)throw TdRequestTimeout()}}
        catch(e:InterruptedException){Thread.currentThread().interrupt();throw IOException("Request interrupted",e)}
        val obj=result.get();if(obj is TdApi.Error)throw TdException(obj.code,obj.message);return obj
    }
    fun chats(limit:Int,archived:Boolean=false):List<TdApi.Chat>{
        val list:TdApi.ChatList=if(archived)TdApi.ChatListArchive() else TdApi.ChatListMain()
        fun knownIds()=(call(TdApi.GetChats(list,limit)) as TdApi.Chats).chatIds
        var ids=knownIds()
        while(ids.size<limit){try{call(TdApi.LoadChats(list,(limit-ids.size).coerceIn(1,100)))}catch(e:TdException){if(e.code==404)break;throw e};val next=knownIds();if(next.size<=ids.size)break;ids=next}
        return ids.map{call(TdApi.GetChat(it)) as TdApi.Chat}
    }
    // Explicit, local chat-title search for the source chooser. No message/history search.
    fun findChats(query:String,limit:Int=100):List<TdApi.Chat>{
        if(query.isBlank())return emptyList()
        return (call(TdApi.SearchChats(query.trim(),null,limit)) as TdApi.Chats).chatIds.map{call(TdApi.GetChat(it)) as TdApi.Chat}
    }
    fun topics(chat:Long):List<Map<String,Any>> {
        val q=TdApi.GetForumTopics().apply { chatId=chat; query=""; limit=100 }
        val topics=linkedMapOf<Int,String>()
        while(true){
            val page=call(q) as TdApi.ForumTopics
            val count=topics.size
            for(item in page.topics) topics[item.info.forumTopicId]=item.info.name
            if(topics.size==count || page.nextOffsetForumTopicId==0 && page.nextOffsetDate==0 && page.nextOffsetMessageId==0L) break
            q.offsetDate=page.nextOffsetDate
            q.offsetMessageId=page.nextOffsetMessageId
            q.offsetForumTopicId=page.nextOffsetForumTopicId
        }
        return topics.map { mapOf("id" to it.key, "title" to it.value) }
    }
}
class TdException(val code:Int,message:String):IOException("TDLib $code: $message")
class TdRequestTimeout:IOException("TDLib request timed out")
