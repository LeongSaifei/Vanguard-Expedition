(() => {
  const REPO = "LeongSaifei/Duelist-Idle-Expedition";
  const GITHUB_API_LATEST = `https://api.github.com/repos/${REPO}/releases/latest`;
  const RELEASES_PAGE = `https://github.com/${REPO}/releases`;
  let detectedOs = "other";

  function detectPlatform() {
    const ua = (navigator.userAgent || "").toLowerCase();
    const plat = ((navigator.userAgentData && navigator.userAgentData.platform) || navigator.platform || "").toLowerCase();
    if (plat.includes("mac") || ua.includes("macintosh") || ua.includes("mac os")) {
      return "macos";
    }
    if (plat.includes("win") || ua.includes("windows")) {
      return "windows";
    }
    return "other";
  }

  function formatBytes(bytes) {
    if (!Number.isFinite(bytes) || bytes <= 0) return "";
    return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
  }

  function formatDate(iso) {
    if (!iso) return "";
    const d = new Date(iso);
    if (Number.isNaN(d.getTime())) return "";
    const y = d.getFullYear();
    const m = String(d.getMonth() + 1).padStart(2, "0");
    const day = String(d.getDate()).padStart(2, "0");
    return `发布于 ${y}-${m}-${day}`;
  }

  function escapeHtml(text) {
    return String(text)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }

  function formatInline(line) {
    let html = escapeHtml(line);
    html = html.replace(/`([^`]+)`/g, "<code>$1</code>");
    html = html.replace(/\*\*([^*]+)\*\*/g, "<strong>$1</strong>");
    html = html.replace(/(https:\/\/[^\s<]+)/g, '<a href="$1" target="_blank" rel="noopener noreferrer">$1</a>');
    return html;
  }

  function renderNotesMarkdown(rawText) {
    const lines = String(rawText || "").replace(/\r\n/g, "\n").split("\n");
    const blocks = [];
    let listItems = [];

    function flushList() {
      if (listItems.length > 0) {
        blocks.push(`<ul>${listItems.join("")}</ul>`);
        listItems = [];
      }
    }

    for (const raw of lines) {
      const line = raw.trim();
      if (!line) {
        flushList();
        continue;
      }
      if (/^#{1,3}\s+/.test(line)) {
        flushList();
        blocks.push(`<h3>${formatInline(line.replace(/^#{1,3}\s+/, ""))}</h3>`);
      } else if (/^[-*•]\s+/.test(line)) {
        listItems.push(`<li>${formatInline(line.replace(/^[-*•]\s+/, ""))}</li>`);
      } else {
        flushList();
        blocks.push(`<p>${formatInline(line)}</p>`);
      }
    }
    flushList();
    return blocks.join("");
  }

  function switchGuideTab(osKey) {
    const target = osKey === "macos" ? "macos" : "windows";
    for (const key of ["windows", "macos"]) {
      const tab = document.getElementById(`tab-${key}`);
      const pane = document.getElementById(`pane-${key}`);
      const active = key === target;
      if (tab) {
        tab.classList.toggle("active", active);
        tab.setAttribute("aria-selected", active ? "true" : "false");
      }
      if (pane) {
        pane.classList.toggle("hidden", !active);
      }
    }
  }

  function highlightPlatform(os) {
    const osLabel = document.getElementById("detected-os");
    if (os === "windows") {
      osLabel.textContent = "已自动识别你的系统：Windows（绿色免安装，解压即玩）";
    } else if (os === "macos") {
      osLabel.textContent = "已自动识别你的系统：macOS（Apple Silicon & Intel 通用）";
    } else {
      osLabel.textContent = "选择适合你电脑的系统版本，绿色免安装、解压即玩";
    }

    switchGuideTab(os);

    const card = document.getElementById(`card-${os}`);
    if (card) {
      card.classList.add("recommended");
      const pill = card.querySelector(".rec-badge");
      if (pill) pill.classList.remove("hidden");
      const grid = document.getElementById("platform-grid");
      if (grid && grid.firstElementChild !== card) {
        grid.insertBefore(card, grid.firstElementChild);
      }
    }
  }

  function bindCopyButton(btn, sha) {
    if (!btn || !sha) return;
    btn.classList.remove("hidden");
    btn.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(sha);
        const old = btn.textContent;
        btn.textContent = "已复制 SHA-256";
        setTimeout(() => {
          btn.textContent = old;
        }, 1800);
      } catch (_err) {
        window.prompt("复制 SHA-256 校验值：", sha);
      }
    });
  }

  function renderManifest(manifest) {
    const badge = document.getElementById("version-badge");
    const navVer = document.getElementById("nav-version");
    const dateEl = document.getElementById("release-date");
    const relLink = document.getElementById("releases-link");
    const notesEl = document.getElementById("release-notes");
    const notesTag = document.getElementById("notes-version-tag");
    const emptyBanner = document.getElementById("empty-notice");
    const heroBtn = document.getElementById("hero-download-btn");
    const heroLabel = document.getElementById("hero-download-label");

    if (!manifest || !manifest.tag) {
      badge.textContent = "尚未发布正式版";
      if (navVer) navVer.textContent = "即将发布";
      dateEl.textContent = "敬请期待";
      heroLabel.textContent = "前往发布页查看";
      heroBtn.href = RELEASES_PAGE;
      heroBtn.classList.remove("disabled");
      emptyBanner.classList.remove("hidden");
      return;
    }

    emptyBanner.classList.add("hidden");
    badge.textContent = `最新版本 ${manifest.tag}`;
    if (navVer) navVer.textContent = manifest.tag;
    dateEl.textContent = formatDate(manifest.published_at) || "最新正式版";
    if (notesTag) notesTag.textContent = manifest.tag;
    if (manifest.release_url) {
      relLink.href = manifest.release_url;
    }

    const platforms = manifest.platforms || {};
    for (const key of ["windows", "macos"]) {
      const info = platforms[key];
      const btn = document.getElementById(`btn-${key}`);
      const meta = document.getElementById(`meta-${key}`);
      const shaBtn = document.getElementById(`sha-${key}`);
      if (info && info.url) {
        btn.href = info.url;
        btn.classList.remove("disabled");
        const sizeText = formatBytes(info.size_bytes);
        meta.textContent = sizeText ? `${info.filename} · ${sizeText}` : info.filename;
        if (info.sha256) {
          bindCopyButton(shaBtn, info.sha256);
        }
      } else {
        meta.textContent = "该平台安装包暂未随此版本发布";
      }
    }

    const primaryKey = detectedOs === "macos" ? "macos" : "windows";
    const primaryInfo = platforms[primaryKey] || platforms.windows || platforms.macos;
    if (primaryInfo && primaryInfo.url) {
      const osName = primaryKey === "macos" && platforms.macos ? "macOS" : "Windows";
      heroBtn.href = primaryInfo.url;
      heroBtn.classList.remove("disabled");
      heroLabel.textContent = `免费下载 ${osName} 版 · ${manifest.tag}`;
    } else {
      heroBtn.href = "#download";
      heroBtn.classList.remove("disabled");
      heroLabel.textContent = "查看下载选项";
    }

    if (manifest.notes && manifest.notes.trim()) {
      notesEl.innerHTML = renderNotesMarkdown(manifest.notes);
    } else {
      notesEl.innerHTML = `<p class="muted">请前往 <a href="${escapeHtml(manifest.release_url || RELEASES_PAGE)}" target="_blank" rel="noopener noreferrer">GitHub 发布页</a> 查看 ${escapeHtml(manifest.tag)} 完整更新详情。</p>`;
    }
  }

  function convertGitHubRelease(data) {
    if (!data || !data.tag_name) return null;
    const assets = Array.isArray(data.assets) ? data.assets : [];
    const winAsset = assets.find((a) => /windows.*\.zip$/i.test(a.name || ""));
    const macAsset = assets.find((a) => /macos.*\.zip$/i.test(a.name || ""));
    const platforms = {};
    if (winAsset) {
      platforms.windows = {
        filename: winAsset.name,
        url: winAsset.browser_download_url,
        size_bytes: winAsset.size || 0,
        sha256: "",
      };
    }
    if (macAsset) {
      platforms.macos = {
        filename: macAsset.name,
        url: macAsset.browser_download_url,
        size_bytes: macAsset.size || 0,
        sha256: "",
      };
    }
    return {
      version: String(data.tag_name).replace(/^v/i, ""),
      tag: data.tag_name,
      published_at: data.published_at || "",
      notes: data.body || "",
      release_url: data.html_url || RELEASES_PAGE,
      platforms,
    };
  }

  async function loadLatest() {
    try {
      const res = await fetch("./latest.json", { cache: "no-store" });
      if (res.ok) {
        const manifest = await res.json();
        if (manifest && manifest.tag) {
          renderManifest(manifest);
          return;
        }
      }
    } catch (_err) {
      // Fallback to GitHub Releases API below.
    }

    try {
      const res = await fetch(GITHUB_API_LATEST, {
        headers: { Accept: "application/vnd.github+json" },
      });
      if (res.ok) {
        const data = await res.json();
        renderManifest(convertGitHubRelease(data));
        return;
      }
    } catch (_err) {
      // Fall through to empty state.
    }

    renderManifest(null);
  }

  function syncNavScroll() {
    const nav = document.getElementById("top-nav");
    if (!nav) return;
    nav.classList.toggle("scrolled", window.scrollY > 36);
  }

  document.addEventListener("DOMContentLoaded", () => {
    detectedOs = detectPlatform();
    highlightPlatform(detectedOs);
    syncNavScroll();
    window.addEventListener("scroll", syncNavScroll, { passive: true });
    for (const btn of document.querySelectorAll(".tab-btn")) {
      btn.addEventListener("click", () => switchGuideTab(btn.dataset.guide));
    }
    loadLatest();
  });
})();
