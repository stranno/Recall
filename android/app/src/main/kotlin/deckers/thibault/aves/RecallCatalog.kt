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
        db.execSQL("""CREATE TABLE IF NOT EXISTS thumbs(
            scope TEXT, msg INTEGER, touched INTEGER, data BLOB, PRIMARY KEY(scope,msg))""")
        db.execSQL("""CREATE TABLE IF NOT EXISTS delta(scope TEXT PRIMARY KEY, boundary INTEGER)""")
        return db
    }

    private fun transaction(db: SQLiteDatabase, action: () -> Unit) {
        db.beginTransaction()
        try {
            action()
            db.setTransactionSuccessful()
        } finally { db.endTransaction() }
    }

    private fun scopes(db: SQLiteDatabase): Set<String> =
        db.rawQuery("SELECT scope FROM scans UNION SELECT scope FROM thumbs", null).use { c ->
            buildSet { while (c.moveToNext()) add(c.getString(0)) }
        }

    private fun scalar(db: SQLiteDatabase, query: String, scope: String) =
        db.rawQuery(query, arrayOf(scope)).use { c -> if (c.moveToFirst()) c.getLong(0) else 0L }

    fun storage(account: Long, allowed: Set<String>): List<Map<String,Any>> = database(account).use { db ->
        val all = scopes(db)
        (allowed.sorted() + "").map { key ->
            val keys = if (key.isEmpty()) all - allowed else setOf(key)
            var index = 0L
            var images = 0L
            for (scope in keys) {
                // Approximate record payload, excluding SQLite page and B-tree overhead.
                for ((table, fields) in mapOf("items" to "length(CAST(name AS BLOB))+length(kind)+48",
                        "metadata" to "length(CAST(name AS BLOB))+32", "scans" to "length(CAST(title AS BLOB))+24")) {
                    index += scalar(db,"SELECT SUM(length(scope)+$fields) FROM $table WHERE scope=?",scope)
                }
                images += scalar(db,"SELECT SUM(length(data)) FROM thumbs WHERE scope=?",scope)
            }
            mapOf("scope" to key, "index" to index, "thumbs" to images)
        }
    }

    fun clear(account: Long, allowed: Set<String>, key: String?, kind: String) {
        val tables = when (kind) {
            "thumbs" -> listOf("thumbs")
            "index" -> listOf("items","metadata","scans","delta")
            else -> error("Invalid cache")
        }
        database(account).use { db ->
            transaction(db) {
                val keys = when (key) {
                    null -> scopes(db)
                    "" -> scopes(db) - allowed
                    else -> setOf(key.also { require(it in allowed) })
                }
                for (scope in keys) for (table in tables) db.delete(table,"scope=?",arrayOf(scope))
            }
            db.execSQL("VACUUM")
        }
    }

    private fun trim(db: SQLiteDatabase, limit: Int) {
        var excess = scalar(db,"SELECT SUM(length(data)) FROM thumbs WHERE ?='all'","all") - limit * 1048576L
        if (excess <= 0) return
        val ids = mutableListOf<String>()
        db.rawQuery("SELECT rowid,length(data) FROM thumbs ORDER BY touched,rowid",null).use { c ->
            while (excess > 0 && c.moveToNext()) {
                ids.add(c.getString(0))
                excess -= c.getLong(1)
            }
        }
        for (id in ids) db.delete("thumbs","rowid=?",arrayOf(id))
    }

    fun trim(account: Long, limit: Int) = database(account).use { db -> transaction(db) { trim(db,limit) } }

    fun thumbnail(account: Long, scope: String, id: Long, limit: Int, valid: () -> Boolean): ByteArray? {
        val args = arrayOf(scope,id.toString())
        database(account).use { db ->
            db.rawQuery("SELECT 1 FROM items WHERE scope=? AND msg=? AND staging=0",args).use {
                if (!it.moveToFirst()) return null
            }
            db.rawQuery("SELECT data FROM thumbs WHERE scope=? AND msg=?",args).use {
                if (it.moveToFirst()) {
                    db.execSQL("UPDATE thumbs SET touched=? WHERE scope=? AND msg=?",arrayOf<Any>(System.currentTimeMillis(),scope,id))
                    return it.getBlob(0)
                }
            }
        }
        if (!valid() || !Telegram.isConnected()) return null
        val chat = scope.substringBefore('/').toLong()
        val topic = scope.substringAfter('/').toInt()
        val msg = Telegram.call(TdApi.GetMessage(chat,id)) as TdApi.Message
        if (msg.id != id || msg.chatId != chat || !msg.canBeSaved || msg.selfDestructType != null || msg.autoDeleteIn > 0 ||
            (topic != 0 && (msg.topicId as? TdApi.MessageTopicForum)?.forumTopicId != topic)) return null
        val (small,mini) = when (val media = msg.content) {
            is TdApi.MessagePhoto -> {
                if (media.isSecret) return null
                val sizes = media.photo.sizes.sortedByDescending { it.width.toLong()*it.height }
                sizes.drop(1).firstOrNull { maxOf(it.width,it.height) <= 640 }?.photo to media.photo.minithumbnail
            }
            is TdApi.MessageVideo -> if (media.isSecret) return null else media.video.thumbnail?.file to media.video.minithumbnail
            is TdApi.MessageDocument -> media.document.thumbnail?.file to media.document.minithumbnail
            else -> return null
        }
        val bytes = small?.takeIf { valid() && maxOf(it.size,it.expectedSize) <= 524288L }?.let {
            val file = Telegram.call(TdApi.DownloadFile(it.id,2,0L,0L,true)) as TdApi.File
            if (file.local.isDownloadingCompleted) {
                val path = File(file.local.path)
                try { if (path.length() in 1L..524288L) path.readBytes() else null }
                finally { if (valid()) runCatching { Telegram.call(TdApi.DeleteFile(file.id)) } }
            } else null
        } ?: mini?.data ?: return null
        database(account).use { db ->
            transaction(db) {
                if (valid()) {
                    db.execSQL("INSERT OR REPLACE INTO thumbs VALUES(?,?,?,?)",arrayOf<Any>(scope,id,System.currentTimeMillis(),bytes))
                    trim(db,limit)
                }
            }
        }
        return bytes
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

    fun list(account: Long, scope: String, offset: Int, grid: Boolean = false): List<Map<String,Any>> = database(account).use { db ->
        val rows = mutableListOf<Map<String,Any>>()
        db.rawQuery("""SELECT i.kind,i.name,i.bytes,i.sent,i.width,i.height,m.captured,i.msg FROM items i
            LEFT JOIN metadata m ON i.scope=m.scope AND i.staging=m.staging AND i.msg=m.msg
            AND i.topic=m.topic AND i.bytes=m.bytes AND i.name=m.name
            WHERE i.scope=? AND i.staging=0 ORDER BY COALESCE(m.captured,i.sent) DESC,i.msg DESC LIMIT ${if (grid) 500 else 50} OFFSET ?""",
            arrayOf(scope, offset.coerceAtLeast(0).toString())).use { c ->
            while(c.moveToNext()) rows.add(if (grid) mapOf("msg" to c.getLong(7), "kind" to c.getString(0),
                "date" to (if (c.isNull(6)) c.getLong(3) else c.getLong(6))) else mapOf("kind" to c.getString(0), "name" to c.getString(1),
                "bytes" to c.getLong(2), "sent" to c.getLong(3), "width" to c.getInt(4),
                "height" to c.getInt(5), "captured" to c.getLong(6)))
        }
        rows
    }

    fun page(account: Long, scope: String, restart: Boolean, incremental: Boolean): Map<String,Any> = database(account).use { db ->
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
        val boundary = when {
            cursor != 0L -> scalar(db,"SELECT boundary FROM delta WHERE scope=?",scope)
            incremental -> scalar(db,"SELECT MAX(msg) FROM items WHERE staging=0 AND scope=?",scope)
            else -> 0L
        }
        val next = (batch.minOfOrNull { it.id } ?: 0L).takeIf { it > boundary } ?: 0L
        val rows = mutableListOf<Array<Any>>()
        val tags = mutableListOf<Array<Any>>()
        for (msg in batch) {
            if (msg.id <= boundary) continue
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
                db.execSQL("INSERT OR REPLACE INTO delta VALUES(?,?)",arrayOf<Any>(scope,boundary))
                for (table in listOf("items","metadata")) db.delete(table,"scope=? AND staging=1",args)
            }
            for (row in rows) db.execSQL("INSERT OR REPLACE INTO items VALUES(?,?,?,?,?,?,?,?,?,?)",row)
            for (row in tags) db.execSQL("INSERT OR IGNORE INTO metadata VALUES(?,?,?,?,?,?,?)",row)
            if (next == 0L) {
                for (table in listOf("items","metadata")) {
                    if (boundary == 0L) db.delete(table,"scope=? AND staging=0",args)
                    db.execSQL("UPDATE OR REPLACE $table SET staging=0 WHERE scope=? AND staging=1",args)
                }
                db.delete("delta","scope=?",args)
                db.delete("thumbs","scope=? AND msg NOT IN (SELECT msg FROM items WHERE scope=? AND staging=0)",arrayOf(scope,scope))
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
