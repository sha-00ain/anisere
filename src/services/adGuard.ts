/**
 * Shared ad/popunder/tracker domain list + safe popup shield.
 * NOTE: We intentionally DO NOT set the HTML iframe `sandbox` attribute because
 * players such as VidNest, VidLink, Videasy, etc. detect `sandbox` and block playback
 * with "Please Disable Sandbox". Instead, Android/TV and Tauri PC block these ad
 * domains and popups natively at the WebView / OS layer.
 */
export const AD_DOMAIN_PATTERNS: string[] = [
  'doubleclick.net',
  'googlesyndication.com',
  'googleadservices.com',
  'adservice.google.',
  'pagead2.googlesyndication.com',
  'popads.net',
  'popcash.net',
  'propellerads.com',
  'exoclick.com',
  'exosrv.com',
  'juicyads.com',
  'trafficjunky.net',
  'adsterra.com',
  'highperformanceformat.com',
  'effectivegatecpm.com',
  'profitablecpmrate.com',
  'adnxs.com',
  'taboola.com',
  'outbrain.com',
  'mgid.com',
  'revcontent.com',
  'clickadu.com',
  'hilltopads.net',
  'monetag.com',
  'onclickalgo.com',
  'alwingulla.com',
  'pushwelcome.com',
  'notifpush.com',
  'a-ads.com',
  'bidvertiser.com',
  'chitika.net',
  'infolinks.com',
  'yllix.com',
  'ero-advertising.com',
  'ad-maven.com',
  'admaven.com',
  'bet365.com',
  '1xbet.com',
  'melbet.com',
  'mostbet.com',
  '22bet.com',
  'linebet.com',
  'histats.com',
  'whos.amung.us',
  'tsyndicate.com',
  'realsrv.com',
  'magsrv.com',
  'acscdn.com',
  'bvtpk.com',
  'wpadmngr.com',
  'd2v5g2f5z6t7.cloudfront.net',
  'syndication.realsrv.com',
  'syndication.exosrv.com',
  's.adroll.com',
  'scorecardresearch.com',
  'quantserve.com',
  'hotjar.com',
  'yandex.ru/metrika',
  'mc.yandex.ru',
  'onclckmn.com',
  'onclckvd.com',
  'pemsrv.com',
  'go.oclasrv.com',
  'go.mnaspm.com',
  'creative.mnaspm.com',
  'chaturbate.com',
  'stripchat.com',
  'bongacams.com',
  'cam4.com',
];

export function isAdUrl(url: string): boolean {
  const lower = url.toLowerCase();
  return AD_DOMAIN_PATTERNS.some((pattern) => lower.includes(pattern));
}

let originalWindowOpen: typeof window.open | null = null;
let popupShieldInstalled = false;

export function setInAppPopupShield(enabled: boolean): void {
  if (typeof window === 'undefined') return;
  if (!originalWindowOpen) {
    originalWindowOpen = window.open.bind(window);
  }
  if (enabled && !popupShieldInstalled) {
    popupShieldInstalled = true;
    window.open = ((url?: string | URL, target?: string, features?: string) => {
      const str = typeof url === 'string' ? url : url?.toString() || '';
      if (!str || isAdUrl(str)) {
        return null;
      }
      // Allow explicit safe user-initiated links only when not an ad/popunder
      if (target === '_blank' && /aethryon-labs|github\.com|workers\.dev/i.test(str)) {
        return originalWindowOpen?.(url, target, features) ?? null;
      }
      return null;
    }) as typeof window.open;
  } else if (!enabled && popupShieldInstalled && originalWindowOpen) {
    window.open = originalWindowOpen;
    popupShieldInstalled = false;
  }
}
