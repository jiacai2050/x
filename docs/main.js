(() => {
  const root = document.documentElement;
  const THEME_KEY = 'jiacai-theme';
  const darkMedia = window.matchMedia('(prefers-color-scheme: dark)');

  const getSystemTheme = () => (darkMedia.matches ? 'dark' : 'light');

  const getSavedTheme = () => {
    try {
      const saved = localStorage.getItem(THEME_KEY);
      if (saved === 'light' || saved === 'dark') return saved;
    } catch (_) {
      // Ignore storage restrictions
    }
    return null;
  };

  const syncToggleLabel = (effectiveTheme) => {
    const btn = document.getElementById('theme-toggle');
    if (btn) {
      const next = effectiveTheme === 'dark' ? 'light' : 'dark';
      btn.setAttribute('aria-label', `Switch to ${next} theme`);
      btn.setAttribute('title', `Switch to ${next} theme`);
    }
  };

  const applyTheme = (savedTheme) => {
    if (savedTheme === 'light' || savedTheme === 'dark') {
      root.setAttribute('data-theme', savedTheme);
      syncToggleLabel(savedTheme);
    } else {
      root.removeAttribute('data-theme');
      syncToggleLabel(getSystemTheme());
    }
  };

  applyTheme(getSavedTheme());

  darkMedia.addEventListener('change', () => {
    if (!getSavedTheme()) {
      applyTheme(null);
    }
  });

  const themeToggle = document.getElementById('theme-toggle');
  if (themeToggle) {
    themeToggle.addEventListener('click', () => {
      const effective = root.getAttribute('data-theme') || getSystemTheme();
      const next = effective === 'dark' ? 'light' : 'dark';
      const system = getSystemTheme();

      if (next === system) {
        applyTheme(null);
        try {
          localStorage.removeItem(THEME_KEY);
        } catch (_) {}
      } else {
        applyTheme(next);
        try {
          localStorage.setItem(THEME_KEY, next);
        } catch (_) {}
      }
    });
  }

  // Header surface separation on scroll
  const nav = document.getElementById('site-nav');
  if (nav && !nav.classList.contains('is-solid')) {
    const syncNavState = () => {
      nav.classList.toggle('is-scrolled', window.scrollY > 24);
    };
    syncNavState();
    window.addEventListener('scroll', syncNavState, { passive: true });
  }

  // Segmented category filter for docs/index.html
  const tabs = Array.from(document.querySelectorAll('[data-project-tab]'));
  const rows = Array.from(document.querySelectorAll('[data-project-category]'));
  const countEl = document.getElementById('project-count');

  if (tabs.length > 0 && rows.length > 0) {
    const activateFilter = (category) => {
      let visible = 0;
      rows.forEach((row) => {
        const matches = category === 'all' || row.dataset.projectCategory === category;
        row.hidden = !matches;
        if (matches) visible += 1;
      });

      tabs.forEach((tab) => {
        const selected = tab.dataset.projectTab === category;
        tab.setAttribute('aria-selected', String(selected));
        tab.setAttribute('tabindex', selected ? '0' : '-1');
      });

      if (countEl) {
        countEl.textContent = `${visible} ${visible === 1 ? 'project' : 'projects'}`;
      }
    };

    tabs.forEach((tab, index) => {
      tab.addEventListener('click', () => activateFilter(tab.dataset.projectTab));
      tab.addEventListener('keydown', (event) => {
        if (event.key !== 'ArrowRight' && event.key !== 'ArrowLeft') return;
        event.preventDefault();
        const step = event.key === 'ArrowRight' ? 1 : -1;
        const nextTab = tabs[(index + step + tabs.length) % tabs.length];
        nextTab.focus();
        activateFilter(nextTab.dataset.projectTab);
      });
    });
  }

  // Copy buttons for any code panel
  document.querySelectorAll('[data-copy-target]').forEach((btn) => {
    btn.addEventListener('click', async () => {
      const target = document.getElementById(btn.dataset.copyTarget);
      if (!target) return;
      try {
        await navigator.clipboard.writeText(target.textContent || '');
        const original = btn.textContent;
        btn.textContent = 'Copied';
        window.setTimeout(() => {
          btn.textContent = original;
        }, 1600);
      } catch (_) {
        btn.textContent = 'Failed';
      }
    });
  });
})();
