import { api, newWriteKey, isLiveChange } from '/assets/rain.js';

function initShelfApp() {
  const root = document.querySelector('[data-shelf-app="1"]');
  if (!root || root.dataset.bound === '1') return;
  root.dataset.bound = '1';

  // Bookmarklet link (built client-side from current origin)
  const slot = document.getElementById('bookmarklet-slot');
  if (slot) {
    const origin = window.location.origin;
    const code = `javascript:(function(){location.href=${JSON.stringify(origin)}+'/?save_url='+encodeURIComponent(location.href)+'&save_title='+encodeURIComponent(document.title);})()`;
    const a = document.createElement('a');
    a.className = 'bookmarklet-link';
    a.href = code;
    a.textContent = '+ Save to Shelf (drag to bar)';
    slot.replaceChildren(a);
  }

  // Quick-save bookmark form
  const saveForm = document.getElementById('quick-save-form');
  if (saveForm) {
    saveForm.addEventListener('submit', async (ev) => {
      ev.preventDefault();
      const url = document.getElementById('save-url')?.value?.trim() || '';
      const title = document.getElementById('save-title')?.value?.trim() || '';
      const tags = document.getElementById('save-tags')?.value?.trim() || '';
      const notes = document.getElementById('save-notes')?.value?.trim() || '';
      const shelf_id = Number(document.getElementById('save-shelf')?.value || '0');
      if (!url) return;
      try {
        await api.createBookmark(
          { url, title, notes, tags, shelf_id },
          newWriteKey(),
        );
        if (window.Rain?.announce) window.Rain.announce('Saved to Shelf — fetching metadata...');
        window.location.href = '/';
      } catch (err) {
        if (window.Rain?.announce) {
          window.Rain.announce(err?.message || 'Could not save URL. Check that it is a valid http(s) link.');
        }
      }
    });
  }

  // New shelf form
  const shelfForm = document.getElementById('new-shelf-form');
  if (shelfForm) {
    shelfForm.addEventListener('submit', async (ev) => {
      ev.preventDefault();
      const nameEl = document.getElementById('new-shelf-name');
      const name = nameEl?.value?.trim() || '';
      if (!name) return;
      try {
        await api.createShelf({ name, description: '', is_public: false }, newWriteKey());
        if (nameEl) nameEl.value = '';
        window.location.reload();
      } catch (err) {
        if (window.Rain?.announce) window.Rain.announce(err?.message || 'Could not create shelf.');
      }
    });
  }

  // Card action buttons
  root.addEventListener('click', async (ev) => {
    const btn = ev.target.closest('button[data-action]');
    if (!btn) return;
    const card = btn.closest('article[data-bookmark-id]');
    if (!card) return;
    const id = Number(card.dataset.bookmarkId);
    const action = btn.dataset.action;

    try {
      if (action === 'delete') {
        await api.deleteBookmark(id);
        card.remove();
        return;
      }
      if (action === 'refetch') {
        await api.refetchBookmark(id, {}, newWriteKey());
        window.location.reload();
        return;
      }

      const isRead = card.dataset.read === 'true';
      const isStarred = card.dataset.starred === 'true';
      const isArchived = card.dataset.archived === 'true';
      const body = {
        title: card.dataset.title || '',
        notes: card.dataset.notes || '',
        tags: card.dataset.tags || '',
        shelf_id: Number(card.dataset.shelfId || '0'),
        is_read: action === 'toggle-read' ? !isRead : isRead,
        is_starred: action === 'toggle-star' ? !isStarred : isStarred,
        is_archived: action === 'toggle-archive' ? !isArchived : isArchived,
      };
      await api.updateBookmark(id, body);
      window.location.reload();
    } catch (err) {
      if (window.Rain?.announce) window.Rain.announce(err?.message || 'Action failed.');
    }
  });

  // Live WebSocket in-place refresh when background fetcher enriches a bookmark.
  // Never calls window.location.reload() so an initial replay cannot cause a reload loop.
  const dot = document.getElementById('live-dot');
  const label = document.getElementById('live-label');
  try {
    const ws = api.subscribe('me');
    let openedAt = 0;
    let refreshing = false;
    ws.addEventListener('open', () => {
      openedAt = Date.now();
      if (dot) dot.classList.add('connected');
      if (label) label.textContent = 'Live sync active';
    });
    ws.addEventListener('message', async (ev) => {
      if (!isLiveChange(ev.data)) return;
      if (Date.now() - openedAt < 500 || refreshing) return;
      refreshing = true;
      try {
        const res = await fetch(window.location.href, { credentials: 'same-origin' });
        if (!res.ok) return;
        const html = await res.text();
        const doc = new DOMParser().parseFromString(html, 'text/html');
        const nextList = doc.getElementById('bookmark-list');
        const curList = document.getElementById('bookmark-list');
        if (nextList && curList) {
          curList.replaceWith(nextList);
        } else {
          const nextMain = doc.querySelector('main.main');
          const curMain = document.querySelector('main.main');
          if (nextMain && curMain) curMain.replaceWith(nextMain);
        }
      } finally {
        setTimeout(() => { refreshing = false; }, 500);
      }
    });
    ws.addEventListener('close', () => {
      if (dot) dot.classList.remove('connected');
      if (label) label.textContent = 'Live sync paused';
    });
  } catch {
    // WebSocket unavailable
  }
}

document.addEventListener('DOMContentLoaded', initShelfApp);
initShelfApp();
