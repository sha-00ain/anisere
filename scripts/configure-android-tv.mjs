import fs from 'node:fs';
import path from 'node:path';

const args = process.argv.slice(2);
const variantArg = args.find((a) => a.startsWith('--variant='));
const variant = variantArg ? variantArg.split('=')[1] : 'tv';
const isTv = variant === 'tv';

const androidRoot = path.resolve('android');
if (!fs.existsSync(androidRoot)) {
  console.error('Missing ./android directory. Run `npx cap add android` first.');
  process.exit(1);
}

const manifestPath = path.join(androidRoot, 'app', 'src', 'main', 'AndroidManifest.xml');
const stringsPath = path.join(androidRoot, 'app', 'src', 'main', 'res', 'values', 'strings.xml');
const gradlePath = path.join(androidRoot, 'app', 'build.gradle');
const drawableDir = path.join(androidRoot, 'app', 'src', 'main', 'res', 'drawable');
const bannerPath = path.join(drawableDir, 'tv_banner.xml');

// 1. Write crisp vector Android TV home-screen banner (320x180 ratio)
fs.mkdirSync(drawableDir, { recursive: true });
const bannerXml = `<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
  <item>
    <shape android:shape="rectangle">
      <gradient
        android:startColor="#090B10"
        android:centerColor="#141821"
        android:endColor="#2A1215"
        android:angle="135" />
    </shape>
  </item>
  <item android:left="18dp" android:right="18dp" android:top="18dp" android:bottom="18dp">
    <shape android:shape="rectangle">
      <stroke android:width="2dp" android:color="#FFB547" />
      <corners android:radius="14dp" />
    </shape>
  </item>
</layer-list>
`;
fs.writeFileSync(bannerPath, bannerXml, 'utf8');

// 2. Patch AndroidManifest.xml for Android TV Leanback + D-pad + cleartext BDIX + fullscreen
if (fs.existsSync(manifestPath)) {
  let manifest = fs.readFileSync(manifestPath, 'utf8');

  if (!manifest.includes('android.software.leanback')) {
    manifest = manifest.replace(
      '<application',
      `    <uses-feature android:name="android.software.leanback" android:required="${isTv ? 'false' : 'false'}" />\n    <uses-feature android:name="android.hardware.touchscreen" android:required="false" />\n    <uses-permission android:name="android.permission.INTERNET" />\n    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />\n    <uses-permission android:name="android.permission.WAKE_LOCK" />\n\n    <application`
    );
  }

  if (!manifest.includes('android:usesCleartextTraffic')) {
    manifest = manifest.replace('<application', '<application android:usesCleartextTraffic="true"');
  }

  if (!manifest.includes('android:banner=')) {
    manifest = manifest.replace(
      '<application',
      '<application android:banner="@drawable/tv_banner"'
    );
  }

  if (isTv && !manifest.includes('LEANBACK_LAUNCHER')) {
    manifest = manifest.replace(
      '<category android:name="android.intent.category.LAUNCHER" />',
      `<category android:name="android.intent.category.LAUNCHER" />\n                <category android:name="android.intent.category.LEANBACK_LAUNCHER" />`
    );
  }

  if (manifest.includes('android:screenOrientation=')) {
    manifest = manifest.replace(
      /android:screenOrientation="[^"]*"/,
      `android:screenOrientation="${isTv ? 'landscape' : 'unspecified'}"`
    );
  } else {
    manifest = manifest.replace(
      '<activity',
      `<activity android:screenOrientation="${isTv ? 'landscape' : 'unspecified'}"`
    );
  }

  fs.writeFileSync(manifestPath, manifest, 'utf8');
  console.log(`Patched AndroidManifest.xml for variant=${variant}`);
}

// 3. Patch app/build.gradle applicationId for separate Mobile & TV APKs
if (fs.existsSync(gradlePath)) {
  let gradle = fs.readFileSync(gradlePath, 'utf8');
  const targetAppId = isTv ? 'com.anisere.anisere.tv' : 'com.anisere.anisere';
  gradle = gradle.replace(/applicationId\s+["'][^"']+["']/, `applicationId "${targetAppId}"`);
  fs.writeFileSync(gradlePath, gradle, 'utf8');
  console.log(`Set applicationId=${targetAppId}`);
}

// 4. Patch strings.xml app name
if (fs.existsSync(stringsPath)) {
  let strings = fs.readFileSync(stringsPath, 'utf8');
  const label = isTv ? 'AniSere TV' : 'AniSere';
  strings = strings.replace(
    /<string name="app_name">[^<]*<\/string>/,
    `<string name="app_name">${label}</string>`
  );
  strings = strings.replace(
    /<string name="title_activity_main">[^<]*<\/string>/,
    `<string name="title_activity_main">${label}</string>`
  );
  fs.writeFileSync(stringsPath, strings, 'utf8');
}

// 5. Enhance MainActivity for remote D-pad Back handling & autoplay/mixed-content WebView
const mainActivityCandidates = [
  path.join(
    androidRoot,
    'app',
    'src',
    'main',
    'java',
    'com',
    'anisere',
    'anisere',
    'MainActivity.java'
  ),
  path.join(
    androidRoot,
    'app',
    'src',
    'main',
    'java',
    'com',
    'anisere',
    'anisere',
    'tv',
    'MainActivity.java'
  ),
];
const activityPath = mainActivityCandidates.find((p) => fs.existsSync(p));
if (activityPath) {
  const pkgLine =
    fs.readFileSync(activityPath, 'utf8').match(/^package\s+[^;]+;/m)?.[0] ||
    'package com.anisere.anisere;';
  const javaSource = `${pkgLine}

import android.os.Bundle;
import android.view.KeyEvent;
import android.webkit.WebSettings;
import android.webkit.WebView;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
  @Override
  public void onCreate(Bundle savedInstanceState) {
    super.onCreate(savedInstanceState);
    if (this.bridge != null && this.bridge.getWebView() != null) {
      WebView wv = this.bridge.getWebView();
      WebSettings settings = wv.getSettings();
      settings.setJavaScriptEnabled(true);
      settings.setDomStorageEnabled(true);
      settings.setDatabaseEnabled(true);
      settings.setMediaPlaybackRequiresUserGesture(false);
      settings.setMixedContentMode(WebSettings.MIXED_CONTENT_ALWAYS_ALLOW);
      settings.setUseWideViewPort(true);
      settings.setLoadWithOverviewMode(true);
      wv.setFocusable(true);
      wv.setFocusableInTouchMode(true);
      wv.requestFocus();
    }
  }

  @Override
  public boolean onKeyDown(int keyCode, KeyEvent event) {
    if (keyCode == KeyEvent.KEYCODE_BACK && this.bridge != null && this.bridge.getWebView() != null) {
      WebView wv = this.bridge.getWebView();
      if (wv.canGoBack()) {
        wv.goBack();
        return true;
      }
    }
    return super.onKeyDown(keyCode, event);
  }
}
`;
  fs.writeFileSync(activityPath, javaSource, 'utf8');
  console.log(`Updated MainActivity.java for Android TV & WebView playback.`);
}
