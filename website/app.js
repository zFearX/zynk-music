(() => {
  const FALLBACK_RELEASES = [
    {
      tag: 'v1.1.0',
      version: '1.1.0',
      title: 'Zynk Music v1.1.0',
      publishedAt: new Date().toISOString(),
      htmlUrl: 'https://github.com/zFearX/zynk-music/releases',
      windowsUrl: 'https://github.com/zFearX/zynk-music/releases/latest',
      windowsName: 'ZynkMusic-Setup-v1.1.0.exe',
      windowsSizeBytes: 0,
      androidUrl: null,
      androidName: null,
      androidSizeBytes: 0,
      notes: [
        '### Novidades',
        '- Perfil completo de Artista/Banda estilo Spotify (banner HD, populares, discografia, artistas parecidos e botão Seguir)',
        '- Aba Buscar repaginada com histórico de cantores/bandas com foto, artistas seguidos e artistas em alta',
        '- Fotos reais dos participantes no Zynk Jam + saída automática quando alguém fecha o app',
        '- Integração com Discord Rich Presence (mostra "Ouvindo Zynk Music" com capa e tempo ao vivo)',
        '- Editar foto e nome do perfil (mesmo logado com Gmail) + menu de botão direito em todo o app',
        '- Novo ícone 100% redondo na barra de tarefas e na janela',
        '### Correções',
        '- Corrigida a exceção ao fechar o aplicativo no Windows',
      ].join('\n'),
    },
  ];

  // Tab navigation with URL hash sync (#visao-geral, #baixar, #instalar-iphone, #patch-notes)
  const HASH_TO_TAB = {
    '#visao-geral': 'overview',
    '#baixar': 'download',
    '#instalar-iphone': 'ios-guide',
    '#patch-notes': 'patch-notes',
  };
  const TAB_TO_HASH = {
    overview: '#visao-geral',
    download: '#baixar',
    'ios-guide': '#instalar-iphone',
    'patch-notes': '#patch-notes',
  };

  function activateTab(tabName, updateHash = true) {
    const valid = ['overview', 'download', 'ios-guide', 'patch-notes'].includes(tabName)
      ? tabName
      : 'overview';

    document.querySelectorAll('.nav-tab').forEach((btn) => {
      btn.classList.toggle('is-active', btn.dataset.tab === valid);
    });
    document.querySelectorAll('.tab-panel').forEach((panel) => {
      panel.classList.toggle('is-active', panel.dataset.panel === valid);
    });

    if (updateHash && TAB_TO_HASH[valid]) {
      history.replaceState(null, '', TAB_TO_HASH[valid]);
    }
    window.scrollTo({ top: 0, behavior: 'instant' });
  }

  document.querySelectorAll('[data-tab]').forEach((btn) => {
    btn.addEventListener('click', () => activateTab(btn.dataset.tab));
  });

  document.querySelectorAll('[data-tab-link]').forEach((el) => {
    el.addEventListener('click', (ev) => {
      const target = el.dataset.tabLink;
      if (target) {
        ev.preventDefault();
        activateTab(target);
      }
    });
  });

  window.addEventListener('hashchange', () => {
    const mapped = HASH_TO_TAB[window.location.hash];
    if (mapped) activateTab(mapped, false);
  });

  if (HASH_TO_TAB[window.location.hash]) {
    activateTab(HASH_TO_TAB[window.location.hash], false);
  }

  // Interactive Theme Switcher inside Hero Mini-App Preview
  const previewWin = document.getElementById('preview-window');
  document.querySelectorAll('[data-set-theme]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const theme = btn.dataset.setTheme;
      if (!previewWin || !theme) return;
      previewWin.dataset.previewTheme = theme;
      document.querySelectorAll('[data-set-theme]').forEach((b) => {
        b.classList.toggle('is-active', b === btn);
      });
    });
  });

  // Formatting helpers
  function escapeHtml(str) {
    return String(str || '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function formatBytes(bytes) {
    if (!bytes || bytes <= 0) return '';
    return `${(bytes / (1024 * 1024)).toFixed(1).replace('.', ',')} MB`;
  }

  function formatDate(iso) {
    if (!iso) return '';
    const d = new Date(iso);
    if (Number.isNaN(d.getTime())) return '';
    return d.toLocaleDateString('pt-BR', {
      day: '2-digit',
      month: 'short',
      year: 'numeric',
    });
  }

  function renderNotesHtml(markdown) {
    const lines = String(markdown || '').split(/\r?\n/);
    let html = '';
    let inList = false;

    const closeList = () => {
      if (inList) {
        html += '</ul>';
        inList = false;
      }
    };

    for (const raw of lines) {
      const t = raw.trim();
      if (!t) {
        closeList();
        continue;
      }
      if (t.startsWith('#')) {
        closeList();
        const heading = t.replace(/^#+\s*/, '');
        html += `<h4>${escapeHtml(heading)}</h4>`;
      } else if (/^[-*•+]\s+/.test(t)) {
        if (!inList) {
          html += '<ul>';
          inList = true;
        }
        const item = t.replace(/^[-*•+]\s+/, '').replace(/\*\*/g, '');
        html += `<li>${escapeHtml(item)}</li>`;
      } else {
        closeList();
        html += `<p>${escapeHtml(t.replace(/\*\*/g, ''))}</p>`;
      }
    }
    closeList();
    return html || '<p>Melhorias de desempenho e correções gerais.</p>';
  }

  function applyReleases(releases) {
    const list = Array.isArray(releases) && releases.length > 0
      ? releases
      : FALLBACK_RELEASES;
    const latest = list[0];

    // Nav & Hero version pills
    const navTag = document.getElementById('nav-latest-tag');
    if (navTag && latest.version) {
      navTag.textContent = `v${latest.version}`;
      navTag.hidden = false;
    }

    const heroReleaseText = document.getElementById('hero-release-text');
    if (heroReleaseText) {
      heroReleaseText.textContent = `Versão v${latest.version} disponível • Ver Patch Notes`;
    }

    // Hero Windows button
    const heroWinBtn = document.getElementById('hero-win-btn');
    const heroWinLabel = document.getElementById('hero-win-label');
    if (heroWinBtn && latest.windowsUrl) {
      heroWinBtn.href = latest.windowsUrl;
    }
    if (heroWinLabel) {
      heroWinLabel.textContent = `Baixar para Windows (v${latest.version})`;
    }

    // Download tab — Windows card
    const winMeta = document.getElementById('win-meta');
    const dlWinBtn = document.getElementById('dl-win-btn');
    const winSize = formatBytes(latest.windowsSizeBytes);
    if (winMeta) {
      winMeta.textContent = `Versão v${latest.version}${winSize ? ` • ${winSize}` : ''}${latest.publishedAt ? ` • Publicada em ${formatDate(latest.publishedAt)}` : ''}`;
    }
    if (dlWinBtn) {
      dlWinBtn.href = latest.windowsUrl || latest.htmlUrl;
      dlWinBtn.textContent = `Baixar Zynk Music v${latest.version} (.exe)`;
    }

    // Download tab — Android card
    const androidMeta = document.getElementById('android-meta');
    const dlAndroidBtn = document.getElementById('dl-android-btn');
    if (latest.androidUrl) {
      const apkSize = formatBytes(latest.androidSizeBytes);
      if (androidMeta) {
        androidMeta.textContent = `Versão v${latest.version}${apkSize ? ` • ${apkSize}` : ''} • Pronto para instalar`;
      }
      if (dlAndroidBtn) {
        dlAndroidBtn.href = latest.androidUrl;
        dlAndroidBtn.textContent = `Baixar APK v${latest.version}`;
        dlAndroidBtn.classList.remove('is-disabled');
      }
    } else {
      if (androidMeta) {
        androidMeta.textContent = 'Build Android (.apk) em preparação — assim que publicada nas Releases, o botão libera automaticamente.';
      }
      if (dlAndroidBtn) {
        dlAndroidBtn.href = latest.htmlUrl;
        dlAndroidBtn.textContent = 'Acompanhar lançamento no GitHub';
      }
    }

    // Download tab — iOS / Web card
    const iosMeta = document.getElementById('ios-meta');
    if (iosMeta && latest.version) {
      iosMeta.textContent = `Versão v${latest.version} • Web App + App nativo (.ipa)`;
    }

    // Patch Notes timeline
    const timeline = document.getElementById('patch-notes-list');
    if (timeline) {
      timeline.innerHTML = list
        .map((rel, idx) => {
          const isLatest = idx === 0;
          const dateText = formatDate(rel.publishedAt);
          const winLink = rel.windowsUrl
            ? `<a class="btn btn-primary btn-sm" href="${escapeHtml(rel.windowsUrl)}">Baixar Windows (${escapeHtml(rel.tag || `v${rel.version}`)})</a>`
            : '';
          const apkLink = rel.androidUrl
            ? `<a class="btn btn-secondary btn-sm" href="${escapeHtml(rel.androidUrl)}">Baixar Android (.apk)</a>`
            : '';
          return `
            <article class="release-card ${isLatest ? 'is-latest' : ''}">
              <div class="release-card-head">
                <div class="release-title-group">
                  <h3>${escapeHtml(rel.title || `Zynk Music v${rel.version}`)}</h3>
                  <span class="ver-badge ${isLatest ? 'latest' : ''}">${isLatest ? `Mais recente • v${escapeHtml(rel.version)}` : `v${escapeHtml(rel.version)}`}</span>
                </div>
                <span class="release-date">${escapeHtml(dateText)}</span>
              </div>
              <div class="release-body">${renderNotesHtml(rel.notes)}</div>
              <div class="release-downloads">
                ${winLink}
                ${apkLink}
                <a class="btn btn-secondary btn-sm" href="${escapeHtml(rel.htmlUrl)}" target="_blank" rel="noopener">Abrir no GitHub</a>
              </div>
            </article>
          `;
        })
        .join('');
    }
  }

  async function loadReleases() {
    try {
      const resp = await fetch('/api/releases');
      if (resp.ok) {
        const data = await resp.json();
        if (data && Array.isArray(data.releases) && data.releases.length > 0) {
          applyReleases(data.releases);
          return;
        }
      }
    } catch (_) {}
    applyReleases(FALLBACK_RELEASES);
  }

  function sendSiteMetricPing() {
    try {
      let cid = localStorage.getItem('zynk_cid_v1');
      if (!cid) {
        cid = 'web_' + Math.random().toString(36).slice(2) + Date.now().toString(36);
        localStorage.setItem('zynk_cid_v1', cid);
      }
      fetch('/api/metrics/ping', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ clientId: cid, platform: 'website', appVersion: 'site' }),
        keepalive: true,
      }).catch(() => {});
    } catch (_) {}
  }

  loadReleases();
  sendSiteMetricPing();
})();
