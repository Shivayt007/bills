package com.satraders.billing

import android.app.*
import android.content.*
import android.database.sqlite.*
import android.os.Build
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID
import java.util.concurrent.Executors

private class Inbox(context: Context) : SQLiteOpenHelper(context, java.io.File(context.noBackupFilesDir,"receipts.db").path,null,1) {
    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE receipts(id TEXT PRIMARY KEY, stamp INTEGER, ref TEXT, body TEXT, hidden INTEGER, data TEXT)")
        db.execSQL("CREATE UNIQUE INDEX refs ON receipts(ref) WHERE ref<>''")
        db.execSQL("CREATE INDEX times ON receipts(stamp)")
    }
    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {}
    fun save(item: JSONObject): Boolean {
        val db=writableDatabase
        val time=item.getLong("receivedAt")
        val body=item.optString("text")
        val ref=item.optString("reference").trim().uppercase()
        if (item.optString("source")!="Statement" && db.rawQuery(
            "SELECT 1 FROM receipts WHERE stamp BETWEEN ? AND ? AND body=? AND (ref='' OR ref=?) LIMIT 1",
            arrayOf((time-120000).toString(),(time+120000).toString(),body,ref)
        ).use { it.moveToFirst() }) return false
        val values=ContentValues().apply {
            put("id",item.getString("id"))
            put("stamp",time)
            put("body",body)
            put("ref",ref)
            put("hidden",if(item.optBoolean("dismissed")) 1 else 0)
            put("data",item.toString())
        }
        return db.insertWithOnConflict("receipts",null,values,SQLiteDatabase.CONFLICT_IGNORE)!=-1L
    }
    fun contents(): String {
        val rows=JSONArray()
        readableDatabase.rawQuery("SELECT data,hidden FROM receipts ORDER BY stamp",null).use { c ->
            while(c.moveToNext()) rows.put(JSONObject(c.getString(0)).put("dismissed",c.getInt(1)==1))
        }
        return rows.toString()
    }
}

class ReceiptListener : NotificationListenerService() {
    companion object {
        private val worker=Executors.newSingleThreadExecutor()
        private var live: ReceiptListener?=null
        private var store: Inbox?=null
        private fun inbox(ctx:Context)=store ?: Inbox(ctx.applicationContext).also { store=it }
        private fun allowed(ctx:Context):Boolean {
            val services=Settings.Secure.getString(ctx.contentResolver,"enabled_notification_listeners") ?: return false
            return services.split(':').any { ComponentName.unflattenFromString(it)==ComponentName(ctx,ReceiptListener::class.java) }
        }
        fun install(activity:Activity, channel:MethodChannel) {
            channel.setMethodCallHandler { call,result ->
                when(call.method) {
                    "settings" -> {
                        activity.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                        result.success(true)
                    }
                    "allowed" -> result.success(allowed(activity))
                    "status" -> result.success(if(!allowed(activity)) "Access required" else if(live==null) "Disconnected" else "Connected")
                    "scan","reconnect" -> {
                        if(live==null && allowed(activity) && Build.VERSION.SDK_INT>=24)
                            runCatching { requestRebind(ComponentName(activity,ReceiptListener::class.java)) }
                        live?.scan()
                        result.success(live!=null)
                    }
                    else -> worker.execute {
                        try {
                            val db=inbox(activity)
                            val value:Any=when(call.method) {
                                "read" -> db.contents()
                                "insert" -> {
                                    val rows=JSONArray(call.arguments as String)
                                    var added=0
                                    val sql=db.writableDatabase
                                    sql.beginTransaction()
                                    try {
                                        for(i in 0 until rows.length()) if(db.save(rows.getJSONObject(i))) added++
                                        sql.setTransactionSuccessful()
                                    } finally { sql.endTransaction() }
                                    added
                                }
                                "hide" -> {
                                    db.writableDatabase.execSQL("UPDATE receipts SET hidden=1 WHERE id=?",arrayOf(call.arguments as String))
                                    true
                                }
                                else -> false
                            }
                            activity.runOnUiThread { result.success(value) }
                        } catch(e:Exception) { activity.runOnUiThread { result.error("storage","Receipt storage unavailable",null) } }
                    }
                }
            }
        }
    }

    private val known=mapOf(
        "com.kotak.bank.mobile" to "Kotak",
        "com.msf.kbank.mobile" to "Kotak",
        "com.kotak811mobilebankingapp.instantsavingsupiscanandpayrecharge" to "Kotak",
        "com.google.android.apps.nbu.paisa.user" to "GPay",
        "net.one97.paytm" to "Paytm",
        "com.paytm.business" to "Paytm",
        "com.phonepe.app" to "PhonePe",
        "com.phonepe.app.business" to "PhonePe",
        "com.google.android.apps.messaging" to "SMS",
        "com.samsung.android.messaging" to "SMS",
        "com.android.mms" to "SMS",
        "com.dreamplug.androidapp" to "CRED",
        "com.pnbindia" to "Bank",
        "com.snapwork.hdfc" to "Bank",
        "com.csam.icici.bank.imobile" to "Bank",
        "com.sbi.lotusintouch" to "Bank",
        "com.axis.mobile" to "Bank"
    )
    override fun onListenerConnected() {
        live=this
        scan()
    }
    override fun onListenerDisconnected() {
        if(live===this) live=null
        if(Build.VERSION.SDK_INT>=24) runCatching { requestRebind(ComponentName(this,ReceiptListener::class.java)) }
    }
    override fun onDestroy(){
        if(live===this) live=null
        super.onDestroy()
    }
    private fun scan(){
        runCatching { activeNotifications?.forEach { capture(it,false) } }
    }
    override fun onNotificationPosted(sbn:StatusBarNotification){ capture(sbn,true) }

    private val reject=Regex("""(?i)\b(otp|verification code|collect request|refund|reversed|failed|declined|pending|sent successfully|withdrawn|transferred to|paid by you|processing|debited|you paid|you sent|paid to|sent to|cashback|offer|requesting|requested|pay now|reward|win)\b""")
    private val credit=Regex("""(?i)\b(received|credited|paid you|payment successful from)\b""")
    private val currency=Regex("""(?i)(?:₹|\bINR|\bRs\.?)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)(?![0-9]|\.\d)""")
    private val reference=Regex("""(?i)(?:UPI\s*(?:ref(?:erence)?|txn|transaction)?|UTR|ref(?:erence)?(?:\s*(?:no|number))?|transaction\s*(?:id|no))\s*[:.#-]?\s*([0-9]{10,22})""")
    private fun capture(s:StatusBarNotification,notify:Boolean) {
        val source=known[s.packageName] ?: return
        val n=s.notification
        if((n.flags and Notification.FLAG_GROUP_SUMMARY)!=0)return
        val e=n.extras ?: return
        val text=listOf(Notification.EXTRA_TITLE,Notification.EXTRA_TEXT,Notification.EXTRA_BIG_TEXT)
            .mapNotNull { e.getCharSequence(it)?.toString() }.distinct().joinToString(" ").trim()
        if(text.length>1500 || reject.containsMatchIn(text))return
        val transaction=text.split(Regex("""(?i)\b(?:avl|avail(?:able)?|a/c|current|closing|total)?\.?\s*bal(?:ance)?\b""")).first()
        if(!credit.containsMatchIn(transaction))return
        val amount=currency.findAll(transaction).mapNotNull { it.groupValues[1].replace(",","").toDoubleOrNull() }.distinct().singleOrNull() ?: return
        if(amount<=0 || amount>100000000)return
        val ref=reference.find(text)?.groupValues?.get(1) ?: ""
        val id=UUID.nameUUIDFromBytes((s.key+"|"+s.postTime+"|"+amount+"|"+ref).toByteArray()).toString()
        val row=JSONObject().put("id",id).put("receivedAt",s.postTime).put("text",text)
            .put("reference",ref).put("amount",amount).put("source",if(source=="SMS")"Bank" else source)
        worker.execute {
            runCatching {
                if(inbox(this).save(row) && notify && Build.VERSION.SDK_INT>=26){
                    val manager=getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    val channel="detected_payments"
                    manager.createNotificationChannel(NotificationChannel(channel,"Detected payments",NotificationManager.IMPORTANCE_DEFAULT))
                    val intent=PendingIntent.getActivity(this,0,Intent(this,MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
                    manager.notify(7318,Notification.Builder(this,channel).setSmallIcon(applicationInfo.icon)
                        .setContentTitle("Payment ready for review").setContentText("Open Notifications → Payments")
                        .setContentIntent(intent).setAutoCancel(true).build())
                }
            }
        }
    }
}
