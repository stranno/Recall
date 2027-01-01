// SPDX-License-Identifier: GPL-3.0-only
package deckers.thibault.aves

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import org.drinkless.tdlib.TdApi
import org.json.JSONObject
import java.io.File
import java.security.MessageDigest
import java.util.zip.GZIPInputStream

/** One bounded page per call. Incomplete scans never replace the visible snapshot. */
class RecallCatalog(private val app: Context) {
    private val photos = setOf("jpg","jpeg","png","heic","heif","avif","webp","gif","bmp","dng","tif","tiff","arw","nef","cr2","cr3","raf","rw2","orf")
    private val videos = setOf("mp4","m4v","mov","3gp","webm","mkv","avi","mts","m2ts","360","insv")
    private fun path(account: Long) = File(app.noBackupFilesDir, "catalog-$account.db")
    private fun database(account: Long): SQLiteDatabase {
        val db = SQLiteDatabase.openOrCreateDatabase(path(account), null)
        db.execSQL("""CREATE TABLE IF NOT EXISTS items(
            scope TEXT, staging INTEGER, msg INTEGER, topic INTEGER, sent INTEGER,
            kind TEXT, name TEXT, bytes INTEGER, width INTEGER, height INTEGER,
            PRIMARY KEY(scope,staging,msg))""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS scans(
            scope TEXT PRIMARY KEY, title TEXT, cursor INTEGER, checked INTEGER, synced INTEGER)""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS metadata(
            scope TEXT, staging INTEGER, msg INTEGER, topic INTEGER, name TEXT, bytes INTEGER,
            captured INTEGER, PRIMARY KEY(scope,staging,msg))""")
        return db
    }

    private fun transaction(db: SQLiteDatabase, action: () -> Unit) {
        db.beginTransaction()
        try {
            action()
            db.setTransactionSuccessful()
        } finally { db.endTransaction() }
    }

    fun prune(account: Long, allowed: Set<String>) {
        if (!path(account).exists()) return
        database(account).use { db ->
            transaction(db) {
                db.rawQuery("SELECT scope FROM scans", null).use { c ->
                    val old = mutableListOf<String>()
                    while (c.moveToNext()) old.add(c.getString(0))
                    for (scope in old - allowed) {
                        for (table in listOf("items","metadata","scans")) db.delete(table,"scope=?",arrayOf(scope))
                    }
                }
            }
        }
    }

    private fun scopeTitle(chat:Long, topic:Int):String {
        val group = (Telegram.call(TdApi.GetChat(chat)) as TdApi.Chat).title
        if (topic == 0) return group
        val label = runCatching { (Telegram.call(TdApi.GetForumTopic(chat,topic)) as TdApi.ForumTopic).info.name }
        return group + " · " + label.getOrDefault("#$topic")
    }

    fun summary(account: Long, allowed: Set<String>): List<Map<String,Any>> = database(account).use { db ->
        allowed.sorted().map { scope ->
            val info = mutableMapOf<String,Any>("scope" to scope, "title" to scope)
            db.rawQuery("SELECT title,cursor,checked,synced FROM scans WHERE scope=?",arrayOf(scope)).use { c ->
                if(c.moveToFirst()) {
                    info["title"] = c.getString(0)
                    info["paused"] = c.getLong(1) > 0
                    info["checked"] = c.getLong(2)
                    info["synced"] = c.getLong(3)
                }
            }
            db.rawQuery("SELECT kind, COUNT(*) FROM items WHERE scope=? AND staging=0 GROUP BY kind",arrayOf(scope)).use { c ->
                while (c.moveToNext()) info[c.getString(0)] = c.getInt(1)
            }
            if (info["title"] == scope && Telegram.isConnected()) {
                info["title"] = runCatching { scopeTitle(scope.substringBefore('/').toLong(),scope.substringAfter('/').toInt()) }.getOrDefault(scope)
            }
            info
        }
    }

    fun list(account: Long, scope: String, offset: Int): List<Map<String,Any>> = database(account).use { db ->
        val rows = mutableListOf<Map<String,Any>>()
        db.rawQuery("""SELECT i.kind,i.name,i.bytes,i.sent,i.width,i.height,m.captured FROM items i
            LEFT JOIN metadata m ON i.scope=m.scope AND i.staging=m.staging AND i.msg=m.msg
            AND i.topic=m.topic AND i.bytes=m.bytes AND i.name=m.name
            WHERE i.scope=? AND i.staging=0 ORDER BY COALESCE(m.captured,i.sent) DESC,i.msg DESC LIMIT 50 OFFSET ?""",
            arrayOf(scope, offset.coerceAtLeast(0).toString())).use { c ->
            while(c.moveToNext()) rows.add(mapOf("kind" to c.getString(0), "name" to c.getString(1),
                "bytes" to c.getLong(2), "sent" to c.getLong(3), "width" to c.getInt(4),
                "height" to c.getInt(5), "captured" to c.getLong(6)))
        }
        rows
    }

    fun page(account: Long, scope: String, restart: Boolean): Map<String,Any> = database(account).use { db ->
        val chat = scope.substringBefore('/').toLong()
        val topic = scope.substringAfter('/').toInt()
        var cursor = 0L
        var checked = 0L
        var title = ""
        if (!restart) db.rawQuery("SELECT cursor,checked,title FROM scans WHERE scope=?",arrayOf(scope)).use { c ->
            if(c.moveToFirst()) {
                cursor = c.getLong(0)
                checked = c.getLong(1)
                title = c.getString(2)
            }
        }
        if (cursor == 0L) {
            title = scopeTitle(chat,topic)
            checked = 0
        }
        val result = if (topic == 0) Telegram.call(TdApi.GetChatHistory(chat,cursor,0,100,false))
            else Telegram.call(TdApi.GetForumTopicHistory(chat,topic,cursor,0,100))
        val batch = (result as TdApi.Messages).messages.filter { it.id > 0 && (cursor == 0L || it.id < cursor) }
        val next = batch.minOfOrNull { it.id } ?: 0L
        val rows = mutableListOf<Array<Any>>()
        val tags = mutableListOf<Array<Any>>()
        for (msg in batch) {
            val actualTopic = (msg.topicId as? TdApi.MessageTopicForum)?.forumTopicId ?: 0
            if (msg.chatId != chat || (topic != 0 && actualTopic != topic)) continue
            if (!msg.canBeSaved || msg.selfDestructType != null || msg.autoDeleteIn > 0 || msg.sendingState != null) continue
            fun add(kind:String, name:String, file:TdApi.File, w:Int=0, h:Int=0) {
                rows.add(arrayOf(scope,1,msg.id,actualTopic,msg.date,kind,name.take(512),file.size,w,h))
            }
            when(val media = msg.content) {
                is TdApi.MessagePhoto -> if (!media.isSecret) {
                    media.photo.sizes.maxByOrNull { it.width.toLong()*it.height }?.let {
                        add("photos","",it.photo,it.width,it.height)
                    }
                }
                is TdApi.MessageVideo -> if (!media.isSecret) with(media.video) {
                    add("videos",fileName,video,width,height)
                }
                is TdApi.MessageDocument -> with(media.document) {
                    val ext = fileName.substringAfterLast('.', "").lowercase()
                    when {
                        fileName.startsWith("recall_catalog_v1_") -> {
                            if ((msg.senderId as? TdApi.MessageSenderUser)?.userId == account && msg.forwardInfo == null) {
                                val entries = readCatalog(scope,chat,actualTopic,media)
                                tags.addAll(entries)
                            }
                        }
                        ext in photos || mimeType.startsWith("image/") -> add("photos",fileName,document)
                        ext in videos || mimeType.startsWith("video/") -> add("videos",fileName,document)
                    }
                }
            }
        }
        checked += batch.size
        check(Telegram.accountId == account && Telegram.isReady())
        transaction(db) {
            val args = arrayOf(scope)
            if (cursor == 0L) {
                db.execSQL("INSERT OR IGNORE INTO scans VALUES(?,?,0,0,0)",arrayOf<Any>(scope,title))
                for (table in listOf("items","metadata")) db.delete(table,"scope=? AND staging=1",args)
            }
            for (row in rows) db.execSQL("INSERT OR REPLACE INTO items VALUES(?,?,?,?,?,?,?,?,?,?)",row)
            for (row in tags) db.execSQL("INSERT OR IGNORE INTO metadata VALUES(?,?,?,?,?,?,?)",row)
            if (next == 0L) {
                for (table in listOf("items","metadata")) {
                    db.delete(table,"scope=? AND staging=0",args)
                    db.execSQL("UPDATE $table SET staging=0 WHERE scope=?",args)
                }
                db.execSQL("UPDATE scans SET synced=? WHERE scope=?",arrayOf<Any>(System.currentTimeMillis(),scope))
            }
            db.execSQL("UPDATE scans SET title=?,cursor=?,checked=? WHERE scope=?",arrayOf<Any>(title,next,checked,scope))
        }
        mapOf("done" to (next == 0L), "checked" to checked)
    }

    // Only the signed-in user's own unforwarded catalog documents can reach this parser.
    private fun readCatalog(scope:String, chat:Long, topic:Int, media:TdApi.MessageDocument):List<Array<Any>> {
        val raw = -1000000000000L - chat
        if(raw <= 0) return emptyList()
        val marker = Regex("RecallCatalogV1 $raw $topic ([0-9a-f]{64})").matchEntire(media.caption.text) ?: return emptyList()
        val hash = marker.groupValues[1]
        val doc = media.document
        if (doc.fileName != "recall_catalog_v1_${raw}_${topic}_${hash.take(24)}.json.gz" ||
            doc.document.size !in 1L..524288L) return emptyList()
        val file = Telegram.call(TdApi.DownloadFile(doc.document.id, 1, 0L, 0L, true)) as TdApi.File
        check(file.local.isDownloadingCompleted)
        return runCatching {
            val bytes = GZIPInputStream(File(file.local.path).inputStream()).use { input ->
                val out = java.io.ByteArrayOutputStream()
                val buf = ByteArray(8192)
                while(true) {
                    val n = input.read(buf)
                    if(n < 0) break
                    require(out.size()+n <= 1048576)
                    out.write(buf,0,n)
                }
                out.toByteArray()
            }
            require(MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) } == hash)
            val root = JSONObject(String(bytes,Charsets.UTF_8))
            require(root.getString("schema")=="RecallCatalogV1" && root.getInt("version")==1)
            val source = root.getJSONObject("source")
            require(source.getLong("chat")==raw && source.getInt("topic")==topic)
            val entries = root.getJSONArray("entries")
            require(entries.length() in 1..128)
            List(entries.length()) { i ->
                val e = entries.getJSONObject(i)
                val msg = e.getLong("message")
                val size = e.getLong("bytes")
                val time = e.getLong("captured_unix")
                val name = e.getString("file")
                require(msg in 1L..2147483647L && size>0 && time in 1L..32503680000L && name.length in 1..512)
                arrayOf<Any>(scope,1,msg shl 20,topic,name,size,time)
            }
        }.getOrDefault(emptyList())
    }
}
