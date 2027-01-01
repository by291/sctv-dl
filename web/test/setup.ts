import '@testing-library/jest-dom/vitest';

// jsdom omits ResizeObserver, IntersectionObserver, and window.matchMedia,
// which Ark UI Popover (`@floating-ui/dom`) and Embla Carousel depend on.
if (typeof globalThis.ResizeObserver === 'undefined') {
  globalThis.ResizeObserver = class ResizeObserver {
    observe() {}
    unobserve() {}
    disconnect() {}
  };
}

if (typeof globalThis.IntersectionObserver === 'undefined') {
  globalThis.IntersectionObserver = class IntersectionObserver {
    readonly root = null;
    readonly rootMargin = '';
    readonly scrollMargin = '';
    readonly thresholds: readonly number[] = [];
    observe() {}
    unobserve() {}
    disconnect() {}
    takeRecords(): IntersectionObserverEntry[] {
      return [];
    }
  };
}

if (typeof window !== 'undefined' && typeof window.matchMedia !== 'function') {
  Object.defineProperty(window, 'matchMedia', {
    writable: true,
    configurable: true,
    value: (query: string) => ({
      matches: false,
      media: query,
      onchange: null,
      addListener: () => {},
      removeListener: () => {},
      addEventListener: () => {},
      removeEventListener: () => {},
      dispatchEvent: () => false,
    }),
  });
}

if (typeof window !== 'undefined') {
  Object.defineProperty(window, 'scrollTo', {
    writable: true,
    configurable: true,
    value: () => {},
  });

  // jsdom's track list stubs on `HTMLMediaElement` omit EventTarget methods
  // that `media-chrome`'s MediaStore subscribes to.
  if (typeof HTMLMediaElement !== 'undefined') {
    const sampleVideo = document.createElement('video') as unknown as Record<string, unknown>;
    for (const trackProp of ['textTracks', 'audioTracks', 'videoTracks']) {
      const value = sampleVideo[trackProp] as { addEventListener?: unknown } | undefined;
      if (value && typeof value.addEventListener !== 'function') {
        Object.defineProperty(HTMLMediaElement.prototype, trackProp, {
          configurable: true,
          get() {
            return {
              length: 0,
              [Symbol.iterator]: () => [][Symbol.iterator](),
              addEventListener: () => {},
              removeEventListener: () => {},
              dispatchEvent: () => false,
            };
          },
        });
      }
    }
  }
}
