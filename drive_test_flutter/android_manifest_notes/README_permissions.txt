Add required permissions to android/app/src/main/AndroidManifest.xml inside <manifest> and <application>:

<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
<uses-permission android:name="android.permission.READ_PHONE_STATE"/>
<uses-permission android:name="android.permission.INTERNET"/>

Also add google-services plugin and Firebase config (google-services.json) to android/app.
See Firebase Android setup docs: https://firebase.google.com/docs/android/setup
