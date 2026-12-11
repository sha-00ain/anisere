// JavaScript run inside embedded provider pages (shared by the Android/iOS and Windows views).

/// Runs on every page start: blocks pop-ups, service workers and DRM key requests. Without DRM
/// the embedded players fall back to plain streams, which the system WebView can play.
const String embedPageStartScript = '''
(function () {
  try {
    window.open = function () { return null; };
    if (navigator) {
      if (navigator.serviceWorker) {
        navigator.serviceWorker.register = function () { return Promise.reject('blocked'); };
      }
      if (navigator.requestMediaKeySystemAccess) {
        navigator.requestMediaKeySystemAccess = function () {
          return Promise.reject(new DOMException('Unsupported', 'NotSupportedError'));
        };
      }
    }
    if (window.HTMLMediaElement && HTMLMediaElement.prototype) {
      HTMLMediaElement.prototype.setMediaKeys = function () { return Promise.resolve(); };
    }
  } catch (e) {}
})();
''';

/// Runs when the page has loaded: starts the video, and falls back to muted playback when the
/// browser refuses sound.
const String embedAutoplayScript = '''
(function () {
  try {
    window.open = function () { return null; };
    document.querySelectorAll('video').forEach(function (v) {
      try {
        var p = v.play();
        if (p && p.catch) {
          p.catch(function () { try { v.muted = true; v.play(); } catch (e) {} });
        }
      } catch (e) {}
    });
    var btn = document.querySelector('.jw-icon-playback, .plyr__control--overlaid, button[aria-label*="Play" i]');
    if (btn) { try { btn.click(); } catch (e) {} }
  } catch (e) {}
})();
''';

/// Answers `bad` when the page is empty or an error page (a title the server does not have).
const String embedCheckScript = '''
(function () {
  try {
    if (document.querySelectorAll('video,iframe,canvas,embed,object').length > 0) { return 'ok'; }
    var t = ((document.body && document.body.innerText) || '').toLowerCase().trim();
    // Only an error page that says so is "bad". A page with little text may still be a player
    // that draws itself after a while, so it is kept.
    if (/(404|not found|no results|unavailable|does not exist|doesn.t exist)/.test(t) && t.length < 400) {
      return 'bad';
    }
    return 'ok';
  } catch (e) { return 'ok'; }
})();
''';
