import { useEffect } from 'react';

const FOCUSABLE_SELECTOR = [
  'a[href]',
  'button:not(:disabled)',
  'input:not(:disabled):not([type="hidden"])',
  'select:not(:disabled)',
  'textarea:not(:disabled)',
  '[role="button"]',
  '[tabindex]:not([tabindex="-1"])',
].join(',');

type Direction = 'up' | 'down' | 'left' | 'right';

function isVisible(el: HTMLElement): boolean {
  const style = window.getComputedStyle(el);
  if (style.display === 'none' || style.visibility === 'hidden' || style.opacity === '0') {
    return false;
  }
  const rect = el.getBoundingClientRect();
  return rect.width > 1 && rect.height > 1;
}

function getActiveScope(): HTMLElement {
  // Scope D-pad navigation to topmost open modal/dialog if present
  const modals = Array.from(
    document.querySelectorAll<HTMLElement>('[role="dialog"], .fixed.inset-0.z-50')
  ).filter(isVisible);
  if (modals.length > 0) {
    return modals[modals.length - 1];
  }
  return document.body;
}

function getFocusableElements(scope: HTMLElement): HTMLElement[] {
  return Array.from(scope.querySelectorAll<HTMLElement>(FOCUSABLE_SELECTOR)).filter(
    (el) => isVisible(el) && el.getAttribute('aria-hidden') !== 'true'
  );
}

function findNextFocusable(current: HTMLElement, dir: Direction, candidates: HTMLElement[]): HTMLElement | null {
  const from = current.getBoundingClientRect();
  const fx = from.left + from.width / 2;
  const fy = from.top + from.height / 2;

  let bestEl: HTMLElement | null = null;
  let bestScore = Infinity;

  for (const el of candidates) {
    if (el === current) continue;
    const to = el.getBoundingClientRect();
    const tx = to.left + to.width / 2;
    const ty = to.top + to.height / 2;
    const dx = tx - fx;
    const dy = ty - fy;

    let primary = 0;
    let secondary = 0;

    if (dir === 'right') {
      if (dx <= 4) continue;
      primary = dx;
      secondary = Math.abs(dy);
    } else if (dir === 'left') {
      if (dx >= -4) continue;
      primary = -dx;
      secondary = Math.abs(dy);
    } else if (dir === 'down') {
      if (dy <= 4) continue;
      primary = dy;
      secondary = Math.abs(dx);
    } else {
      if (dy >= -4) continue;
      primary = -dy;
      secondary = Math.abs(dx);
    }

    // Strongly favor aligned rows/columns so remote navigation feels natural on TV grids
    const score = primary + secondary * 2.4;
    if (score < bestScore) {
      bestScore = score;
      bestEl = el;
    }
  }

  return bestEl;
}

/**
 * Spatial D-pad / Android TV remote navigation controller.
 * Works alongside mouse & touch so every button, card, tab, and input
 * can be browsed, scrolled, clicked, and exited using only a TV remote.
 */
export function TvNavigation() {
  useEffect(() => {
    const onPointer = () => {
      document.body.classList.remove('tv-mode');
    };

    const onKeyDown = (e: KeyboardEvent) => {
      const key = e.key;
      const isArrow =
        key === 'ArrowUp' ||
        key === 'ArrowDown' ||
        key === 'ArrowLeft' ||
        key === 'ArrowRight';
      const isBack = key === 'Escape' || key === 'GoBack' || key === 'BrowserBack';
      const isOk = key === 'Enter' || key === 'NumpadEnter' || key === 'Select';

      if (isArrow || isOk || isBack) {
        document.body.classList.add('tv-mode');
      }

      const active = document.activeElement instanceof HTMLElement ? document.activeElement : null;
      const scope = getActiveScope();

      // Handle Back / Escape on Android TV remotes cleanly
      if (isBack) {
        if (active && (active.tagName === 'INPUT' || active.tagName === 'TEXTAREA')) {
          active.blur();
          return;
        }
        const closeBtn = scope.querySelector<HTMLElement>(
          'button[aria-label="Close"], button[aria-label="Back"], button[data-tv-back="true"]'
        );
        if (closeBtn && isVisible(closeBtn)) {
          e.preventDefault();
          closeBtn.click();
        }
        return;
      }

      // Let <video> or <select> keep native arrows unless leaving them
      if (active && active.tagName === 'VIDEO' && (key === 'ArrowLeft' || key === 'ArrowRight')) {
        return;
      }
      if (active && active.tagName === 'SELECT' && (key === 'ArrowUp' || key === 'ArrowDown')) {
        return;
      }

      // Let text inputs keep left/right caret movement when typing
      if (
        active &&
        (active.tagName === 'INPUT' || active.tagName === 'TEXTAREA') &&
        (key === 'ArrowLeft' || key === 'ArrowRight')
      ) {
        const input = active as HTMLInputElement;
        if (input.type !== 'button' && input.type !== 'checkbox' && input.type !== 'radio') {
          const valLen = input.value?.length ?? 0;
          if (valLen > 0) return;
        }
      }

      if (isArrow) {
        const candidates = getFocusableElements(scope);
        if (candidates.length === 0) return;

        if (!active || active === document.body || !scope.contains(active)) {
          e.preventDefault();
          const first = candidates[0];
          first.focus({ preventScroll: true });
          first.scrollIntoView({ block: 'nearest', inline: 'nearest', behavior: 'smooth' });
          return;
        }

        const dir: Direction =
          key === 'ArrowUp'
            ? 'up'
            : key === 'ArrowDown'
              ? 'down'
              : key === 'ArrowLeft'
                ? 'left'
                : 'right';

        const next = findNextFocusable(active, dir, candidates);
        if (next) {
          e.preventDefault();
          next.focus({ preventScroll: true });
          next.scrollIntoView({ block: 'nearest', inline: 'nearest', behavior: 'smooth' });
        }
        return;
      }

      // Treat DPAD_CENTER / Select / Enter on custom role="button" elements as click
      if (isOk && active && active.getAttribute('role') === 'button') {
        e.preventDefault();
        active.click();
      }
    };

    window.addEventListener('keydown', onKeyDown, true);
    window.addEventListener('mousemove', onPointer, { passive: true });
    window.addEventListener('pointerdown', onPointer, { passive: true });

    return () => {
      window.removeEventListener('keydown', onKeyDown, true);
      window.removeEventListener('mousemove', onPointer);
      window.removeEventListener('pointerdown', onPointer);
    };
  }, []);

  return null;
}
