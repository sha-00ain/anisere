import React, { useEffect, useRef, useState } from 'react';
import {
  Bookmark,
  ChevronLeft,
  ChevronRight,
  DownloadCloud,
  Film,
  HardDrive,
  Home,
  LifeBuoy,
  Radio,
  Search,
  Settings,
} from 'lucide-react';
import anisereIcon from '../assets/anisere-icon.png';
import { useApp } from '../context/AppContext';
import {
  getCurrentAusLinks,
  hasSeenWelcome,
  markWelcomeSeen,
  openSafeExternalUrl,
  refreshAusLinks,
} from '../services/ausLinks';
import type { ActiveTab } from '../types/models';
import { BdixScreen } from './BdixScreen';
import { DetailsScreen } from './DetailsScreen';
import { DownloadsScreen } from './DownloadsScreen';
import { DramaScreen } from './DramaScreen';
import { HomeScreen } from './HomeScreen';
import { LibraryScreen } from './LibraryScreen';
import { LiveTvScreen } from './LiveTvScreen';
import { PlayerScreen } from './PlayerScreen';
import { ProviderDirectoryScreen } from './ProviderDirectoryScreen';
import { SearchScreen } from './SearchScreen';
import { SettingsScreen } from './SettingsScreen';
import { SourcePlayerScreen } from './SourcePlayerScreen';
import { TorrentsScreen } from './TorrentsScreen';
import { QuickSearchModal } from './modals/QuickSearchModal';
import { WelcomeModal } from './modals/WelcomeModal';

interface NavItem {
  id: ActiveTab;
  label: string;
  icon: React.ComponentType<{ className?: string }>;
}

const SIDEBAR_TABS: NavItem[] = [
  { id: 'home', label: 'Home', icon: Home },
  { id: 'search', label: 'Search', icon: Search },
  { id: 'drama', label: 'Drama', icon: Film },
  { id: 'live_tv', label: 'Live TV', icon: Radio },
  { id: 'library', label: 'Library', icon: Bookmark },
  { id: 'bdix', label: 'BDIX', icon: HardDrive },
  { id: 'torrents', label: 'Torrents', icon: DownloadCloud },
];

const MOBILE_TABS: NavItem[] = SIDEBAR_TABS.slice(0, 5);

export function MainShell() {
  const {
    appVersion,
    activeTab,
    setActiveTab,
    navigateBack,
    quickSearchOpen,
    setQuickSearchOpen,
    overlayStack,
    popOverlay,
    pushOverlay,
    toastMessage,
    showToast,
  } = useApp();
  const [expanded, setExpanded] = useState(true);
  const [showWelcome, setShowWelcome] = useState(() => !hasSeenWelcome());

  const swipeStartRef = useRef<{ x: number; y: number } | null>(null);
  const skipSwipeRef = useRef(false);
  const navigateBackRef = useRef(navigateBack);
  navigateBackRef.current = navigateBack;
  const quickSearchOpenRef = useRef(quickSearchOpen);
  quickSearchOpenRef.current = quickSearchOpen;

  useEffect(() => {
    void refreshAusLinks();
  }, []);

  // PC / Desktop / Web Back navigation: Escape, Alt+Left, Mouse Back button, Browser history popstate
  useEffect(() => {
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.altKey && e.key === 'ArrowLeft') {
        if (navigateBackRef.current()) {
          e.preventDefault();
        }
        return;
      }
      if (e.key === 'Escape') {
        const tag = (document.activeElement?.tagName || '').toLowerCase();
        // Let Escape close QuickSearchModal or overlays immediately
        if (tag === 'input' || tag === 'textarea' || tag === 'select') {
          if (quickSearchOpenRef.current) {
            e.preventDefault();
            setQuickSearchOpen(false);
          }
          return;
        }
        if (navigateBackRef.current()) {
          e.preventDefault();
        }
      }
    };

    const onMouseUp = (e: MouseEvent) => {
      if (e.button === 3 && navigateBackRef.current()) {
        e.preventDefault();
      }
    };

    // Keep one sentinel entry in browser history so Back button/gesture navigates inside app
    try {
      window.history.replaceState({ anisereRoot: true }, '');
      window.history.pushState({ anisereApp: true }, '');
    } catch {
      // ignore if restricted
    }

    const onPopState = () => {
      const handled = navigateBackRef.current();
      if (handled) {
        try {
          window.history.pushState({ anisereApp: true }, '');
        } catch {
          // ignore
        }
      }
    };

    window.addEventListener('keydown', onKeyDown);
    window.addEventListener('mouseup', onMouseUp);
    window.addEventListener('popstate', onPopState);
    return () => {
      window.removeEventListener('keydown', onKeyDown);
      window.removeEventListener('mouseup', onMouseUp);
      window.removeEventListener('popstate', onPopState);
    };
  }, [setQuickSearchOpen]);

  // Swipe left/right on empty page area to switch tabs on Android / touch devices
  const handleMainTouchStart = (e: React.TouchEvent<HTMLElement>) => {
    if (overlayStack.length > 0 || quickSearchOpen) {
      skipSwipeRef.current = true;
      return;
    }
    const target = e.target as HTMLElement | null;
    if (
      target &&
      target.closest(
        '[data-no-tab-swipe="true"], .overflow-x-auto, input, textarea, select, video, iframe, [role="slider"]'
      )
    ) {
      skipSwipeRef.current = true;
      return;
    }
    skipSwipeRef.current = false;
    const t = e.touches[0];
    if (t) swipeStartRef.current = { x: t.clientX, y: t.clientY };
  };

  const handleMainTouchEnd = (e: React.TouchEvent<HTMLElement>) => {
    const start = swipeStartRef.current;
    swipeStartRef.current = null;
    if (skipSwipeRef.current || !start || overlayStack.length > 0 || quickSearchOpen) return;
    const t = e.changedTouches[0];
    if (!t) return;
    const dx = t.clientX - start.x;
    const dy = t.clientY - start.y;
    if (Math.abs(dx) >= 72 && Math.abs(dx) > Math.abs(dy) * 1.6) {
      const list = MOBILE_TABS;
      const idx = list.findIndex((item) => item.id === activeTab);
      if (idx === -1) return;
      if (dx < 0 && idx < list.length - 1) {
        setActiveTab(list[idx + 1].id);
      } else if (dx > 0 && idx > 0) {
        setActiveTab(list[idx - 1].id);
      }
    }
  };

  const handleOpenSupport = () => {
    const ok = openSafeExternalUrl(getCurrentAusLinks().support_url);
    if (!ok) showToast('Could not open Support link.');
  };

  const handleWelcomeDone = () => {
    markWelcomeSeen();
    setShowWelcome(false);
  };

  const topOverlay = overlayStack.length > 0 ? overlayStack[overlayStack.length - 1] : null;
  const isSettingsOpen = topOverlay?.type === 'settings';

  const renderTab = () => {
    switch (activeTab) {
      case 'home':
        return <HomeScreen />;
      case 'search':
        return <SearchScreen />;
      case 'drama':
        return <DramaScreen />;
      case 'live_tv':
        return <LiveTvScreen />;
      case 'library':
        return <LibraryScreen />;
      case 'bdix':
        return <BdixScreen />;
      case 'torrents':
        return <TorrentsScreen />;
      default:
        return <HomeScreen />;
    }
  };

  const renderOverlay = () => {
    if (!topOverlay) return null;
    switch (topOverlay.type) {
      case 'details':
        return <DetailsScreen media={topOverlay.media} onBack={popOverlay} />;
      case 'source_player':
        return <SourcePlayerScreen media={topOverlay.media} onBack={popOverlay} />;
      case 'player':
        return <PlayerScreen source={topOverlay.source} onBack={popOverlay} />;
      case 'downloads':
        return <DownloadsScreen initialTab={topOverlay.initialTab} onBack={popOverlay} />;
      case 'settings':
        return <SettingsScreen onBack={popOverlay} />;
      case 'providers':
        return <ProviderDirectoryScreen onBack={popOverlay} />;
      default:
        return null;
    }
  };

  return (
    <div className="flex h-dvh w-full overflow-hidden bg-[#090B10] text-[#F4F5F7]">
      {/* Desktop collapsible sidebar rail */}
      <aside
        className={`hidden shrink-0 flex-col border-r border-[#2A3342]/70 bg-[#141821] transition-all duration-200 min-[900px]:flex ${
          expanded ? 'w-[220px]' : 'w-[76px]'
        }`}
      >
        <div
          className={`flex h-16 items-center border-b border-[#2A3342]/60 ${
            expanded ? 'justify-between px-4' : 'flex-col justify-center gap-1 py-2'
          }`}
        >
          <div className="flex min-w-0 items-center gap-2.5">
            <img
              src={anisereIcon}
              alt="AniSere"
              className="h-8 w-8 shrink-0 rounded-xl object-cover shadow-md"
            />
            {expanded && (
              <span className="truncate text-lg font-extrabold tracking-tight text-[#F4F5F7]">
                AniSere
              </span>
            )}
          </div>
          <button
            type="button"
            title={expanded ? 'Collapse sidebar' : 'Expand sidebar'}
            aria-label={expanded ? 'Collapse sidebar' : 'Expand sidebar'}
            onClick={() => setExpanded((prev) => !prev)}
            className="flex h-8 w-8 shrink-0 items-center justify-center rounded-lg text-[#9AA4B2] transition-colors hover:bg-[#1C2330] hover:text-[#F4F5F7]"
          >
            {expanded ? (
              <ChevronLeft className="h-4 w-4" />
            ) : (
              <ChevronRight className="h-4 w-4" />
            )}
          </button>
        </div>

        <nav className="flex-1 space-y-1 overflow-y-auto px-3 py-4">
          {SIDEBAR_TABS.map(({ id, label, icon: Icon }) => {
            const active = !topOverlay && activeTab === id;
            return (
              <button
                key={id}
                type="button"
                title={!expanded ? label : undefined}
                onClick={() => setActiveTab(id)}
                className={`flex w-full items-center rounded-xl py-2.5 text-sm font-semibold transition-colors ${
                  expanded ? 'gap-3 px-3' : 'justify-center px-2'
                } ${
                  active
                    ? 'bg-[#E5484D]/15 text-[#E5484D]'
                    : 'text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#F4F5F7]'
                }`}
              >
                <Icon className="h-5 w-5 shrink-0" />
                {expanded && <span className="truncate">{label}</span>}
              </button>
            );
          })}
        </nav>

        <div className="space-y-1 border-t border-[#2A3342]/60 px-3 py-3">
          <button
            type="button"
            title={!expanded ? 'Support' : undefined}
            aria-label="Support"
            onClick={handleOpenSupport}
            className={`mb-1 flex w-full items-center rounded-xl border border-[#FFB547]/45 bg-[#FFB547]/15 py-2 text-xs font-bold text-[#FFB547] transition-colors hover:bg-[#FFB547]/25 ${
              expanded ? 'gap-2.5 px-3' : 'justify-center px-2'
            }`}
          >
            <LifeBuoy className="h-4 w-4 shrink-0" />
            {expanded && <span className="truncate">Support</span>}
          </button>

          <button
            type="button"
            title={!expanded ? 'Settings' : undefined}
            onClick={() => {
              if (!isSettingsOpen) pushOverlay({ type: 'settings' });
            }}
            className={`flex w-full items-center rounded-xl py-2.5 text-sm font-semibold transition-colors ${
              expanded ? 'gap-3 px-3' : 'justify-center px-2'
            } ${
              isSettingsOpen
                ? 'bg-[#E5484D]/15 text-[#E5484D]'
                : 'text-[#9AA4B2] hover:bg-[#1C2330] hover:text-[#F4F5F7]'
            }`}
          >
            <Settings className="h-5 w-5 shrink-0" />
            {expanded && <span className="truncate">Settings</span>}
          </button>
        </div>
      </aside>

      {/* Main viewport */}
<<<<<<< HEAD
      <main
        className="relative flex min-w-0 flex-1 flex-col overflow-hidden"
        onTouchStart={handleMainTouchStart}
        onTouchEnd={handleMainTouchEnd}
      >
        <div
          className={`flex-1 overflow-y-auto ${
            topOverlay ? 'pb-0' : 'pb-16 min-[900px]:pb-0'
          }`}
        >
=======
      <main className="relative flex min-w-0 flex-1 flex-col overflow-hidden">
        <div className={`flex-1 overflow-y-auto ${topOverlay ? 'pb-0' : 'pb-16 min-[900px]:pb-0'}`}>
>>>>>>> f3d4ea5793ffa2056cc495035110ffd52889fbb1
          {topOverlay ? renderOverlay() : renderTab()}
        </div>

        {/* Mobile bottom navigation bar */}
        {!topOverlay && (
          <nav className="fixed inset-x-0 bottom-0 z-30 flex min-h-16 items-center justify-around border-t border-[#2A3342]/70 bg-[#141821]/95 px-1 pb-[env(safe-area-inset-bottom)] backdrop-blur-md min-[900px]:hidden">
            {MOBILE_TABS.map(({ id, label, icon: Icon }) => {
              const active = activeTab === id;
              return (
                <button
                  key={id}
                  type="button"
                  onClick={() => setActiveTab(id)}
                  className={`flex flex-1 flex-col items-center justify-center gap-1 py-1 text-[10px] font-semibold transition-colors ${
                    active ? 'text-[#E5484D]' : 'text-[#9AA4B2]'
                  }`}
                >
                  <Icon className="h-5 w-5" />
                  <span>{label}</span>
                </button>
              );
            })}
          </nav>
        )}

        {/* Toast notification */}
        {toastMessage && (
          <div className="pointer-events-none fixed bottom-20 left-1/2 z-50 -translate-x-1/2 min-[900px]:bottom-6">
            <div className="rounded-xl border border-[#2A3342] bg-[#1C2330] px-4 py-2.5 text-xs font-semibold text-[#F4F5F7] shadow-2xl">
              {toastMessage}
            </div>
          </div>
        )}
      </main>

<<<<<<< HEAD
      {quickSearchOpen && (
        <QuickSearchModal onClose={() => setQuickSearchOpen(false)} />
      )}

      {showWelcome && (
        <WelcomeModal appVersion={appVersion} onGetStarted={handleWelcomeDone} />
      )}
=======
      {showWelcome && <WelcomeModal appVersion={appVersion} onGetStarted={handleWelcomeDone} />}
>>>>>>> f3d4ea5793ffa2056cc495035110ffd52889fbb1
    </div>
  );
}
