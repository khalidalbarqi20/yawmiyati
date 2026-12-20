import glob
import sys

MANIFEST = 'android/app/src/main/AndroidManifest.xml'

PERMS = """    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM"/>
    <uses-permission android:name="android.permission.USE_EXACT_ALARM"/>
"""

RECEIVERS = """        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver"/>
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"/>
        <receiver android:exported="false" android:enabled="true" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON"/>
                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
"""

with open(MANIFEST, encoding='utf-8') as f:
    m = f.read()
if 'POST_NOTIFICATIONS' not in m:
    if '<application' not in m or '</application>' not in m:
        sys.exit('manifest: application tag not found')
    m = m.replace('<application', PERMS + '    <application', 1)
    m = m.replace('</application>', RECEIVERS + '    </application>', 1)
    with open(MANIFEST, 'w', encoding='utf-8') as f:
        f.write(m)

kts = glob.glob('android/app/build.gradle.kts')
groovy = glob.glob('android/app/build.gradle')

if kts:
    path = kts[0]
    with open(path, encoding='utf-8') as f:
        s = f.read()
    if 'isCoreLibraryDesugaringEnabled' not in s:
        if 'compileOptions {' not in s:
            sys.exit('gradle.kts: compileOptions not found')
        s = s.replace(
            'compileOptions {',
            'compileOptions {\n        isCoreLibraryDesugaringEnabled = true',
            1,
        )
        s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")\n}\n'
        with open(path, 'w', encoding='utf-8') as f:
            f.write(s)
elif groovy:
    path = groovy[0]
    with open(path, encoding='utf-8') as f:
        s = f.read()
    if 'coreLibraryDesugaringEnabled' not in s:
        if 'compileOptions {' not in s:
            sys.exit('gradle: compileOptions not found')
        s = s.replace(
            'compileOptions {',
            'compileOptions {\n        coreLibraryDesugaringEnabled true',
            1,
        )
        s += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.0.4'\n}\n"
        with open(path, 'w', encoding='utf-8') as f:
            f.write(s)
else:
    sys.exit('no app gradle file found')

print('android patched')

with open('android/gradle.properties', 'a', encoding='utf-8') as gp:
    gp.write('\nkotlin.jvm.target.validation.mode=warning\n')
print('gradle.properties patched')
