package app.lemad

import android.content.ComponentName
import android.content.Context
import android.content.Intent

/** Some makers have a list of their own of the apps that may start by themselves. Off that list, no message gets through. */
object Autostart {
    private val pages = listOf(
        "com.miui.securitycenter" to "com.miui.permcenter.autostart.AutoStartManagementActivity",
        "com.transsion.phonemaster" to "com.cyin.himgr.autostart.AutoStartActivity",
        "com.coloros.safecenter" to "com.coloros.safecenter.permission.startup.StartupAppListActivity",
        "com.coloros.safecenter" to "com.coloros.safecenter.startupapp.StartupAppListActivity",
        "com.oppo.safe" to "com.oppo.safe.permission.startup.StartupAppListActivity",
        "com.vivo.permissionmanager" to "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
        "com.iqoo.secure" to "com.iqoo.secure.ui.phoneoptimize.BgStartUpManager",
        "com.huawei.systemmanager" to "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
        "com.huawei.systemmanager" to "com.huawei.systemmanager.optimize.process.ProtectActivity",
        "com.hihonor.systemmanager" to "com.hihonor.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
        "com.letv.android.letvsafe" to "com.letv.android.letvsafe.AutobootManageActivity",
        "com.asus.mobilemanager" to "com.asus.mobilemanager.autostart.AutoStartActivity",
    )

    /** The page of this phone, or null if it has none that an app may open. */
    fun find(context: Context): Intent? = pages.asSequence().map { (p, c) -> Intent().setComponent(ComponentName(p, c)) }.firstOrNull { i ->
        context.packageManager.resolveActivity(i, 0)?.activityInfo?.let { it.exported && (it.permission == null || context.checkSelfPermission(it.permission) == 0) } == true
    }
}
