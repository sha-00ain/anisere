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

const resRoot = path.join(androidRoot, 'app', 'src', 'main', 'res');
const manifestPath = path.join(androidRoot, 'app', 'src', 'main', 'AndroidManifest.xml');
const stringsPath = path.join(androidRoot, 'app', 'src', 'main', 'res', 'values', 'strings.xml');
const gradlePath = path.join(androidRoot, 'app', 'build.gradle');
const drawableDir = path.join(resRoot, 'drawable');
const bannerPath = path.join(drawableDir, 'tv_banner.xml');

// 1. Copy unique AniSere launcher icon into Android mipmap directories
const brandIcon = path.resolve('public', 'assets', 'anisere-icon.png');
if (fs.existsSync(brandIcon)) {
  const mipmaps = ['mipmap-mdpi', 'mipmap-hdpi', 'mipmap-xhdpi', 'mipmap-xxhdpi', 'mipmap-xxxhdpi'];
  for (const dir of mipmaps) {
    const targetDir = path.join(resRoot, dir);
    fs.mkdirSync(targetDir, { recursive: true });
    for (const name of ['ic_launcher.png', 'ic_launcher_round.png', 'ic_launcher_foreground.png']) {
      fs.copyFileSync(brandIcon, path.join(targetDir, name));
    }
  }
  const bgPath = path.join(resRoot, 'values', 'ic_launcher_background.xml');
  if (fs.existsSync(path.dirname(bgPath))) {
    fs.writeFileSync(
      bgPath,
      `<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">#090B10</color>\n</resources>\n`,
      'utf8'
    );
  }
  const anydpiDir = path.join(resRoot, 'mipmap-anydpi-v26');
  fs.mkdirSync(anydpiDir, { recursive: true });
  const adaptiveXml = `<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
`;
  fs.writeFileSync(path.join(anydpiDir, 'ic_launcher.xml'), adaptiveXml, 'utf8');
  fs.writeFileSync(path.join(anydpiDir, 'ic_launcher_round.xml'), adaptiveXml, 'utf8');
  console.log('Copied unique AniSere icon to Android launcher mipmaps.');
}

// 2. Write crisp vector Android TV home-screen banner (320x180 ratio)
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

// 3. Patch AndroidManifest.xml for Android TV Leanback + D-pad + cleartext BDIX + fullscreen
if (fs.existsSync(manifestPath)) {
  let manifest = fs.readFileSync(manifestPath, 'utf8');

  if (!manifest.includes('android.software.leanback')) {
    manifest = manifest.replace(
      '<application',
      `    <uses-feature android:name="android.software.leanback" android:required="false" />\n    <uses-feature android:name="android.hardware.touchscreen" android:required="false" />\n    <uses-permission android:name="android.permission.INTERNET" />\n    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE" />\n    <uses-permission android:name="android.permission.WAKE_LOCK" />\n\n    <application`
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

// 4. Patch app/build.gradle applicationId for separate Mobile & TV APKs
if (fs.existsSync(gradlePath)) {
  let gradle = fs.readFileSync(gradlePath, 'utf8');
  const targetAppId = isTv ? 'com.anisere.anisere.tv' : 'com.anisere.anisere';
  gradle = gradle.replace(/applicationId\s+["'][^"']+["']/, `applicationId "${targetAppId}"`);
  fs.writeFileSync(gradlePath, gradle, 'utf8');
  console.log(`Set applicationId=${targetAppId}`);
}

// 5. Patch strings.xml app name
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

// 6. Enhance MainActivity for smart Back gesture/D-pad navigation, native ad-blocker & WebView media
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

import android.net.Uri;
import android.os.Bundle;
import android.view.KeyEvent;
import android.webkit.ValueCallback;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import androidx.activity.OnBackPressedCallback;
import com.getcapacitor.BridgeActivity;
import com.getcapacitor.BridgeWebViewClient;
import java.io.ByteArrayInputStream;
import java.util.Arrays;
import java.util.List;

public class MainActivity extends BridgeActivity {
  private static final List<String> AD_DOMAINS = Arrays.asList(
    "doubleclick.net", "googlesyndication.com", "googleadservices.com",
    "popads.net", "popcash.net", "propellerads.com", "exoclick.com",
    "exosrv.com", "juicyads.com", "trafficjunky.net", "adsterra.com",
    "highperformanceformat.com", "effectivegatecpm.com", "profitablecpmrate.com",
    "adnxs.com", "taboola.com", "outbrain.com", "mgid.com", "revcontent.com",
    "clickadu.com", "hilltopads.net", "monetag.com", "onclickalgo.com",
    "alwingulla.com", "pushwelcome.com", "notifpush.com", "a-ads.com",
    "bidvertiser.com", "infolinks.com", "yllix.com", "ad-maven.com",
    "admaven.com", "bet365.com", "1xbet.com", "melbet.com", "mostbet.com",
    "22bet.com", "linebet.com", "histats.com", "whos.amung.us",
    "tsyndicate.com", "realsrv.com", "magsrv.com", "acscdn.com",
    "wpadmngr.com", "onclckmn.com", "onclckvd.com", "pemsrv.com",
    "go.oclasrv.com", "go.mnaspm.com", "chaturbate.com", "stripchat.com",
    "bongacams.com", "cam4.com", "scorecardresearch.com", "quantserve.com"
  );

  private static boolean isAdHost(String url) {
    if (url == null) return false;
    String lower = url.toLowerCase();
    for (String domain : AD_DOMAINS) {
      if (lower.contains(domain)) return true;
    }
    return false;
  }

  private void dispatchSmartBack() {
    if (this.bridge != null && this.bridge.getWebView() != null) {
      WebView wv = this.bridge.getWebView();
      wv.evaluateJavascript(
        "(function(){try{return window.__anisereHandleBack ? String(window.__anisereHandleBack()) : 'false';}catch(e){return 'false';}})()",
        new ValueCallback<String>() {
          @Override
          public void onReceiveValue(String value) {
            boolean handled = value != null && value.replace("\\"", "").equals("true");
            if (!handled) {
              if (wv.canGoBack()) {
                wv.goBack();
              } else {
                finish();
              }
            }
          }
        }
      );
    } else {
      finish();
    }
  }

  @Override
  public void onCreate(Bundle savedInstanceState) {
    super.onCreate(savedInstanceState);

    getOnBackPressedDispatcher().addCallback(this, new OnBackPressedCallback(true) {
      @Override
      public void handleOnBackPressed() {
        dispatchSmartBack();
      }
    });

    if (this.bridge != null && this.bridge.getWebView() != null) {
      WebView wv = this.bridge.getWebView();
      WebSettings settings = wv.getSettings();
      settings.setJavaScriptEnabled(true);
      settings.setDomStorageEnabled(true);
      settings.setDatabaseEnabled(true);
      settings.setMediaPlaybackRequiresUserGesture(false);
      settings.setMixedContentMode(WebSettings.MIXED_CONTENT_ALWAYS_ALLOW);
      settings.setJavaScriptCanOpenWindowsAutomatically(false);
      settings.setSupportMultipleWindows(false);
      settings.setUseWideViewPort(true);
      settings.setLoadWithOverviewMode(true);

      wv.setWebViewClient(new BridgeWebViewClient(this.bridge) {
        @Override
        public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
          Uri uri = request.getUrl();
          if (uri != null && isAdHost(uri.toString())) {
            return new WebResourceResponse("text/plain", "UTF-8", new ByteArrayInputStream(new byte[0]));
          }
          return super.shouldInterceptRequest(view, request);
        }

        @Override
        public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
          Uri uri = request.getUrl();
          if (uri != null && isAdHost(uri.toString())) {
            return true;
          }
          return super.shouldOverrideUrlLoading(view, request);
        }
      });

      wv.setFocusable(true);
      wv.setFocusableInTouchMode(true);
      wv.requestFocus();
    }
  }

  @Override
  public boolean onKeyDown(int keyCode, KeyEvent event) {
    if (keyCode == KeyEvent.KEYCODE_BACK) {
      dispatchSmartBack();
      return true;
    }
    return super.onKeyDown(keyCode, event);
  }
}
`;
  fs.writeFileSync(activityPath, javaSource, 'utf8');
  console.log(
    'Updated MainActivity.java with smart Back gesture, custom icon & native ad-blocker.'
  );
}
