(() => {
  const DISMISS_KEY = 'atende_pwa_install_dismissed_v3';
  let deferredPrompt = null;

  const isStandalone = () => {
    try {
      if (window.matchMedia('(display-mode: standalone)').matches) return true;
      if (window.matchMedia('(display-mode: fullscreen)').matches) return true;
      if (window.navigator.standalone === true) return true;
    } catch (_) {}
    return false;
  };

  const isIos = () => /iphone|ipad|ipod/i.test(navigator.userAgent || '');
  const isMobile = () => {
    try {
      return window.matchMedia('(max-width: 920px)').matches ||
        /android|iphone|ipad|ipod|mobile/i.test(navigator.userAgent || '');
    } catch (_) {
      return /android|iphone|ipad|ipod|mobile/i.test(navigator.userAgent || '');
    }
  };

  window.addEventListener('beforeinstallprompt', (event) => {
    event.preventDefault();
    deferredPrompt = event;
    window.dispatchEvent(new CustomEvent('atende-pwa-prompt-available'));
  });

  window.addEventListener('appinstalled', () => {
    deferredPrompt = null;
    try { localStorage.removeItem(DISMISS_KEY); } catch (_) {}
    window.dispatchEvent(new CustomEvent('atende-pwa-installed'));
  });

  window.AtendePwa = {
    isStandalone,
    isIos,
    isMobile,
    canNativeInstall: () => !!deferredPrompt,
    wasDismissed: () => {
      try { return localStorage.getItem(DISMISS_KEY) === '1'; } catch (_) { return false; }
    },
    dismiss: () => {
      try { localStorage.setItem(DISMISS_KEY, '1'); } catch (_) {}
    },
    promptInstall: async () => {
      if (!deferredPrompt) return { ok: false, outcome: 'unavailable' };
      const promptEvent = deferredPrompt;
      deferredPrompt = null;
      promptEvent.prompt();
      const choice = await promptEvent.userChoice;
      return { ok: choice.outcome === 'accepted', outcome: choice.outcome };
    },
  };
})();
